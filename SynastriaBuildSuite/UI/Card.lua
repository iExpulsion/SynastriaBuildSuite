local _, NS = ...
local SBS = NS.SBS

-- The Build Card: a whole build on one screen, laid out to screenshot and post (on Discord, say). Read only; every
-- perk, talent, glyph and item shows its tooltip on hover.
local Card = {}
SBS.Card = Card

local S = SBS.Style
local C = S.colors

local PAD = S.PAD
-- a full card is as wide as talents, gear and affixes side by side, which is also four perk columns
local TALENT_W, GEAR_W, AFFIX_W, NOTES_W, COL_GAP = 328, 250, 250, 328, 20
local PERK_COLUMNS, DETAIL_COLUMNS, PERK_W, ASPECT_W = 4, 3, 202, 110
local W = PAD + TALENT_W + COL_GAP + GEAR_W + COL_GAP + AFFIX_W + PAD
local CLOSE_W = 56
local CLASS_ICON = 34
local HEADER_H = PAD + CLASS_ICON + PAD
local SECTION_H, LINE_H, SMALL_H, BLOCK_GAP = 22, 16, 13, 14
local GEAR_ROW, GEAR_ICON, GLYPH_ICON, PERK_ROW = 22, 18, 16, 20
local TREE_HEAD, AFFIX_ROW, AFFIX_NUMBER_W = 20, 20, 16
local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

local frame, current
local pools, used = { text = {}, hot = {}, rule = {}, icon = {} }, {}

local function showTip(self)
	if self.tip then
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		self.tip(GameTooltip)
		GameTooltip:Show()
	end
end

local function hideTip()
	GameTooltip:Hide()
end

local function acquire(kind, make)
	used[kind] = (used[kind] or 0) + 1
	local item = pools[kind][used[kind]] or make()
	pools[kind][used[kind]] = item
	item:ClearAllPoints()
	item:Show()
	return item
end

local function releaseAll()
	for kind, list in pairs(pools) do
		for _, item in ipairs(list) do item:Hide() end
		used[kind] = 0
	end
end

local function text(x, y, size, color, width, value, justify)
	local fs = acquire("text", function() return frame.body:CreateFontString(nil, "ARTWORK") end)
	S.SetFont(fs, size)
	fs:SetTextColor(unpack(color or C.text))
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	fs:SetWidth(width)
	fs:SetPoint("TOPLEFT", frame.body, "TOPLEFT", x, -y)
	fs:SetText(value)
	return fs
end

-- An invisible area over a row of text that shows the row's tooltip.
local function hot(x, y, width, height, tip)
	local b = acquire("hot", function()
		local h = CreateFrame("Button", nil, frame.body)
		h:SetScript("OnEnter", showTip)
		h:SetScript("OnLeave", hideTip)
		return h
	end)
	b:SetSize(width, height)
	b:SetPoint("TOPLEFT", frame.body, "TOPLEFT", x, -y)
	b.tip = tip
	return b
end

local function rule(x, y, width)
	local t = acquire("rule", function() return S.Solid(frame.body, "BORDER", C.border) end)
	t:SetVertexColor(unpack(C.border))
	t:SetSize(width, 1)
	t:SetPoint("TOPLEFT", frame.body, "TOPLEFT", x, -y)
	return t
end

-- An icon with a 1px border in `border` (dimmed when `dim`), and a rank badge when `rank` is given.
local function icon(x, y, size, texture, tip, border, dim, rank)
	local b = acquire("icon", function()
		local i = CreateFrame("Button", nil, frame.body)
		S.Panel(i, { 0, 0, 0, 1 }, C.border)
		i.icon = i:CreateTexture(nil, "ARTWORK")
		i.icon:SetPoint("TOPLEFT", 1, -1)
		i.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		i.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		i.badge = S.Solid(i, "OVERLAY", { 0, 0, 0, 0.85 })
		i.badge:SetSize(12, 11)
		i.badge:SetPoint("BOTTOMRIGHT", i, "BOTTOMRIGHT", 3, -3)
		i.rank = S.Text(i, "small", C.text, "OVERLAY")
		i.rank:SetPoint("CENTER", i.badge, "CENTER", 0, 0)
		i:SetScript("OnEnter", showTip)
		i:SetScript("OnLeave", hideTip)
		return i
	end)
	b:SetSize(size, size)
	b:SetPoint("TOPLEFT", frame.body, "TOPLEFT", x, -y)
	b:SetBackdropBorderColor(unpack(border or C.border))
	b.icon:SetTexture(texture or QUESTION)
	b.icon:SetDesaturated(dim == true)
	b.icon:SetAlpha(dim and 0.3 or 1)
	b.tip = tip
	if rank then
		b.rank:SetText(rank)
		b.rank:Show()
		b.badge:Show()
	else
		b.rank:Hide()
		b.badge:Hide()
	end
	return b
