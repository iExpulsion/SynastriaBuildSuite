local _, NS = ...
local SBS = NS.SBS

-- The Perks tab: the perks the build's classes can use, by category, with a checkbox for whether the build has
-- each one, and a detail pane for the selected perk's effect, chosen ability and options. Edits change the build;
-- Apply Build sends them to the character.
local Editor = {}
SBS.PerkEditor = Editor

local S = SBS.Style
local C = S.colors
local Perks

local PAD, GAP, CONTROL_H = S.PAD, S.GAP, S.CONTROL_H
-- the detail pane starts PAD after the list, the same gap as between the gear doll or glyph sockets and their panes
local LIST_W, TOOLBAR_H = 380, CONTROL_H + GAP
local CHECK_W, RANK_W, STATUS_W, SET_INDENT = 28, 60, 98, 12
local SEGMENTED_W = 2 * 80 - 1
-- detail pane: the icon row, then the toggle row, then the sections
local ICON_ROW, TOGGLE_Y = 36, PAD + 36 + PAD
local SECTIONS_Y = TOGGLE_Y + CONTROL_H + PAD
local ICON, ICON_GAP = 28, 4
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local CATEGORY_ORDER = { 15, 16, 17, 18, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 13, 19, 0 }
local CATEGORY_NAMES = { [15] = "Offensive", [16] = "Defensive", [17] = "Support", [18] = "Utility", [13] = "Class", [19] = "Misc" }

local panel, current
local state = { selected = nil, filter = "build", search = "" }
Editor.state = state

local function categoryName(cat)
	local key = SBS.CLASS_KEYS[cat]
	return key and (SBS.Window.ClassText({ key }, true) .. " Class") or CATEGORY_NAMES[cat] or "Other"
end

-- Each category's heading color: a theme hue for the four general ones, the class color for a class category, and
-- the usual heading color for the rest. Class colors are made once each.
local CATEGORY_HUES = { [15] = "red", [16] = "blue", [17] = "green", [18] = "yellow" }
local classColors = {}

local function categoryColor(cat)
	local hue = CATEGORY_HUES[cat]
	local key = SBS.CLASS_KEYS[cat]
	local raid = key and RAID_CLASS_COLORS and RAID_CLASS_COLORS[key]
	if raid and not classColors[cat] then classColors[cat] = { raid.r, raid.g, raid.b, 1 } end
	return hue and S.colors[hue] or classColors[cat]
end

-- The heading a perk is listed under: a named category, its class's category, or 0 (Other).
local function categoryOf(perk)
	return CATEGORY_NAMES[perk.cat] and perk.cat or SBS.CLASS_KEYS[perk.cat] and perk.cat or 0
end

Editor.CATEGORY_ORDER = CATEGORY_ORDER
Editor.CategoryOf, Editor.CategoryName, Editor.CategoryColor = categoryOf, categoryName, categoryColor

local function spellIcon(id)
	return id and select(3, GetSpellInfo(id)) or QUESTION
end

