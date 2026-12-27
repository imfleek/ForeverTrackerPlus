-- 3.2.2 (user picked idea 3): Tracker/Diagnostics.lua, the error journal, debug capture and speed table (from ForeverCore)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local handlers, slash = nil, {}
local cvars = { taintLog = "0", advancedCombatLogging = "0" }
local chatLog, combatLog = false, false
local errHandler = function() end
local passedOn = 0
local function mkFrame()
	return setmetatable({}, { __index = function(_, k)
		if k == "SetScript" then return function(_, _, fn) handlers = fn end end
		return function() end
	end })
end
local ns = { api = {}, onLogin = {}, db = {} }
ns.api.addSlash = function(name, _, fn) slash[name] = fn end
local env = setmetatable({
	CreateFrame = mkFrame, time = function() return 1000 end,
	GetCVar = function(k) return cvars[k] end, SetCVar = function(k, v) cvars[k] = v end,
	LoggingChat = function(v) if v ~= nil then chatLog = v end return chatLog end,
	LoggingCombat = function(v) if v ~= nil then combatLog = v end return combatLog end,
	geterrorhandler = function() return errHandler end,
	seterrorhandler = function(fn) errHandler = fn end,
	debugstack = function() return "Interface/AddOns/ForeverTrackerPlus/Tracker/Rares.lua:10: in function\nline2" end,
	C_AddOnProfiler = { IsEnabled = function() return true end, GetAddOnMetric = function(_, id) return id * 0.5 end,
		GetOverallMetric = function(id) return id end },
	Enum = { AddOnProfilerMetric = { SessionAverageTime = 1, RecentAverageTime = 2, PeakTime = 3, CountTimeOver5Ms = 4, CountTimeOver50Ms = 5 } },
	UpdateAddOnMemoryUsage = function() end, GetAddOnMemoryUsage = function() return 2048 end,
}, { __index = _G })
env._G = env
local prev = function() passedOn = passedOn + 1 end
errHandler = prev
assert(loadfile(dir .. "/Tracker/Diagnostics.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api

-- the journal
errHandler("Interface/AddOns/ForeverTrackerPlus/Tracker/Rares.lua:10: attempt to index nil")
check("no BugGrabber: our error is kept, and still passed on", #api.errorJournal() == 1 and passedOn == 1)
env.debugstack = function() return "Interface/AddOns/ForeverTrackerPlus/Tracker/Diagnostics.lua:120: in function\nInterface/AddOns/OtherAddon/x.lua:5" end
errHandler("Interface/AddOns/OtherAddon/x.lua:5: boom")
check("another addon's error (our handler in its stack): passed on, not kept", passedOn == 2 and #api.errorJournal() == 1)
env.debugstack = function() return "nothing of ours" end
errHandler("Interface/AddOns/OtherAddon/x.lua:5: boom")
check("(with our stack gone) still only ours", #api.errorJournal() == 1)
errHandler("Interface/AddOns/ForeverTrackerPlus/Tracker/Rares.lua:11: attempt to index nil")
local j = api.errorJournal()
check("the same error again (other line number): one entry, counted", #j == 1 and j[1].n == 2)
handlers(nil, "ADDON_ACTION_BLOCKED", "ForeverTrackerPlus", "SetPoint")
handlers(nil, "ADDON_ACTION_FORBIDDEN", "OtherAddon", "CastSpell")
j = api.errorJournal()
check("a blocked action of ours: kept, newest first", #j == 2 and j[1].kind == "blocked" and j[1].message == "Blocked: SetPoint")
for i = 1, 40 do api.journalRecord("error", "error " .. string.rep("x", i)) end
check("at most 30 kept", #ns.db.errorJournal == 30)
-- after a reload: kept, marked as an earlier session
local saved = ns.db
local ns2 = { api = { addSlash = function() end }, onLogin = {}, db = saved }
assert(loadfile(dir .. "/Tracker/Diagnostics.lua", "t", env))("ForeverTrackerPlus", { tracker = ns2 })
for _, fn in ipairs(ns2.onLogin) do fn() end
j = ns2.api.errorJournal()
check("after a reload: still there, from an earlier session", #j == 30 and j[1].thisSession == false)
ns2.api.journalRecord("error", "new one")
do -- the bug report asks for the last 20 sessions only
	local list = ns2.db.errorJournal
	local now, a, b = ns2.db.errorSession, list[2].session, list[3].session
	list[2].session, list[3].session = now - 20, now - 19
	local gone, kept = list[2].message, list[3].message
	local seen = {}
	for _, e in ipairs(ns2.api.errorJournal(nil, 20)) do seen[e.message] = true end
	check("journal: only the last 20 sessions", not seen[gone] and seen[kept] and #ns2.api.errorJournal() == #list)
	list[2].session, list[3].session = a, b
end
check("this session's first", ns2.api.errorJournal(1)[1].message == "new one" and ns2.api.errorJournal(1)[1].thisSession)

-- the capture
local said
slash.capture("on", function(t) said = t end)
check("capture on: taint and combat logs on", cvars.taintLog == "1" and cvars.advancedCombatLogging == "1" and chatLog and combatLog)
check("the old values saved", ns.db.debugCapture.taintLog == "0" and ns.db.debugCapture.chat == false)
api.startCapture()
check("on twice: the first old values are kept", ns.db.debugCapture.taintLog == "0")
handlers(nil, "PLAYER_ENTERING_WORLD", false, true)
check("a reload: still on", api.captureOn() and cvars.taintLog == "1")
handlers(nil, "PLAYER_ENTERING_WORLD", true, false)
check("the next login: off, old values back", not api.captureOn() and cvars.taintLog == "0" and not chatLog and not combatLog)
slash.capture("on", function() end)
slash.capture("off", function(t) said = t end)
check("capture off: back", cvars.taintLog == "0" and said:find("off", 1, true))

-- the speed table
local lines = api.speedLines()
local all = table.concat(lines, "\n")
check("speed: ours and all addons, and memory", all:find("ForeverTrackerPlus", 1, true) and all:find("All addons", 1, true)
	and all:find("Memory: 2.0 MB", 1, true))
check("in the bug report", io.open(dir .. "/Tracker/BugReport.lua"):read("a"):find("api.errorJournal(8, MAX_SESSIONS)", 1, true) ~= nil)
check("credits ForeverCore", io.open(dir .. "/Tracker/Diagnostics.lua"):read("a"):find("cjber", 1, true) ~= nil)
print(pass and "ALL OK" or "SOME FAILED")
