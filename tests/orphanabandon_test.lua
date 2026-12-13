-- 3.5.84: orphaned quests come from RestedXP's list; abandoning re-checks each quest and goes one at a time
local A = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local timers = {}
_G.InCombatLockdown = function() return combat end
local clock = 0
_G.GetTime = function() return clock end
_G.C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local function run() while #timers > 0 do table.remove(timers, 1)() end end
local log = { 11, 12, 13 }
local selected, abandoned = nil, {}
_G.C_QuestLog = { GetLogIndexForQuestID = function(id) for i, q in ipairs(log) do if q == id then return i end end end,
	GetNumQuestLogEntries = function() return #log + 1 end,
	GetInfo = function(i) if i == 1 then return { isHeader = true, title = "Westfall" } end return { questID = log[i - 1] } end }
_G.SelectQuestLogEntry = function(i) selected = log[i] end
_G.SetAbandonQuest = function() end
_G.AbandonQuest = function() abandoned[#abandoned + 1] = selected; for i, q in ipairs(log) do if q == selected then table.remove(log, i) end end end
local hiddenSeen
local RXP = { isHidden = true, currentGuide = { key = "g" } }
RXP.GetOrphanedQuests = function()
	hiddenSeen = RXP.isHidden
	local out = {}
	for _, q in ipairs(log) do if q ~= 13 then table.insert(out, 1, { questID = q, questLogTitleText = "Q" .. q, level = 10 }) end end
	return out
end
local said = {}
local ns = { isSecret = function() return false end, rxp = RXP, db = {}, say = function(t) said[#said + 1] = t end, refresh = function() end }
assert(loadfile(A .. "/Objectives/Settings.lua"))("x", { objectives = ns })
local g = ns.settings
local list = g.orphans()
check("RestedXP's list, read with its window treated as shown", hiddenSeen == false and RXP.isHidden == true)
check("each with its quest log zone", list[1].zone == "Westfall" and list[2].zone == "Westfall")
check("in quest-log order", #list == 2 and list[1].questID == 11 and list[2].questID == 12 and list[1].title == "Q11")
local finished
g.abandonOrphans({ 12, 13 }, function(c) finished = c end)
run()
check("only orphans abandoned (13 is part of the guide)", #abandoned == 1 and abandoned[1] == 12 and finished == 1)
abandoned = {}
g.abandonOrphans({ 11 }, function(c) finished = c end)
run()
check("single quest by hover", #abandoned == 1 and abandoned[1] == 11 and said[#said]:find("Q11", 1, true) ~= nil)
RXP.GetOrphanedQuests = nil
check("no RestedXP function: not offered", not g.orphansAvailable() and #g.orphans() == 0)

-- 3.3.2: RestedXP 4.11.43: RXP.orphans:Scan, which answers later or, when it was stopped, never
log, abandoned = { 21, 22, 23 }, {}
local answer, scans = { 21, 22 }, 0
local o = {}
o.GetQuests = function() end
function o:Scan(work, done)
	assert(work == o.GetQuests)
	scans = scans + 1
	local scan = {}
	self.scan = scan
	C_Timer.After(0, function()
		if self.scan ~= scan then return end
		self.scan = nil
		if combat then return end
		local out
		if answer then
			out = {}
			for _, q in ipairs(answer) do for _, l in ipairs(log) do if l == q then out[#out + 1] = { questID = q, questLogTitleText = "Q" .. q, level = 10 } end end end
		end
		done(self, out, nil, {})
	end)
end
RXP.orphans, RXP.isHidden = o, false
check("new RestedXP: offered", g.orphansAvailable())
local l, why = g.orphans()
check("first: no answer yet, and it says so", #l == 0 and why == "scanning" and scans == 1)
g.orphans()
check("one scan at a time", scans == 1)
run()
l, why = g.orphans()
check("then the list, with zones", #l == 2 and l[1].questID == 21 and l[1].zone == "Westfall" and why == nil)
g.orphans()
check("nothing changed: not scanned again", scans == 1)
table.remove(log, 1)
check("a quest gone from the log is not shown, and a new scan starts", #g.orphans() == 1 and scans == 2)
run()
answer = { 23 } -- the guide moved on: 22 is needed now
finished = nil
g.abandonOrphans({ 22 }, function(c) finished = c end)
run()
check("checked again before abandoning: a quest needed now is kept", finished == 0 and #abandoned == 0)
g.abandonOrphans({ 23 }, function(c) finished = c end)
run()
check("an orphan is abandoned", finished == 1 and abandoned[1] == 23)
combat = true
g.abandonOrphans({ 22 }, function(c) finished = c end)
run()
check("in combat: nothing abandoned, and it says so", finished == 0 and #abandoned == 1 and said[#said]:find("no quest abandoned", 1, true))
combat = false
answer = nil
clock = 100
g.orphans(); run()
l, why = g.orphans()
check("RestedXP cannot tell: said, not shown as none", #l == 0 and why == "unknown")
clock, scans = 200, 0
g.orphans(); o.scan = nil; run(); g.orphans()
check("a stopped scan: waits a little before the next", scans == 1)
clock = 204
g.orphans()
check("then tries again", scans == 2)
print(pass and "ALL OK" or "SOME FAILED")
