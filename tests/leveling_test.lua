-- 3.3.4: the leveling helpers: XP in the bank and "was it worth it" (Tracker/Leveling.lua), the live pace
-- (DungeonPlus.lua), and the guide's step keys (Objectives/features/StepKeys.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local function any() return setmetatable({}, { __index = function(t, k)
	if k == "SetScript" then return function(s, n, fn) s["on" .. n] = fn end end
	return function() end end }) end
local xp, max, level, laid = 5000, 20000, 23, 0
local log = { { isHeader = true, title = "Westfall" }, { questID = 1, title = "A" }, { questID = 2, title = "B" }, { questID = 3, title = "C" } }
local done, reward = { [1] = true, [2] = true }, { [1] = 1400, [2] = 2000, [3] = 9000 }
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
api.applyLayout = function() laid = laid + 1 end
api.questXPReward = function(id) return reward[id] end
local env = setmetatable({ CreateFrame = any, UnitXP = function() return xp end, UnitXPMax = function() return max end, UnitLevel = function() return level end,
	C_QuestLog = { GetNumQuestLogEntries = function() return #log end, GetInfo = function(i) return log[i] end, IsComplete = function(id) return done[id] == true end } }, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Leveling.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local b = api.xpBank()
check("bank: the finished quests only, the most first", b.xp == 3400 and b.n == 2 and b.list[1].title == "B")
local e = api.xpBankEntry()
check("strip: 42% of the level", e.title == "2 turn-ins: 3400 XP" and e.hint == "Then 42% of level 23 is done" and not e.ding)
done[2] = nil; api.xpBankFresh()
check("one quest, no level: no strip", api.xpBankEntry() == nil)
xp = 18600; check("one quest that gives the level: the strip", api.xpBankEntry().hint == "That is level 24" and api.xpBankEntry().title == "1 turn-in: 1400 XP")
local n = laid; api.xpBankFresh(); api.xpBankFresh(); check("laid out only when it changes", laid == n + 1)
ns.db.xpBank = false; check("switched off", api.xpBankEntry() == nil); ns.db.xpBank = nil
max = 0; check("no experience bar (level cap): nothing", api.xpBankEntry() == nil); max = 20000

local t, good = api.dungeonWorth({ xp = 30000, questXP = 6000, dur = 3600, questRate = 24000 })
check("worth it: with its quests, better", t == "36k XP an hour with its quests, questing gives you 24k: 50% better" and good == true)
t, good = api.dungeonWorth({ xp = 12000, dur = 3600, questRate = 24000 })
check("not worth it: slower", t == "12k XP an hour, questing gives you 24k: 50% slower" and good == false)
t, good = api.dungeonWorth({ xp = 12000, dur = 3600 })
check("questing not known: only the run", t == "12k XP an hour" and good == nil)
check("no experience, or a short run: nothing", not api.dungeonWorth({ xp = 0, dur = 3600 }) and not api.dungeonWorth({ xp = 900, dur = 100 }))

-- the live pace: the function out of DungeonPlus.lua
do
	local src = io.open(dir .. "/Tracker/DungeonPlus.lua", "rb"):read("a"):gsub("\r\n", "\n")
	local a = src:find("function api.dungeonPace", 1, true)
	local z = src:find("function api.dungeonSavedRefresh", a, true)
	local now, book = 0, {}
	local run = { name = "D", start = 0, kills = {} }
	local a2 = {}
	assert(load("local api, run, splitBook, killedNow, GetTime = ...\n" .. src:sub(a, z - 1)))(a2, run, function() return book end,
		function(b2) for _, k in ipairs(run.kills) do if k[1] == b2 then return true end end return false end, function() return now end)
	now = 50; check("pace: first run: nothing", a2.dungeonPace() == nil)
	book = { A = 100, Opt = 150, B = 200, C = 400 }
	check("pace: before the first boss's best time: nothing", a2.dungeonPace() == nil)
	now = 130; check("pace: past it: 30 s behind, live", a2.dungeonPace() == 30)
	run.kills[1] = { "A", 90, 100 }; book.A = 90; now = 120
	check("pace: 10 s ahead after a faster kill", a2.dungeonPace() == -10)
	run.kills[2] = { "B", 190, 200 }; book.B = 190; now = 300
	check("pace: a boss you passed by does not count", a2.dungeonPace() == -10)
	now = 425; check("pace: past the next one's time: 25 s behind", a2.dungeonPace() == 25)
	run.cleared = true; check("pace: cleared: it stands still", a2.dungeonPace() == -10)
end

-- the step keys
do
	local buttons, said, calls, clock, at = {}, {}, {}, 100, 7
	local RXP = { currentGuide = { steps = {} }, GetGuideProgress = function() return at end }
	local o = { rxp = RXP, isSecret = function() return false end, say = function(x) said[#said + 1] = x end,
		stepForward = function(p) calls[#calls + 1] = "next" .. tostring(p) end, stepBack = function(p) calls[#calls + 1] = "back" .. tostring(p) end,
		markStepDone = function(i) calls[#calls + 1] = "done" .. i end }
	local e2 = setmetatable({ CreateFrame = function(_, name) local f = any(); buttons[name] = f; return f end, UIParent = {}, GetTime = function() return clock end }, { __index = _G })
	e2._G = e2
	assert(loadfile(dir .. "/Objectives/features/StepKeys.lua", "t", e2))("ForeverTrackerPlus", { objectives = o })
	local function press(k) buttons["ForeverTrackerPlusStep" .. k].onOnClick() end
	press("Next"); press("Back"); press("Done"); press("Done")
	check("keys: next, back (never another guide with Shift), done once for a double press", table.concat(calls, ",") == "nexttrue,backtrue,done7")
	at = 8; press("Done"); check("keys: the next step's done works at once", calls[4] == "done8")
	RXP.currentGuide = nil; press("Next"); check("keys: no guide: a line in chat", #calls == 4 and #said == 1)
	local xml = io.open(dir .. "/Bindings.xml"):read("a")
	local all = true
	for name in pairs(buttons) do all = all and xml:find("CLICK " .. name .. ":LeftButton", 1, true) and rawget(e2, "BINDING_NAME_CLICK " .. name .. ":LeftButton") end
	check("keys: all in Bindings.xml, with a name", all)
end
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
