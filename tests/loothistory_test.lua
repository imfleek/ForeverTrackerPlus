-- 3.2.6: the loot history (LootHistory.lua; user: "Gear finder + history"): boss drops from the loot window and loot
-- rolls inside a dungeon, "you got it" from your own loot line, newest first, per dungeon, a count per item.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local handler
local frameStub = setmetatable({}, { __index = function(_, k)
	if k == "SetScript" then return function(self, n, fn) if n == "OnEvent" then handler = fn end end end
	if k == "GetScript" then return function() return handler end end
	return function() end
end })
local inside = true
local now, clock = 1000, 5000
local loot = {} -- { link, guid }
local rollLink
local items = { [100] = 2, [101] = 1, [102] = 4, [103] = 3 } -- quality
local db = {}
local ns = { api = {}, onLogin = {}, db = db }
local api = ns.api
api.dungeonInstance = function() if inside then return "party", "The Deadmines", 36 end end
api.lootHere = function() return "TheDeadmines", { name = "The Deadmines" } end
api.lootBossByNpc = function(npc) if npc == 639 then return { name = "Edwin VanCleef", npc = 639 } end end
local run = { start = 0, kills = {} }
api.dungeonRunInfo = function() return run end
local env = setmetatable({
	CreateFrame = function() return frameStub end,
	GetTime = function() return now end, time = function() return clock end,
	date = function() return "03 Dec" end,
	UnitFullName = function() return "Bob", "Realm" end,
	GetItemInfo = function(link) local id = tonumber(link) or tonumber(link:match("item:(%d+)")); return "x", link, items[id] end,
	GetNumLootItems = function() return #loot end,
	GetLootSlotLink = function(i) return loot[i][1] end,
	GetLootSourceInfo = function(i) return loot[i][2], 1 end,
	GetLootRollItemLink = function() return rollLink end,
	strsplit = function(sep, s) local out = {}; for p in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = p end; return table.unpack(out) end,
	issecretvalue = function() return false end, wipe = function(t) for k in pairs(t) do t[k] = nil end end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/LootHistory.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local function fire(e, a) api.lootHistoryOnEvent(e, a) end
local function link(id) return ("|cff1eff00|Hitem:%d::::|h[x]|h|r"):format(id) end

loot = { { link(100), "Creature-0-1-2-3-639-00AA" }, { link(101), "Creature-0-1-2-3-639-00AA" },
	{ link(102), "Creature-0-1-2-3-1730-00AB" }, { link(103), "Creature-0-1-2-3-1730-00AB" } }
fire("LOOT_OPENED")
local h = api.lootHistory()
check("boss loot window: the green kept, the white not; trash: only blue or better", #h == 3)
local byId = {}
for _, x in ipairs(h) do byId[x.id] = x end
check("the boss and the dungeon kept", byId[100] and byId[100].boss == "Edwin VanCleef" and byId[100].npc == 639
	and byId[100].dn == "The Deadmines" and byId[100].key == "TheDeadmines" and byId[100].char == "Bob-Realm")
check("off a trash mob: Trash", byId[102] and byId[102].boss == "Trash" and byId[103] and byId[103].boss == "Trash")
fire("LOOT_OPENED")
check("the same corpse looted again: not counted twice", #api.lootHistory() == 3)
-- a roll after a boss kill: that boss; the same item seen in the window just before: once
now = now + 10
run.kills = { { "Edwin VanCleef", now - 30 } }
rollLink = link(100)
fire("START_LOOT_ROLL", 7)
check("a roll for the same drop: once", #api.lootHistory() == 3)
items[104] = 3
rollLink = link(104)
fire("START_LOOT_ROLL", 8)
check("a roll: the boss killed last", api.lootHistory()[1].id == 104 and api.lootHistory()[1].boss == "Edwin VanCleef")
api.lootHistoryMine(104)
check("your own loot line: you got it", api.lootHistory()[1].mine == true)
local n, last, mine = api.lootHistoryCount(104)
check("count per item: seen 1, you got it 1", n == 1 and last == clock and mine == 1)
local dl = api.lootHistoryDungeons()
check("per dungeon: The Deadmines, 4 drops", #dl == 1 and dl[1].name == "The Deadmines" and dl[1].count == 4)
inside = false
items[105] = 4
loot = { { link(105), "Creature-0-1-2-3-639-00AC" } }
fire("LOOT_OPENED")
check("outside a dungeon: nothing kept", #api.lootHistory() == 4)
inside = true
for i = 1, 520 do api.lootHistoryAdd(1000 + i, "Boss" .. i, nil) end
check("500 at most, the oldest go first", #db.lootHistory == 500 and db.lootHistory[500].id == 1520)
-- 3.2.6 (user: "Remove Scourgestones from Loot History."): never kept, and old ones not shown
local before = #db.lootHistory
api.lootHistoryAdd(12840, "Edwin VanCleef", nil)
db.lootHistory[#db.lootHistory + 1] = { id = 12841, boss = "Trash", key = "TheDeadmines", dn = "The Deadmines", t = now }
local shown = false
for _, x in ipairs(api.lootHistory()) do if x.id == 12840 or x.id == 12841 then shown = true end end
check("Scourgestones: not kept, not shown", #db.lootHistory == before + 1 and not shown)
-- 3.2.6 (user: "Loot history tooltip should show party rolls, and who won the item."): the game's roll lines
env.LOOT_ROLL_NEED = "%s has selected Need for: %s"
env.LOOT_ROLL_GREED = "%s has selected Greed for: %s"
env.LOOT_ROLL_PASSED = "%s passed on: %s"
env.LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s"
env.LOOT_ROLL_ROLLED_GREED = "Greed Roll - %d for %s by %s"
env.LOOT_ROLL_WON = "%s won: %s"
env.LOOT_ROLL_YOU_WON = "You won: %s"
api.lootHistoryAdd(777, "Edwin VanCleef", 639)
local L7 = link(777)
api.lootHistoryRollLine("Alice has selected Need for: " .. L7)
api.lootHistoryRollLine("Carl passed on: " .. L7)
api.lootHistoryRollLine("Need Roll - 87 for " .. L7 .. " by Alice-Realm")
api.lootHistoryRollLine("Greed Roll - 12 for " .. L7 .. " by Bob")
api.lootHistoryRollLine("Alice won: " .. L7)
local e7 = db.lootHistory[#db.lootHistory]
local byP = {}
for _, r in ipairs(e7.rolls or {}) do byP[r.p] = r end
check("rolls: who chose what, the numbers, the winner", e7.id == 777 and byP.Alice and byP.Alice.k == "need"
	and byP.Alice.r == 87 and byP.Carl.k == "pass" and byP.Bob.r == 12 and e7.won == "Alice" and not e7.mine)
api.lootHistoryAdd(778, "Edwin VanCleef", 639)
api.lootHistoryRollLine("You won: " .. link(778))
check("you won: yours", db.lootHistory[#db.lootHistory].won == "Bob" and db.lootHistory[#db.lootHistory].mine)
-- 3.3.3: WoW Forever's lines start with a "[Loot]" link with its own number
do
	local keep = {}
	for k, v in pairs({ LOOT_ROLL_WON = "|HlootHistory:%d|h[Loot]|h: %s won: %s", LOOT_ROLL_YOU_WON = "|HlootHistory:%d|h[Loot]|h: You won: %s",
		LOOT_ITEM = "%s receives loot: %s." }) do keep[k] = env[k]; env[k] = v end
	check("the link is taken off the game's text, with its argument number", api.lootLineFormat(env.LOOT_ROLL_WON) == "%s won: %s"
		and api.lootLineFormat("|HlootHistory:%1$d|h[Loot]|h: %3$s: %2$s") == "%2$s: %1$s")
	local ns2 = { api = setmetatable({}, { __index = api }), onLogin = {}, db = db }
	assert(loadfile(dir .. "/Tracker/LootHistory.lua", "t", env))("ForeverTrackerPlus", { tracker = ns2 })
	local A = ns2.api
	local function last() return db.lootHistory[#db.lootHistory] end
	A.lootHistoryAdd(780, "Rath'mael", nil)
	A.lootHistoryRollLine("|HlootHistory:12|h[Loot]|h: Dashaad Shock won: " .. link(780))
	check("a Forever line: the winner", last().won == "Dashaad Shock" and not last().mine)
	A.lootHistoryAdd(781, "Rath'mael", nil)
	A.lootHistoryRollLine("|HlootHistory:13|h[Loot]|h: You won: " .. link(781))
	check("a Forever line: you won", last().mine == true)
	A.lootHistoryAdd(782, "Rath'mael", nil)
	A.lootHistoryRollLine("Dashaad Shock receives loot: " .. link(782) .. ".")
	check("no roll line: who picked it up", last().won == "Dashaad Shock")
	-- the game's loot window data
	A.lootHistoryAdd(783, "Rath'mael", nil)
	local drop = { itemHyperlink = link(783), rollInfos = { { playerName = "Ann", state = 0, roll = 90 }, { playerName = "x", isSelf = true, state = 5 },
		{ playerName = "Carl", state = 4 } } }
	env.C_LootHistory = { GetSortedInfoForDrop = function() return drop end }
	A.lootHistoryOnEvent("LOOT_HISTORY_UPDATE_DROP", 5, 1)
	check("loot window: the rolls, no winner yet, no choice left out", #last().rolls == 2 and last().rolls[1].r == 90
		and last().rolls[2].p == "Bob" and last().rolls[2].k == "pass" and last().won == nil)
	drop.winner = { playerName = "Ann", isSelf = false }
	A.lootHistoryOnEvent("LOOT_HISTORY_UPDATE_DROP", 5, 1)
	check("loot window: the winner", last().won == "Ann" and not last().mine)
	drop.winner = { playerName = "Carl", isSelf = false }
	A.lootHistoryOnEvent("LOOT_HISTORY_UPDATE_DROP", 5, 2)
	check("a second drop of the same item: the first keeps its winner", last().won == "Ann")
	for _, k in ipairs({ "LOOT_ROLL_WON", "LOOT_ROLL_YOU_WON", "LOOT_ITEM" }) do env[k] = keep[k] end
	env.C_LootHistory = nil
	for i = #db.lootHistory, 1, -1 do if db.lootHistory[i].id >= 780 and db.lootHistory[i].id <= 783 then table.remove(db.lootHistory, i) end end
end
check("a roll line for an item not in the history: nothing", api.lootHistoryRollLine("Alice won: " .. link(999)) == false)
-- 3.2.6 (user: "I liked the loot history a lot ... improve our Dungeon runs"): a run's drops, item names, tooltip lines
local runRec = { char = "Bob-Realm", at = clock - 100, dur = 200 }
local forRun = api.lootHistoryForRun(runRec)
local has777 = false
for _, x in ipairs(forRun) do if x.id == 777 then has777 = true end end
check("a run's drops: the same character inside the run's time", #forRun >= 2 and has777)
check("another character's run: not its drops", #api.lootHistoryForRun({ char = "Alt-Realm", at = clock - 100, dur = 200 }) == 0)
check("a run long before: not its drops", #api.lootHistoryForRun({ char = "Bob-Realm", at = clock - 9000, dur = 200 }) == 0)
local nm, lk = api.lootHistoryItem(100)
check("an item's name in its quality colour, and its link", nm == "|cff1eff00x|r" and lk:find("item:100", 1, true) ~= nil)
check("who got it: you, the winner, or nothing", api.lootHistoryWinner(db.lootHistory[#db.lootHistory]):find("you", 1, true)
	and api.lootHistoryWinner(e7):find("Alice", 1, true) and api.lootHistoryWinner({}) == "")
local tl = {}
local tip = { AddLine = function(_, s) tl[#tl + 1] = s end, AddDoubleLine = function(_, a, b) tl[#tl + 1] = a .. " | " .. b end }
api.lootHistoryTooltip(tip, e7)
local tt = table.concat(tl, " // ")
check("tooltip: boss, dungeon, rolls high first, winner", tt:find("Edwin VanCleef, The Deadmines", 1, true)
	and tt:find("Alice  |cff5fd068(won)|r | |cff5fd068Need|r  87", 1, true) and tt:find("Won by Alice", 1, true)
	and (tt:find("Alice", 1, true) < tt:find("Bob |", 1, true)))
-- 3.2.10: the full name on Forever (old entries: first name only, or the surname where the realm goes)
do
	local keep = db.lootHistory
	api.playerName = function() return "Bob Stone", "Bob" end
	api.playerKey = function() return "Bob Stone-" end
	env.GetRealmName = function() return "" end
	db.lootHistory = { { id = 1, char = "Bob-Stone", at = 10 }, { id = 2, char = "Bob-", at = 10 }, { id = 3, char = "Bob-Hill", at = 10 } }
	db.dungeonRuns = { { char = "Bob", at = 5, dur = 20 }, { char = "Ana", at = 5 } }
	api.lootHistoryNames()
	local h, r = db.lootHistory, db.dungeonRuns
	check("full name: old loot entries", h[1].char == "Bob Stone-" and h[2].char == "Bob Stone-" and h[3].char == "Bob-Hill")
	check("full name: old runs, not another character's", r[1].char == "Bob Stone" and r[2].char == "Ana")
	check("full name: a run still finds its drops", #api.lootHistoryForRun(r[1]) == 2)
	api.playerName, api.playerKey, db.lootHistory, db.dungeonRuns = nil, nil, keep, nil
end

print(pass and "PASS" or "FAILED")
