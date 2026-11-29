-- 3.2.2 (user's 4th StutterAlert report: it names the addon, not the part): Bootstrap.lua root.timedFn / timedCall
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local t = 0
_G.debugprofilestop = function() return t end
_G.GetZoneText = function() return "Badlands" end
local root = {}
assert(loadfile(dir .. "/Bootstrap.lua"))("ForeverTrackerPlus", root)
local seen
local h = root.timedFn("Tracker/Test", function(self, event, a) seen = { self, event, a }; t = t + 40 end)
h("frame", "AREA_POIS_UPDATED", 7)
check("the handler still gets its arguments", seen[1] == "frame" and seen[2] == "AREA_POIS_UPDATED" and seen[3] == 7)
local w = root.slowWorst["Tracker/Test AREA_POIS_UPDATED"]
check("a slow call is written down, with its event", w and w.n == 1 and w.max == 40)
check("the log has its zone and time", root.slowLog[1].zone == "Badlands" and root.slowLog[1].ms == 40)
local quick = root.timedFn("Tracker/Quick", function() t = t + 2 end)
quick(nil, "X")
check("a quick call is not written down", root.slowWorst["Tracker/Quick X"] == nil)
root.timedCall("Tracker/Layout", function(x) t = t + x end, 20)
check("timedCall: a slow timer is written down", root.slowWorst["Tracker/Layout"].max == 20)
check("not a function: left as it is", root.timedFn("x", nil) == nil)
for i = 1, 40 do root.noteSlowForTests("n", nil, 16) end
check("the log keeps the last 30", #root.slowLog == 30)
_G.debugprofilestop = nil
print(pass and "ALL OK" or "SOME FAILED")