local function buildMask(build)
	return Perks.ClassMask(build.classes and #build.classes > 0 and build.classes or SBS:PlayerClasses())
end

-- Misc perks are edited in the shared list, every other perk in the build.
local function entryFor(id)
	local entry
	if Perks.IsShared(id) then entry = Perks.SharedEntry(id) else entry = Perks.Entry(current, id) end
	return entry
end

-- What applying the build would do to each perk, by perk ID. Empty, with `off` set, for a build linked to a spec
-- that isn't active, since the character's perks belong to another spec.
local function planLookup(build)
	local plan = Perks.BuildPlan(build)
	local look = { plan = plan, activate = {}, deactivate = {}, skipped = {}, options = {}, off = not SBS.Window.IsComparing(build) }
	if look.off then plan = { activate = {}, deactivate = {}, skipped = {}, options = {}, spells = {} } end
	for _, id in ipairs(plan.activate) do look.activate[id] = true end
	for _, id in ipairs(plan.deactivate) do look.deactivate[id] = true end
	for _, s in ipairs(plan.skipped) do look.skipped[s.id] = s.reason end
	for _, o in ipairs(plan.options) do look.options[o.id] = true end
	for _, s in ipairs(plan.spells) do look.options[s.id] = true end
	return look
end

local function rowStatus(id, entry, look)
	local status
	if look.off then status = nil
	elseif look.skipped[id] then status = S.Hex(C.muted, "Skipped")
	elseif entry and look.activate[id] then status = S.Hex(C.warn, "To Activate")
	elseif entry then status = S.Hex(C.muted, "Active")
	elseif look.deactivate[id] then status = S.Hex(C.bad, "To Deactivate")
	elseif Perks.IsShared(id) and not Perks.IsChosen(id) and not Perks.Locked(PerkMgrPerks[id]) then
		status = S.Hex(C.muted, "Not Chosen")
	end
	if entry and look.options[id] and not look.skipped[id] and not look.activate[id] then
		status = S.Hex(C.warn, "Options Differ")
	end
	return status
end

-- The character's rank out of the perk's ranks, and its color: green "Max" at the last of several, yellow at 0 for a
-- perk that isn't learned.
local function rankText(perk)
	local rank, maxRank = GetPerkAcquired(perk.id), perk.levels and #perk.levels or 0
	local text, color = tostring(rank or 0), rank and C.muted or C.warn
	if rank and maxRank > 1 and rank >= maxRank then
		text, color = "Max", C.good
	elseif maxRank > 0 then
		text = text .. "/" .. maxRank
	end
	return text, color
end

local function toggle(id)
	local perk = PerkMgrPerks[id]
	if perk and not Perks.Locked(perk) then
		state.selected = id
		local on
		if Perks.IsShared(id) then on = Perks.ToggleShared(id) else on = Perks.Toggle(current, id) end
		PlaySound(on and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
		SBS:Changed()
	end
end

local function selectPerk(id)
	state.selected = id
	SBS.Window.Render()
end

local function perkTooltip(tt, perk)
	local id, shared, locked = perk.id, Perks.IsShared(perk.id), Perks.Locked(perk)
	tt:AddLine(perk.name, 1, 1, 1)
	tt:AddLine(categoryName(perk.cat), 0.6, 0.6, 0.66)
	local desc = Perks.Description(id, GetPerkAcquired(id) or 1)
	if desc then tt:AddLine(desc, 1, 1, 1, true) end
	tt:AddLine(locked and "This perk can't be activated or deactivated. Click for details."
		or shared and "Check to add it to Shared Perks. Click the name for details and options."
		or "Check to add it to the build. Click the name for details and options.", 0.6, 0.6, 0.66, true)
	if shared and not locked and not Perks.IsChosen(id) then
		tt:AddLine("Not chosen yet, so builds leave it as it is. To have them turn it off, check it, then uncheck it.",
			0.6, 0.6, 0.66, true)
	end
end

-- List ------------------------------------------------------------------------------------------------------

local function visiblePerks(build, mask, look)
	local byCat = {}
	for id, perk in pairs(PerkMgrPerks) do
		local entry = entryFor(id)
		local relevant = entry or look.deactivate[id] or id == state.selected
			or ((state.filter == "all" or build.sharedOnly) and Perks.UsableFor(perk, mask))
		local matches = state.search == "" or (perk.name or ""):lower():find(state.search, 1, true)
		-- Misc perks are listed only under Shared Perks, and Shared Perks lists nothing else
		local inMode = Perks.IsShared(id) == (build.sharedOnly == true)
		if relevant and matches and inMode then
			local cat = categoryOf(perk)
			byCat[cat] = byCat[cat] or {}
			table.insert(byCat[cat], perk)
		end
	end
	for _, perks in pairs(byCat) do
		table.sort(perks, function(a, b)
			if (a.sort or 0) ~= (b.sort or 0) then return (a.sort or 0) < (b.sort or 0) end
			return (a.name or ""):upper() < (b.name or ""):upper()
		end)
	end
	return byCat
end

local function categoryStatus(build, cat, mask)
	local count = cat == Perks.SHARED_CAT and Perks.SharedCount() or Perks.CategoryCount(build, cat, mask)
	local index = Perks.LimitIndex(cat)
	local text
	if index == 6 or index == 0 then
		text = S.Hex(C.muted, count)
	else
		local limit = GetPerkLimit(index) or 0
		text = S.Hex(count > limit and C.warn or C.muted, ("%d / %d"):format(count, limit))
	end
	return text
end

-- Whether a set perk counts for the build: it's in the build, or it can't be toggled (like the Buffs perks class
-- unlocks grant) and the character has it.
local function inSet(id)
	local perk = PerkMgrPerks[id]
	return entryFor(id) ~= nil or (perk ~= nil and Perks.Locked(perk) and GetPerkActive(id) and GetPerkAcquired(id) ~= nil) == true
end

-- "5 / 8" for the set's counted perks, green once a bonus is active.
local function setStatus(set)
	local count, total = Perks.SetCount(set, inSet)
	local active = false
	for _, b in ipairs(Perks.SetBonuses(set, inSet)) do active = active or b.active end
	return S.Hex(active and C.good or C.muted, ("%d / %d"):format(count, total))
end

local SET_NOTE = "Counts the set's perks in this build, plus locked ones your character has."

local function setTooltip(tt, set)
	tt:AddLine(set.name, 1, 1, 1)
	for _, b in ipairs(Perks.SetBonuses(set, inSet)) do tt:AddLine(b.text, 1, 1, 1, true) end
	tt:AddLine(SET_NOTE, 0.6, 0.6, 0.66, true)
end

-- Collapsed categories are saved; searching shows every one open, so a match is never hidden.
local function collapsed(cat)
	return state.search == "" and (SBS.db.perksCollapsed or {})[cat] == true
end

local function toggleCollapsed(cat)
	if state.search == "" then
		SBS.db.perksCollapsed = SBS.db.perksCollapsed or {}
		SBS.db.perksCollapsed[cat] = not SBS.db.perksCollapsed[cat] or nil
		SBS.Window.Render()
	end
end

local function categoryTooltip(tt, cat)
	tt:AddLine(categoryName(cat), 1, 1, 1)
	tt:AddLine(cat == Perks.SHARED_CAT and "Misc perks every build applies. Not included in exports."
		or "Perks in this build, and how many can be on at once.", 0.8, 0.8, 0.8, true)
	if state.search == "" then
		tt:AddLine(collapsed(cat) and "Click to expand." or "Click to collapse.", 0.6, 0.6, 0.66)
	end
end

-- A category's perks with each set's members together under the set, sets first in the order their first
-- perk sorts, then the perks in no set.
local function groupBySet(perks)
	local groups, loose, index = {}, {}, {}
	for _, perk in ipairs(perks) do
		local set = SBS.Perks.SetOf(perk.id)
		if set then
			if not index[set] then
				groups[#groups + 1] = { set = set, perks = {} }
				index[set] = groups[#groups]
			end
			table.insert(index[set].perks, perk)
		else
			loose[#loose + 1] = perk
		end
	end
	if #loose > 0 then groups[#groups + 1] = { perks = loose } end
	return groups
end
Editor.GroupBySet = groupBySet

-- The list's rows: { cat, counts } for a category's heading, { set, counts } for a set's row, and { perk, entry,
-- status, indent } for a perk. The second return is the first perk listed.
local function listItems(build, mask, look)
	local items, first = {}, nil
	local byCat = visiblePerks(build, mask, look)
	for _, cat in ipairs(CATEGORY_ORDER) do
		local groups = groupBySet(byCat[cat] or {})
		if groups[1] then
			first = first or groups[1].perks[1].id
			items[#items + 1] = { cat = cat, counts = categoryStatus(build, cat, mask) }
		end
		for _, group in ipairs(collapsed(cat) and {} or groups) do
			local set = group.set
			if set then items[#items + 1] = { set = set, counts = setStatus(set) } end
			for _, perk in ipairs(group.perks) do
				local entry = entryFor(perk.id)
				items[#items + 1] = { perk = perk, entry = entry, status = rowStatus(perk.id, entry, look),
					indent = set and SET_INDENT or 0 }
			end
		end
	end
	return items, first
end

local function cell(item, key)
	local text, color
	if item.set then
		if key == "name" then text, color = item.set.name, C.set elseif key == "status" then text = item.counts end
	elseif key == "name" then
		text, color = item.perk.name, GetPerkAcquired(item.perk.id) and C.text or C.muted
	elseif key == "rank" then
		text, color = rankText(item.perk)
	elseif key == "status" then
		text = item.status
	end
	return text, color
end

local function checked(item)
	local on
	if item.perk and not Perks.Locked(item.perk) then on = item.entry ~= nil end
	return on
end

local function rowTooltip(tt, item)
	if item.cat then categoryTooltip(tt, item.cat)
	elseif item.set then setTooltip(tt, item.set)
	else perkTooltip(tt, item.perk) end
end

local function rowClick(item)
	if item.cat then toggleCollapsed(item.cat) elseif item.perk then selectPerk(item.perk.id) end
end

-- The list goes back to its top for another build, filter or search, and stays put otherwise.
local shownFor = {}

local function renderList(build, mask, look)
	local items, first = listItems(build, mask, look)
	if not (state.selected and PerkMgrPerks[state.selected]) then state.selected = first end
	local same = shownFor.build == build and shownFor.filter == state.filter and shownFor.search == state.search
	shownFor.build, shownFor.filter, shownFor.search = build, state.filter, state.search
	panel.list:SetItems(items, state.search ~= "" and "No Perks Match" or build.sharedOnly and "No Misc Perks to Show"
		or "No Perks Yet: Show All Perks to Add Some", same)
end

-- Detail pane -----------------------------------------------------------------------------------------------

local function pooled(pool, i, make)
	pool[i] = pool[i] or make()
	return pool[i]
end

-- A spell's icon to click in the details.
local function newIcon(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(ICON, ICON)
	S.Panel(b, { 0, 0, 0, 1 }, C.border)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local hover = S.Solid(b, "HIGHLIGHT", { 1, 1, 1, 0.15 })
	hover:SetAllPoints(b.icon)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

-- One of a Hunter's pet aspects: a click turns it on or off in the build. Untamed kinds can be planned too.
local function newAspect(parent)
	local b = newIcon(parent)
	b:SetScript("OnClick", function(self)
		if self.editable then
			Perks.TogglePetAspect(current, self.aspect.index)
			PlaySound(self.aspect.on and "igMainMenuOptionCheckBoxOff" or "igMainMenuOptionCheckBoxOn")
			SBS:Changed()
		else
			UIErrorsFrame:AddMessage("Add the perk first.", 1, 0.3, 0.3)
		end
	end)
	b:SetScript("OnEnter", function(self)
		local a = self.aspect
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink("spell:" .. a.spell)
		if a.exotic then GameTooltip:AddLine("This is an exotic beast and needs the Beast Mastery talent.", 1, 0.2, 1, true) end
		if a.untamed then GameTooltip:AddLine("You haven't tamed this kind of beast yet.", 1, 0.2, 0.2, true) end
		GameTooltip:AddLine(a.on and "Click to turn it off in this build." or "Click to turn it on in this build.", 0.6, 0.6, 0.66, true)
		GameTooltip:Show()
	end)
	return b
end

local function newAbility(parent)
	local b = newIcon(parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(self, mouse)
		local entry = entryFor(self.perk)
		if entry then
			entry.spell = mouse == "RightButton" and 0 or self.spell
			Perks.Edited(entry)
			PlaySound("igMainMenuOptionCheckBoxOn")
			SBS:Changed()
		else
			UIErrorsFrame:AddMessage("Add the perk first.", 1, 0.3, 0.3)
		end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink("spell:" .. self.spell)
		if bit.band(self.flags or 0, 1) ~= 0 then GameTooltip:AddLine("(This ability deals damage)", 1, 0.2, 0.2) end
		if bit.band(self.flags or 0, 2) ~= 0 then GameTooltip:AddLine("(This ability heals)", 0.2, 1, 0.2) end
		GameTooltip:AddLine("Left-click to choose it, right-click to clear the choice.", 0.6, 0.6, 0.66, true)
		GameTooltip:Show()
	end)
	return b
end

local function newOption(parent, width)
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(width, 22)
	S.Highlight(row)
	row.check = S.Check(row, nil, function() row:Click() end)
	row.check:SetPoint("LEFT", 4, 0)
	row.label = S.Text(row, "small")
	row.label:SetPoint("LEFT", row.check, "RIGHT", 8, 0)
	row.label:SetPoint("RIGHT", -4, 0)
	row:SetScript("OnClick", function(self)
		local entry = entryFor(self.perk)
		if entry and entry.known then Perks.TakeOptions(self.perk, entry, true) end
		if entry and Perks.SetOption(entry, self.options, self.index, not self.check.on) then
			Perks.Edited(entry)
			PlaySound("igMainMenuOptionCheckBoxOn")
			SBS:Changed()
		elseif not entry then
			UIErrorsFrame:AddMessage("Add the perk first.", 1, 0.3, 0.3)
		end
	end)
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(self.label:GetText(), 1, 1, 1)
		if self.tip and self.tip ~= "" then GameTooltip:AddLine(self.tip, 1, 0.82, 0, true) end
		if self.group then GameTooltip:AddLine("Only one option in this group can be on at a time.", 0.6, 0.6, 0.66, true) end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

local function renderDetail(build, mask, look)
	local d = panel.detail
	local id = state.selected
	local perk = id and PerkMgrPerks[id]
	if perk then d.child:Show() d.none:Hide() else d.child:Hide() d.none:Show() end
	if perk then
		local child, width = d.child, d.innerW
		local entry = entryFor(id)
		local shared = Perks.IsShared(id)
		local rank, maxRank = GetPerkAcquired(id), perk.levels and #perk.levels or 0
		d.icon:SetTexture(spellIcon(perk.icon))
		d.name:SetText(perk.name)
		d.sub:SetText(categoryName(perk.cat) .. "   " .. (rank and ("Rank %d/%d"):format(rank, maxRank)
			or S.Hex(C.warn, "Not Learned")))

		local locked = Perks.Locked(perk)
		if shared then
			d.toggle:SetLabel(entry and "Remove from Shared" or "Add to Shared")
		else
			d.toggle:SetLabel(entry and "Remove from Build" or "Add to Build")
		end
		d.toggle:SetKind("secondary")
		if locked then d.toggle:Disable() else d.toggle:Enable() end
		d.toggle.tooltipText = locked and "This perk can't be activated or deactivated."
			or shared and "Misc perks go in Shared Perks, which every build applies." or nil
		local onChar = GetPerkActive(id)
		d.state:SetText(rowStatus(id, entry, look) or look.off and "" or S.Hex(C.muted, onChar and "Active Now" or "Inactive Now"))

		local y = SECTIONS_Y
		local function header(fs, text)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", PAD, -y)
			fs:SetText(text)
			fs:Show()
			y = y + 18
		end
		local function body(fs, text)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", PAD, -y)
			fs:SetWidth(width)
			fs:SetText(text)
			fs:Show()
			y = y + (fs:GetStringHeight() or 14) + PAD
		end

		local function effect(head, fs, at, label)
			local desc = at and at >= 1 and at <= maxRank and Perks.Description(id, at)
			if desc then
				header(head, ("Rank %d (%s)"):format(at, label))
				body(fs, desc)
			else
				head:Hide()
				fs:Hide()
			end
		end
		local nextRank = (rank or 0) + 1
		effect(d.effectHead, d.effect, rank, "Current")
		effect(d.nextHead, d.next, nextRank, rank and "Next" or "Once Learned")
		effect(d.maxHead, d.max, maxRank > nextRank and maxRank or nil, "Max")

		local abilities = Perks.HasAbility(perk) and Perks.Abilities(id, mask) or {}
		local perRow = math.max(1, math.floor((width + ICON_GAP) / (ICON + ICON_GAP)))
		for i, a in ipairs(abilities) do
			local b = pooled(d.abilities, i, function() return newAbility(child) end)
			b.perk, b.spell, b.flags = id, a.spell, a.flags
			b.icon:SetTexture(spellIcon(a.spell))
			local chosen = entry and entry.spell == a.spell
			b:SetBackdropBorderColor(unpack(chosen and C.accent or C.border))
			b.icon:SetDesaturated(entry ~= nil and not chosen and (entry.spell or 0) ~= 0)
			b:SetAlpha(entry and 1 or 0.5)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", PAD + ((i - 1) % perRow) * (ICON + ICON_GAP), -(y + 36 + math.floor((i - 1) / perRow) * (ICON + ICON_GAP)))
			b:Show()
		end
		for i = #abilities + 1, #d.abilities do d.abilities[i]:Hide() end
		if #abilities > 0 then
			header(d.abilityHead, "Ability")
			local spell = entry and (entry.spell or 0) ~= 0 and entry.spell
			d.abilityNote:ClearAllPoints()
			d.abilityNote:SetPoint("TOPLEFT", PAD, -y)
			d.abilityNote:SetWidth(width)
			d.abilityNote:SetText(spell and (GetSpellInfo(spell) or tostring(spell))
				or S.Hex(C.muted, entry and "None Chosen" or "Add the Perk to Choose an Ability"))
			d.abilityNote:Show()
			y = y + 18 + math.ceil(#abilities / perRow) * (ICON + ICON_GAP) + PAD
		else
			d.abilityHead:Hide()
			d.abilityNote:Hide()
		end

		-- a Hunter's pet aspects, which belong to the build rather than to one perk of the set
		local aspects = Perks.HasPetAspects(id) and Perks.PetAspects(build.pet) or {}
		if #aspects > 0 then
			local names, limit, editable = {}, Perks.PetAspectLimit(id, inSet), false
			for _, w in ipairs(build.perks or {}) do editable = editable or Perks.HasPetAspects(w.id) end
			for _, a in ipairs(aspects) do
				if a.on then names[#names + 1] = ((GetSpellInfo(a.spell) or tostring(a.spell)):gsub("^Aspect: ", "")) end
			end
			header(d.petHead, "Pet Aspects   " .. S.Hex(#names > limit and C.warn or C.muted, ("%d / %d"):format(#names, limit)))
			body(d.pet, #names > 0 and table.concat(names, ", ") or S.Hex(C.muted, not editable and "Add the Perk to Choose Aspects"
				or build.pet and "None Chosen" or "Not Chosen: Your Pet Stays as It Is"))
			y = y - PAD + ICON_GAP
			for i, a in ipairs(aspects) do
				local b = pooled(d.aspects, i, function() return newAspect(child) end)
				b.aspect, b.editable = a, editable
				b.icon:SetTexture(spellIcon(a.spell))
				b.icon:SetDesaturated(a.untamed)
				b:SetBackdropBorderColor(unpack(a.on and C.accent or C.border))
				b:SetAlpha(editable and (a.on or not a.untamed) and 1 or 0.5)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", PAD + ((i - 1) % perRow) * (ICON + ICON_GAP), -(y + math.floor((i - 1) / perRow) * (ICON + ICON_GAP)))
				b:Show()
			end
			y = y + math.ceil(#aspects / perRow) * (ICON + ICON_GAP) + PAD
		else
			d.petHead:Hide()
			d.pet:Hide()
		end
		for i = #aspects + 1, #d.aspects do d.aspects[i]:Hide() end

		local set = Perks.SetOf(id)
		if set then
			local count, total = Perks.SetCount(set, inSet)
			header(d.setHead, ("Set: %s   %s"):format(set.name, S.Hex(C.muted, ("%d / %d"):format(count, total))))
			-- the set's counted perks, green when they count, then its bonuses, as the Perk Manager shows them
			local members = {}
			for _, member in ipairs(set.perks or {}) do
				if Perks.SetCounts(member) then members[#members + 1] = member end
			end
			table.sort(members, function(a, b) return PerkMgrPerks[a].name:upper() < PerkMgrPerks[b].name:upper() end)
			local names = {}
			for _, member in ipairs(members) do
				names[#names + 1] = S.Hex(inSet(member) and C.good or C.muted, "    " .. PerkMgrPerks[member].name)
			end
			local lines = { table.concat(names, "\n") }
			for _, b in ipairs(Perks.SetBonuses(set, inSet)) do lines[#lines + 1] = b.text end
			if Perks.SetCounts(id) == false then lines[#lines + 1] = S.Hex(C.muted, "This perk doesn't count toward the set.") end
			lines[#lines + 1] = S.Hex(C.muted, SET_NOTE)
			body(d.set, table.concat(lines, "\n\n"))
		else
			d.setHead:Hide()
			d.set:Hide()
		end

		local options = Perks.Options(id, mask)
		for i, o in ipairs(options) do
			local row = pooled(d.options, i, function() return newOption(child, width) end)
			row.perk, row.options, row.index, row.tip, row.group = id, options, o.index, o.tip, o.group
			row.label:SetText(o.name)
			row.check:SetChecked(entry and bit.band(Perks.EntryOptions(id, entry), bit.lshift(1, o.index - 1)) ~= 0)
			row.check:SetEnabled(entry ~= nil)
			row.label:SetTextColor(unpack(entry and C.text or C.muted))
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", PAD - 4, -(y + 18 + (i - 1) * 22))
			row:Show()
		end
		for i = #options + 1, #d.options do d.options[i]:Hide() end
		if #options > 0 then
			header(d.optionHead, "Options")
			y = y + #options * 22 + PAD
		else
			d.optionHead:Hide()
		end

		local info = Perks.Info(id)
		if #info > 0 then
			header(d.infoHead, "Notes")
			body(d.info, S.Hex(C.muted, table.concat(info, "\n\n")))
		else
			d.infoHead:Hide()
			d.info:Hide()
		end

		child:SetHeight(y)
		d.scroll:UpdateScrollChildRect()
		d.updateBar()
	end
end

-- Toolbar ---------------------------------------------------------------------------------------------------

-- Shared Perks always lists every Misc perk, so it has no In Build / All Perks switch and the search fills the row.
local function renderToolbar()
	local shared = current.sharedOnly == true
	panel.showBuild:SetKind(state.filter == "build" and "selected" or "secondary")
	panel.showAll:SetKind(state.filter == "all" and "selected" or "secondary")
	if shared then panel.showBuild:Hide() panel.showAll:Hide() else panel.showBuild:Show() panel.showAll:Show() end
	panel.search:ClearAllPoints()
	if shared then
		panel.search:SetPoint("TOPLEFT", 0, 0)
		panel.search:SetWidth(LIST_W)
	else
		panel.search:SetPoint("LEFT", panel.showAll, "RIGHT", GAP, 0)
		panel.search:SetWidth(LIST_W - SEGMENTED_W - GAP)
	end
end

local function summary(look)
	local plan = look.plan
	local changes = #plan.activate + #plan.deactivate
	local text
	local options = #plan.options + #plan.spells
	local pet = SBS.Build.PetChange(current)
	local aspects = pet and #Perks.PetAspectChanges(pet, GetHunterBM()) or 0
	if changes + options + aspects == 0 then
		text = S.Hex(C.good, current.sharedOnly and "Your Misc Perks Match Shared Perks" or "Your Perks Match This Build")
	else
		-- only the counts that aren't zero, so the line fits the footer
		local parts = {}
		if #plan.activate > 0 then parts[#parts + 1] = #plan.activate .. " to Activate" end
		if #plan.deactivate > 0 then parts[#parts + 1] = #plan.deactivate .. " to Deactivate" end
		if options > 0 then parts[#parts + 1] = S.Count(options, "Option Change") end
		if aspects > 0 then parts[#parts + 1] = S.Count(aspects, "Aspect Change") end
		text = table.concat(parts, ", ")
		if changes > 0 and not Perks.Writable() then
			text = text .. "   " .. S.Hex(C.warn, "Visit an Innkeeper")
		end
	end
	return text
end

function Editor.Render(build)
	if build ~= current then state.selected = nil end
	current = build
	Perks = SBS.Perks
	local text
	renderToolbar()
	if PerkMgrPerks then
		local mask = buildMask(build)
		local look = planLookup(build)
		renderList(build, mask, look)
		renderDetail(build, mask, look)
		text = summary(look)
	else
		panel.list:SetItems({}, "Perk Data Hasn't Arrived from the Server Yet")
		state.selected = nil
		renderDetail(build, 0, nil)
	end
	return text
end

-- Construction ----------------------------------------------------------------------------------------------

local function createDetail(width, height)
	local d = CreateFrame("Frame", nil, panel)
	d:SetSize(width, height)
	S.Well(d)
	-- the scrolling detail sits inside the well's frame, however thick the theme draws it
	local wi = 1 + S.metrics.wellInset
	d.scroll = CreateFrame("ScrollFrame", "SynastriaBuildSuitePerkDetail", d, "UIPanelScrollFrameTemplate")
	d.scroll:SetPoint("TOPLEFT", wi, -wi)
	d.scroll:SetPoint("BOTTOMRIGHT", -11 - wi, wi)
	local child = CreateFrame("Frame", nil, d.scroll)
	child:SetSize(width - 12 - 2 * wi, height)
	d.scroll:SetScrollChild(child)
	d.child, d.innerW = child, width - 12 - 2 * wi - 2 * PAD
	d.updateBar = S.List.AutoHideBar(d.scroll, "SynastriaBuildSuitePerkDetail")

	d.none = S.Text(d, "small", C.muted)
	d.none:SetPoint("CENTER")
	d.none:SetText("Select a perk to see its details.")

	d.icon = child:CreateTexture(nil, "ARTWORK")
	d.icon:SetSize(ICON_ROW, ICON_ROW)
	d.icon:SetPoint("TOPLEFT", PAD, -PAD)
	d.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- name and sub line (about 30px together) centered beside the icon
	d.name = S.Text(child, "large")
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", GAP, -3)
	d.name:SetPoint("RIGHT", -PAD, 0)
	d.sub = S.Text(child, "small", C.muted)
	d.sub:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -4)
	d.sub:SetPoint("RIGHT", -PAD, 0)
	d.toggle = S.Button(child, "Add to Build", "secondary", 130, function() toggle(state.selected) end)
	d.toggle:SetPoint("TOPLEFT", PAD, -TOGGLE_Y)
	d.state = S.Text(child, "small")
	d.state:SetPoint("LEFT", d.toggle, "RIGHT", GAP, 0)
	d.state:SetPoint("RIGHT", -PAD, 0)

	for _, key in ipairs({ "effect", "next", "max", "pet", "set", "info" }) do
		d[key .. "Head"] = S.Text(child, "normal", C.heading)
		d[key] = S.Text(child, "small")
	end
	d.abilityHead = S.Text(child, "normal", C.heading)
	d.abilityNote = S.Text(child, "small")
	d.optionHead = S.Text(child, "normal", C.heading)
	d.abilities, d.aspects, d.options = {}, {}, {}
	return d
end

function Editor.Create(parent, width, height)
	Perks = SBS.Perks
	panel = CreateFrame("Frame", nil, parent)
	panel:SetSize(width, height)

	-- a segmented button: the two halves share their middle border
	panel.showBuild = S.Button(panel, "In Build", "selected", 80, function()
		state.filter = "build"
		SBS.Window.Render()
	end, "Show the perks in this build, and any it would turn off.")
	panel.showBuild:SetPoint("TOPLEFT", 0, 0)
	panel.showAll = S.Button(panel, "All Perks", "secondary", 80, function()
		state.filter = "all"
		SBS.Window.Render()
	end, "Show every perk the build's classes can use.")
	panel.showAll:SetPoint("LEFT", panel.showBuild, "RIGHT", -1, 0)
	panel.search = S.Input(panel, "SynastriaBuildSuitePerkSearch", LIST_W - SEGMENTED_W - GAP, "Search Perks", 40)
	panel.search:SetPoint("LEFT", panel.showAll, "RIGHT", GAP, 0)
	panel.search:HookScript("OnTextChanged", function(self)
		state.search = self:GetText():lower()
		SBS.Window.Render()
	end)

	-- Companion's perk list, with a checkbox for the build in front
	panel.list = S.Table.New(panel, "SynastriaBuildSuitePerkList", LIST_W, height - TOOLBAR_H, {
		columns = {
			{ key = "in", label = "", width = CHECK_W, sortable = false, check = true },
			{ key = "name", label = "Perk", width = 180, stretch = true, sortable = false },
			{ key = "rank", label = "Rank", width = RANK_W, justify = "RIGHT", sortable = false },
			{ key = "status", label = "Status", width = STATUS_W, justify = "RIGHT", sortable = false },
		},
		rowH = 20, icons = true, cell = cell,
		icon = function(item) return item.perk and spellIcon(item.perk.icon) end,
		indent = function(item) return item.indent end,
		header = function(item) return item.cat and categoryName(item.cat) end, headerClicks = true, stickyHeaders = true,
		headerColor = function(item) return categoryColor(item.cat) end,
		headerStatus = function(item) return item.counts end,
		collapsed = function(item) return collapsed(item.cat) end,
		checked = checked,
		onCheck = function(item) toggle(item.perk.id) end,
		isSelected = function(item) return item.perk ~= nil and item.perk.id == state.selected end,
		tooltip = rowTooltip,
		onClick = rowClick,
	})
	panel.list.frame:SetPoint("TOPLEFT", 0, -TOOLBAR_H)

	panel.detail = createDetail(width - LIST_W - PAD, height)
	panel.detail:SetPoint("TOPLEFT", LIST_W + PAD, 0)
	return panel
end
