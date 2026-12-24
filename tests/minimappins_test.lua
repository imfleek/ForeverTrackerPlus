-- 3.2.2 (user picked idea 9): Tracker/MinimapPins.lua, our pins on the minimap (HereBeDragons way)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local setPoints = 0
local function frame()
	local f = { shown = true, scripts = {}, points = {} }
	return setmetatable(f, { __index = function(_, k)
		local m = {
			Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end,
			IsShown = function(s) return s.shown end,
			SetScript = function(s, n, fn) s.scripts[n] = fn end,
			SetPoint = function(s, ...) setPoints = setPoints + 1; s.points = { ... } end,
			CreateTexture = function() return frame() end, CreateFontString = function() return frame() end, CreateLine = function() return frame() end,
			SetStartPoint = function(s, _, _, x, y) s.from = { x, y } end,
			SetEndPoint = function(s, _, _, x, y) s.to = { x, y } end,
			GetWidth = function() return 140 end, GetHeight = function() return 140 end,
			GetZoom = function() return 0 end, GetFrameLevel = function() return 1 end,
		}
		return m[k] or function() end
	end })
end
local me = { continent = 0, x = 0, y = 0 }
local cvars = { rotateMinimap = "0", minimapZoom = "0" }
local facing = 0
local ns = { api = {}, onLogin = {}, db = {} }
ns.api.playerWorldPos = function() return { continent = me.continent, x = me.x, y = me.y } end
local env = setmetatable({
	CreateFrame = function() return frame() end, Minimap = frame(),
	C_Minimap = { GetViewRadius = function() return 100 end },
	GetCVar = function(k) return cvars[k] end, GetPlayerFacing = function() return facing end,
	C_Map = { GetWorldPosFromMapPos = function(_, v) return 0, { x = v.x * 1000, y = v.y * 1000 } end },
	CreateVector2D = function(x, y) return { x = x, y = y } end,
	GameTooltip = setmetatable({}, { __index = function() return function() end end }),
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/MinimapPins.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api

local c, x, y = api.minimapWorld(1429, 0.1, 0.2)
check("a map place in world yards", c == 0 and x == 100 and y == 200)

local north = { c = 0, x = 50, y = 0, tex = "t", tip = "north" }
local east = { c = 0, x = 0, y = -50, tex = "t", tip = "east" }
local far = { c = 0, x = 500, y = 0, tex = "t", tip = "far" }
local rare = { c = 0, x = 0, y = 900, tex = "star", float = true, tip = "rare" }
api.minimapPinsSet("database", { north, east, far })
local frames = api.minimapPinFrames()
local function at(tip)
	for _, f in ipairs(frames) do if f.shown and f.e and f.e.tip == tip then return f.points[4], f.points[5] end end
end
local nx, ny = at("north")
check("50 yd north: up, half way to the edge", nx == 0 and ny == 35)
local ex, ey = at("east")
check("50 yd east: right", ex == 35 and ey == 0)
check("past the edge: hidden", at("far") == nil)

api.minimapPinsSet("rare", { rare })
local rx, ry = at("rare")
check("the rare far west: on the left edge", rx and rx < -60 and math.abs(ry) < 0.001)

cvars.rotateMinimap = "1"; facing = math.pi / 2 -- you face west
api.minimapPinsPlace(true)
rx, ry = at("rare")
check("rotating minimap, facing west: the rare is up", math.abs(rx) < 0.001 and ry > 60)
cvars.rotateMinimap = "0"; facing = 0
api.minimapPinsPlace(true)

local before = setPoints
api.minimapPinsPlace()
check("(speed) you did not move: nothing placed again", setPoints == before)
me.x = 1
api.minimapPinsPlace()
check("you moved: placed again", setPoints > before)

me.continent = 1
api.minimapPinsPlace()
check("another continent: hidden", at("north") == nil and at("rare") == nil)
me.continent = 0

ns.db.minimapPins = false
api.refreshMinimapPins()
check("switch off: all hidden", at("north") == nil)
ns.db.minimapPins = true
api.refreshMinimapPins()
check("switch on: back", at("north") ~= nil)
api.minimapPinsSet("database", nil); api.minimapPinsSet("rare", {})
check("no pins: all hidden", at("north") == nil and at("rare") == nil)

-- 3.2.10: the farm route's lines
do
	me.x, me.y, me.continent = 0, 0, 0
	local function at(i) local l = api.minimapLines()[i]; return l and l.shown and l.front end
	local function near(a, b) return math.abs(a - b) < 1e-6 end
	api.minimapLinesSet({ { c = 0, x1 = 50, y1 = 0, x2 = 0, y2 = -50 }, { c = 0, x1 = 900, y1 = 0, x2 = 900, y2 = 50 },
		{ c = 0, x1 = 0, y1 = -1000, x2 = 0, y2 = 1000 }, { c = 1, x1 = 0, y1 = 0, x2 = 9, y2 = 9 } })
	local l = at(1)
	check("line: 50 yd north to 50 yd east", l and near(l.from[1], 0) and near(l.from[2], 35) and near(l.to[1], 35) and near(l.to[2], 0))
	l = at(2)
	check("line: a long one is cut at the edge", l and near(l.from[1], 66.5) and near(l.to[1], -66.5) and near(l.to[2], 0))
	check("line: far ones and other continents do not show", not at(3))
	me.x = 2000
	api.minimapPinsPlace()
	check("line: you went away: gone", not at(1) and not at(2))
	me.x = 0
	api.minimapPinsPlace()
	check("line: back again", at(1) and at(2))
	check("line: square minimap, to the corner", select(2, api.minimapLineInside(0, 0, 2, 2, true)) == 0.475)
	ns.db.minimapPins = false; api.refreshMinimapPins()
	check("line: the minimap switch hides them", not at(1))
	ns.db.minimapPins = true; api.refreshMinimapPins()
	api.minimapLinesSet({ { c = 0, x1 = 0, y1 = 0, x2 = 20, y2 = 0, soft = true } }, "steps")
	check("line: the steps' line beside the route's", at(1) and at(2) and at(3))
	api.minimapLinesSet(nil)
	check("line: the route off, the steps' line stays", at(1) and not at(2))
	api.minimapLinesSet({}, "steps")
	check("line: no route, no lines", not at(1) and not at(2))
end

-- 3.2.10: a killed unit's pin shows its time
do
	api.nodeTimeText = function() return "~1:00" end
	api.minimapPinsSet("database", { { c = 0, x = 10, y = 0, tex = "t", tip = "dead", dead = 5, point = {} } })
	local f
	for _, g in ipairs(api.minimapPinFrames()) do if g.shown and g.e and g.e.tip == "dead" then f = g end end
	check("killed: a time under the pin", f and type(f.time) == "table")
	local said
	rawset(f.time, "SetText", function(_, t) said = t end)
	api.minimapPinTimers()
	check("killed: the time runs", said == "~1:00")
	api.minimapPinsSet("database", nil)
end

-- 3.2.2 (user: "Yes, add pulse"): the rare's star pulses, with its own switch
local played, stopped = 0, 0
local function group() return setmetatable({}, { __index = function(_, k)
	if k == "Play" then return function() played = played + 1 end end
	if k == "Stop" then return function() stopped = stopped + 1 end end
	if k == "CreateAnimation" then return function() return setmetatable({}, { __index = function() return function() end end }) end end
	return function() end
end }) end
local animOn = true
api.animOn = function(kind) return kind == "raremm" and animOn end
local pf = { pulsing = false, glow = false, pulseGroup = false, CreateTexture = function()
	return setmetatable({ CreateAnimationGroup = group }, { __index = function() return function() end end })
end }
setmetatable(pf, { __index = function() return function() end end })
api.minimapPinPulse(pf, "raremm")
check("a pulse pin: its glow plays", pf.glow ~= nil and played == 1)
api.minimapPinPulse(pf, "raremm")
check("(speed) set again: nothing new", played == 1)
animOn = false
api.minimapPinPulse(pf, "raremm")
check("its switch off: stopped", stopped == 1 and not pf.pulsing)
check("the rare's pin asks for it", io.open(dir .. "/Tracker/Rares.lua"):read("a"):find('e.pulse = "raremm"', 1, true) ~= nil)
check("its switch on the Animations page", io.open(dir .. "/Tracker/Animations.lua"):read("a"):find('key = "raremm"', 1, true) ~= nil)

local src = io.open(dir .. "/Tracker/MinimapPins.lua"):read("a")
check("credits HereBeDragons", src:find("HereBeDragons", 1, true) ~= nil)
check("its switch", io.open(dir .. "/Tracker/Config.lua"):read("a"):find('"Pins on the minimap"', 1, true) ~= nil)
print(pass and "ALL OK" or "SOME FAILED")
