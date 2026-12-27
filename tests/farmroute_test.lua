-- 3.2.10: the farm route (FarmRoute.lua) and the unit pictures (NpcFaces.lua): the loop is the shortest one (checked
-- against every possible loop), stops, the background steps, the lines, the walks on foot, the display IDs.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local unpack = unpack or table.unpack

local clock, combat = 100, false
local frames = {}
local function obj()
	local o = { shown = true }
	return setmetatable(o, { __index = function(_, k)
		if k == "Show" then return function(s) s.shown = true end end
		if k == "Hide" then return function(s) s.shown = false end end
		if k == "SetScript" then return function(s, w, f) s["on" .. w] = f end end
		if k == "SetStartPoint" then return function(s, _, _, x, y) s.from = { x, y } end end
		if k == "SetEndPoint" then return function(s, _, _, x, y) s.to = { x, y } end end
		if k == "SetThickness" then return function(s, t) s.thick = t end end
		if k:match("^ftp") or k:match("^on") then return nil end
		return function() end
	end })
end
local model -- the hidden PlayerModel
local shows = { [832] = 5555 } -- npc -> display
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function(kind)
		local f = obj()
		frames[#frames + 1] = f
		if kind == "PlayerModel" then
			model = f
			rawset(f, "GetDisplayInfo", function(s) return s.display or 0 end)
			rawset(f, "ClearModel", function(s) s.display = 0 end)
			rawset(f, "SetCreature", function(s, id) s.want = id end)
		end
		return f
	end,
	UIParent = obj(), GetTime = function() return clock end, InCombatLockdown = function() return combat end,
	SetPortraitTextureFromCreatureDisplayID = function() end, unpack = unpack,
	geterrorhandler = function() return function(e) print("FAIL error " .. tostring(e)); pass = false end end,
}, { __index = _G })
env._G = env
for _, f in ipairs({ "NpcFaces", "FarmRoute" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
end
local api = ns.api

-- the loop against every possible loop
local function matrix(pts)
	local n, D = #pts, {}
	for a = 1, n do for b = 1, n do D[(a - 1) * n + b] = math.sqrt((pts[a][1] - pts[b][1]) ^ 2 + (pts[a][2] - pts[b][2]) ^ 2) end end
	return n, D
end
local function whole(tour, n)
	local seen = {}
	for _, a in ipairs(tour) do if seen[a] then return false end seen[a] = true end
	return #tour == n
end
local function brute(n, D)
	local best, used = math.huge, { [1] = true }
	local function go(a, count, len)
		if len >= best then return end
		if count == n then best = math.min(best, len + D[(a - 1) * n + 1]) return end
		for b = 2, n do if not used[b] then used[b] = true; go(b, count + 1, len + D[(a - 1) * n + b]); used[b] = nil end end
	end
	go(1, 1, 0)
	return best
end
math.randomseed(5)
local bad, broken, wrongLen = 0, 0, 0
for t = 1, 40 do
	local pts = {}
	for i = 1, 4 + t % 6 do pts[i] = { math.random() * 1000, math.random() * 1000 } end
	local n, D = matrix(pts)
	local tour, len = api.farmRouteLoop(n, D)
	if not whole(tour, n) then broken = broken + 1 end
	local real = 0
	for i = 1, n do real = real + D[(tour[i] - 1) * n + tour[i % n + 1]] end
	if math.abs(real - len) > 1e-6 then wrongLen = wrongLen + 1 end
	if len > brute(n, D) + 1e-6 then bad = bad + 1 end
end
check("40 small farms: every stop once", broken == 0)
check("the length is the loop's own", wrongLen == 0)
check("each loop is the shortest of all possible loops (" .. bad .. " not)", bad == 0)
-- a known big one: stops on a circle, mixed up
do
	local pts, order = {}, {}
	for i = 1, 80 do order[i] = i end
	for i = 80, 2, -1 do local j = math.random(i); order[i], order[j] = order[j], order[i] end
	for i = 1, 80 do local a = order[i] / 80 * 2 * math.pi; pts[i] = { 1000 * math.cos(a), 1000 * math.sin(a) } end
	local n, D = matrix(pts)
	local t0 = os.clock()
	local tour, len = api.farmRouteLoop(n, D)
	check("80 stops on a circle: round the circle", whole(tour, n) and math.abs(len - 80 * 2000 * math.sin(math.pi / 80)) < 1e-6)
	local far = {}
	for i = 1, 200 do far[i] = { math.random() * 4000, math.random() * 3000 } end
	n, D = matrix(far)
	tour, len = api.farmRouteLoop(n, D)
	check(("200 stops: whole, about as short as it can be (%.2f), %.1f s"):format(len / (0.7124 * math.sqrt(200 * 12e6)), os.clock() - t0),
		whole(tour, n) and len < 0.7124 * math.sqrt(200 * 12e6) * 1.12)
end
check("1, 2 and 3 stops", #api.farmRouteLoop(1, { 0 }) == 1 and select(2, api.farmRouteLoop(2, { 0, 5, 5, 0 })) == 10
	and #api.farmRouteLoop(3, { 0, 1, 1, 1, 0, 1, 1, 1, 0 }) == 3)

-- the stops
api.minimapWorld = function(_, x, y) return 0, x * 1000, y * 1000 end
api.journalProject = function(src, x, y, id) if src == id then return x, y end end
local e = { key = "units", id = 832 }
local function P(x, y, style, map) return { map or 1436, x, y, style or "unit", "Dust Devil", "Unit", e, nil, npc = 832 } end
local points = { P(0.1, 0.1), P(0.9, 0.9), P(0.9, 0.1), P(0.1, 0.9), P(0.105, 0.1), P(0.5, 0.5, "vendor"), P(0.5, 0.5, "unit", 1437) }
local st, yards = api.farmRouteStops(1436, points)
check("stops: near spots joined, no vendor, only this map", #st == 4 and yards and math.abs(st[1].x - 0.1025) < 1e-9)

-- off: nothing is made
local layer = obj()
rawset(layer, "CreateLine", function() return obj() end)
local base = getmetatable(layer).__index
getmetatable(layer).__index = function(t, k) if k == "IsVisible" then return function() return true end end return base(t, k) end
local draws = 0
api.dbDrawPins = function() draws = draws + 1; api.farmRouteDraw(layer, points, 1436, 1000, 700) end
api.dbDrawPins()
check("off: no route, no lines", select(2, api.farmRouteLines()) == 0 and not api.farmRouteBusy())
check("off: the tooltip offers it", select(2, api.farmRouteTip(points[1])) == "Alt-click: show the farm route" and api.farmRouteTip(points[6]) == nil)
local function run() local k = 0; while api.farmRouteBusy() and k < 5000 do api.farmRouteStep(); clock = clock + 0.1; k = k + 1 end return k end
api.setFarmRoute(true)
check("on: it works in the background", ns.db.farmRoute == true and api.farmRouteBusy())
combat = true
run()
check("in combat: the route is made and drawn", select(2, api.farmRouteLines()) == 4 and not api.farmRouteBusy())
combat = false
local lines, shown = api.farmRouteLines()
check("4 stops: 4 lines, a closed loop", shown == 4 and lines[1].front.shown and lines[1].back.thick == lines[1].front.thick * 2
	and lines[4].front.to[1] == lines[1].front.from[1] and lines[4].front.to[2] == lines[1].front.from[2])
check("the tooltip says how long", api.farmRouteTip(points[1]) == "Farm route: 4 stops, 3198 yards in straight lines"
	or print(api.farmRouteTip(points[1])))
-- the animation: the line runs round the loop, once, after the route is turned on
do
	local play
	api.animRouteDraw = function(fn) play = fn; fn(0) end
	api.dbDrawPins()
	check("animation: not for a route that was on already", play == nil)
	api.setFarmRoute(false); api.setFarmRoute(true); run()
	check("animation: starts with no line", play ~= nil and not lines[1].front.shown and not lines[4].front.shown)
	play(0.5)
	local a = lines[1].front
	check("animation: half way, the first line whole, the last not there", a.shown and a.to[1] == lines[1].x2 and not lines[4].front.shown)
	api.dbDrawPins()
	check("animation: a redraw keeps the part", lines[1].front.shown and not lines[4].front.shown)
	play(1)
	check("animation: ends with the whole loop", lines[4].front.shown and lines[4].front.to[2] == lines[4].y2)
	layer.IsVisible = function() return false end
	play = nil
	api.setFarmRoute(false); api.setFarmRoute(true); run()
	check("animation: waits until the map is open", play == nil and lines[4].front.shown)
	layer.IsVisible = nil
	api.dbDrawPins()
	check("animation: plays when you open it", play ~= nil)
	play(1)
	api.animRouteDraw = nil
end
local d0 = draws
api.dbDrawPins()
check("the same pins: not made again", not api.farmRouteBusy() and draws == d0 + 1)

-- the minimap gets the same loop, and only when it changed
do
	local got, n = nil, 0
	api.minimapLinesSet = function(l) got = l; n = n + 1 end
	api.dbDrawPins(); api.dbDrawPins()
	check("minimap: the loop in world yards, sent once", n == 1 and #got == 4 and got[1].c == 0 and got[4].x2 == got[1].x1)
	api.setFarmRoute(false)
	check("minimap: off, no lines", n == 2 and #got == 0)
	env.C_Map = { GetBestMapForUnit = function() return 1437 end }
	points[#points + 1] = P(0.1, 0.5, "unit", 1437); points[#points + 1] = P(0.5, 0.1, "unit", 1437)
	api.setFarmRoute(true); run()
	check("minimap: the zone you are in too", #got == 7)
	points[#points], points[#points - 1], env.C_Map = nil, nil, nil
	api.setFarmRoute(false); api.setFarmRoute(true); run()
	api.minimapLinesSet = nil
end

-- Ctrl-click: one spot out of the route
do
	points[8] = P(0.5, 0.95)
	api.setFarmRoute(false)
	check("ctrl-click: nothing while the route is off", api.farmRouteToggleNode(points[8]) == false)
	api.setFarmRoute(true); run()
	check("ctrl-click: 5 stops before", select(2, api.farmRouteLines()) == 5)
	check("ctrl-click: the tooltip offers it", select(3, api.farmRouteTip(points[8])) == "Ctrl-click: take this spot out of the route")
	check("ctrl-click: not for a vendor", api.farmRouteToggleNode(points[6]) == false)
	api.farmRouteToggleNode(points[8])
	check("ctrl-click: the old line stays until the new one is made", select(2, api.farmRouteLines()) == 5 and api.farmRouteBusy())
	run()
	check("ctrl-click: that spot is out, the others stay", select(2, api.farmRouteLines()) == 4 and api.farmRouteSkips(points[8])
		and not api.farmRouteSkips(points[1]))
	check("ctrl-click: the tooltip says so", api.farmRouteTip(points[8]) == "This spot is not in the farm route")
	api.farmRouteToggleNode(points[8]); run()
	check("ctrl-click again: back in", select(2, api.farmRouteLines()) == 5 and next(ns.db.farmSkip) == nil)
	points[8] = nil
	api.setFarmRoute(false); api.setFarmRoute(true); run()
end

-- the walks (PathFind.lua api.pathFind): a wall on the left (x under 400, at y 500): the loop goes round it and the lines follow the walk
local asked, answer, drops = 0, nil, nil
local function length(p)
	local n = 0
	for i = 2, #p do n = n + math.sqrt((p[i][1] - p[i - 1][1]) ^ 2 + (p[i][2] - p[i - 1][2]) ^ 2) end
	return n
end
api.pathReady = function(c) return c == 0 end
api.pathFind = function(c, x1, y1, x2, y2, cb)
	asked = asked + 1
	if asked == 1 then return false, "queue full" end
	return answer(x1, y1, x2, y2, function(points) if points then cb({ points = points, yards = length(points), drops = drops }) else cb(nil, "no way on foot") end end)
end
local function wall(x1, y1, x2, y2, cb)
	if x1 < 400 and x2 < 400 and (y1 < 500) ~= (y2 < 500) then
		cb({ { x1, y1 }, { 3000, 500 }, { x2, y2 } })
	else
		cb({ { x1, y1 }, { x2, y2 } })
	end
	return true
end
answer = wall
api.setFarmRoute(false)
check("off again: the lines go", select(2, api.farmRouteLines()) == 0 and lines[1].front.shown == false)
combat = true
api.setFarmRoute(true)
for _ = 1, 2000 do api.farmRouteStep(); clock = clock + 0.1 end
check("walks: they come in combat too", asked > 1 and not api.farmRouteBusy())
combat = false
run()
lines, shown = api.farmRouteLines()
check("walks: a full queue is asked again", asked > 1)
check("walks: each pair of stops is asked one time", asked <= 1 + 6)
check("walks: open ground is a straight line", shown == 4 or print(shown))
local leftwall = false
for i = 1, shown do if lines[i].front.from[1] < 500 and lines[i].front.to[1] < 500 then leftwall = true end end
check("walks: not through the wall", leftwall == false)
check("walks: the tooltip", (api.farmRouteTip(points[1]) or ""):find("on foot", 1, true) ~= nil)
do -- a hill in the way of the top line: it keeps its bend, at the right place on the map
	answer = function(x1, y1, x2, y2, cb)
		if y1 < 200 and y2 < 200 then
			cb({ { x1, y1 }, { 500, 180 }, { x2, y2 } })
			return true
		end
		return wall(x1, y1, x2, y2, cb)
	end
	api.setFarmRoute(false); api.setFarmRoute(true); run()
	lines, shown = api.farmRouteLines()
	local bend = false
	for i = 1, shown do local t = lines[i].front.to; if math.abs(t[1] - 500) < 0.01 and math.abs(t[2] + 126) < 0.01 then bend = true end end
	check("walks: a hill in the way: that line keeps its bend", shown == 5 and bend)
end
do
	local function again() local n = asked; api.setFarmRoute(false); api.setFarmRoute(true); run() return asked - n end
	local before = again()
	drops = 1
	local with = again()
	check("walks: a way down a cliff is not used as the way back", with > before, before .. " " .. with)
	drops = 0
end
answer = function(_, _, _, _, cb) cb(nil) return true end
api.setFarmRoute(false); api.setFarmRoute(true); run()
check("no way on foot anywhere: the straight loop stays", select(2, api.farmRouteLines()) == 4)
answer = function() return false, "no map" end
api.setFarmRoute(false); api.setFarmRoute(true); run()
check("no walking data: the straight loop stays", select(2, api.farmRouteLines()) == 4)

-- the pictures
local ready = 0
api.dbPicturesReady = function() ready = ready + 1 end
check("a picture not known yet: nil, asked for", api.npcFace(832) == nil and api.npcFace(832) == nil)
api.npcFacesStep()
check("the model is set to the NPC", model.want == 832)
api.npcFacesStep()
check("not loaded yet: still nil", api.npcFace(832) == nil and ready == 0)
model.display = shows[832]; model.onOnModelLoaded(model)
api.npcFacesStep()
check("loaded: its display, kept, the pins told", api.npcFace(832) == 5555 and ns.db.npcDisplays[832] == 5555 and ready == 1)
api.npcFace(999)
for _ = 1, 8 do api.npcFacesStep(); clock = clock + 3 end
check("no answer: given up for now, the dot stays", api.npcFace(999) == nil and model.shown == false)
ns.db.unitPictures = false
check("switched off: no pictures", api.npcFace(832) == nil)

print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