end

-- A section title with an optional note on its right, over a rule. Returns the y below it.
local function heading(x, y, width, label, note, color)
	text(x, y, "normal", color or C.heading, width, label)
	if note then text(x, y + 1, "small", C.muted, width, note, "RIGHT") end
	rule(x, y + 16, width)
	return y + SECTION_H
end

local function spellIcon(id)
	return id and select(3, GetSpellInfo(id)) or QUESTION
end

local function itemTip(id)
	return function(tt) tt:SetHyperlink("item:" .. id) end
end

-- Perks ------------------------------------------------------------------------------------------------------

local function perkGroups(build)
	local Editor = SBS.PerkEditor
	local groups = {}
	for _, entry in ipairs(build.perks or {}) do
		local perk = PerkMgrPerks and PerkMgrPerks[entry.id]
		local cat = perk and Editor.CategoryOf(perk) or 0
		groups[cat] = groups[cat] or {}
		table.insert(groups[cat], { id = entry.id, entry = entry, perk = perk, name = SBS.Perks.Name(entry.id) })
	end
	for _, list in pairs(groups) do
		table.sort(list, function(a, b)
			local sa, sb = a.perk and a.perk.sort or 0, b.perk and b.perk.sort or 0
			if sa ~= sb then return sa < sb end
			return a.name:upper() < b.name:upper()
		end)
	end
	return groups
end

