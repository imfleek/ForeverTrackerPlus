-- 3.3.3 (user: "I am a level 8 mage. None of these are available to me. It should show me potential best quest rewards,
-- potential dungeon loot, and BoEs I could buy from auction house or vendors."): LevelPicks.lua with the real data
local dir = arg[1] or ".."
local show = arg[2] == "show"
local pass = true
local function check(name, ok) print((ok and "ok   " or "FAIL ") .. name); if not ok then pass = false end end
local IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local class, level, side, race, doneQ, worn, spec, guideList, view = "MAGE", 8, "Horde", 5, {}, {}, nil, "Current BiS", false
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local env = setmetatable({
	UnitClass = function() return class, class, IDS[class] end, UnitLevel = function() return level end,
	UnitFactionGroup = function() return side end, UnitRace = function() return "x", "x", race end,
	C_QuestLog = { IsQuestFlaggedCompleted = function(q) return doneQ[q] == true end },
	C_Map = { GetAreaInfo = function(a) return "Area " .. a end },
	GetInventoryItemID = function(_, s) return worn[s] end,
	GetInventoryItemLink = function(_, s) return worn[s] and ("|Hitem:%d::::::::::::1:%d|h"):format(worn[s], worn.sfx or 1) end,
	CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, _, f) env_event = f end } end,
	issecretvalue = function() return false end,
}, { __index = _G })
env._G = env
local function load(f) assert(loadfile(dir .. "/Tracker/" .. f, "t", env))("ForeverTrackerPlus", { tracker = ns }) end
load("LootData.lua"); load("GearWeights.lua"); load("LevelGear.lua")
-- (api.specWeightsFor as in Rewards.lua, without its curve: the level's own weights below 10 are the level-10 ones)
do
	local src = io.open(dir .. "/Tracker/Rewards.lua"):read("a"):gsub("\r\n", "\n")
	local a = src:find("local function curveAt", 1, true)
	local b = src:find("local simpleScore", a, true)
	local c = src:find("function api.specWeightsFor", 1, true)
	local e = src:find("local function specScore", c, true)
	assert(load ~= nil)
	assert(_G.load("local api, ns = ...\n" .. src:sub(a, b - 1) .. "\n" .. src:sub(c, e - 1), "weights", "t", env))(api, ns)
end
api.ourBisSpec = function() return class, spec end
api.lootItemInfo = function(id) return { name = "Item " .. id } end
api.lootDualWield = function() return class == "ROGUE" or class == "WARRIOR" or class == "HUNTER" end
api.gearScopeWanted = function() return view end
api.bisGuideListName = function() return guideList end
local srcIdx = {}
for key, e in pairs(ns.lootData.instances) do
	for _, b in ipairs(e.bosses) do for _, it in ipairs(b.items or {}) do
		if type(it) == "number" then srcIdx[it] = srcIdx[it] or {}; table.insert(srcIdx[it], { key = key, inst = e.name, boss = b.name, npc = b.npc }) end
	end end
end
api.lootSources = function(id) return srcIdx[id] end
do -- the class table, from LootExtras.lua
	local src = io.open(dir .. "/Tracker/LootExtras.lua"):read("a"):gsub("\r\n", "\n")
	local a = src:find("local function set(list)", 1, true)
	local b = src:find("api.lootClassTable = CLASS", a, true)
	api.lootClassTable = assert(_G.load(src:sub(a, b - 1) .. "\nreturn CLASS"))()
end
load("LevelPicks.lua")
local SLOTS = { { "head", 1, "Head" }, { "neck", 2, "Neck" }, { "shoulder", 3, "Shoulder" }, { "back", 15, "Back" }, { "chest", 5, "Chest" },
	{ "wrist", 9, "Wrist" }, { "mainhand", 16, "Main Hand" }, { "offhand", 17, "Off Hand" }, { "hands", 10, "Hands" }, { "waist", 6, "Waist" },
	{ "legs", 7, "Legs" }, { "feet", 8, "Feet" }, { "finger", 11, "Finger" }, { "finger", 12, "Finger" }, { "trinket", 13, "Trinket" }, { "ranged", 18, "Ranged" } }
local function sheet() api.levelPicksForget(); return api.levelSheet(SLOTS) end
local function print1(res)
	if not show then return end
	print("=====", class, level, side, spec)
	for _, sl in ipairs(SLOTS) do for _, x in ipairs(res.slots[sl[1]] or {}) do print("  " .. sl[1], x.id, api.levelTag(x), x.where, x.sfx or "") end end
	for i, p in ipairs(res.dungeons) do if i < 4 then print("  dungeon", p.name, p.count) end end
end
local rowLv = {}
for _, text in pairs(ns.levelGear) do for id, lv in text:gmatch("(%d+),(%d+),%d+,%d+,%d+u?,") do rowLv[tonumber(id)] = tonumber(lv) end end

check("on below 60", api.levelPicksOn())
view = true; check("off for another class or Level 60", not api.levelPicksOn()); view = false
guideList = "Level 20"; check("off with a guide list for a level", not api.levelPicksOn()); guideList = "Current BiS"
level = 60; check("off at 60", not api.levelPicksOn()); level = 8

local res = sheet(); print1(res)
local n, early = 0, true
for _, l in pairs(res.slots) do for _, x in ipairs(l) do n = n + 1; if x.lv > 8 + 5 then early = false end end end
check("level 8 mage: something for many slots, nothing far above the level", n >= 8 and early)
check("level 8 mage: no level-60 quest reward", not (res.slots.head and res.slots.head[1].id == 270099))
local soonAfter = true
for _, sl in ipairs(SLOTS) do
	local seen
	for _, x in ipairs(api.levelGearFor(sl[2])) do if x.soon then seen = true elseif seen then soonAfter = false end end
end
check("what you can get now comes before what is for later", soonAfter)
local cloth = true
for _, sl in ipairs({ 1, 3, 5, 9, 10, 6, 7, 8 }) do
	for _, x in ipairs(api.levelGearFor(sl)) do
		for _, t in pairs(ns.levelGear) do
			local k = (";" .. t):match(";" .. x.id .. ",%d+,%d+,(%d+)")
			if k and k ~= "401" and k ~= "400" then cloth = false end
		end
	end
end
check("a mage gets cloth only", cloth)
check("a dungeon to look forward to", res.dungeons[1] ~= nil and res.dungeons[1].count > 0)
-- quests: your side's, not done
side = "Alliance"; race = 1
local ally = sheet(); print1(ally)
local function hasQuest(list, q) for _, x in ipairs(list) do if x.kind == "q" and x.key == q then return true end end return false end
check("Alliance: the Hogger reward", hasQuest(api.levelGearFor(5), 176))
doneQ[176] = true; api.levelPicksForget()
check("a quest you did is left out", not hasQuest(api.levelGearFor(5), 176)); doneQ[176] = nil
-- 3.3.3 (user: "a horde player shouldn't see anything that is alliance only"): gear only the other side can get
-- (api.lootStoredSide, ItemSources.lua) is never a pick
local oldStored = api.lootStoredSide
api.lootStoredSide = function() return "Horde" end; api.levelPicksForget()
check("Alliance: no Horde-only gear", #api.levelGearFor(5) == 0)
api.lootStoredSide = function() return "Alliance" end; api.levelPicksForget()
check("Alliance: Alliance-only gear yes", hasQuest(api.levelGearFor(5), 176))
api.lootStoredSide = oldStored; api.levelPicksForget()
side = "Horde"; race = 5; api.levelPicksForget()
local zeph = false
for _, sl in ipairs(SLOTS) do zeph = zeph or hasQuest(api.levelGearFor(sl[2]), 92645) end
check("the new race's start zone quests: not for an Undead", not zeph)
race = 86; api.levelPicksForget()
check("the new race's start zone quests: for that race", hasQuest(api.levelGearFor(9), 92645)); race = 5; api.levelPicksForget()
check("Horde: not the Hogger reward", not hasQuest(api.levelGearFor(5), 176))
-- what you wear: only better items
local wand = api.levelGearFor(18)[1]
worn[18] = wand.id
res = sheet()
check("you wear the best wand: no worse one", not res.slots.ranged or res.slots.ranged[1].lv > 8); worn[18] = nil
-- the list of a slot
local rows = api.levelRows(5, function() return true end)
local heads, best = {}, 0
for _, r in ipairs(rows) do if r.kind == "head" then heads[r.text] = true elseif r.rank then best = best + 1 end end
check("a slot's list: quest rewards, and auction house and vendors", heads["Quest rewards"] and heads["Auction house and vendors"])
check("one item is the best now", best == 1)
-- 3.3.4: the same as one trail: now (the best first), then what opens later, level by level
do
	local tr = api.levelTrail(5, function() return true end)
	local okNow, okLater, nowN, laterN, bestN, last = true, true, 0, 0, 0, nil
	local score = {}
	for _, x in ipairs(api.levelGearFor(5)) do score[x.id] = x.score end
	for i, x in ipairs(tr) do
		if x.best then bestN = bestN + 1; if i ~= 1 then okNow = false end end
		if x.now then
			nowN = nowN + 1
			if x.lv > level or laterN > 0 or (last and score[x.id] > last) then okNow = false end
			last = score[x.id]
		else
			laterN = laterN + 1
			if x.lv <= level or (tr[i - 1] and not tr[i - 1].now and tr[i - 1].lv > x.lv) then okLater = false end
		end
	end
	check("the trail: what you can get now first, the best on top, one \"Best now\"", nowN > 0 and okNow and bestN == 1)
	check("the trail: later items by the level that opens them, 8 at most", okLater and laterN > 0 and laterN <= 8)
	check("the trail: the search counts", #api.levelTrail(5, function() return false end) == 0)
	local line, pct = api.levelLine({ kind = "i", id = 1, boss = "Boss", lv = level + 2 })
	check("the sheet's line: a later item says its level", line:find("Level " .. (level + 2), 1, true) and line:find("Boss", 1, true) and pct == nil)
end
-- random greens: the suffix your spec wants
level = 20; spec = "Fire"
local sfx
api.levelPicksForget()
for _, s in ipairs({ 5, 7, 8, 10, 6 }) do for _, x in ipairs(api.levelGearFor(s)) do sfx = sfx or x.sfx end end
check("a random green names its best suffix", sfx == "of the Eagle" or sfx == "of the Owl" or sfx == "of the Whale")
print1(sheet())
-- the glow after a level up: once, only the slots the new level opened
do
	local glowed, fight = {}, false
	env.UnitName = function() return "Me" end; env.GetRealmName = function() return "Realm" end
	env.InCombatLockdown = function() return fight end
	api.animSlotGlow = function(c) glowed[#glowed + 1] = c; return true end
	local cells = { { item = { tier = "level", lv = 9 } }, { item = { tier = "level", lv = 5 } }, { item = { tier = "level", lv = 13 } }, {} }
	check("glow: not the first time you open it", api.levelGlow({ level = 8, waiting = 0 }, cells) == 0)
	check("glow: not while items are read", api.levelGlow({ level = 9, waiting = 2 }, cells) == 0)
	fight = true; check("glow: not in combat", api.levelGlow({ level = 9, waiting = 0 }, cells) == 0); fight = false
	check("glow: the slot the new level opened", api.levelGlow({ level = 9, waiting = 0 }, cells) == 1 and glowed[1] == cells[1])
	check("glow: once", api.levelGlow({ level = 9, waiting = 0 }, cells) == 0)
end
-- every class at every level: no error, no item above the level but the soon ones
local ok = true
for c in pairs(IDS) do
	class, spec = c, nil
	for l = 1, 59, (show and 19 or 3) do
		level = l
		local r = sheet(); if show and l == 20 then print1(r) end
		for _, x in pairs(r.slots) do if x[1].lv > l + 5 then ok = false end end
		if l >= 10 and next(r.slots) == nil then ok = false end
	end
end
check("every class at every level", ok)
-- 3.3.3 (user: "Why are these items showing on my level 19 mage? Those are items from molten core"): low copies of raid epics
do
	local f = assert(io.open("../Tracker/LevelGear.lua")); local src = f:read("a"); f:close()
	local n = 0
	for _, id in ipairs({ 288900, 288926, 288927, 288928, 288929, 288930, 288931, 289303 }) do
		if src:find("[\";]" .. id .. ",") then n = n + 1 end
	end
	check("no low copies of raid epics", n == 0 and src:find("[\";]1982,") ~= nil)
end
-- 3.3.4: with a two-hand weapon picked, a dungeon's off hands are no upgrades
do
	local bad, seen = 0, 0
	for _, cls in ipairs({ "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "HUNTER" }) do
		for l = 14, 54, 4 do
			class, level = cls, l
			local r = sheet()
			if r.unused then
				seen = seen + 1
				for _, p in ipairs(r.dungeons) do for _, x in ipairs(p.list) do if x[1] == "Off Hand" then bad = bad + 1 end end end
			end
		end
	end
	check("no off hands in the dungeon counts with a two-hand weapon (" .. seen .. " sheets)", seen > 0 and bad == 0)
end
-- 3.3.4: the dungeons inside the other side's capital are never offered; your own side's are
do
	local HOME = { TheStockade = "Alliance", TheHallOfThanes = "Alliance", Ragefire = "Horde" }
	local bad, own = 0, {}
	local was = side
	for _, s in ipairs({ "Horde", "Alliance" }) do
		side = s
		for _, cls in ipairs({ "WARRIOR", "MAGE", "ROGUE", "SHAMAN", "PALADIN", "HUNTER" }) do
			for l = 9, 30, 3 do
				class, level = cls, l
				for _, p in ipairs(sheet().dungeons) do
					if HOME[p.key] == s then own[p.key] = true elseif HOME[p.key] then bad = bad + 1 end
				end
				for slot = 1, 18 do
					for _, x in ipairs(api.levelGearFor(slot)) do
						if x.kind == "i" and HOME[x.key] and HOME[x.key] ~= s then bad = bad + 1 end
					end
				end
			end
		end
	end
	side = was
	check("no dungeon in the other side's capital", bad == 0)
	check("your own side's capital dungeons still show", own.TheStockade and own.TheHallOfThanes and own.Ragefire)
end
-- 3.3.4: Self-Found: nothing from the auction house, only your own crafts
do
	local mine = {}
	api.haveProfession = function(n) return mine[n] == true end
	local function count()
		api.levelPicksForget()
		local n = { q = 0, i = 0, v = 0, c = 0, w = 0 }
		for slot = 1, 18 do for _, x in ipairs(api.levelGearFor(slot)) do n[x.kind] = n[x.kind] + 1 end end
		return n
	end
	class, level = "MAGE", 25
	local before = count()
	api.selfFound = function() return true end
	local none = count()
	mine.Tailoring = true
	local tailor = count()
	check("Self-Found: no world drops or crafts, quests and dungeons stay", before.w > 0 and before.c > 0 and none.w == 0 and none.c == 0
		and none.q >= before.q and none.i >= before.i and none.q + none.i > 0)
	check("Self-Found tailor: tailoring only", tailor.c > 0 and tailor.w == 0)
	api.selfFound = nil
end
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
