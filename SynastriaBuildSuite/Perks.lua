local _, NS = ...
local SBS = NS.SBS

local Perks = {}
SBS.Perks = Perks

local FLAG_LOCKED = 0x80
local MAX_OPTION = 32

-- Limit index GetPerkLimit takes for a perk category (6 = Misc, no limit).
function Perks.LimitIndex(cat)
	if cat == 15 then return 1
	elseif cat == 16 then return 2
	elseif cat == 17 then return 3
	elseif cat == 18 then return 4
	elseif cat == 19 then return 6
	elseif (cat > 0 and cat <= 11) or cat == 13 then return 5
	end
	return 0
end

-- Same rule as the client's IsSameCategory: each class counts on its own, cat 13 counts with every class.
function Perks.SameCategory(a, b)
	return a ~= 0 and b ~= 0 and (a == b
		or (a == 13 and (b <= 11 or b == 13))
		or (b == 13 and a <= 11))
end

-- Same rule as the client's IsPerkHidden.
function Perks.IsHidden(perk)
	local flags, req = perk.flags or 0, bit.band(perk.req or 0, 0x7FF)
	local wrongClass = false
	if bit.band(flags, 0x200) == 0 and req ~= 0 then
		if bit.band(flags, 0x8000) == 0 then
			wrongClass = not CustomIsClassMask(req)
		else
			wrongClass = bit.band(req, CustomGetClassMask()) ~= req
		end
	end
	return wrongClass
		or bit.band(flags, 0x400) ~= 0
		or (bit.band(flags, 0x4000) ~= 0 and GetCustomGameData(29, perk.id) == 0)
end

-- IsHidden's rules for any set of classes, so builds for other classes can be edited. Class perks carry no class
-- mask; their category is the class ID.
function Perks.UsableFor(perk, mask)
	local flags, req, cat = perk.flags or 0, bit.band(perk.req or 0, 0x7FF), perk.cat or 0
	local all = bit.band(flags, 0x8000) ~= 0
	local classOk = bit.band(flags, 0x200) ~= 0 or req == 0
		or (not all and bit.band(req, mask) ~= 0)
		or (all and bit.band(req, mask) == req)
	return classOk
		and bit.band(flags, 0x400) == 0
		and not (bit.band(flags, 0x4000) ~= 0 and GetCustomGameData(29, perk.id) == 0)
		and (cat > 11 or cat == 0 or bit.band(mask, bit.lshift(1, cat - 1)) ~= 0)
end

function Perks.Usable(perk)
	return Perks.UsableFor(perk, CustomGetClassMask())
end

function Perks.ClassMask(classes)
	local mask = 0
	for _, key in ipairs(classes or {}) do
		local id = SBS.CLASS_IDS[key]
		if id then mask = bit.bor(mask, bit.lshift(1, id - 1)) end
	end
	return mask
end

function Perks.Locked(perk)
	return bit.band(perk.flags or 0, FLAG_LOCKED) ~= 0
end

function Perks.Writable()
	return PerkMgrFrame ~= nil and PerkMgrFrame:IsShown() and not PerkMgrReadOnly
end

