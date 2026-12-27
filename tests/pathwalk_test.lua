-- 3.3.7: the way on foot for the arrows after quest titles (Tracker/PathWalk.lua).
local dir = arg[1]
local pass = true
local function check(l, c, got) print((c and "ok   " or "FAIL ") .. l .. (c and "" or "  got: " .. tostring(got))); pass = pass and c end
local clock, taxi = 100, false
local asks, reply = {}, nil
local ns = { api = {} }
local env = setmetatable({ GetTime = function() return clock end, UnitOnTaxi = function() return taxi end }, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/PathWalk.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
local function at(x, y) return { continent = 0, x = x, y = y, map = 1 } end
local function near(a, b) return a and math.abs(a - b) < 0.5 end
-- the quest is 200 yards north (x), a wall between: the way goes 100 west (y) first, then north, then back
local function way(me, id) local d = math.sqrt((200 - me.x) ^ 2 + me.y ^ 2) return api.walkWay(id or 7, me, d, (math.atan2 or math.atan)(-me.y, 200 - me.x)) end

api.pathReady = function() return false end
local y, a = way(at(0, 0))
check("no map here: straight", y == 200 and a == 0)
api.pathReady = function() return true end
local hard = false
api.pathRules = function() return hard and "" or "j" end
api.pathFind = function(map, x1, y1, x2, y2, cb) asks[#asks + 1] = { map, x1, y1, x2, y2 }; return reply(cb) end
local open
reply = function(cb) open = cb return true end
y, a = way(at(0, 0))
check("asked, straight until the answer", #asks == 1 and near(asks[1][4], 200) and near(asks[1][5], 0) and y == 200 and a == 0)
way(at(0, 0), 8)
check("one question at a time", #asks == 1)
open({ points = { { 0, 0 }, { 0, 100 }, { 200, 100 }, { 200, 0 } } })
y, a = way(at(0, 0))
check("the yards are the way on foot", near(y, 400), y)
check("the arrow points along the path (west), not through the wall", near(a, math.pi / 2), a)
y, a = way(at(0, 100))
check("at the corner: north", near(y, 300) and math.abs(a) < 0.01, tostring(y) .. " " .. tostring(a))
y, a = way(at(100, 105))
check("a little beside the path: its yards, back to it", near(y, 205) and a < 0 and a > -0.5, tostring(y) .. " " .. tostring(a))
check("no new question while you follow it", #asks == 1)
clock = clock + 5
y = way(at(100, 140))
check("off the path, but asked a moment ago: the old path stays", #asks == 1 and near(y, 240), y)
clock = clock + 15
way(at(100, 140))
check("off the path: asked again from where you stand", #asks == 2 and asks[2][2] == 100 and asks[2][3] == 140)
open({ points = { { 100, 140 }, { 200, 140 }, { 200, 0 } } })
y = way(at(100, 140))
check("the new path", near(y, 240), y)
y, a = way(at(180, 0))
check("close by: straight", near(y, 20) and math.abs(a) < 0.01, y)
taxi = true; y = way(at(100, 140)); taxi = false
check("on a flight: straight", near(y, math.sqrt(100 ^ 2 + 140 ^ 2)), y)
check("no arrow known: as it was", select("#", api.walkWay(7, at(0, 0), 200, nil)) == 2 and api.walkWay(7, at(0, 0), 200, nil) == 200)
check("very far: straight, not asked", api.walkWay(9, at(0, 0), 9000, 1) == 9000 and #asks == 2)
-- no way, off, an error
clock = clock + 100; reply = function(cb) cb(nil, "no way on foot") return true end
y = way(at(0, 0), 20); clock = clock + 15; way(at(0, 0), 20)
check("no way on foot: straight, and not asked again soon", y == 200 and #asks == 3, #asks)
clock = clock + 60; reply = function() return false, "queue full" end
y = way(at(0, 0), 20)
check("a full queue: straight", y == 200 and #asks == 4)
ns.db = { walkArrows = false }
clock = clock + 60; way(at(0, 0), 20)
check("switched off: straight, not asked", way(at(0, 0), 20) == 200 and #asks == 4)
ns.db = {}
clock = clock + 60; reply = function(cb) open = cb return true end
way(at(0, 0), 30); local late = open
clock = clock + 100; way(at(0, 0), 31)
late({ points = { { 0, 0 }, { 200, 0 } } })
check("no answer for long: the next quest is asked, a late answer is left out", #asks == 6 and way(at(0, 0), 30) == 200, #asks)
-- a path made with jumps is not kept for a Hardcore character
clock = clock + 100; reply = function(cb) cb({ points = { { 0, 0 }, { 0, 100 }, { 200, 100 }, { 200, 0 } } }) return true end
way(at(0, 0), 40); y = way(at(0, 0), 40)
hard = true; reply = function(cb) return true end
local n = #asks
clock = clock + 5
check("now Hardcore: the old path goes, a new one is asked for", near(y, 400) and way(at(0, 0), 40) == 200 and #asks == n + 1, y)
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
