-- 3.2.1 (user: "Yes, add the dungeon quest warnings"): DungeonJournal's quest warnings on the dungeon card, read live.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local log = { [2201] = true, [1198] = true, [500] = true, [700] = true }
local titles = { [2201] = "Find the Gems", [1198] = "In Search of Thaelrid", [500] = "Optional One", [700] = "Elsewhere" }
local FDJ = {
	DB = {
		Uldaman = { quests = { { id = 2201, name = "Find the Gems" }, { id = 500, warning = "OPTIONAL, not required" } } },
		["Blackfathom Deeps"] = { quests = { { id = 1198, warning = "Warning: if not completed before accepting Blackfathom Villainy, this quest becomes unavailable." } } },
		Other = { quests = { { id = 700, warning = "Done outside." } } },
	},
	QUEST_PREREQ_DETAILS = { [2201] = { warning = "Complete this quest before killing the last boss." } },
}
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	ForeverDungeonJournal_NS = FDJ,
	C_QuestLog = {
		GetLogIndexForQuestID = function(id) return log[id] and 1 or nil end,
		GetTitleForQuestID = function(id) return titles[id] end,
		GetNumQuestLogEntries = function() return 1 end,
		GetInfo = function() return { questID = 700 } end,
	},
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/DungeonWarnings.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api

check("a warning from the step details", api.dungeonQuestWarning(2201) == "Complete this quest before killing the last boss.")
check("a warning from the dungeon's quest list", api.dungeonQuestWarning(1198):find("Blackfathom Villainy", 1, true) ~= nil)
check("OPTIONAL is a label, not a warning", api.dungeonQuestWarning(500) == nil)
local list = api.dungeonWarnings("Uldaman")
check("Uldaman: one warning, for Find the Gems", #list == 1 and list[1].title == "Find the Gems")
log[2201] = nil
check("not in your log: no warning", #api.dungeonWarnings("Uldaman") == 0)
log[2201] = true
local here = api.dungeonWarnings("Uldaman", function(id) return id == 700 end)
check("a quest whose zone is this dungeon counts too", #here == 2)
local e = api.dungeonWarningEntry("Uldaman")
check("the card's line names the quest", e and e.text:find("Find the Gems", 1, true) ~= nil)
local tip = e.tip()
check("hover: the warning", tip[3][1] == "Complete this quest before killing the last boss.")
check("two: a count", api.dungeonWarningEntry("Uldaman", function(id) return id == 700 end).text:find("2 quest warnings", 1, true) ~= nil)
FDJ.LocalizeQuestField = function(id, field, fallback) return id == 2201 and "Termine cette quête avant le dernier boss." or fallback end
check("in your language", api.dungeonQuestWarning(2201) == "Termine cette quête avant le dernier boss.")
ns.db.dungeonWarnings = false
check("switched off: no line", api.dungeonWarningEntry("Uldaman") == nil)
ns.db.dungeonWarnings = nil
env.ForeverDungeonJournal_NS = nil
check("no DungeonJournal, no copied data: nothing", #api.dungeonWarnings("Uldaman") == 0)
-- 3.2.6 (user: "Update + 1, 2, 3"): our copy of its quests (DungeonQuestData.lua)
ns.lootData = { instances = { Uldaman = { name = "Uldaman" }, BlackfathomDeeps = { name = "Blackfathom Deeps" } } }
ns.dungeonQuestData = { byInst = { Uldaman = { 2201, 500 } }, chains = {},
	q = { [2201] = { n = "Find the Gems", w = "Kill the last boss last." }, [500] = { w = "OPTIONAL, not required" } } }
local ws = api.dungeonWarnings("Uldaman")
check("no DungeonJournal: the copied warnings of the quests in your log", #ws == 1 and ws[1].id == 2201
	and ws[1].warning == "Kill the last boss last." and api.dungeonQuestWarning(2201) == "Kill the last boss last.")
-- the real file: every quest has a name, chains point at quests
local real = { api = {}, onLogin = {} }
assert(loadfile(dir .. "/Tracker/DungeonQuestData.lua", "t", env))("ForeverTrackerPlus", { tracker = real })
local d, okQ, nInst, nW = real.dungeonQuestData, true, 0, 0
for _, ids in pairs(d.byInst) do nInst = nInst + 1; for _, id in ipairs(ids) do if not (d.q[id] and d.q[id].n) then okQ = false end end end
for _, e in pairs(d.q) do if e.w then nW = nW + 1 end end
check("DungeonQuestData.lua: over 30 dungeons, each quest named, warnings", nInst > 30 and okQ and nW > 10)

print(pass and "ALL OK" or "SOME FAILED")