-- The perk's chosen ability and the options set on it, as lines that fit `width`.
local function perkChoices(entry, mask, width)
	local parts = {}
	if (entry.spell or 0) ~= 0 then parts[#parts + 1] = GetSpellInfo(entry.spell) or ("Spell " .. entry.spell) end
	if (entry.opt or 0) ~= 0 and PerkMgrPerks and PerkMgrPerks[entry.id] then
		for _, o in ipairs(SBS.Perks.Options(entry.id, mask)) do
			if bit.band(entry.opt, bit.lshift(1, o.index - 1)) ~= 0 then parts[#parts + 1] = o.name end
		end
	end
	local lines = {}
	for i, part in ipairs(parts) do
		if i < #parts then part = part .. "," end
		local joined = lines[1] and lines[#lines] .. " " .. part
		if joined and S.TextWidth(joined, "small") <= width then lines[#lines] = joined else lines[#lines + 1] = part end
	end
	return lines
end

local function perkTip(row)
	return function(tt)
		local Editor = SBS.PerkEditor
		tt:AddLine(row.name, 1, 1, 1)
		if row.perk then
			tt:AddLine(Editor.CategoryName(Editor.CategoryOf(row.perk)), 0.6, 0.6, 0.66)
			local desc = SBS.Perks.Description(row.entry.id, GetPerkAcquired(row.entry.id) or 1)
			if desc then tt:AddLine(desc, 1, 1, 1, true) end
		end
	end
end

-- Offensive, Defensive, Support and Utility, which have limits of their own.
local function isGeneral(cat)
	return cat >= 15 and cat <= 18
end

local function categoryTally(cat, count)
	local limit = isGeneral(cat) and GetPerkLimit and GetPerkLimit(SBS.Perks.LimitIndex(cat))
	return limit and limit > 0 and ("%d/%d"):format(count, limit) or tostring(count)
end

-- Only the build's own perks count: the viewer's would change the card.
local function inBuild(build)
	return function(id) return SBS.Perks.Entry(build, id) ~= nil end
end

local function setTip(set, has)
	return function(tt)
		tt:AddLine(set.name, 1, 1, 1)
		for _, b in ipairs(SBS.Perks.SetBonuses(set, has)) do tt:AddLine(b.text, 1, 1, 1, true) end
	end
end

-- A perk's icon and name, with its choices under the name. Returns the height used.
local function drawPerk(row, x, y, width, mask)
	local left = GLYPH_ICON + 6
	icon(x, y, GLYPH_ICON, spellIcon(row.perk and row.perk.icon), perkTip(row))
	text(x + left, y + 1, "normal", C.text, width - left, row.name)
	local rowH = PERK_ROW
	for _, line in ipairs(perkChoices(row.entry, mask, width - left)) do
		text(x + left, y + rowH - 3, "small", C.muted, width - left, line)
		rowH = rowH + SMALL_H
	end
	hot(x + GLYPH_ICON, y, width - GLYPH_ICON, rowH, perkTip(row))
	return rowH
end

-- A category's perks under their sets, side by side where the width has room. A set's perks are indented, so the ones
-- after them don't look like part of it.
local function drawCategory(build, cat, list, x, y, width)
	local Editor, has = SBS.PerkEditor, inBuild(build)
	local mask = SBS.Perks.ClassMask(build.classes and #build.classes > 0 and build.classes or SBS:PlayerClasses())
	y = heading(x, y, width, Editor.CategoryName(cat), categoryTally(cat, #list), Editor.CategoryColor(cat))
	for _, group in ipairs(Editor.GroupBySet(list)) do
		local set, indent = group.set, group.set and 8 or 0
		if set then
			local count, total = SBS.Perks.SetCount(set, has)
			text(x, y, "small", C.set, width, ("%s  %s"):format(set.name, S.Hex(C.muted, ("%d/%d"):format(count, total))))
			hot(x, y, width, LINE_H, setTip(set, has))
			y = y + LINE_H
		end
		local across = math.max(1, math.floor((width + PAD) / (PERK_W + PAD)))
		local cellW = math.floor((width - indent - (across - 1) * PAD) / across)
		for first = 1, #group.perks, across do
			local rowH = 0
			for i = first, math.min(first + across - 1, #group.perks) do
				rowH = math.max(rowH, drawPerk(group.perks[i], x + indent + (i - first) * (cellW + PAD), y, cellW, mask))
			end
			y = y + rowH
		end
	end
	return y
end

-- Pet aspects ------------------------------------------------------------------------------------------------

-- The build's Hunter pet aspects and how many its perks allow. None when the perks allow none, since they'd do nothing.
local function petAspects(build)
	local chosen, limit = {}, 0
	for _, entry in ipairs(build.pet and build.perks or {}) do
		if SBS.Perks.HasPetAspects(entry.id) then limit = SBS.Perks.PetAspectLimit(entry.id, inBuild(build)) end
	end
	for _, a in ipairs(limit > 0 and SBS.Perks.PetAspects(build.pet) or {}) do
		if a.on then chosen[#chosen + 1] = a end
	end
	return chosen, limit
end

local function aspectTip(a)
	return function(tt)
		tt:SetHyperlink("spell:" .. a.spell)
		if a.exotic then tt:AddLine("This is an exotic beast and needs the Beast Mastery talent.", 1, 0.2, 1, true) end
	end
end

local function drawPetAspects(chosen, limit, x, y, width)
	y = heading(x, y, width, "Pet Aspects", ("%d / %d"):format(#chosen, limit))
	local across = math.max(1, math.min(2, math.floor((width + PAD) / (ASPECT_W + PAD))))
	local cellW = math.floor((width - (across - 1) * PAD) / across)
	for i, a in ipairs(chosen) do
		local ax, ay = x + (i - 1) % across * (cellW + PAD), y + math.floor((i - 1) / across) * PERK_ROW
		local name = (GetSpellInfo(a.spell) or "Aspect " .. a.spell):gsub("^Aspect: ", "")
		icon(ax, ay, GLYPH_ICON, spellIcon(a.spell), aspectTip(a))
		text(ax + GLYPH_ICON + 6, ay + 1, "normal", C.text, cellW - GLYPH_ICON - 6, name)
		hot(ax + GLYPH_ICON, ay, cellW - GLYPH_ICON, GLYPH_ICON, aspectTip(a))
	end
	return y + math.ceil(#chosen / across) * PERK_ROW
end

-- The functions that draw a column of perks each: the general categories, then the class's and any others with the pet
-- aspects after them.
local function perkColumns(build)
	local groups, general, rest = perkGroups(build), {}, {}
	for _, cat in ipairs(SBS.PerkEditor.CATEGORY_ORDER) do
		local list = groups[cat]
		if list then
			table.insert(isGeneral(cat) and general or rest, function(x, y, width) return drawCategory(build, cat, list, x, y, width) end)
		end
	end
	local chosen, limit = petAspects(build)
	if #chosen > 0 then rest[#rest + 1] = function(x, y, width) return drawPetAspects(chosen, limit, x, y, width) end end
	return general, rest
end

local function addRows(rows, columns)
	for i, draw in ipairs(columns) do
		if (i - 1) % PERK_COLUMNS == 0 then rows[#rows + 1] = {} end
		table.insert(rows[#rows], draw)
	end
end

-- Talents ----------------------------------------------------------------------------------------------------

-- The build's classes that spend talent points, build classes first.
local function talentClasses(build)
	local Calc = SBS.TalentCalc
	local classes, seen = {}, {}
	local function consider(class)
		local trees = build.talents and build.talents[class]
		if not seen[class] and Calc.Trees(class) and trees and Calc.TotalPoints(trees) > 0 then
			classes[#classes + 1] = class
		end
		seen[class] = true
	end
	for _, class in ipairs(build.classes or {}) do consider(class) end
	local rest = {}
	for class in pairs(build.talents or {}) do rest[#rest + 1] = class end
	table.sort(rest)
	for _, class in ipairs(rest) do consider(class) end
	return classes
end

local function talentSplit(class, trees)
	local Calc = SBS.TalentCalc
	local parts = {}
	for tab in ipairs(Calc.Trees(class)) do parts[#parts + 1] = Calc.TreePoints(trees[tab]) end
	return table.concat(parts, " / ")
end

local function talentTip(t, rank)
	return function(tt)
		tt:SetHyperlink("spell:" .. t[3][math.max(rank, 1)])
		tt:AddLine(("Rank %d/%d"):format(rank, #t[3]), 1, 1, 1)
	end
end

local function drawTrees(class, trees, x, y, cell)
	local Calc = SBS.TalentCalc
	local data = Calc.Trees(class)
	local treeW = 4 * cell
	local gap = math.floor((TALENT_W - #data * treeW) / math.max(#data - 1, 1))
	local tiers = 0
	for _, tree in ipairs(data) do
		for _, t in ipairs(tree.talents) do tiers = math.max(tiers, t[1]) end
	end
	for tab, tree in ipairs(data) do
		local tx = x + (tab - 1) * (treeW + gap)
		local ranks = trees[tab] or {}
		local points = Calc.TreePoints(ranks)
		text(tx + 2, y + 1, "small", points > 0 and C.text or C.muted, treeW - 6 - S.TextWidth(tostring(points), "small"), tree.name)
		text(tx, y + 1, "small", points > 0 and C.accent or C.muted, treeW, points, "RIGHT")
		for i, t in ipairs(tree.talents) do
			local rank, max = ranks[i] or 0, #t[3]
			local border = rank >= max and C.accent or rank > 0 and C.good or C.border
			icon(tx + (t[2] - 1) * cell + 2, y + TREE_HEAD + (t[1] - 1) * cell + 2, cell - 4, spellIcon(t[3][1]),
				talentTip(t, rank), border, rank == 0, rank > 0 and rank or nil)
		end
	end
	return y + TREE_HEAD + tiers * cell
end

local function drawTalents(build, x, y)
	local classes = talentClasses(build)
	if #classes > 0 then
		local single = #classes == 1
		y = heading(x, y, TALENT_W, "Talents", single and talentSplit(classes[1], build.talents[classes[1]]) or nil)
		local cell = single and 26 or 24
		for _, class in ipairs(classes) do
			local trees = build.talents[class]
			if not single then
				text(x, y, "normal", C.text, TALENT_W, SBS.Window.ClassText({ class }) .. "  " .. S.Hex(C.muted, talentSplit(class, trees)))
				y = y + LINE_H + 2
			end
			y = drawTrees(class, trees, x, y, cell) + 6
		end
	end
	return y
end

-- Glyphs -----------------------------------------------------------------------------------------------------

local function glyphClasses(build)
	local classes, seen = {}, {}
	for _, class in ipairs(build.classes or {}) do
		if not seen[class] and next(SBS.Glyphs.For(build, class)) then classes[#classes + 1] = class end
		seen[class] = true
	end
	for class, sockets in pairs(build.glyphs or {}) do
		if not seen[class] and next(sockets) then classes[#classes + 1] = class end
		seen[class] = true
	end
	return classes
end

local function drawGlyphs(build, x, y)
	local classes = glyphClasses(build)
	if #classes > 0 then
		y = heading(x, y, TALENT_W, "Glyphs")
		local half = math.floor((TALENT_W - PAD) / 2)
		for _, class in ipairs(classes) do
			if #classes > 1 then
				text(x, y, "small", C.text, TALENT_W, SBS.Window.ClassText({ class }))
				y = y + LINE_H
			end
			local sockets = SBS.Glyphs.For(build, class)
			local rowY = { major = y + SMALL_H + 2, minor = y + SMALL_H + 2 }
			text(x, y, "small", C.muted, half, "Major")
			text(x + half + PAD, y, "small", C.muted, half, "Minor")
			for socket, info in ipairs(SBS.Glyphs.SOCKETS) do
				local spell = sockets[socket]
				if spell then
					local g = SBS.Glyphs.Find(spell)
					local gx = info.kind == "major" and x or x + half + PAD
					local gy = rowY[info.kind]
					local name = g and g.name or GetSpellInfo(spell) or ("Glyph " .. spell)
					local tip = g and itemTip(g.item) or function(tt) tt:SetHyperlink("spell:" .. spell) end
					icon(gx, gy, GLYPH_ICON, g and GetItemIcon(g.item) or spellIcon(spell), tip)
					text(gx + GLYPH_ICON + 6, gy + 2, "small", C.text, half - GLYPH_ICON - 6, (name:gsub("^Glyph of ", "")))
					hot(gx + GLYPH_ICON, gy, half - GLYPH_ICON, GLYPH_ICON, tip)
					rowY[info.kind] = gy + GLYPH_ICON + 4
				end
			end
			y = math.max(rowY.major, rowY.minor) + 2
		end
	end
	return y
end

-- Gear, affixes and notes ------------------------------------------------------------------------------------

local function drawGear(build, x, y, width)
	y = heading(x, y, width, "Gear")
	for slot = 1, 18 do
		local items = build.gear[slot]
		local id = items and items[1]
		if id then
			local name, _, quality, _, _, _, _, _, _, texture = SBS.ItemInfo(id)
			local alts = #items - 1
			icon(x, y, GEAR_ICON, texture or GetItemIcon(id), itemTip(id))
			text(x + GEAR_ICON + 6, y + 3, "normal", S.QualityColor(quality), width - GEAR_ICON - 6 - (alts > 0 and 44 or 0),
				name or ("Item " .. id))
			if alts > 0 then text(x, y + 4, "small", C.muted, width, "+" .. S.Count(alts, "Alt"), "RIGHT") end
			hot(x + GEAR_ICON, y, width - GEAR_ICON, GEAR_ICON, itemTip(id))
			y = y + GEAR_ROW
		end
	end
	return y
end

local function drawAffixes(build, x, y, width)
	y = heading(x, y, width, "Affix Priority")
	for i, id in ipairs(build.affixes) do
		text(x, y + 3, "small", C.muted, AFFIX_NUMBER_W, i .. ".", "RIGHT")
		text(x + AFFIX_NUMBER_W + 6, y + 3, "small", C.text, width - AFFIX_NUMBER_W - 6, SBS.Affixes.Name(id))
		y = y + AFFIX_ROW
	end
	return y
end

local function drawNotes(notes, x, y, width)
	y = heading(x, y, width, "Notes")
	frame.notes:ClearAllPoints()
	frame.notes:SetPoint("TOPLEFT", frame.body, "TOPLEFT", x, -y)
	frame.notes:SetWidth(width)
	frame.notes:SetText(notes)
	frame.notes:Show()
	return y + frame.notes:Measure()
end

-- Window -----------------------------------------------------------------------------------------------------

-- The class icons, name and what's in the build. Returns the width it needs, with the brand and Close button beside it.
local function drawHeader(build)
	local left, seen, shown = 0, {}, 0
	for _, class in ipairs(build.classes or {}) do
		local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
		if coords and not seen[class] then
			shown = shown + 1
			local tex = frame.classIcons[shown] or frame:CreateTexture(nil, "ARTWORK")
			frame.classIcons[shown] = tex
			tex:SetTexture(CLASS_ICONS)
			tex:SetTexCoord(unpack(coords))
			tex:SetSize(CLASS_ICON, CLASS_ICON)
			tex:ClearAllPoints()
			tex:SetPoint("TOPLEFT", frame.edge + PAD + left, -(frame.edge + PAD))
			tex:Show()
			left = left + CLASS_ICON + S.GAP
		end
		seen[class] = true
	end
	for i = shown + 1, #frame.classIcons do frame.classIcons[i]:Hide() end
	frame.title:ClearAllPoints()
	frame.title:SetPoint("TOPLEFT", frame.edge + PAD + left, -(frame.edge + PAD))
	frame.title:SetText(build.name)

	local parts = { build.classes and #build.classes > 0 and SBS.Window.ClassText(build.classes) or S.Hex(C.muted, "No Class") }
	local spec, talents, perks = build.spec or "", talentClasses(build), #(build.perks or {})
	if spec ~= "" and spec ~= build.name then parts[#parts + 1] = S.Hex(C.muted, "Spec: ") .. spec end
	if #talents == 1 then parts[#parts + 1] = S.Hex(C.muted, talentSplit(talents[1], build.talents[talents[1]])) end
	if perks > 0 then parts[#parts + 1] = S.Hex(C.muted, S.Count(perks, "Perk")) end
	frame.sub:SetText(table.concat(parts, "   "))
	return left + math.max(frame.title:GetStringWidth() or 0, frame.sub:GetStringWidth() or 0)
		+ (frame.brand:GetStringWidth() or 0) + CLOSE_W + 3 * S.GAP
end

-- The bottom row's columns that have something in them, as { width, draw }.
local function detailColumns(build)
	local columns = {}
	local hasTalents = #talentClasses(build) > 0
	if hasTalents or #glyphClasses(build) > 0 then
		columns[1] = { width = TALENT_W, draw = function(x, y)
			return drawGlyphs(build, x, hasTalents and drawTalents(build, x, y) + BLOCK_GAP - 6 or y)
		end }
	end
	if next(build.gear or {}) then
		columns[#columns + 1] = { width = GEAR_W, stretch = true, draw = function(x, y, width) return drawGear(build, x, y, width) end }
	end
	if #(build.affixes or {}) > 0 then
		columns[#columns + 1] = { width = AFFIX_W, stretch = true, draw = function(x, y, width) return drawAffixes(build, x, y, width) end }
	end
	return columns
end

local function rowWidth(columns, width)
	local total = (#columns - 1) * COL_GAP
	for _, col in ipairs(columns) do total = total + (width or col.width) end
	return total
end

-- Rows from the top: perks, then talents, gear and affixes side by side, then notes. Class perks and pet aspects go
-- beside the talents when gear or affixes leave room there. Only what the build has is drawn, and the card is as wide
-- as its widest row.
function Card.Render()
	local build = current
	releaseAll()
	frame.notes:Hide()
	local perks, details = {}, detailColumns(build)
	local general, rest = perkColumns(build)
	addRows(perks, general)
	if #details > 0 and not details[1].stretch and #details + #rest <= DETAIL_COLUMNS then
		for i, draw in ipairs(rest) do table.insert(details, i + 1, { width = GEAR_W, stretch = true, draw = draw }) end
	else
		addRows(perks, rest)
	end
	local notes = (build.notes or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local bodyW = math.max(drawHeader(build), rowWidth(details), notes ~= "" and NOTES_W or 0)
	for _, columns in ipairs(perks) do bodyW = math.max(bodyW, rowWidth(columns, PERK_W)) end
	bodyW = math.ceil(bodyW)

	local y = 0
	for _, columns in ipairs(perks) do
		local width, bottom = math.floor((bodyW - (#columns - 1) * COL_GAP) / #columns), y
		for i, draw in ipairs(columns) do bottom = math.max(bottom, draw((i - 1) * (width + COL_GAP), y, width)) end
		y = bottom + BLOCK_GAP
	end

	-- spare width goes to the first column that can use it, since the talent trees keep their size
	local x, bottom, spare = 0, y, bodyW - rowWidth(details)
	for _, col in ipairs(details) do
		local width = col.width
		if col.stretch then width, spare = width + spare, 0 end
		bottom = math.max(bottom, col.draw(x, y, width))
		x = x + width + COL_GAP
	end
	if #details > 0 then y = bottom + BLOCK_GAP end

	if notes ~= "" then y = drawNotes(notes, 0, y, bodyW) + BLOCK_GAP end
	if y == 0 then
		text(0, 0, "small", C.muted, bodyW, "Nothing to Show")
		y = LINE_H + BLOCK_GAP
	end

	local bodyH = math.ceil(y - BLOCK_GAP)
	frame.body:SetSize(bodyW, bodyH)
	frame:SetSize(2 * frame.edge + PAD + bodyW + PAD, 2 * frame.edge + HEADER_H + PAD + bodyH + PAD)
end

-- `sections` ({ key = true }, as the export box picks them) limits what's shown; nil shows everything.
function Card.Open(build, sections)
	frame = frame or Card.Create()
	current = SBS.Codec.Pick(build, sections)
	frame:Show()
	frame:Raise()
	Card.Render()
	-- wrapped notes know their height only once drawn, so lay out again on the next frame
	frame.relayout = true
end

function Card.Hide()
	if frame then frame:Hide() end
end

function Card.Frame()
	return frame
end

function Card.Create()
	S.RefreshFonts()
	local f = CreateFrame("Frame", "SynastriaBuildSuiteCard", UIParent)
	frame = f
	local edge = S.metrics.edge
	f.edge = edge
	f:SetSize(W + 2 * edge, 400)
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false)
	end)
	SBS.PixelScale(f)
	f:SetPoint("CENTER")
	S.Frame(f, "window")
	tinsert(UISpecialFrames, "SynastriaBuildSuiteCard")
	f:Hide()

	local left = edge + PAD
	f.classIcons = {}
	f.title = S.Text(f, "large")
	f.sub = S.Text(f, "small")
	f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
	local close = S.Button(f, "Close", "ghost", CLOSE_W, function() f:Hide() end)
	close:SetPoint("TOPRIGHT", -(edge + PAD), -(edge + (HEADER_H - S.CONTROL_H) / 2))
	local brand = S.Text(f, "small", C.muted)
	f.brand = brand
	brand:SetPoint("RIGHT", close, "LEFT", -S.GAP, 0)
	brand:SetText("Synastria " .. S.Hex(C.accent, "Build Suite") .. S.Hex(C.muted, " v" .. SBS.version))
	local divider, dividerH = S.Divider(f, "rule")
	divider:SetHeight(dividerH)
	divider:SetPoint("TOPLEFT", edge, -(edge + HEADER_H))
	divider:SetPoint("TOPRIGHT", -edge, -(edge + HEADER_H))

	f.body = CreateFrame("Frame", nil, f)
	f.body:SetPoint("TOPLEFT", left, -(edge + HEADER_H + PAD))
	f.body:SetSize(W - 2 * PAD, 1)
	f.notes = S.Wrapped(f.body, "small", C.text)
	f.pools = pools

	f:SetScript("OnShow", function() PlaySound("igCharacterInfoOpen") end)
	f:SetScript("OnHide", function()
		PlaySound("igCharacterInfoClose")
		GameTooltip:Hide()
	end)
	f:SetScript("OnUpdate", function(self)
		if self.relayout then
			self.relayout = false
			Card.Render()
		end
	end)
	return f
end
