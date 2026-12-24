-- 3.3.3 (user: "I am a level 8 mage. None of these are available to me. It should show me potential best quest rewards,
-- potential dungeon loot, and BoEs I could buy from auction house or vendors."): below level 60 the Gear Finder's
-- "Current level" shows the gear you can get now (LevelGear.lua), by your spec's stat weights at your level, and not
-- the guides' level-60 lists. "Level 60", another class, or a guide list for a level ("Level 20") still show the lists.
local _, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local SOON, SOON_DUNGEON = 3, 5 -- (levels ahead the lists look: a little for all, more for a dungeon)
local GROUPS = { [1] = { "head" }, [2] = { "neck" }, [3] = { "shoulder" }, [15] = { "back" }, [5] = { "chest" }, [9] = { "wrist" },
	[10] = { "hands" }, [6] = { "waist" }, [7] = { "legs" }, [8] = { "feet" }, [11] = { "finger" }, [12] = { "finger" },
	[13] = { "trinket" }, [14] = { "trinket" }, [16] = { "one", "main", "two" }, [17] = { "off", "one" }, [18] = { "ranged" } }
-- the game's stat IDs -> the stat weights' keys (GearWeights.lua)
local STAT = { [0] = "mana", [1] = "hp", [3] = "agi", [4] = "str", [5] = "int", [6] = "spi", [7] = "sta", [12] = "def", [13] = "dodge",
	[14] = "parry", [15] = "block", [31] = "hit", [32] = "crit", [36] = "haste", [37] = "exp", [38] = "ap", [39] = "rap", [40] = "fap",
	[41] = "heal", [42] = "sp", [43] = "mp5", [44] = "arpen", [45] = "sp", [46] = "hp5", [47] = "spen", [48] = "bv", [50] = "armor",
	[84] = "holy", [85] = "fire", [86] = "nature", [87] = "frost", [88] = "shadow", [89] = "arcane" }
local CRAFT = { [2] = "Blacksmithing", [3] = "Leatherworking", [8] = "Tailoring", [9] = "Engineering", [10] = "Enchanting", [14] = "Jewelcrafting" }
local KIND_ORDER = { q = 1, i = 2, v = 3, c = 4, w = 5 }
api.levelKindNames = { q = "Quest", i = "Dungeon", v = "Vendor", c = "Auction house", w = "Auction house" }

-- (a random green's tooltip shows its suffix: LootCore.lua api.lootSuffixLink)
ns.bisSuffixBonus = ns.bisSuffixBonus or {}
for _, x in ipairs(ns.levelGearSuffix or {}) do ns.bisSuffixBonus[x[1]] = ns.bisSuffixBonus[x[1]] or x[2] end

local function myLevel()
	local ok, l = pcall(UnitLevel, "player")
	return ok and type(l) == "number" and not isSecret(l) and l or 60
end
-- does the Gear Finder show the leveling lists now?
function api.levelPicksOn()
	if not (ns.levelGear and ns.gearWeights and api.specWeightsFor) or myLevel() >= 60 then return false end
	if (api.gearAt60 and api.gearAt60()) or (api.gearScopeWanted and api.gearScopeWanted()) then return false end
	local name = api.bisGuideListName and api.bisGuideListName()
	return not (type(name) == "string" and name:find("^Level %d"))
end

-- a slot group's rows up to a level, read from the text once (the text is sorted by level: no more is read than needed)
local parsed, readTo, byID = {}, {}, {}
local function rowsOf(group, upto)
	local t = parsed[group] or {}
	parsed[group] = t
	local text, at = tostring(ns.levelGear[group] or ""), readTo[group] or 1
	while at <= #text and not (t[#t] and t[#t].lv > upto) do
		local stop = text:find(";", at, true) or #text + 1
		local row = text:sub(at, stop - 1)
		at = stop + 1
		local id, lv, inv, kind, classes, uniq, stats, srcs = row:match("^(%d+),(%d+),(%d+),(%d+),(%d+)(u?),([^,]*),(.*)$")
		if id then
			kind = tonumber(kind)
			local r = { id = tonumber(id), lv = tonumber(lv), inv = tonumber(inv), class = math.floor(kind / 100), sub = kind % 100,
				classes = tonumber(classes), unique = uniq == "u", stats = {}, srcText = srcs }
			for k, v in stats:gmatch("(%w+)=([%d%.]+)") do r.stats[tonumber(k) or k] = tonumber(v) end
			t[#t + 1] = r
			byID[r.id] = r
		end
	end
	readTo[group] = at
	return t
end
local function rowByID(id, slot)
	for _, g in ipairs(GROUPS[slot] or {}) do rowsOf(g, myLevel() + SOON_DUNGEON) end
	return byID[id]
end

local function hasBit(mask, n) return math.floor(mask / 2 ^ (n - 1)) % 2 == 1 end
local function questDone(q)
	local fn = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or rawget(_G, "IsQuestFlaggedCompleted")
	if type(fn) ~= "function" then return false end
	local ok, v = pcall(fn, q)
	return ok and not isSecret(v) and v == true
end
local function me()
	local _, _, classID = UnitClass("player")
	local okF, fac = pcall(UnitFactionGroup, "player")
	local okR, _, _, race = pcall(UnitRace or function() end, "player")
	return { class = type(classID) == "number" and not isSecret(classID) and classID or 0, level = myLevel(),
		side = okF and (fac == "Alliance" and "a" or fac == "Horde" and "h") or nil,
		race = okR and type(race) == "number" and not isSecret(race) and race or nil }
end
-- can your class wear it at your level?
local function canWear(r, who)
	if r.classes > 0 and who.class > 0 and not hasBit(r.classes, who.class) then return false end
	local c = api.lootClassTable and api.lootClassTable[who.class]
	if not c then return true end
	if r.class == 2 then return c.weapons[r.sub] == true end
	if r.sub == 0 or r.inv == 16 or r.sub == 5 then return true end
	if r.sub <= 4 then return r.sub <= ((c.low and who.level < 40) and c.low or c.armor) end
	return c.extra[r.sub] == true
end
-- (a quest's races: bits 1-8 the old ones, 9 WoW Forever's new race, whose ID is above 8)
-- where you can get it: the best of its sources you can use; { kind, id or key, lv }, or nil (wrong side, quest done)
local function parseSources(text)
	local out = {}
	for s in text:gmatch("[^+]+") do
		local k = s:sub(1, 1)
		if k == "q" then
			local q, side, lv, rest = s:match("^q(%d+)(%a)(%d+)(.*)$")
			local race, classes = rest:match("^%.(%d+)%.(%d+)$")
			out[#out + 1] = { kind = "q", key = tonumber(q), side = side, lv = tonumber(lv), race = tonumber(race) or 0, classes = tonumber(classes) or 0 }
		else
			local what, lv = s:match("^%a(.*)@(%d+)$")
			local npc, side
			if k == "v" then npc, side = what:match("^(%d+)(%a)$") end
			out[#out + 1] = { kind = k, key = k == "c" and tonumber(what) or tonumber(npc) or what, side = side or "b", lv = tonumber(lv) }
		end
	end
	return out
end
local SIDE_WORD = { a = "Alliance", h = "Horde" }
-- 3.3.4 (user: Horde offered The Stockade and Hall of Thanes: "it's wrong, fix"): dungeons inside one side's capital
-- (Stormwind, Ironforge, Orgrimmar) are never a pick for the other side
local CAPITAL = { TheStockade = "a", TheHallOfThanes = "a", Ragefire = "h" }
api.levelCapital = CAPITAL -- (WhatNext.lua)
local function sourceOf(r, who)
	if not r.srcs then r.srcs, r.srcText = parseSources(r.srcText), nil end
	-- 3.3.3 (user: "a horde player shouldn't see anything that is alliance only"): gear only the other side can get
	-- (ItemSources.lua, LootExtras.lua api.lootStoredSide) is never a pick
	local only = who.side and api.lootStoredSide and api.lootStoredSide(r.id)
	if only and only ~= SIDE_WORD[who.side] then return nil end
	local best
	local self = api.selfFound and api.selfFound()
	for _, x in ipairs(r.srcs) do
		local ok = x.lv <= who.level + (x.kind == "i" and SOON_DUNGEON or SOON) and (x.side == "b" or not who.side or x.side == who.side)
			and not (x.kind == "i" and who.side and CAPITAL[x.key] and CAPITAL[x.key] ~= who.side)
		if ok and x.kind == "q" then
			ok = (x.race == 0 or not who.race or hasBit(x.race, math.min(who.race, 9)))
				and (x.classes == 0 or who.class == 0 or hasBit(x.classes, who.class)) and not questDone(x.key)
		end
		-- 3.3.4: Self-Found: no auction house, so no world drops, and only what your own professions can make
		if ok and self then ok = x.kind ~= "w" and (x.kind ~= "c" or api.haveProfession(CRAFT[x.key])) end
		if ok then
			local now, bestNow = x.lv <= who.level, best and best.lv <= who.level
			if not best or (now and not bestNow) or (now == bestNow and (KIND_ORDER[x.kind] < KIND_ORDER[best.kind])) then best = x end
		end
	end
	return best
end

-- an item's score by the weights W, in a character slot; for a random green also its best suffix: { name, bonus ID }
local function scoreOf(r, W, slot, fixed)
	local rating = ns.gearWeights.rating or {}
	local total, sfx = 0, nil
	local function one(stat, v)
		local s = STAT[stat]
		if not s then return 0 end
		local w
		if s == "hit" then w = math.max(W.hit or 0, W.shit or 0)
		elseif s == "crit" then w = math.max(W.crit or 0, W.scrit or 0)
		elseif s == "sp" and stat == 45 then w = math.max(W.sp or 0, W.heal or 0)
		else w = W[s] or 0 end
		return w > 0 and (rating[s] and v / rating[s] or v) * w or 0
	end
	for k, v in pairs(r.stats) do
		if k == "a" then total = total + v * (W.armor or 0)
		elseif k == "d" then
			local w
			if slot == 17 then w = W.dpsoh or (W.dpsmelee or 0) * 0.5
			elseif slot == 18 then w = (r.sub == 19 and W.dpswand) or W.dpsranged or W.dps or 0
			else w = W.dpsmelee or W.dps or 0 end
			total = total + v * w
		elseif k == "r" then
			local top = 0
			for _, x in ipairs(ns.levelGearSuffix or {}) do
				if not fixed or fixed == x[2] then
					local n = 0
					for i = 3, #x, 2 do n = n + one(x[i], math.floor(v * x[i + 1] / 10000 + 0.5)) end
					if n > top then top, sfx = n, x end
				end
			end
			total = total + top
		else total = total + one(k, v) end
	end
	return total, sfx
end

local cache, cacheKey = {}, nil
function api.levelPicksForget() cache, cacheKey = {}, nil end
local function weights(who)
	local class, spec
	if api.ourBisSpec then class, spec = api.ourBisSpec() end
	return api.specWeightsFor(class, spec, who.level), tostring(class) .. tostring(spec)
end
-- the items for an inventory slot, the best first: { { id, score, lv, kind, key, soon, sfx, sfxID, inv, unique } }; soon:
-- not yet, in a few levels (after the ones you can get now)
function api.levelGearFor(slot)
	local who = me()
	local W, wk = weights(who)
	if not (W and GROUPS[slot]) then return {} end
	local key = who.level .. "|" .. wk
	if cacheKey ~= key then cache, cacheKey = {}, key end
	if slot == 12 then slot = 11 elseif slot == 14 then slot = 13 end
	if cache[slot] then return cache[slot] end
	-- (far below your level: never the best; but necks, rings and trinkets are rare)
	local from = (slot == 2 or slot == 11 or slot == 13) and 0 or who.level - 20
	local out = {}
	for _, g in ipairs(GROUPS[slot]) do
		if not (slot == 17 and g == "one" and not (api.lootDualWield and api.lootDualWield())) then
			for _, r in ipairs(rowsOf(g, who.level + SOON_DUNGEON)) do
				if r.lv > who.level + SOON_DUNGEON then break end -- (sorted by level)
				if r.lv >= from and canWear(r, who) then
					local src = sourceOf(r, who)
					local sc, sfx = 0, nil
					if src then sc, sfx = scoreOf(r, W, slot) end
					if sc > 0 then
						out[#out + 1] = { id = r.id, score = sc, lv = src.lv, kind = src.kind, key = src.key, soon = src.lv > who.level,
							sfx = sfx and sfx[1], sfxID = sfx and sfx[2], inv = r.inv, unique = r.unique, two = r.inv == 17 }
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.soon ~= b.soon then return b.soon end
		if a.score ~= b.score then return a.score > b.score end
		return a.id < b.id
	end)
	cache[slot] = out
	return out
end
-- the score of what you wear in a slot (0: nothing), and whether it is a two-hand weapon
function api.levelWornScore(slot)
	local okI, id = pcall(GetInventoryItemID, "player", slot)
	if not okI or type(id) ~= "number" or isSecret(id) then return 0, false end
	local okL, link = pcall(GetInventoryItemLink, "player", slot)
	link = okL and type(link) == "string" and not isSecret(link) and link or nil
	local W = weights(me())
	local r = rowByID(id, slot)
	local two = r and r.inv == 17 or false
	if not r and link then
		local fn = C_Item and C_Item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
		local ok, _, _, _, loc = pcall(fn or function() end, id)
		two = ok and loc == "INVTYPE_2HWEAPON"
	end
	if r and W and not r.stats.r then return (scoreOf(r, W, slot)), two end
	if r and W and link then
		for _, x in ipairs(ns.levelGearSuffix or {}) do
			if link:find(":" .. x[2] .. "%f[%D]") then return (scoreOf(r, W, slot, x[2])), two end
		end
	end
	local ok, v = pcall(api.specScore or function() end, link, W) -- (W: the picked spec, as the lists)
	return ok and tonumber(v) or 0, two
end

local function areaName(area)
	if not (area and area > 0 and C_Map and C_Map.GetAreaInfo) then return nil end
	local ok, n = pcall(C_Map.GetAreaInfo, area)
	return ok and type(n) == "string" and not isSecret(n) and n ~= "" and n or nil
end
local function named(t, id)
	local name, area = tostring(t and t[id] or ""):match("^(.*);(%-?%d+)$")
	if not name then return nil end
	local zone = areaName(tonumber(area))
	return zone and ("%s (%s)"):format(name, zone) or name
end
-- the boss entry of a dungeon drop
local function bossOf(x)
	for _, s in ipairs(x.kind == "i" and api.lootSources and api.lootSources(x.id) or {}) do if s.key == x.key then return s end end
end
-- where an item of the lists is from, in words
function api.levelWhere(x)
	if x.kind == "q" then return named(ns.levelGearQuests, x.key) or "Quest reward" end
	if x.kind == "v" then return named(ns.levelGearVendors, x.key) or "Sold by a vendor" end
	if x.kind == "c" then return "Crafted: " .. (CRAFT[x.key] or "a profession") end
	if x.kind == "w" then return "World drop" end
	local s = bossOf(x)
	if not s then
		local e = ns.lootData and ns.lootData.instances[x.key]
		return e and e.name or "Dungeon"
	end
	local where = ("%s (%s)"):format(tostring(s.boss), tostring(s.inst))
	local c = s.npc and api.lootDropChance and api.lootDropChance(s.npc, x.id)
	if type(c) == "number" then where = ("%s  |cffe8c860%s%%|r"):format(where, c >= 10 and math.floor(c + 0.5) or c) end
	return where
end
-- the short word beside an item: where it is from, or the level it needs
function api.levelTag(x)
	if x.lv and x.lv > myLevel() then return ("|cffff9060Level %d|r"):format(x.lv) end
	if x.kind == "c" and api.selfFound and api.selfFound() then return "|cff5fd068You can make it|r" end
	return "|cff5fd068" .. (api.levelKindNames[x.kind] or "Upgrade") .. "|r"
end

-- 3.3.4: the line under an item on the sheet: the boss and his drop chance, or the quest, vendor or craft
function api.levelLine(x)
	local line = x.kind == "i" and tostring(x.boss or x.instName or "Dungeon") or tostring(x.where or "")
	local pct = x.kind == "i" and x.npc and api.lootDropChance and api.lootDropChance(x.npc, x.id) or nil
	if x.lv and x.lv > myLevel() then line = ("|cffff9060Level %d|r  %s"):format(x.lv, line) end
	return line, type(pct) == "number" and pct or nil
end

-- the Gear Finder's sheet: the best item you can get for each slot (better than what you wear), and the dungeons that
-- drop something better. Same shape as LootWindow.lua's gearSheet.
function api.levelSheet(slots)
	local res = { slots = {}, dungeons = {}, waiting = 0, level = myLevel() }
	-- (3.3.4: the items you picked yourself: LootWindow.lua G.applyPicks puts them in their places)
	local done, usedUnique, perInst = {}, api.gearPickIDs and api.gearPickIDs() or {}, {}
	local hand = api.gearPickHand and api.gearPickHand()
	local insts = ns.lootData and ns.lootData.instances or {}
	local function free(x)
		return not usedUnique[x.id] and not (api.gearWearing and api.gearWearing(x.id)) and not (api.lootOwned and api.lootOwned(x.id))
			and not (api.lootItemMissing and not api.lootItemInfo(x.id) and api.lootItemMissing(x.id))
	end
	local function first(list, over, ok)
		for _, x in ipairs(list) do if x.score > over * 1.02 + 0.01 and (not ok or ok(x)) and free(x) then return x end end
	end
	local function cell(x)
		if x.unique then usedUnique[x.id] = true end
		if api.lootItemInfo and not api.lootItemInfo(x.id) then res.waiting = res.waiting + 1 end
		local b = bossOf(x)
		return { id = x.id, tier = "level", kind = x.kind, lv = x.lv, sfx = x.sfx, g = 1, inst = x.kind == "i" and x.key or nil,
			boss = b and b.boss, npc = b and b.npc, instName = b and b.inst or api.levelWhere(x), where = api.levelWhere(x) }
	end
	res.cellOf = cell
	for _, sl in ipairs(slots) do
		local sk, inv = sl[1], sl[2]
		if not done[sk] then
			done[sk] = true
			local list, out = api.levelGearFor(inv), {}
			local worn, wornTwo = api.levelWornScore(inv)
			if sk == "finger" or sk == "trinket" then
				local w2 = api.levelWornScore(inv + 1)
				local lo, hi = math.min(worn, w2), math.max(worn, w2)
				local a = first(list, lo)
				local b = a and first(list, hi, function(x) return x.id ~= a.id end)
				worn = lo
				if a then out[1] = cell(a) end
				if b then out[2] = cell(b) end
			elseif sk == "mainhand" then
				-- a two-hand weapon, or a one-hand weapon with the best off hand: what is better together
				local offWorn = api.levelWornScore(17)
				local function nowOnly(two) return function(x) return (x.two or false) == two and not x.soon end end
				local one, two = first(list, -1, nowOnly(false)), first(list, -1, nowOnly(true))
				local off = first(api.levelGearFor(17), offWorn, function(x) return not x.soon and not (one and x.id == one.id) end)
				local oneSum = math.max(one and one.score or 0, wornTwo and 0 or worn) + math.max(off and off.score or 0, offWorn)
				local twoSum = math.max(two and two.score or 0, wornTwo and worn or 0)
				if hand == "two" or not hand and twoSum > oneSum then
					res.unused = { offhand = true }
					if two and two.score > (wornTwo and worn or worn + offWorn) * 1.02 + 0.01 then out[1] = cell(two) end
				elseif one and one.score > (wornTwo and 0 or worn) * 1.02 + 0.01 then out[1] = cell(one) end
				if not out[1] then
					local soon = first(list, wornTwo and worn or worn + offWorn, function(x) return x.soon end)
					if soon then out[1] = cell(soon) end
				end
				res.mainPick = out[1] and out[1].id
			elseif not (sk == "offhand" and res.unused) then
				local x = first(list, worn, sk == "offhand" and function(y) return y.id ~= res.mainPick end or nil)
				if x then out[1] = cell(x) end
			end
			if #out > 0 then res.slots[sk] = out end
			-- the dungeons: each one's best item for the slot
			local seen = {}
			for _, x in ipairs(list) do
				-- 3.3.4: an off hand counts only when the sheet uses one, a two-hand weapon must beat both of your weapons
				local over = sk == "mainhand" and x.two and not wornTwo and worn + (api.levelWornScore(17)) or worn
				if x.kind == "i" and not seen[x.key] and not (sk == "offhand" and res.unused) and x.score > over * 1.02 + 0.01
					and free(x) and insts[x.key] then
					seen[x.key] = true
					local p = perInst[x.key] or { key = x.key, name = insts[x.key].name, count = 0, score = 0, list = {} }
					perInst[x.key] = p
					p.count, p.score = p.count + 1, p.score + (x.score - over)
					local b = bossOf(x)
					p.list[#p.list + 1] = { sl[3], "level", x.id, nil, b and b.npc and api.lootDropChance and api.lootDropChance(b.npc, x.id) or nil, sk, b and b.boss }
				end
			end
		end
	end
	for _, p in pairs(perInst) do
		table.sort(p.list, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[3] < b[3] end)
		res.dungeons[#res.dungeons + 1] = p
	end
	table.sort(res.dungeons, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if a.score ~= b.score then return a.score > b.score end
		return a.name < b.name
	end)
	return res
end

-- 3.3.3 (user: "Yes, add the glow"): after a level up, the slots whose best item your new level opened glow gold once,
-- the next time the sheet shows (db.gearGlowLevel[character]: the level it last showed). cells: the sheet's slot buttons
function api.levelGlow(res, cells)
	if not (res and res.level and ns.db) or res.waiting > 0 then return 0 end
	local okN, name = pcall(UnitName or function() end, "player")
	local okR, realm = pcall(GetRealmName or function() end)
	if not okN or type(name) ~= "string" or isSecret(name) then return 0 end
	local key = name .. "-" .. (okR and type(realm) == "string" and realm or "?")
	local seen = type(ns.db.gearGlowLevel) == "table" and ns.db.gearGlowLevel or {}
	ns.db.gearGlowLevel = seen
	local last = seen[key]
	if last and last < res.level then
		-- (not in combat: the glow waits for the next time)
		if InCombatLockdown and InCombatLockdown() then return 0 end
	end
	seen[key] = res.level
	if not last or last >= res.level then return 0 end
	local n = 0
	for _, c in ipairs(cells) do
		local x = c.item
		if x and x.tier == "level" and x.lv > last and x.lv <= res.level and api.animSlotGlow and api.animSlotGlow(c, c.icon, n * 0.12) then n = n + 1 end
	end
	return n
end

-- a slot's list: quest rewards, dungeon drops, then auction house and vendors, each the best first
local SECTIONS = { { { q = true }, "Quest rewards", "quests you can do and have not done" },
	{ { i = true }, "Dungeon drops", "dungeons for about your level" },
	{ { c = true, w = true, v = true }, "Auction house and vendors", "gear that binds when you equip it, or that a vendor sells" } }
function api.levelRows(inv, matches)
	local rows, waiting = {}, 0
	local list = api.levelGearFor(inv)
	local best
	for _, s in ipairs(SECTIONS) do
		local n = 0
		for _, x in ipairs(list) do
			if n >= 8 then break end
			if s[1][x.kind] and matches(x.id) and not (api.lootItemMissing and not api.lootItemInfo(x.id) and api.lootItemMissing(x.id)) then
				if n == 0 then rows[#rows + 1] = { kind = "head", text = s[2], sub = s[3] } end
				n = n + 1
				if not api.lootItemInfo(x.id) then waiting = waiting + 1 end
				local b = bossOf(x)
				local row = { kind = "item", id = x.id, npc = b and b.npc, sfx = x.sfx, score = not x.soon and x.score or nil,
					note = ("%s  |cff9d9d9d%s|r"):format(api.levelTag(x), api.levelWhere(x)) }
				if row.score and (not best or row.score > best.score) then best = row end
				rows[#rows + 1] = row
			end
		end
	end
	if best then best.rank = "|cffe8c860Best now|r" end
	return rows, waiting
end
-- 3.3.4: the same items as one trail (LootWindow.lua G.drawSlot): what you can get now, the best first (8 of a kind at
-- most: quests, dungeons, auction house and vendors), then what opens later, by level (8 at most, the best of them).
-- { { kind = "item", id, npc, sfx, lv, now, src = its kind's letter, place, word, best = the first } }, items not read yet
local KIND_GROUP = { q = "q", i = "i", c = "b", w = "b", v = "b" }
function api.levelTrail(inv, matches)
	local now, later, n, waiting = {}, {}, {}, 0
	for _, x in ipairs(api.levelGearFor(inv)) do
		local g = x.soon and "later" or KIND_GROUP[x.kind]
		if (n[g] or 0) < 8 and matches(x.id) and not (api.lootItemMissing and not api.lootItemInfo(x.id) and api.lootItemMissing(x.id)) then
			n[g] = (n[g] or 0) + 1
			if not api.lootItemInfo(x.id) then waiting = waiting + 1 end
			local b = bossOf(x)
			local list = x.soon and later or now
			list[#list + 1] = { kind = "item", id = x.id, npc = b and b.npc, sfx = x.sfx, lv = x.lv, now = not x.soon, src = x.kind, at = #list,
				place = b and ("%s, %s"):format(tostring(b.boss), tostring(b.inst)) or api.levelWhere(x), word = x.kind == "q" and "Quest" or nil }
		end
	end
	if now[1] then now[1].best = true end
	table.sort(later, function(a, b) if a.lv ~= b.lv then return a.lv < b.lv end return a.at < b.at end)
	for _, x in ipairs(later) do now[#now + 1] = x end
	return now, waiting
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", function(_, event)
		api.levelPicksForget()
		if api.lootGearForget and myLevel() < 60 then api.lootGearForget() end
		-- (the open Gear Finder shows the new level's gear; a moment later, when the game says the new level)
		if event == "PLAYER_LEVEL_UP" and C_Timer and C_Timer.After then
			C_Timer.After(1, function() if api.lootChanged then api.lootChanged() end end)
		end
	end)
end