function Perks.Capture()
	local list = {}
	for id, perk in pairs(PerkMgrPerks or {}) do
		if GetPerkActive(id) and Perks.Usable(perk) then
			local spell = GetDruidSpec and GetDruidSpec(id) or 0
			list[#list + 1] = { id = id, opt = GetPerkOptions(id) or 0, spell = spell or 0 }
		end
	end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end

local function countActive(active, cat)
	local n = 0
	for id in pairs(active) do
		local p = PerkMgrPerks[id]
		if Perks.SameCategory(cat, p.cat) and not Perks.IsHidden(p) then n = n + 1 end
	end
	return n
end

-- What applying `wanted` (a build's perk list) would change, without changing anything. `inScope(id)`, when given,
-- limits which active perks may be turned off (Shared Perks only touch Misc perks). A Misc perk is turned off only
-- when Shared Perks has it off. An entry's `mask`, when given, limits which option bits are compared.
function Perks.Plan(wanted, inScope)
	local plan = { deactivate = {}, activate = {}, options = {}, spells = {}, skipped = {} }
	local want, active = {}, {}

	for _, w in ipairs(wanted or {}) do
		local perk = PerkMgrPerks[w.id]
		if not perk then
			plan.skipped[#plan.skipped + 1] = { id = w.id, reason = "Not Available" }
		elseif not Perks.Usable(perk) then
			plan.skipped[#plan.skipped + 1] = { id = w.id, reason = "Not Available to Your Classes" }
		else
			want[w.id] = w
		end
	end

	for id in pairs(PerkMgrPerks) do
		if GetPerkActive(id) then active[id] = true end
	end

	for id in pairs(active) do
		local perk = PerkMgrPerks[id]
		local record = Perks.IsShared(id) and Perks.Shared()[id]
		local mayTurnOff = not Perks.IsShared(id) or (record ~= nil and not record.on and not Perks.Locked(perk))
		if not want[id] and mayTurnOff and Perks.Usable(perk) and (not inScope or inScope(id)) then
			if bit.band(perk.flags or 0, FLAG_LOCKED) ~= 0 then
				plan.skipped[#plan.skipped + 1] = { id = id, reason = "Can't Be Deactivated" }
			else
				plan.deactivate[#plan.deactivate + 1] = id
				active[id] = nil
			end
		end
	end

	local ids = {}
	for id in pairs(want) do ids[#ids + 1] = id end
	table.sort(ids)

	for _, id in ipairs(ids) do
		local perk, w = PerkMgrPerks[id], want[id]
		if not active[id] then
			local limitIndex = Perks.LimitIndex(perk.cat)
			local limit = GetPerkLimit(limitIndex) or 0
			if bit.band(perk.flags or 0, FLAG_LOCKED) ~= 0 then
				plan.skipped[#plan.skipped + 1] = { id = id, reason = "Can't Be Activated" }
			elseif limitIndex ~= 6 and countActive(active, perk.cat) >= limit then
				plan.skipped[#plan.skipped + 1] = { id = id, reason = "Category Full" }
			else
				plan.activate[#plan.activate + 1] = id
				active[id] = true
			end
		end

		local have = GetPerkOptions(id) or 0
		if (perk.options or 0) ~= 0 and w.opt ~= have then
			local diff = bit.bxor(w.opt, have)
			if w.mask then diff = bit.band(diff, w.mask) end
			for i = 1, MAX_OPTION do
				local mask = bit.lshift(1, i - 1)
				if bit.band(diff, mask) ~= 0 then
					plan.options[#plan.options + 1] = { id = id, index = i, on = bit.band(w.opt, mask) ~= 0 }
				end
			end
		end

		if (w.spell or 0) ~= 0 and GetDruidSpec and GetDruidSpec(id) ~= w.spell then
			plan.spells[#plan.spells + 1] = { id = id, spell = w.spell }
		end
	end

	-- Turn options off before on, so a group's new choice isn't undone by clearing the old one.
	table.sort(plan.options, function(a, b)
		if a.on ~= b.on then return not a.on end
		if a.id ~= b.id then return a.id < b.id end
		return a.index < b.index
	end)

	plan.needsInnkeeper = #plan.deactivate + #plan.activate > 0
	return plan
end

-- Options and chosen abilities apply anywhere; activations only with the Perk Manager open at an innkeeper.
-- Returns true when activations were sent, then how many option changes the game made and how many it left as they
-- were (already set, or not allowed).
function Perks.Apply(plan)
	local writable = Perks.Writable()
	if writable then
		for _, id in ipairs(plan.deactivate) do
			NotifyServer(2, 2, tostring(id))
			SetCustomGameData(3, id, 0)
		end
		for _, id in ipairs(plan.activate) do
			NotifyServer(2, 1, tostring(id))
			SetCustomGameData(3, id, 1)
		end
	end
	local changed, unchanged = 0, 0
	for _, o in ipairs(plan.options) do
		if ChangePerkOption(o.id, o.index, o.on) then changed = changed + 1 else unchanged = unchanged + 1 end
	end
	for _, s in ipairs(plan.spells) do
		ChangeDruidSpec(s.id, s.spell)
	end
	if UpdatePerkMgr then UpdatePerkMgr() end
	return writable, changed, unchanged
end

function Perks.Name(id)
	local perk = PerkMgrPerks and PerkMgrPerks[id]
	return perk and perk.name or ("Perk " .. id)
end

-- Shared perks ----------------------------------------------------------------------------------------------
-- Misc perks (category 19) live in one account-wide list that every build applies, SynastriaBuildSuiteDB.sharedPerks:
-- [id] = { on, opt, known, spell, at = when it was last chosen }. Some Misc perks and options belong to one class, so
-- a perk without a record, and an option bit missing from `known`, hasn't been chosen on any character that has it,
-- and applying leaves it be.
-- Synastria Companion's loadouts use the same list. With both addons on, they share one table, so a change in either
-- is there for both; each still saves it, since the game can't read the data of an addon that's off. Companion's
-- PerkLoadouts.lua has the same rules: change them together.

Perks.SHARED_CAT = 19

-- The option bits this character can set on a perk.
local function visibleBits(id)
	local bits = 0
	for _, o in ipairs(Perks.Options(id, CustomGetClassMask())) do bits = bit.bor(bits, bit.lshift(1, o.index - 1)) end
	return bits
end

-- Lists saved up to 1.8.1 held only the perks kept on, and everything else was turned off. That stays true for what
-- every class has; class-only perks and options may just never have been seen, so they start as not chosen.
local function convertShared(old)
	local records = SBS.db.sharedPerks
	for _, w in ipairs(old.perks or {}) do
		local known = w.opt or 0
		for _, o in ipairs(Perks.Options(w.id, 0)) do known = bit.bor(known, bit.lshift(1, o.index - 1)) end
		records[w.id] = { on = true, opt = w.opt or 0, known = known, spell = w.spell or 0, at = 0 }
	end
	for id, perk in pairs(next(records) and PerkMgrPerks or {}) do
		if Perks.IsShared(id) and not records[id] and not Perks.Locked(perk) and Perks.UsableFor(perk, 0) then
			records[id] = { on = false, opt = 0, known = 0, spell = 0, at = 0 }
		end
	end
end

local function convertOld()
	if SBS.db.shared and PerkMgrPerks then
		convertShared(SBS.db.shared)
		SBS.db.shared = nil
	end
end

-- Merges `from` into `into`: the choice made last wins, and option bits only one side knows are kept.
local function mergeShared(into, from)
	for id, theirs in pairs(from) do
		local ours = into[id]
		if not ours then
			into[id] = theirs
		elseif ours ~= theirs then
			local newer, older = ours, theirs
			if (theirs.at or 0) > (ours.at or 0) then newer, older = theirs, ours end
			local missing = bit.bxor(older.known, bit.band(older.known, newer.known))
			newer.opt = bit.bor(newer.opt, bit.band(older.opt, missing))
			newer.known = bit.bor(newer.known, missing)
			into[id] = newer
		end
	end
end

local joined = false

local function companion()
	return _G.SynastriaCompanion and _G.SynastriaCompanion.API
end

-- The other addon's half of sharing the list: takes theirs in, and returns the table both use from then on. Nil
-- before there's anything to share with.
function Perks.JoinShared(theirs)
	local records
	if SBS.db and PerkMgrPerks then
		convertOld()
		records = SBS.db.sharedPerks
		if records ~= theirs then mergeShared(records, theirs) end
		joined = true
	end
	return records
end

-- The shared list: Companion's too once both addons and the perk data are there.
function Perks.Shared()
	convertOld()
	local api = not joined and PerkMgrPerks and companion()
	local records = api and api.ShareMiscPerks and api.ShareMiscPerks(SBS.db.sharedPerks)
	if records then
		SBS.db.sharedPerks = records
		joined = true
	end
	return SBS.db.sharedPerks
end

-- Lets Companion redraw after a change here.
local function sharedChanged()
	local api = companion()
	if api and api.MiscPerksChanged then api.MiscPerksChanged() end
end

-- Takes the character's options into a shared record: every one it can see, or with `missing` only those not chosen
-- yet. Options of other classes keep what was chosen there.
function Perks.TakeOptions(id, record, missing)
	local bits = visibleBits(id)
	if missing then bits = bit.bxor(bits, bit.band(bits, record.known)) end
	local kept = bit.bxor(record.opt, bit.band(record.opt, bits))
	record.opt = bit.bor(kept, bit.band(GetPerkOptions(id) or 0, bits))
	record.known = bit.bor(record.known, bits)
end

function Perks.IsChosen(id)
	return Perks.Shared()[id] ~= nil
end

-- The perk's shared record while it's kept on. A locked perk is on when the character has it on.
function Perks.SharedEntry(id)
	local record, perk = Perks.Shared()[id], PerkMgrPerks and PerkMgrPerks[id]
	local on = record and record.on
	if record and perk and Perks.Locked(perk) then on = GetPerkActive(id) end
	return on and record or nil
end

function Perks.SharedCount()
	local n = 0
	for id in pairs(Perks.Shared()) do
		if Perks.SharedEntry(id) then n = n + 1 end
	end
	return n
end

-- Call after changing an entry's options or ability: a shared one is stamped, so the change wins over older ones.
function Perks.Edited(entry)
	if entry.known then
		entry.at = time()
		sharedChanged()
	end
end

local function recordShared(id, on)
	local records = Perks.Shared()
	local record = records[id] or { opt = 0, known = 0 }
	record.on, record.at = on, time()
	record.spell = GetDruidSpec and GetDruidSpec(id) or 0
	Perks.TakeOptions(id, record)
	records[id] = record
end

-- The Misc perks this character has a say in: learned ones it can use, and locked ones only while they're on.
local function eachShared(fn)
	for id, perk in pairs(PerkMgrPerks or {}) do
		if Perks.IsShared(id) and Perks.Usable(perk) and (GetPerkActive(id) or (GetPerkAcquired(id) and not Perks.Locked(perk))) then
			fn(id)
		end
	end
end

-- Adds the Misc perks and options nobody has chosen yet, on or off, as this character has them.
function Perks.LearnShared()
	eachShared(function(id)
		local record = Perks.Shared()[id]
		if record then Perks.TakeOptions(id, record, true) else recordShared(id, GetPerkActive(id) ~= nil) end
	end)
	sharedChanged()
end

-- Makes the shared list match every Misc perk this character has. Other classes' perks and options stay.
function Perks.UseCurrentShared()
	eachShared(function(id) recordShared(id, GetPerkActive(id) ~= nil) end)
	sharedChanged()
end

-- Turns a shared perk on (with the character's own options and ability) or off. Returns whether it's on.
function Perks.ToggleShared(id)
	local entry = Perks.SharedEntry(id)
	if entry then entry.on, entry.at = false, time() else recordShared(id, true) end
	sharedChanged()
	return entry == nil
end

-- An entry's options, with the character's own for any not chosen yet.
function Perks.EntryOptions(id, entry)
	local opt = entry.opt or 0
	if entry.known then
		local have = GetPerkOptions(id) or 0
		opt = bit.bor(opt, bit.bxor(have, bit.band(have, entry.known)))
	end
	return opt
end

function Perks.IsShared(id)
	local perk = PerkMgrPerks and PerkMgrPerks[id]
	return perk ~= nil and perk.cat == Perks.SHARED_CAT
end

-- Splits a perk list into a build's own perks and Misc perks.
function Perks.Split(list)
	local own, shared = {}, {}
	for _, w in ipairs(list or {}) do
		if Perks.IsShared(w.id) then shared[#shared + 1] = w else own[#own + 1] = w end
	end
	return own, shared
end

-- The perk plan for a build: its own perks plus the shared ones. The Shared Perks entry (`sharedOnly`), and a build
-- still waiting for its perks (`perksPending`), plan the shared list alone and leave every other perk as it is.
function Perks.BuildPlan(build)
	return Perks.Plan(Perks.Wanted(build), (build.sharedOnly or build.perksPending) and Perks.IsShared or nil)
end

-- What applying a build wants: its own perks plus the shared ones this character has a use for, with the option bits
-- that are both chosen and settable here.
function Perks.Wanted(build)
	local list = {}
	for _, w in ipairs(build.perks or {}) do list[#list + 1] = w end
	for id in pairs(Perks.Shared()) do
		local perk, w = PerkMgrPerks[id], Perks.SharedEntry(id)
		if w and perk and Perks.Usable(perk) then
			list[#list + 1] = { id = id, opt = w.opt, spell = w.spell, mask = bit.band(w.known, visibleBits(id)) }
		end
	end
	return list
end

-- Editing a build -------------------------------------------------------------------------------------------

function Perks.Entry(build, id)
	for _, w in ipairs(build.perks or {}) do
		if w.id == id then return w end
	end
end

-- Adds the perk (starting from the character's own options and ability) or removes it. Returns whether it's in.
function Perks.Toggle(build, id)
	build.perks = build.perks or {}
	-- editing perks by hand means the player has chosen them, so nothing fills them in later
	build.perksPending = nil
	local entry = Perks.Entry(build, id)
	if entry then
		for i, w in ipairs(build.perks) do
			if w == entry then
				table.remove(build.perks, i)
				break
			end
		end
	else
		entry = { id = id, opt = GetPerkOptions(id) or 0, spell = GetDruidSpec and GetDruidSpec(id) or 0 }
		build.perks[#build.perks + 1] = entry
		table.sort(build.perks, function(a, b) return a.id < b.id end)
	end
	return Perks.Entry(build, id) ~= nil
end

-- Perks in the build that share a limit with `cat`.
function Perks.CategoryCount(build, cat, mask)
	local n = 0
	for _, w in ipairs(build.perks or {}) do
		local p = PerkMgrPerks[w.id]
		if p and Perks.SameCategory(cat, p.cat) and Perks.UsableFor(p, mask) then n = n + 1 end
	end
	return n
end

-- The options a build can set: the client's toggles for these classes, not its one-off action buttons. `group`
-- options are pick-one; a group of 256 or more always keeps one picked. `index` is the option's bit, 1-based.
function Perks.Options(id, mask)
	local list = {}
	local perk = PerkMgrPerks[id]
	local info = perk and (perk.options or 0) ~= 0 and GetPerkOptionsInfo and GetPerkOptionsInfo(id)
	if info then
		for i = 1, MAX_OPTION do
			local opt = info[i]
			if opt and opt.n ~= "NULL" and not opt.b
				and (not opt.cl or bit.band(mask, bit.lshift(1, opt.cl - 1)) ~= 0)
				and (not opt.cond or opt.cond()) then
				list[#list + 1] = { index = i, name = opt.n, tip = opt.t, group = opt.grp, required = (opt.grp or 0) >= 256 }
			end
		end
	end
	return list
end

-- Sets one option on a build entry, clearing the rest of its group like ChangePerkOption. Returns whether it changed.
function Perks.SetOption(entry, options, index, on)
	local target
	for _, o in ipairs(options) do
		if o.index == index then target = o end
	end
	local before = entry.opt or 0
	local opt, mask = before, bit.lshift(1, index - 1)
	if target and on then
		for _, o in ipairs(options) do
			local m = bit.lshift(1, o.index - 1)
			if target.group and o.group == target.group and o.index ~= index and bit.band(opt, m) ~= 0 then opt = opt - m end
		end
		opt = bit.bor(opt, mask)
	elseif target and not target.required and bit.band(opt, mask) ~= 0 then
		opt = opt - mask
	end
	entry.opt = opt
	return opt ~= before
end

local ABILITY_PERK_FIRST, ABILITY_PERK_LAST = 1561, 1568

function Perks.HasAbility(perk)
	return bit.band(perk.flags or 0, 0x10000) ~= 0
end

-- Abilities of these classes that perk `id` can be set to improve, as {spell, flags}; flags 1 = deals damage, 2 = heals.
function Perks.Abilities(id, mask)
	local list = {}
	if id >= ABILITY_PERK_FIRST and id <= ABILITY_PERK_LAST then
		local perkMask = bit.lshift(1, id - ABILITY_PERK_FIRST)
		for _, a in ipairs(NS.AbilityData or {}) do
			if (a[2] == 0 or bit.band(mask, bit.lshift(1, a[2] - 1)) ~= 0) and bit.band(a[3], perkMask) ~= 0 then
				list[#list + 1] = { spell = a[1], flags = a[4] }
			end
		end
	end
	return list
end

-- Hunter pet aspects: build.pet is the game's mask of the chosen ones, nil when the build leaves the pet alone. A perk
-- set's bonuses allow one, then more. Exotic beasts need the Beast Mastery talent.
local ASPECT_COUNT, ASPECT_FIRST_SPELL = 32, 80414
local ASPECT_EXOTIC = { [7] = true, [8] = true, [11] = true, [19] = true, [22] = true, [24] = true, [32] = true }
local ASPECTS_TAMED_LOW, ASPECTS_TAMED_HIGH = 1303, 1304
local ASPECT_LIMIT_BONUSES = { [1303] = true, [1305] = true }

function Perks.HasPetAspects(id)
	local perk = PerkMgrPerks[id]
	local info = perk and (perk.options or 0) ~= 0 and GetPerkOptionsInfo and GetPerkOptionsInfo(id) or {}
	for i = 1, MAX_OPTION do
		if info[i] and info[i].n == "Pet Aspects" then return true end
	end
	return false
end

-- Every pet aspect, as { index, spell, exotic, on, untamed }, `on` when it's in `chosen`. Only a Hunter's own beasts are
-- known, so nothing is untamed on another class.
function Perks.PetAspects(chosen)
	local list, hunter = {}, SBS:HasClass("HUNTER")
	local low, high = GetCustomGameData(24, ASPECTS_TAMED_LOW) or 0, GetCustomGameData(24, ASPECTS_TAMED_HIGH) or 0
	local tamed = bit.bor(bit.lshift(high, 16), low)
	for i = 1, ASPECT_COUNT do
		local mask = bit.lshift(1, i - 1)
		list[i] = { index = i, spell = ASPECT_FIRST_SPELL + i - 1, exotic = ASPECT_EXOTIC[i] == true,
			on = bit.band(chosen or 0, mask) ~= 0, untamed = hunter and bit.band(tamed, mask) == 0 }
	end
	return list
end

function Perks.TogglePetAspect(build, index)
	local mask, chosen = bit.lshift(1, index - 1), build.pet or 0
	build.pet = bit.band(chosen, mask) ~= 0 and chosen - mask or bit.bor(chosen, mask)
end

-- The aspects that differ between two masks, as { spell, on }, `on` when it's in `want`.
function Perks.PetAspectChanges(want, have)
	local list, current = {}, Perks.PetAspects(have)
	for i, a in ipairs(Perks.PetAspects(want)) do
		if a.on ~= current[i].on then list[#list + 1] = { spell = a.spell, on = a.on } end
	end
	return list
end

-- How many pet aspects the perk's set allows with the perks `has` says are in.
function Perks.PetAspectLimit(id, has)
	local set, limit = Perks.SetOf(id), 0
	local count = set and Perks.SetCount(set, has) or 0
	for _, b in ipairs(set and set.bonus or {}) do
		if ASPECT_LIMIT_BONUSES[b.perkid] and count >= (b.count or 0) then
			local raw = (IsPerkDouble and IsPerkDouble(b.perkid, true) and b.amounts2 or b.amounts) or {}
			limit = math.max(limit, GetModifiedPerkValue and GetModifiedPerkValue(raw[1] or 0, b.perkid, 1) or raw[1] or 0)
		end
	end
	return limit
end

local DESC_COLORS = { text = "|cffffffff", symbol = "|cff8080ff", symbol2 = "|cffffffff" }

-- The perk's effect at a rank, built the way the Perk Manager builds it (GeneratePerkDescription is local there).
function Perks.Description(id, rank)
	local perk = PerkMgrPerks[id]
	local level = perk and perk.levels and (perk.levels[rank] or perk.levels[1])
	local text
	if level and CustomGenerateDescription then
		local raw = (IsPerkDouble and IsPerkDouble(perk) and level.amounts2 or level.amounts) or {}
		local amounts = {}
		for i = 1, 5 do
			amounts[i] = GetModifiedPerkValue and GetModifiedPerkValue(raw[i] or 0, id, i) or raw[i] or 0
		end
		amounts[6] = GetCustomGameData(29, id)
		text = CustomGenerateDescription(perk.desc or "", amounts, DESC_COLORS)
	end
	return text
end

-- Perk sets ------------------------------------------------------------------------------------------------
-- PerkMgrSets[id] = { id, name, perks = { perk IDs }, bonus = { { count, desc, amounts, amounts2, perkid } } }.
-- Each set's perks sit in one category. Perks flagged 0x800 belong to a set but don't count toward its bonuses.

local FLAG_SET_UNCOUNTED = 0x800
local setOf, setOfSource

function Perks.SetOf(id)
	if PerkMgrSets and setOfSource ~= PerkMgrSets then
		setOf, setOfSource = {}, PerkMgrSets
		for _, set in pairs(PerkMgrSets) do
			for _, perkId in ipairs(set.perks or {}) do setOf[perkId] = set end
		end
	end
	return setOf and setOf[id]
end

local function counts(id)
	local perk = PerkMgrPerks[id]
	return perk ~= nil and bit.band(perk.flags or 0, FLAG_SET_UNCOUNTED) == 0
end
Perks.SetCounts = counts

-- How many of the set's counted perks `has(id)` says are in, out of how many there are.
function Perks.SetCount(set, has)
	local count, total = 0, 0
	for _, id in ipairs(set.perks or {}) do
		if counts(id) then
			total = total + 1
			if has(id) then count = count + 1 end
		end
	end
	return count, total
end

local SET_COLORS = {
	[true] = { text = "|cff60ff60", symbol = "|cff60ff60", symbol2 = "|cff60ff60" },
	[false] = { text = "|cff808080", symbol = "|cff808080", symbol2 = "|cff808080" },
}

-- Some bonuses scale with the ranks of the set's perks: the share of extra ranks learned, over the counted perks
-- `has` says are in.
local function rankScale(set, has)
	local learned, possible, any = 0, 0, false
	for _, id in ipairs(set.perks or {}) do
		local rank = counts(id) and has(id) and GetPerkAcquired(id)
		if rank then
			any = true
			learned = learned + (rank - 1)
			possible = possible + (#(PerkMgrPerks[id].levels or {}) - 1)
		end
	end
	return learned > 0 and math.max(0, math.min(1, learned / possible)) or any and 1 or 0
end

-- The set's bonuses as { count, active, text }, active once `has` covers `count` perks. The text is built the way
-- the Perk Manager does it (GenerateSetDescription is local there), green when active and gray when not.
function Perks.SetBonuses(set, has)
	local count = Perks.SetCount(set, has)
	local scale = rankScale(set, has)
	local out = {}
	for _, b in ipairs(set.bonus or {}) do
		if b.desc and b.desc ~= "" then
			local active = count >= (b.count or 0)
			local raw = (IsPerkDouble and IsPerkDouble(b.perkid, true) and b.amounts2 or b.amounts) or {}
			local amounts = {}
			for i = 1, 5 do
				amounts[i] = GetModifiedPerkValue and GetModifiedPerkValue(raw[i] or 0, b.perkid, i) or raw[i] or 0
			end
			amounts[6] = scale
			local colors = SET_COLORS[active]
			local desc = CustomGenerateDescription and CustomGenerateDescription(b.desc, amounts, colors) or b.desc
			out[#out + 1] = { count = b.count or 0, active = active,
				text = colors.text .. ("(%d) "):format(b.count or 0) .. desc .. "|r" }
		end
	end
	return out
end

-- The Perk Manager's "Additional information" notes, by perk.info bit (ProcessInfo is local there).
local INFO = {
	[0x1] = "This amount is based on your character level.",
	[0x8] = "Resource means mana, energy, rage, runic power or focus.",
	[0x10] = "Pets also include totems, minions and guardians.",
	[0x20] = "Slower weapons have higher chance to proc.",
	[0x40] = "Ally means party member or anyone you summoned.",
	[0x80] = "Enemy means anyone you are currently in combat with.",
	[0x100] = "Enemies with breakable crowd control effect are not targeted.",
	[0x200] = "This does not work in battlegrounds, arena or duel.",
	[0x400] = "This does not count as a healing effect.",
	[0x800] = "Effects that increase regeneration do not count as generating resources.",
	[0x1000] = "This effect does not stack.",
	[0x2000] = "Highest amount is selected at any given moment.",
	[0x4000] = "This effect does not cause any threat.",
	[0x8000] = "This doesn't work for pets.",
	[0x10000] = "This effect does not stack if applied from multiple characters.",
	[0x20000] = "Only applied when manually using the ability.",
	[0x40000] = "Same target can be chosen more than once.",
	[0x80000] = "Slower weapons have higher effect.",
	[0x100000] = "You need to have learned the ability for this effect to work.",
	[0x200000] = "This can not critically hit.",
	[0x400000] = "Ability means skill, spell, talent or item, but NOT perk.",
}
local CHANCE_NOTE = "Chance above 100 per-cent means it can happen more than once."

function Perks.Info(id)
	local perk = PerkMgrPerks[id]
	local lines = {}
	local info = perk and perk.info or 0
	local first = perk and perk.levels and perk.levels[1] and perk.levels[1].amounts
	for bitValue = 0, 22 do
		local flag = bit.lshift(1, bitValue)
		if flag == 2 then
			if bit.band(info, 2) ~= 0 or (bit.band(info, 4) ~= 0 and first and (first[1] or 0) > 100) then
				lines[#lines + 1] = CHANCE_NOTE
			end
		elseif bit.band(info, flag) ~= 0 and INFO[flag] then
			lines[#lines + 1] = INFO[flag]
		end
	end
	for _, x in ipairs(GetPerkInfoInfo and GetPerkInfoInfo(id) or {}) do
		if x and x.t and x.t ~= "" then lines[#lines + 1] = x.t end
	end
	return lines
end
