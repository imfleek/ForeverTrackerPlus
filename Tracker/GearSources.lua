-- ForeverTrackerPlus 3.2.6: gear sources on the character sheet (user: "Gear sources on the character sheet (disabled
-- at level 60)", from the list of what the journal addons have; ideas only, nothing of theirs is copied).
-- Hover a slot on the character sheet: the best dungeon drops for that slot that are better than what you wear (the
-- reward arrows' score, Rewards.lua api.itemUpgradeGain), with the boss and the dungeon. Empty slots too.
-- Only dungeons you can go to soon (lowest level at most yours + 3; no raids) and items you can wear within 5 levels.
-- At level 60: your spec's best items for the slot from the guides' lists (BisGuides.lua), each with where it drops in our
-- loot data, or "You wear it"; without a list, the better drops as below (raids too).
-- Off with db.gearSourcesTip == false (Quest list > Dungeons > Loot and bosses).
-- The list per slot is kept 30 seconds, or until your gear or level changes; while item data loads, it is not kept.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local MAX_LEVEL, SHOW = 60, 3 -- MAX_LEVEL: the level-60 lists from here
local SLOT_BUTTONS = {
	CharacterHeadSlot = 1, CharacterNeckSlot = 2, CharacterShoulderSlot = 3, CharacterBackSlot = 15,
	CharacterChestSlot = 5, CharacterWristSlot = 9, CharacterHandsSlot = 10, CharacterWaistSlot = 6,
	CharacterLegsSlot = 7, CharacterFeetSlot = 8, CharacterFinger0Slot = 11, CharacterFinger1Slot = 12,
	CharacterTrinket0Slot = 13, CharacterTrinket1Slot = 14, CharacterMainHandSlot = 16,
	CharacterSecondaryHandSlot = 17, CharacterRangedSlot = 18,
}
local function set(list) local t = {} for _, v in ipairs(list) do t[v] = true end return t end
local SLOT_LOCS = {
	[1] = set({ "INVTYPE_HEAD" }), [2] = set({ "INVTYPE_NECK" }), [3] = set({ "INVTYPE_SHOULDER" }),
	[15] = set({ "INVTYPE_CLOAK" }), [5] = set({ "INVTYPE_CHEST", "INVTYPE_ROBE" }), [9] = set({ "INVTYPE_WRIST" }),
	[10] = set({ "INVTYPE_HAND" }), [6] = set({ "INVTYPE_WAIST" }), [7] = set({ "INVTYPE_LEGS" }),
	[8] = set({ "INVTYPE_FEET" }), [11] = set({ "INVTYPE_FINGER" }), [12] = set({ "INVTYPE_FINGER" }),
	[13] = set({ "INVTYPE_TRINKET" }), [14] = set({ "INVTYPE_TRINKET" }),
	[16] = set({ "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND" }),
	[17] = set({ "INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_WEAPONOFFHAND" }),
	[18] = set({ "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" }),
}
api.gearSlotLocs = SLOT_LOCS -- (tests)

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function myLevel()
	local ok, l = pcall(UnitLevel, "player")
	return ok and not isSecret(l) and tonumber(l) or 1
end
local function equipLoc(id)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn then return nil end
	local ok, _, _, _, loc = pcall(fn, id)
	return ok and type(loc) == "string" and loc or nil
end

local cache, cachedAt = {}, {} -- [slot] = list, GetTime()
-- 3.3.2 (user: "The better dungeon loot line is constantly updating"): the list is only shown whole. An item the game
-- does not have is not waited for, nothing is waited for longer than READ_MAX seconds, and an item read once stays
-- known when the game drops its data again. While a kept list is read again, the old one stays.
local READ_MAX, READ_STEP = 12, 0.5
local known, gains = {}, {} -- [id] = info (this session); [id] = the last gain (until your gear or level changes)
local readSince, partial, partialAt = {}, {}, {} -- [slot]: reading since, the list so far, when it was made
-- the better drops for a slot: { { id, link, name, gain, boss, inst } } best first; pending: item data still loading
function api.gearSourcesFor(slot)
	local locs = SLOT_LOCS[slot]
	local d = ns.lootData
	if not (locs and d and api.itemUpgradeGain and api.lootItemInfo) then return {}, false end
	local now = GetTime and GetTime() or 0
	if cache[slot] and now - (cachedAt[slot] or 0) < 30 then return cache[slot], false end
	-- (the game draws a tooltip again many times: while reading, look again twice a second at most)
	if partialAt[slot] and now - partialAt[slot] < READ_STEP then return cache[slot] or partial[slot], not cache[slot] end
	local level = myLevel()
	local out, seen, pending = {}, {}, false
	for key, e in pairs(d.instances) do
		-- 3.2.6: only what is in WoW Forever now (Phases.lua)
		local live = not api.contentLive or api.contentLive(key)
		if live and ((type(e.lvl) == "table" and (e.lvl[1] or 0) <= level + 3) or (not e.lvl and level >= MAX_LEVEL)) then
			for _, b in ipairs(e.bosses) do
				for _, it in ipairs(b.items or {}) do
					if type(it) == "number" and not seen[it] and locs[equipLoc(it) or ""] then
						seen[it] = true
						local info = known[it] or api.lootItemInfo(it)
						known[it] = info
						if not info then
							if not (api.lootItemMissing and api.lootItemMissing(it)) then pending = true end
						elseif (info.minLevel or 0) <= level + 5 and (not api.lootUsable or api.lootUsable(it)) then
							local gain, wait = api.itemUpgradeGain(info.link or ("item:" .. it))
							if wait then gain = gains[it] else gains[it] = gain end
							if wait and not gain then pending = true
							elseif gain and gain > 0.5 then
								out[#out + 1] = { id = it, link = info.link, name = info.name, gain = gain, boss = b.name, inst = e.name }
							end
						end
					end
				end
			end
		end
	end
	table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
	if pending then
		readSince[slot] = readSince[slot] or now
		if now - readSince[slot] < READ_MAX then
			partial[slot], partialAt[slot] = out, now
			return cache[slot] or out, not cache[slot]
		end
	end
	readSince[slot], partial[slot], partialAt[slot] = nil, nil, nil
	cache[slot], cachedAt[slot] = out, now
	return out, false
end
function api.gearSourcesForget()
	for _, t in ipairs({ cache, gains, readSince, partial, partialAt }) do for k in pairs(t) do t[k] = nil end end
	 if api.gearBisOwnedForget then api.gearBisOwnedForget() end
end

local function on() return ns.db and ns.db.gearSourcesTip ~= false end
-- the battleground reward collections (LootData.lua): [itemID] = { [side] = { standing rank, standing, battleground } }
local BG_COLL = { "pvpAV", "pvpWSG", "pvpAB" }
local STAND_RANK = { Friendly = 5, Honored = 6, Revered = 7, Exalted = 8 }
local bgIndex
function api.gearBgStanding(id)
	if not bgIndex then
		bgIndex = {}
		local C = ns.lootData and ns.lootData.collections or {}
		for _, key in ipairs(BG_COLL) do
			local coll = C[key]
			for _, g in ipairs(coll and coll.groups or {}) do
				local r = STAND_RANK[g.name]
				if r then
					for _, it in ipairs(g.items or {}) do
						if type(it) == "number" then
							local e = bgIndex[it] or {}
							bgIndex[it] = e
							local side = g.side or "both"
							if not e[side] or e[side][1] > r then e[side] = { r, g.name, coll.name } end
						end
					end
				end
			end
		end
	end
	local e = type(id) == "number" and bgIndex[id]
	if not e then return nil end
	local okF, fac = pcall(UnitFactionGroup or function() end, "player")
	local x = (okF and e[fac]) or e.both or e.Alliance or e.Horde
	return x and ("%s with %s"):format(x[2], x[3]) or nil
end
function api.gearBgForget() bgIndex = nil end -- (tests)

local function wearing(id)
	for slot = 1, 19 do
		local ok, w = pcall(GetInventoryItemID, "player", slot)
		if ok and w == id then return true end
	end
	return false
end
-- 3.2.10 (user: "Add all three"): an item you have: where it is (red: in the bank)
local function haveText(id)
	local w = api.lootOwnedWhere and api.lootOwnedWhere(id)
	if w == "bank" then return "|cffff6050In your bank|r" end
	if w == "bags" then return "|cff5fd068In your bags|r" end
	return "|cff5fd068You have it|r"
end
-- your spec's best items for the slot: { { id, link, where } }, or nil and why ("none"): our lists (LootCore.lua api.ourBisFor);
-- the third value says whose list it is
function api.gearBisFor(slot)
	local ids, from
	if api.ourBisFor then ids, from = api.ourBisFor(slot) end
	if not ids then return nil, "none" end
	local out, seen = {}, {}
	for _, id in ipairs(ids) do
		-- (user: "I have the Defiler's Talisman, but it's saying to get Talisman of Arathor"): the other side's item
		-- becomes your side's twin (LootExtras.lua api.lootForMySide); one with no twin is left out
		id = api.lootForMySide and api.lootForMySide(id) or (not api.lootForMySide and id) or nil
		if id and not seen[id] then
			seen[id] = true
			local info = api.lootItemInfo and api.lootItemInfo(id)
			out[#out + 1] = { id = id, link = info and info.link or ("item " .. id), where = api.gearWhere(id), loaded = info ~= nil }
		end
	end
	return out, nil, from
end
-- 3.2.8 (user: "0.5 tier gear should have the source \"Quest: 0.5 Dungeon Chain\"")
local T05_QUEST = "Quest: 0.5 Dungeon Chain"
-- where an item comes from, or that you wear or have it
function api.gearWhere(id)
	if wearing(id) then return "|cff5fd068You wear it|r" end
	if api.lootOwned and api.lootOwned(id) then return haveText(id) end
	local s = api.lootSources and api.lootSources(id)
	s = s and s[1]
	if s and s.reals then return "Pix Xizzix: Tarnished Undermine Reals" end
	-- 3.2.6 (user: "0.5 tier bis should show "Quest: Lord Valthalak Laid to Rest" as a source, not "Sold by Mokvar"")
	if ns.t05Prereq and ns.t05Prereq[id] then return T05_QUEST end
	local t1 = api.tier1Source and api.tier1Source(id) -- 3.3.9 (Tier1.lua)
	if t1 then return t1 end
	if s then
		local where = ("%s (%s)"):format(s.boss, s.inst)
		if s.key and api.contentOut and not api.contentOut(s.key) then where = where .. " |cff9d9d9d- not in WoW Forever yet|r" end
		return where
	end
	-- 3.2.6 (user: "Not a dungeon or raid drop" well state where it's from instead)
	local o = api.itemOrigin and api.itemOrigin(id)
	return o or "|cff9d9d9dsource not known|r"
end
api.gearWearing = wearing
-- 3.2.8 (user: "Dungeon drops should show the boss they drop from, and the drop %. Reputation should show the
-- reputation required to buy. Reals should show amount of reals needed to buy. Remove "Tarnished" to make room."):
-- the gear sheet's short source line (also: PvP gear its cost and rank)
function api.gearWhereShort(id)
	if wearing(id) then return "|cff5fd068You wear it|r" end
	if api.lootOwned and api.lootOwned(id) then return haveText(id) end
	local s = api.lootSources and api.lootSources(id)
	s = s and s[1]
	if s and s.reals then
		return type(s.reals) == "number" and ("Pix Xizzix: %d Undermine Reals"):format(s.reals) or "Pix Xizzix: Undermine Reals"
	end
	if ns.t05Prereq and ns.t05Prereq[id] then return T05_QUEST end
	local t1 = api.tier1Source and api.tier1Source(id) -- 3.3.9 (Tier1.lua)
	if t1 then return t1 end
	if s then
		local where = ("%s (%s)"):format(tostring(s.boss), tostring(s.inst))
		local c = s.npc and api.lootDropChance and api.lootDropChance(s.npc, id)
		if type(c) == "number" then where = ("%s  |cffe8c860%s%%|r"):format(where, c >= 10 and math.floor(c + 0.5) or c) end
		return where
	end
	local vc = api.vendorCost and api.vendorCost(id)
	-- (user: "the pvp honor gear should show the cost requirements and rank requirements"): "Rank 3  4500 [honor]  10 [mark]"
	if vc and vc.r and api.vendorCostShort then
		local cost = api.vendorCostShort(id):gsub("%s*rank %d+", "")
		return ("|cffe8c860Rank %d|r  %s"):format(vc.r, cost)
	end
	if vc and vc.st and vc.rep and api.vendorStanding then
		-- (user: "on sheet, show only your factions classifier, for example "Exalted with Silverwing Sentinels" for
		-- alliance, and horde "Exalted with Warsong Outriders""): "A / B" reputations: your side's part
		local rep = tostring(vc.rep)
		if rep:find(" / ", 1, true) then
			local okF, fac = pcall(UnitFactionGroup or function() end, "player")
			for part in (rep .. " / "):gmatch("(.-) / ") do
				if okF and api.lootRepSideByName and api.lootRepSideByName(part) == fac then rep = part end
			end
		end
		return ("%s with %s"):format(api.vendorStanding(vc.st), rep)
	end
	-- 3.2.9 (user: "This should say "Exalted with Alterac Valley""): a battleground reward with no known cost yet: the
	-- standing its group in our loot data needs, for your side ("Exalted with Alterac Valley")
	local bg = api.gearBgStanding and api.gearBgStanding(id)
	if bg then return bg end
	return api.gearWhere(id)
end
-- (user: "I don't see bis alternatives in the gear finder, only the BIS. The gear finder should source upgrades from
-- our bis lists, then our bis alternative lists; not stat weights."): a slot's items in list order: the best in slot
-- (the guide's picks, or without a guide list our pre-raid pick), then the alternatives (the rest of the list).
-- { { id, tier = "bis" or "alt" } }, whose list the best is ("<guide> list", "pre-raid list"); .reading: item facts
-- are still loading
function api.gearListFor(slot)
	local out, seen, from = {}, {}, nil
	local hasBis = false
	local function add(id, tier)
		if type(id) == "number" and api.lootForMySide then id = api.lootForMySide(id) end
		if type(id) ~= "number" or seen[id] then return end
		seen[id] = true
		if tier == "bis" then hasBis = true end
		out[#out + 1] = { id = id, tier = tier }
	end
	if myLevel() >= MAX_LEVEL or (api.gearAt60 and api.gearAt60()) then
		local bis, why, f = api.gearBisFor(slot)
		if why == "reading" then out.reading = true end
		for _, x in ipairs(bis or {}) do add(x.id, "bis") end
		if hasBis then from = f end
	end
	local picks, rest
	if api.ourPreRaidTiers then picks, rest = api.ourPreRaidTiers(slot) end
	local pickTier = hasBis and "alt" or "bis"
	for _, id in ipairs(picks or {}) do add(id, pickTier) end
	if not from and hasBis then from = "pre-raid list" end
	for _, id in ipairs(rest or {}) do add(id, "alt") end
	-- 3.2.10 (user: "Add a checkbox to show/hide pvp items, and items that require a reputation. If theyre BIS, show
	-- the next option as BIS now."): hidden kinds leave the list (one you wear or have stays); for each best in slot
	-- item left out, the next item stands in as best in slot
	local hidePvp = ns.db and ns.db.gearHidePvp
	local hideRep = ns.db and ns.db.gearHideRep
	local hideT05 = ns.db and ns.db.gearHideT05 -- (3.2.10: Tier 0.5 dungeon set items, the same way)
	if hidePvp or hideRep or hideT05 then
		local kept, lost = { reading = out.reading }, 0
		for _, x in ipairs(out) do
			local hide = ((hidePvp and api.lootItemPvp and api.lootItemPvp(x.id))
				or (hideRep and api.lootItemNeedsRep and api.lootItemNeedsRep(x.id))
				or (hideT05 and api.lootItemT05 and api.lootItemT05(x.id)))
				and not wearing(x.id) and not (api.lootOwned and api.lootOwned(x.id))
			if hide then
				if x.tier == "bis" then lost = lost + 1 end
			else
				if x.tier ~= "bis" and lost > 0 then x, lost = { id = x.id, tier = "bis", standIn = true }, lost - 1 end
				kept[#kept + 1] = x
			end
		end
		out = kept
	end
	return out, from
end
-- (the hidden kinds, for the caches' keys)
function api.gearHideKey()
	return (ns.db and ns.db.gearHidePvp and "p" or "") .. (ns.db and ns.db.gearHideRep and "r" or "")
		.. (ns.db and ns.db.gearHideT05 and "t" or "")
end


-- 3.2.6 (user: "Add icons to the left of each item signifying which spec that item is for."): each spec's icon (the
-- game's talent tree icons; Feral Tank: bear form)
local SPEC_ICON = {
	DRUID = { Balance = 136096, ["Feral DPS"] = 132115, ["Feral Tank"] = 132276, Restoration = 136041 },
	HUNTER = { ["Beast Mastery"] = 132164, Marksmanship = 132222, Survival = 132215, ["Survival Melee"] = 132215 },
	MAGE = { Arcane = 135932, Fire = 135812, Frost = 135846 },
	PALADIN = { Holy = 135920, Protection = 135893, Retribution = 135873, Shockadin = 135920 },
	PRIEST = { Discipline = 135940, Holy = 135920, Shadow = 136207 },
	ROGUE = { Assassination = 136189, Combat = 132282, Subtlety = 132320 },
	SHAMAN = { Elemental = 136048, Enhancement = 132314, Restoration = 136043 },
	WARLOCK = { Affliction = 136145, Demonology = 136172, Destruction = 136186 },
	WARRIOR = { Arms = 132292, Fury = 132347, Protection = 134952 },
}
-- (a spec made of others, "A + B": 3.2.8, more than one spec picked; LootCore.lua api.ourBisComboParts)
local PARTS = setmetatable({}, { __index = function(_, spec)
	if spec == "Feral Both" then return { "Feral DPS", "Feral Tank" } end
	if type(spec) ~= "string" or not spec:find(" + ", 1, true) then return nil end
	local out = {}
	for part in (spec .. " + "):gmatch("(.-) %+ ") do out[#out + 1] = part end
	return #out > 1 and out or nil
end })
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function specIcon(class, spec)
	local i = SPEC_ICON[class] and SPEC_ICON[class][spec]
	return i and ("|T%s:16:16:0:0|t"):format(i) or ""
end
api.gearSpecIcon = specIcon -- (tests)
-- every list an item is on: index[id] = { [class] = { [spec] = "bis" or "alt" } } (our pre-raid lists: the pick is
-- best in slot; the level-60 lists: all best in slot)
local index
-- breathe: called between two specs (preload: a pause to the next frame); nil: all at once
local function buildIndex(breathe)
	local guide = api.bisGuide and api.bisGuide()
	local index_ = {}
	local function put(id, class, spec, tier)
		if type(id) ~= "number" or PARTS[spec] then return end
		local c = index_[id] or {}
		index_[id] = c
		c[class] = c[class] or {}
		if c[class][spec] ~= "bis" then c[class][spec] = tier end
	end
	-- (3.2.8: the chosen guide's lists first; our own lists only for a spec the guide has none for)
	local covered = {}
	local g = ns.bisGuides and guide and ns.bisGuides[guide]
	for class, specs in pairs(g or {}) do
		covered[class] = {}
		for spec, slots in pairs(specs) do
			covered[class][spec] = true
			if breathe then breathe() end
			for _, list in pairs(type(slots) == "table" and slots or {}) do
				for _, x in ipairs(list) do
					if x < 0 then put(-x, class, spec, "bis")
					else put(x, class, spec, (api.bisGuideIsBis and api.bisGuideIsBis(class, spec, x)) and "bis" or "alt") end
				end
			end
		end
	end
	local function own(class, spec) return not (covered[class] and covered[class][spec]) end
	local d = ns.lootData
	for class, specs in pairs(d and type(d.bis) == "table" and d.bis or {}) do
		for spec, slots in pairs(specs) do
			if breathe then breathe() end
			if own(class, spec) and type(slots) == "table" then for _, list in pairs(slots) do
				for _, x in ipairs(list) do if x < 0 then put(-x, class, spec, "bis") else put(x, class, spec, "alt") end end
			end end
		end
	end
	index_.guide = guide
	index = index_
end
-- the lists an item (or its other faction's twin) is on
local function listsOf(id)
	if not index or index.guide ~= (api.bisGuide and api.bisGuide()) then buildIndex() end
	local t = index[id]
	if not t and api.lootFactionTwin then
		local tw = api.lootFactionTwin(id)
		t = tw and index[tw]
	end
	return t or {}
end
api.gearListsOf = listsOf -- (tests)
-- 3.2.6 (user: "would it cost a lot to always have these specific items loaded?" then "Yes, preload."): 5 s after
-- login, every item on your class's lists that the game has not loaded yet is asked for, 10 every quarter second,
-- so the best in slot lines rarely say "Loading item ..."
local function preloadIds()
	local ok, _, class = pcall(UnitClass, "player")
	if not ok or type(class) ~= "string" or isSecret(class) then return {} end
	if not index then buildIndex() end
	local ids = {}
	for id, t in pairs(index) do if t[class] then ids[#ids + 1] = id end end
	table.sort(ids)
	return ids
end
api.gearPreloadIds = preloadIds -- (tests)
local function preload()
	local ask = C_Item and C_Item.RequestLoadItemDataByID
	if type(ask) ~= "function" or not (C_Timer and C_Timer.NewTicker) then return end
	local ids, i = preloadIds(), 0
	if #ids == 0 then return end
	local info = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	C_Timer.NewTicker(0.25, function()
		for _ = 1, 10 do
			i = i + 1
			local id = ids[i]
			if not id then return end
			local okI, name = pcall(info or function() end, id)
			if not (okI and name) then pcall(ask, id) end
		end
	end, math.ceil(#ids / 10))
end
api.gearPreload = preload -- (tests)
-- 3.3.4 (stutter 5 s after login): the lists are read a few specs a frame, about 3 ms each, then the items are asked for
local function preloadSoon()
	local clock = debugprofilestop
	if index or type(clock) ~= "function" then return preload() end
	local till = 0
	local co = coroutine.create(function()
		buildIndex(function() if clock() > till then coroutine.yield() end end)
	end)
	local function step()
		if index then return preload() end -- (a tooltip needed them first)
		if InCombatLockdown and InCombatLockdown() then C_Timer.After(1, step) return end
		till = clock() + 3
		local ok, err = coroutine.resume(co)
		if not ok then geterrorhandler()(err) return end
		if coroutine.status(co) == "dead" then preload() else C_Timer.After(0, step) end
	end
	step()
end
ns.onLogin[#ns.onLogin + 1] = function() if C_Timer and C_Timer.After then C_Timer.After(5, function() pcall(preloadSoon) end) end end
local function myClass()
	local ok, _, class = pcall(UnitClass, "player")
	return ok and type(class) == "string" and not isSecret(class) and class or nil
end
-- the specs an item of your list is for: your spec, or (more than one spec picked) the parts whose lists have it
local function itemSpecIcons(id, class, spec)
	if not (class and spec) then return "" end
	local parts = PARTS[spec]
	if not parts then return specIcon(class, spec) end
	-- (user: "Don't show a spec icon, if it's because it's an alternative option"): only the lists it is best in slot on
	local on, out = listsOf(id)[class] or {}, ""
	for _, p in ipairs(parts) do if on[p] == "bis" then out = out .. specIcon(class, p) end end
	return out
end
local function realsHave()
	local C = rawget(_G, "C_CurrencyInfo")
	if not (C and type(C.GetCurrencyInfo) == "function") then return nil end
	local ok, t = pcall(C.GetCurrencyInfo, 3469)
	local q = ok and type(t) == "table" and t.quantity
	return type(q) == "number" and not isSecret(q) and q or nil
end
local function realsIcon()
	local C = rawget(_G, "C_CurrencyInfo")
	if C and type(C.GetCurrencyInfo) == "function" then
		local ok, t = pcall(C.GetCurrencyInfo, 3469)
		if ok and type(t) == "table" and t.iconFileID and not isSecret(t.iconFileID) then return t.iconFileID end
	end
	return "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\CoinGold"
end
-- (user: "Add "Source - " infront of all sources in tooltip, unless you have it." and "Add a drop % after the
-- (Dungeon)."; "tarnished reals bis should show "Pix Xizzix: Tarnished Undermine Reals", an icon and amount of reals
-- required.")
function api.gearTipSource(id)
	if wearing(id) then return "|cff5fd068You wear it|r" end
	if api.lootOwned and api.lootOwned(id) then return haveText(id) end
	local s = api.lootSources and api.lootSources(id)
	s = s and s[1]
	if s and s.reals then
		-- (user: "6(show as N / 75)"): how many Reals you have, of the cost; green when you have enough
		local have = realsHave()
		local amount = have and ("%s%d / %d|r"):format(have >= s.reals and "|cff5fd068" or "|cffffffff", have, s.reals) or tostring(s.reals)
		return ("Source - Pix Xizzix: Tarnished Undermine Reals %s |T%s:14:14:0:0|t"):format(amount, tostring(realsIcon()))
	end
	if ns.t05Prereq and ns.t05Prereq[id] then return "Source - " .. T05_QUEST end
	local t1 = api.tier1Source and api.tier1Source(id, true)
	if t1 then return "Source - " .. t1 end
	if s then
		local where = ("%s (%s)"):format(s.boss, s.inst)
		local c = s.npc and api.lootDropChance and api.lootDropChance(s.npc, id)
		if c then where = where .. (" %s%%"):format(c >= 10 and math.floor(c + 0.5) or c) end
		if s.key and api.contentOut and not api.contentOut(s.key) then where = where .. " |cff9d9d9d- not in WoW Forever yet|r" end
		return "Source - " .. where
	end
	local o = api.itemOrigin and api.itemOrigin(id)
	return o and ("Source - " .. o) or "|cff9d9d9dsource not known|r"
end
local GOLD = { 0.94, 0.75, 0.38 }
-- (user: "Add a space, then show other specializations that use this, then a space, then show other classes it's BIS
-- for."): for the item hovered
local function otherLines(tip, hid, class, spec)
	if type(hid) ~= "number" or not class then return end
	local on = listsOf(hid)
	local skip = { [spec or ""] = true }
	for _, p in ipairs(PARTS[spec] or {}) do skip[p] = true end
	tip:AddLine(" ")
	tip:AddLine("Other specs that use this:", GOLD[1], GOLD[2], GOLD[3])
	local n = 0
	for _, name in ipairs(api.ourBisSpecs and api.ourBisSpecs() or {}) do
		local tier = not skip[name] and on[class] and on[class][name]
		if tier then
			n = n + 1
			tip:AddDoubleLine(specIcon(class, name) .. " " .. name, api.bisGuideRank and api.bisGuideRank(class, name, hid)
				or (tier == "bis" and "BIS" or "Alternative"),
				1, 1, 1, 0.8, 0.8, 0.8)
		end
	end
	if n == 0 then tip:AddLine("None", 0.6, 0.6, 0.6) end
	tip:AddLine(" ")
	-- (user: "Change "Other classes it's best in slot for:" to "Other classes that use this:" and show if it's "BIS" or
	-- "Alternative" example "Protection - Alternative""): one line per spec, its class in class colour
	tip:AddLine("Other classes that use this:", GOLD[1], GOLD[2], GOLD[3])
	n = 0
	for _, c in ipairs(CLASS_ORDER) do
		if c ~= class and on[c] then
			local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
			local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or (c:sub(1, 1) .. c:sub(2):lower())
			for _, name in ipairs(api.ourBisSpecsOf and api.ourBisSpecsOf(c) or {}) do
				local tier = on[c][name]
				if tier then
					n = n + 1
					tip:AddDoubleLine(specIcon(c, name) .. " " .. cname, ("%s - %s"):format(name, api.bisGuideRank and api.bisGuideRank(c, name, hid) or (tier == "bis" and "BIS" or "Alternative")),
						col and col.r or 1, col and col.g or 1, col and col.b or 1, 0.8, 0.8, 0.8)
				end
			end
		end
	end
	if n == 0 then tip:AddLine("None", 0.6, 0.6, 0.6) end
end
-- (user: "On rings and trinkets, keep the specs together."): with Feral Both, the Feral DPS items first, then the Feral
-- Tank ones (each in list order)
local function groupBySpec(list, class, spec)
	local parts = PARTS[spec]
	if not (parts and class) then return list end
	local keyed = {}
	for i, x in ipairs(list) do
		local on, g = listsOf(x.id)[class] or {}, #parts + 1
		for k, p in ipairs(parts) do if on[p] == "bis" then g = k break end end
		keyed[i] = { x = x, g = g, i = i }
	end
	table.sort(keyed, function(a, b) if a.g ~= b.g then return a.g < b.g end return a.i < b.i end)
	local out = {}
	for i, k in ipairs(keyed) do out[i] = k.x end
	return out
end
api.gearGroupBySpec = function(...) return groupBySpec(...) end -- (tests)
-- which list of your spec an item is on: 1 (a spec of one list), or for Feral Both the first part it is best in slot
-- on, else the first part it is on (the Gear Finder counts what you own per list)
function api.gearSpecGroup(id)
	local class = (api.gearViewing and api.gearViewing()) or myClass() -- (3.2.8: the class the Gear Finder views)
	local spec = api.ourBisSpec and select(2, api.ourBisSpec())
	local parts = PARTS[spec]
	if not (parts and class) then return 1 end
	local on = listsOf(id)[class] or {}
	for k, p in ipairs(parts) do if on[p] == "bis" then return k end end
	for k, p in ipairs(parts) do if on[p] then return k end end
	return #parts + 1
end
-- (user: "Why does it say this sometimes on tooltip?" - "item 252484"): an item the game has not loaded yet says
-- "Loading item ..."; when it arrives (GET_ITEM_INFO_RECEIVED) the tooltip is drawn again
local loadingOn = {}
local lastTip -- (the tooltip of the last best in slot lines: redrawn when Shift changes)
local function itemText(x, tip)
	if x.loaded ~= false then return x.link end
	if api.lootItemMissing and api.lootItemMissing(x.id) then return ("|cff9d9d9dItem %d|r"):format(x.id) end
	loadingOn[x.id] = tip
	return "|cff9d9d9dLoading item ...|r"
end
local function redraw(tip)
	if not (tip and tip.IsShown and tip:IsShown()) then return end
	-- 3.2.7 (user's error: "bad argument #1 to 'UnitPlayerControlled' ... Secret values"): the tooltip may show a unit
	-- by now (Shift pressed over a player); a redraw from our code then breaks the game's unit tooltip. Only redraw
	-- a tooltip that still shows an item and no unit.
	if tip.GetUnit then
		local okU, _, unit = pcall(tip.GetUnit, tip)
		if not okU or type(unit) ~= "nil" then return end
	end
	if tip.GetItem then
		local okI, _, link = pcall(tip.GetItem, tip)
		if not okI or type(link) == "nil" then return end
	end
	-- (a character sheet slot, or no RefreshData: its owner's OnEnter draws it again, with our slot lines)
	local owner = tip.GetOwner and tip:GetOwner()
	local enter = owner and owner.GetScript and owner:GetScript("OnEnter")
	if enter and (api.gearIsSlotOwner(tip) or type(tip.RefreshData) ~= "function") then pcall(enter, owner)
	elseif type(tip.RefreshData) == "function" then pcall(tip.RefreshData, tip) end
end
api.gearRedraw = redraw -- (tests)
local loadFrame = CreateFrame("Frame")
pcall(loadFrame.RegisterEvent, loadFrame, "GET_ITEM_INFO_RECEIVED")
pcall(loadFrame.RegisterEvent, loadFrame, "MODIFIER_STATE_CHANGED")
loadFrame:SetScript("OnEvent", function(_, event, a)
	if event == "MODIFIER_STATE_CHANGED" then
		-- (Shift: other specs and classes shown or hidden)
		if type(a) == "string" and a:find("SHIFT", 1, true) and lastTip then redraw(lastTip) end
		return
	end
	local tip = type(a) == "number" and loadingOn[a]
	if not tip then return end
	for k in pairs(loadingOn) do loadingOn[k] = nil end
	redraw(tip)
end)
api.gearLoadingOn = loadingOn -- (tests)
-- 3.3.2: a tooltip that says "Reading items ..." is drawn again once, when its slot's list is whole
local readTips, readTimer = setmetatable({}, { __mode = "k" }), false -- [tooltip] = slot
local function readCheck()
	readTimer = false
	local again, done = false, {}
	for tip, slot in pairs(readTips) do
		if not (tip.IsShown and tip:IsShown()) then readTips[tip] = nil
		else
			local _, pending = api.gearSourcesFor(slot)
			if pending then again = true else readTips[tip] = nil; done[#done + 1] = tip end
		end
	end
	for _, tip in ipairs(done) do redraw(tip) end
	if again and not readTimer then readTimer = true; C_Timer.After(READ_STEP + 0.05, readCheck) end
end
local function redrawWhenRead(tip, slot)
	if not (C_Timer and C_Timer.After) then return end
	readTips[tip] = slot
	if not readTimer then readTimer = true; C_Timer.After(READ_STEP + 0.05, readCheck) end
end
-- (user: "Remove upgrade arrow.": the heading alone)
local function heading(tip, text)
	tip:AddLine(" ")
	tip:AddLine(text, GOLD[1], GOLD[2], GOLD[3])
end
-- (user: "3" - a "this item" marker): the line of the item hovered (or its other faction's twin)
local function isThis(id, hid)
	if type(hid) ~= "number" then return false end
	if id == hid then return true end
	return api.lootFactionTwin and api.lootFactionTwin(id) == hid or false
end
local THIS = " |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t" -- (user: "Remove \"this\" from beside the star icon")
-- (user: "2" - Shift for more): other specs and classes only while Shift is down; it redraws when Shift changes
local function shiftDown() return type(IsShiftKeyDown) == "function" and IsShiftKeyDown() and true or false end
-- 3.3.4 (user: "the bis tooltips are abit "too much""): short: the item's place on your list and who drops it; the rest
-- while Shift is down, or always with db.gearTipFull
local function isShort() return not (ns.db and ns.db.gearTipFull == true) and not shiftDown() end
local MORE = "Hold Shift: more"
local function others(tip, hid, class, spec)
	if type(hid) ~= "number" or not class then return end
	lastTip = tip
	if shiftDown() then otherLines(tip, hid, class, spec)
	else tip:AddLine("Hold Shift: other specs and classes", 0.5, 0.5, 0.5) end
end
-- (user: "4" - a missing slots summary): on the character sheet, how many of your best in slot items you have
-- (rings and trinkets: two each; a slot with no list does not count). Kept until your gear changes or 10 s.
local OWN_SLOTS = { { 1 }, { 2 }, { 3 }, { 15 }, { 5 }, { 9 }, { 10 }, { 6 }, { 7 }, { 8 }, { 11, 12 }, { 13, 14 }, { 16 }, { 17 }, { 18 } }
local ownCache
function api.gearBisOwned()
	local now = GetTime and GetTime() or 0
	if ownCache and now - ownCache.at < 10 then return ownCache.have, ownCache.total end
	local have, total, reading = 0, 0, false
	for _, g in ipairs(OWN_SLOTS) do
		local bis, why = api.gearBisFor(g[1])
		if why == "reading" then reading = true end
		if bis and #bis > 0 then
			local n = 0
			for _, x in ipairs(bis) do if wearing(x.id) or (api.lootOwned and api.lootOwned(x.id)) then n = n + 1 end end
			total = total + #g
			have = have + math.min(n, #g)
		end
	end
	if not reading then ownCache = { at = now, have = have, total = total } end
	return have, total
end
function api.gearBisOwnedForget() ownCache = nil end
-- 3.2.8 (user: "1" - BiS progress on the Gear Finder): the slots where you have a best in slot item of the Gear
-- Finder's lists (any level; rings and trinkets: two each); a slot with no best in slot does not count
function api.gearSheetBisOwned()
	local have, total = 0, 0
	for _, g in ipairs(OWN_SLOTS) do
		local n, any = 0, false
		for _, x in ipairs(api.gearListFor(g[1])) do
			if x.tier == "bis" then
				any = true
				if wearing(x.id) or (api.lootOwned and api.lootOwned(x.id)) then n = n + 1 end
			end
		end
		if any then total = total + #g; have = have + math.min(n, #g) end
	end
	return have, total
end
-- 3.2.8 (user: "4, but with option to show/hide list place"): the hovered item's word on your spec's list and its
-- place there: "Your spec: Great, #3 of 7 for Back"; the place only with db.gearTipListPlace
local SLOT_NAME = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [15] = "Back", [5] = "Chest", [9] = "Wrist", [10] = "Hands",
	[6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket",
	[16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged" }
-- the word, the place, how long the list is, and "bis" or "alt"; nil: not on the list
local function listPlace(slot, hid)
	if type(hid) ~= "number" then return nil end
	local list = api.gearListFor(slot)
	for i, x in ipairs(list) do
		if isThis(x.id, hid) then
			return api.ourBisRank and api.ourBisRank(hid) or (x.tier == "bis" and "BiS" or "Alternative"), i, #list, x.tier
		end
	end
end
function api.gearListPlaceText(slot, hid)
	local w, at, count = listPlace(slot, hid)
	if not w then return nil end
	if ns.db and ns.db.gearTipListPlace == false then return "Your spec: " .. w end
	return ("Your spec: %s, #%d of %d for %s"):format(w, at, count, SLOT_NAME[slot] or "this slot")
end
local function placeLine(tip, slot, hid)
	local t = api.gearListPlaceText(slot, hid)
	if t then tip:AddLine(t, 0.56, 0.75, 0.94) end
end
-- 3.2.10 (user: "BIS Tooltips still show pvp or reputation items when the gearfinder has them disabled."): the best
-- in slot items the tooltip shows follow the Gear Finder's PvP and reputation switches (gearListFor: a hidden one
-- leaves, the next item stands in as best in slot)
function api.gearTipBis(slot)
	local bis, why = api.gearBisFor(slot)
	if not (ns.db and (ns.db.gearHidePvp or ns.db.gearHideRep or ns.db.gearHideT05)) or not bis then return bis, why end
	local out = {}
	for _, x in ipairs(api.gearListFor(slot)) do
		if x.tier == "bis" then
			local info = api.lootItemInfo and api.lootItemInfo(x.id)
			out[#out + 1] = { id = x.id, link = info and info.link or ("item " .. x.id), where = api.gearWhere(x.id), loaded = info ~= nil }
		end
	end
	return out, why
end
-- the tooltip lines for a slot (the slot button's OnEnter); hid: the item hovered (other specs and classes);
-- sheet: hovered on the character sheet
function api.gearSourcesLines(tip, slot, hid, sheet)
	if not on() or not tip then return end
	local class = myClass()
	local spec = api.ourBisSpec and select(2, api.ourBisSpec())
	if type(hid) == "number" and isShort() then
		lastTip = tip
		local t = api.gearListPlaceText(slot, hid)
		if t then
			tip:AddLine(" ")
			tip:AddLine(t, 0.56, 0.75, 0.94)
			tip:AddLine(MORE, 0.5, 0.5, 0.5)
			if tip.Show then tip:Show() end
		end
		return
	end
	if myLevel() >= MAX_LEVEL then
		local bis, why = api.gearTipBis(slot)
		if bis or why == "reading" then
			heading(tip, "Best in slot for your spec:")
			for _, x in ipairs(groupBySpec(bis or {}, class, spec)) do
				local icons = itemSpecIcons(x.id, class, spec)
				tip:AddDoubleLine((icons ~= "" and icons .. " " or "") .. itemText(x, tip) .. (isThis(x.id, hid) and THIS or ""),
					api.gearTipSource(x.id), 1, 1, 1, 0.8, 0.8, 0.8)
			end
			if why == "reading" then tip:AddLine("Reading items ... hover again.", 0.6, 0.6, 0.6)
			elseif #bis == 0 then tip:AddLine("No best item for this slot on the list.", 0.6, 0.6, 0.6) end
			if sheet then
				local have, total = api.gearBisOwned()
				if total > 0 then tip:AddLine(("You have %d of %d best in slot"):format(have, total), 0.8, 0.8, 0.8) end
			end
			placeLine(tip, slot, hid)
			others(tip, hid, class, spec)
			if tip.Show then tip:Show() end
			return
		end
	end
	local list, pending = api.gearSourcesFor(slot)
	readTips[tip] = nil
	if #list == 0 and not pending then
		if type(hid) == "number" then placeLine(tip, slot, hid); others(tip, hid, class, spec); if tip.Show then tip:Show() end end
		return
	end
	heading(tip, "Better dungeon drops for this slot:")
	for i = 1, pending and 0 or math.min(#list, SHOW) do
		local x = list[i]
		tip:AddDoubleLine(("|cff5fd068+%d|r %s"):format(math.floor(x.gain + 0.5), x.link or x.name or ("item " .. x.id)),
			("%s (%s)"):format(x.boss, x.inst), 1, 1, 1, 0.6, 0.6, 0.6)
	end
	if pending then tip:AddLine("Reading items ...", 0.6, 0.6, 0.6); redrawWhenRead(tip, slot)
	elseif #list > SHOW then tip:AddLine(("and %d more: the Gear Finder (/gf)"):format(#list - SHOW), 0.6, 0.6, 0.6) end
	placeLine(tip, slot, hid)
	others(tip, hid, class, spec)
	if tip.Show then tip:Show() end
end

-- 3.2.6 (user: "These should be in all gear tooltips, not just in the character pane."): any gear item's tooltip
-- (bags, bank, loot, links; LootExtras.lua calls this) gets the lines of its slot. The character pane's own slot
-- buttons keep their OnEnter hook below (it also covers an empty slot), so they are skipped here.
local LOC_SLOT = {}
for _, slot in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16, 17, 18 }) do
	for loc in pairs(SLOT_LOCS[slot]) do LOC_SLOT[loc] = LOC_SLOT[loc] or slot end
end
local function equipLoc(id)
	local fn = C_Item and C_Item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
	if type(fn) ~= "function" then return nil end
	local ok, _, _, _, loc = pcall(fn, id)
	return ok and type(loc) == "string" and not isSecret(loc) and loc or nil
end
-- is the tooltip on one of the character sheet's slot buttons?
function api.gearIsSlotOwner(tip)
	local owner = tip and tip.GetOwner and tip:GetOwner()
	if not (owner and owner.GetName) then return false end
	local ok, name = pcall(owner.GetName, owner)
	return ok and type(name) == "string" and SLOT_BUTTONS[name] ~= nil or false
end
function api.gearItemTipLines(tip, id)
	if not on() or ns.db.gearItemTip == false or not tip or type(id) ~= "number" then return end
	local slot = LOC_SLOT[equipLoc(id) or ""]
	if not slot then return end
	if api.gearIsSlotOwner(tip) then return end
	api.gearSourcesLines(tip, slot, id)
end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (the "Trail" look the user picked): the best in slot card: our own frame docked under the gear tooltip (over it
-- when there is no room, else beside it); the game's tooltip stays as it is. The verdict is on top: the place on your
-- list in a gold seal, how many best in slot items you have, the slot's other best items (under level 60: the better
-- drops), other specs and classes with Shift, and who drops it with the chance. The same facts and switches as the
-- lines above, which stay for when the card cannot show. It is drawn again only when something on it changed.
---------------------------------------------------------------------------------------------------------------------
local cards = setmetatable({}, { __mode = "k" }) -- [tooltip] = card
local GREEN, GREY, BLUE = { 0.373, 0.816, 0.408 }, { 0.6, 0.6, 0.6 }, { 0.561, 0.753, 0.941 }
local WORD_COLOR = { great = { 0.12, 1, 0 }, good = { 0.85, 0.92, 0.75 } }
local function wordColor(word, tier)
	if tier == "bis" then return GOLD end
	return WORD_COLOR[tostring(word):lower()] or { 0.8, 0.8, 0.8 }
end
local sheetOwn
local function ownCount()
	if myLevel() >= MAX_LEVEL then return api.gearBisOwned() end
	local now = GetTime and GetTime() or 0
	if not sheetOwn or now - sheetOwn.at >= 10 then
		local have, total = api.gearSheetBisOwned()
		sheetOwn = { at = now, have = have, total = total }
	end
	return sheetOwn.have, sheetOwn.total
end
local function plainSource(id) return (api.gearTipSource(id):gsub("^Source %- ", "")) end
local function percent(c) return ("%s%%"):format(c >= 10 and math.floor(c + 0.5) or c) end
-- the rows for the card (TooltipSkin.lua api.tipCard); sheet: hovered on the character sheet
local function cardRows(tip, slot, id, sheet)
	local rows = {}
	local function add(x) rows[#rows + 1] = x end
	local function rule() if #rows > 0 and rows[#rows].k ~= "rule" then add({ k = "rule" }) end end
	local gear = slot and on() and (sheet or ns.db.gearItemTip ~= false)
	local mine = type(id) == "number" and (wearing(id) and "|cff5fd068You wear it|r" or api.lootOwned and api.lootOwned(id) and haveText(id)) or nil
	local onList = false
	-- (an empty slot of the character sheet has no item to be short about: its whole list)
	local short = type(id) == "number" and isShort()
	if gear then
		lastTip = tip -- (Shift draws it again, also when the short card had nothing to say)
		local class = myClass()
		local spec = api.ourBisSpec and select(2, api.ourBisSpec())
		local name = SLOT_NAME[slot] or "this slot"
		local word, at, count, tier = listPlace(slot, id)
		if word then
			onList = true
			local places = ns.db.gearTipListPlace ~= false
			local sub = (places and ("#%d of %d for %s"):format(at, count, name) or name) .. (spec and ", " .. spec or "")
			-- (the guide's own word when it says more than "best in slot")
			if tier == "bis" and word ~= "BiS" and word:lower() ~= "best in slot" then sub = word .. ", " .. sub end
			add({ k = "title", num = places and "#" .. at or nil,
				icon = not places and "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Star" or nil,
				text = tier == "bis" and "Best in slot" or word, sub = sub, note = mine })
		end
		if not short and (word or sheet) then
			local have, total = ownCount()
			if total > 0 then add({ k = "dots", have = have, total = total, text = ("You have |cfff4c654%d|r of %d best in slot"):format(have, total) }) end
		end
		-- (short: what to get instead only on the character sheet, one item, and not when you wear the best)
		local lists = not short or sheet and tier ~= "bis"
		local bis, why
		if lists and myLevel() >= MAX_LEVEL then bis, why = api.gearTipBis(slot) end
		if not lists then readTips[tip] = nil
		elseif bis or why == "reading" then
			local others = {}
			for _, x in ipairs(groupBySpec(bis or {}, class, spec)) do if not isThis(x.id, id) then others[#others + 1] = x end end
			if #others > 0 or why == "reading" or #bis == 0 then
				rule()
				add({ k = "head", text = word and tier == "bis" and "Also best for " .. name or "Best in slot for " .. name })
				for i = 1, short and math.min(#others, 1) or #others do
					local x = others[i]
					local icons = itemSpecIcons(x.id, class, spec)
					add({ k = "text", text = (icons ~= "" and icons .. " " or "") .. itemText(x, tip), tight = true })
					add({ k = "text", text = plainSource(x.id), size = 11, color = { 0.72, 0.7, 0.66 }, indent = icons ~= "" and 20 or 0, wrap = true })
				end
				if why == "reading" then add({ k = "text", text = "Reading items ...", color = GREY })
				elseif #bis == 0 then add({ k = "text", text = "No best item for this slot on the list", color = GREY }) end
			end
		elseif not bis then
			local list, pending = api.gearSourcesFor(slot)
			readTips[tip] = nil
			if #list > 0 or pending then
				rule()
				add({ k = "head", text = "Better drops for " .. name })
				for i = 1, pending and 0 or math.min(#list, short and 1 or SHOW) do
					local x = list[i]
					add({ k = "text", text = x.link or x.name or ("item " .. x.id), right = ("+%d"):format(math.floor(x.gain + 0.5)), rightColor = GREEN, tight = true })
					add({ k = "text", text = ("%s, %s"):format(x.boss, x.inst), size = 11, color = { 0.72, 0.7, 0.66 } })
				end
				if pending then add({ k = "text", text = "Reading items ...", color = GREY }); redrawWhenRead(tip, slot)
				elseif #list > SHOW and not short then add({ k = "text", text = ("and %d more: the Gear Finder (/gf)"):format(#list - SHOW), size = 11, color = GREY }) end
			end
		end
		-- (user: "2" - Shift for more): other specs and classes only while Shift is down
		if type(id) == "number" and class and not short then
			local lists = listsOf(id)
			local skip = { [spec or ""] = true }
			for _, p in ipairs(PARTS[spec] or {}) do skip[p] = true end
			local found = {}
			local function specsOf(c, names)
				local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
				local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or (c:sub(1, 1) .. c:sub(2):lower())
				for _, s in ipairs(names or {}) do
					local t = lists[c] and lists[c][s]
					if t and not (c == class and skip[s]) then
						local w = api.bisGuideRank and api.bisGuideRank(c, s, id) or (t == "bis" and "Best in slot" or "Alternative")
						found[#found + 1] = { k = "spec", color = col and { col.r, col.g, col.b } or { 0.8, 0.8, 0.8 }, a = cname, b = s,
							right = w, rightColor = wordColor(w, t) }
					end
				end
			end
			if lists[class] then specsOf(class, api.ourBisSpecs and api.ourBisSpecs()) end
			for _, c in ipairs(CLASS_ORDER) do if c ~= class and lists[c] then specsOf(c, api.ourBisSpecsOf and api.ourBisSpecsOf(c)) end end
			if shiftDown() then
				rule()
				add({ k = "head", text = "Also good for" })
				for _, x in ipairs(found) do add(x) end
				if #found == 0 then add({ k = "text", text = "No other spec or class", color = GREY }) end
			elseif #found > 0 or #rows > 0 then
				rule()
				add({ k = "text", text = "Hold Shift: other specs and classes", size = 11, color = BLUE })
			end
		end
	end
	-- who drops it, the best chance first; the first with its place's picture
	local drops, cost
	if type(id) == "number" and api.lootSourceRows then drops, cost = api.lootSourceRows(id) end
	drops = drops or {}
	if (#drops > 0 or cost) and not short then rule() end
	for i = 1, math.min(#drops, short and 1 or 3) do
		local s, chance = drops[i].s, drops[i].chance
		if short then
			-- (one line, no picture)
			add({ k = "text", text = s.reals and ("|cfff0c060Sold for:|r %d Undermine Reals"):format(s.reals)
				or ("|cfff0c060Drops from:|r %s, %s"):format(s.boss, s.inst), right = chance > 0 and percent(chance) or nil, wrap = true })
		elseif s.reals then
			local have = realsHave()
			add({ k = "source", icon = realsIcon(), label = "Sold for", name = "Undermine Reals", place = "Pix Xizzix, Booty Bay",
				big = have and ("%d/%d"):format(have, s.reals) or tostring(s.reals) })
		elseif i == 1 then
			add({ k = "source", key = s.key, label = "Drops from", name = s.boss, place = s.inst, big = chance > 0 and percent(chance) or nil })
		else
			add({ k = "text", text = ("%s, %s"):format(s.boss, s.inst), right = chance > 0 and percent(chance) or nil, size = 11 })
		end
	end
	if #drops > 3 and not short then add({ k = "text", text = ("and %d more"):format(#drops - 3), size = 11, color = GREY }) end
	if cost then add({ k = "text", text = "|cfff0c060Costs:|r " .. cost, wrap = true }) end
	-- on your list, but no boss of ours drops it: where it is from, in words
	if onList and #drops == 0 and not cost and not mine then
		if not short then rule() end
		add({ k = "text", text = "|cfff0c060From:|r " .. plainSource(id), wrap = true })
	end
	if short and #rows > 0 and (gear or #drops > 1) then
		lastTip = tip
		add({ k = "text", text = MORE, size = 11, color = GREY })
	end
	while rows[#rows] and rows[#rows].k == "rule" do rows[#rows] = nil end
	return rows
end
api.gearCardRows = cardRows -- (tests)

-- docked under the tooltip, at the edge away from the comparison tooltip; over it when there is no room below; else
-- beside it. Drawn in the tooltip's own scale
local function placeCard(card, tip)
	local l, r, t, b = api.tipRect(tip)
	card:ClearAllPoints()
	local cl, cr = api.tipRect(rawget(_G, "ShoppingTooltip1"))
	local left = not (cl and r and cl < l) -- (true: flush with the tooltip's left edge)
	if not l then card:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 0, -3) return end
	local s = (card:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	local h, w = (card:GetHeight() or 0) * s + 4, (card:GetWidth() or 0) * s + 4
	local top, wide = UIParent:GetHeight() or 768, UIParent:GetWidth() or 1024
	local side = left and "LEFT" or "RIGHT"
	-- (the tooltip near the screen's right edge: a wider card grows to the left)
	if l + w > wide then side = "RIGHT" end
	if b - h >= 0 then card:SetPoint("TOP" .. side, tip, "BOTTOM" .. side, 0, -3)
	elseif t + h <= top then card:SetPoint("BOTTOM" .. side, tip, "TOP" .. side, 0, 3)
	elseif (cl and cl < l or not cl and r + w <= wide) and r + w <= wide then card:SetPoint("TOPLEFT", tip, "TOPRIGHT", 3, 0)
	else card:SetPoint("TOPRIGHT", (cl and cl < l) and rawget(_G, "ShoppingTooltip1") or tip, "TOPLEFT", -3, 0) end
end
api.gearCardPlace = placeCard -- (tests)
local function hideCard(tip)
	local card = cards[tip]
	if not card then return end
	card.stale = nil
	if card:IsShown() then card.gone = GetTime and GetTime() end
	card:Hide()
end
-- the next frame: the tooltip has its real size now. A new item takes it as it is; the same item's card only grows
local function settleCard(card, tip)
	card.waiting = nil
	if not card:IsShown() then return end
	local l, r = api.tipRect(tip)
	if l then
		local w = math.min(math.max(math.floor((r - l) / (card.tipScale or 1) + 0.5), 270), 330)
		if not card.settled or w > card.wide then card.wide = w end
		card.settled = true
		card:Draw(card.rows, card.wide)
	end
	placeCard(card, tip)
	card:SetAlpha(1)
end
local function cardOf(tip)
	local card = cards[tip]
	if card or not api.tipCard then return card end
	card = api.tipCard(tip == rawget(_G, "GameTooltip") and "ForeverTrackerPlusGearCard" or nil)
	if not card then return nil end
	cards[tip] = card
	card.top:Set(GOLD)
	if tip.HookScript then
		pcall(tip.HookScript, tip, "OnHide", hideCard)
		-- the tooltip got a new content: the card goes unless the same frame brings it back (no flicker)
		pcall(tip.HookScript, tip, "OnTooltipCleared", function()
			if not card:IsShown() or card.stale then return end
			card.stale = true
			C_Timer.After(0, function() if card.stale then hideCard(tip) end end)
		end)
	end
	return card
end
-- show the card for item id on this tooltip; slot, sheet: from the character sheet. true: the card does the job (also
-- when there is nothing to say), false: use the lines in the tooltip
function api.gearCardShow(tip, id, slot, sheet)
	if not (tip and ns.db and C_Timer and C_Timer.After) then return false end
	if not slot and tip.GetOwner then
		-- (a slot of the character sheet: the sheet's own card, also when the game refreshes the tooltip)
		local owner = tip:GetOwner()
		local ok, name = pcall(function() return owner and owner.GetName and owner:GetName() end)
		if ok and type(name) == "string" and not isSecret(name) and SLOT_BUTTONS[name] then slot, sheet = SLOT_BUTTONS[name], true end
	end
	local card = cardOf(tip)
	if not card then return false end
	slot = slot or type(id) == "number" and LOC_SLOT[equipLoc(id) or ""] or nil
	local ok, rows = pcall(cardRows, tip, slot, id, sheet)
	if not ok then hideCard(tip) return false end
	if #rows == 0 then hideCard(tip) return true end
	local l, r = api.tipRect(tip)
	local scale = 1
	pcall(function()
		local s = tip:GetEffectiveScale() / UIParent:GetEffectiveScale()
		if not isSecret(s) and s > 0.2 and s < 5 then scale = s end
	end)
	card:SetScale(scale)
	card.tipScale = scale
	-- 3.3.6 (user: "keeps growing and shrinking nonstop"): the game fills a shown tooltip again many times a second, and
	-- in the middle of that its size is wrong. So the same item's card keeps its width and its place here; only
	-- settleCard, a frame later, measures. (Hidden and shown again in one frame: still the same)
	local key = tostring(id) .. ":" .. tostring(slot) .. ":" .. tostring(sheet)
	local shown = card:IsShown() or card.gone ~= nil and card.gone == (GetTime and GetTime())
	local same = shown and card.item == key and card.wide ~= nil
	if not same then
		card.item, card.settled = key, nil
		card.wide = math.min(math.max(l and math.floor((r - l) / scale + 0.5) or 290, 270), 330)
	end
	local okD = pcall(card.Draw, card, rows, card.wide)
	if not okD then card.sig = nil; hideCard(tip) return false end
	card.stale = nil
	if not same then placeCard(card, tip) end
	if not card:IsShown() then
		if not shown then card:SetAlpha(0) end
		card:Show()
	end
	if not card.waiting then
		card.waiting = true
		C_Timer.After(0, function() settleCard(card, tip) end)
	end
	return true
end
api.gearCard = function(tip) return cards[tip] end -- (tests)

local hooked = {}
local function hookSlots()
	for name, slot in pairs(SLOT_BUTTONS) do
		local b = rawget(_G, name)
		if b and not hooked[b] and b.HookScript then
			hooked[b] = true
			pcall(b.HookScript, b, "OnEnter", function(self)
				local tip = rawget(_G, "GameTooltip")
				if tip and (not tip.GetOwner or tip:GetOwner() == self) then
					local okW, worn = pcall(GetInventoryItemID, "player", slot)
					worn = okW and type(worn) == "number" and not isSecret(worn) and worn or nil
					if api.gearCardShow(tip, worn, slot, true) then return end -- (3.3.4: our card)
					pcall(api.gearSourcesLines, tip, slot, worn, true)
					-- (the item's "Drops from" lines last, under a divider: LootExtras.lua)
					if worn and api.lootAddSourceLines then pcall(api.lootAddSourceLines, tip, worn, true); if tip.Show then tip:Show() end end
				end
			end)
		end
	end
end
api.gearSourcesHook = hookSlots -- (tests)

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function() sheetOwn = nil; api.gearSourcesForget() end)
ns.onLogin[#ns.onLogin + 1] = function() pcall(hookSlots) end
