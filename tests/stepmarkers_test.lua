-- 3.3.2 small markers for the RestedXP steps that are not the tracked one (Tracker/StepMarkers.lua): the camera from
-- one spot, the places of a step, the nameplate, and when they hide.
local dir = arg[1]
local pass = true
local function check(l, c, got) print((c and "ok   " or "FAIL ") .. l .. (c and "" or "  got: " .. tostring(got))); pass = pass and c end
local noop = function() end
local function frame(t)
	t = t or {}
	t.shown = t.shown ~= false
	return setmetatable(t, { __index = {
		Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
		SetShown = function(s, v) s.shown = v end, SetText = function(s, v) s.text = v end, SetScale = function(s, v) s.scale = v end,
		SetPoint = function(s, ...) s.point = { ... } end, ClearAllPoints = noop, SetScript = function(s, k, fn) s[k] = fn end,
		GetCenter = function(s) return s.cx, s.cy end, GetEffectiveScale = function(s) return s.scale or 1 end,
		GetWidth = function(s) return s.w end, GetHeight = function(s) return s.h end } })
end

local W, H = 1365, 768
local F = H / 2 / math.tan(math.rad(54) / 2)
local px, py = 100, 50
local nav = frame({ cx = 0, cy = 0 })
local way = { uiMapID = 1, position = { x = 0, y = 0 } }
local plates, clamped, clock, ticker, inside, yardsOff = {}, false, nil, nil, false, 0
local points, asked = { { 7, 20, 30 } }, nil
local env = setmetatable({
	UIParent = frame(), WorldFrame = frame({ cx = W / 2, cy = H / 2, w = W, h = H }),
	CreateFrame = function() clock = frame() return clock end,
	UnitPosition = function() return px, py, 0, 0 end, UnitName = function(u) return plates[u] and plates[u].name end,
	UnitIsDead = function(u) return plates[u] and plates[u].dead end, GetTime = function() return 0 end,
	GetCameraZoom = function() return 15 end, GetCVar = function() return "90" end, InCombatLockdown = function() return false end,
	IsInInstance = function() return inside, "party" end, geterrorhandler = function() return function(e) error(e, 0) end end,
	C_Timer = { NewTicker = function(_, fn) ticker = fn end },
	C_Map = { GetUserWaypoint = function() return way end, GetBestMapForUnit = function() return 1 end },
	C_QuestLog = {}, C_SuperTrack = { IsSuperTrackingUserWaypoint = function() return true end },
	C_Navigation = { GetFrame = function() return nav end, WasClampedToScreen = function() return clamped end,
		GetDistance = function() return math.sqrt((way.position.x * 1000 - px) ^ 2 + (way.position.y * 1000 - py) ^ 2) + yardsOff end },
	C_NamePlate = { GetNamePlates = function() local l = {}; for _, p in pairs(plates) do l[#l + 1] = p.np end return l end,
		GetNamePlateForUnit = function(u) return plates[u] and plates[u].np end },
}, { __index = _G })
env._G = env
local main = { active = true, index = 25, elements = { { tag = "complete" } } }
local weed = { active = true, index = 23, elements = { { tag = "complete", questId = 5481, obj = 1 }, { textOnly = true, mobs = { "Weed Guard" } } } }
local steps = { weed, main }
local api = {
	mapToWorld = function(m, x, y) if m == 1 then return 0, x * 1000, y * 1000 end return 0, y * 1000, x * 1000 end, -- (7: a zone map)
	questieUiMap = function(a) return a end, questieActionPoints = function(q, want) asked = { q, want } return points end,
	worldMarkerScale = function() return 1 end,
	newStepMarker = function() local f = frame({ shown = false }); f.title, f.dist = frame(), frame() return f end,
}
local ns = { api = api, db = {}, onLogin = {} }
local root = { tracker = ns, objectives = { rxp = { RXPFrame = { activeSteps = steps } },
	waypointStep = function() return main end, summarizeStep = function() return "Loot the Gloom Weed" end } }
assert(loadfile(dir .. "/Tracker/StepMarkers.lua", "t", env))("ForeverTrackerPlus", root)

-- the camera there and back
local worst = 0
for _, turn in ipairs({ -2.5, 0, 1.2, 3 }) do for _, tilt in ipairs({ -0.9, -0.3, 0, 0.2 }) do for _, zoom in ipairs({ 0, 15, 39 }) do
	for _, side in ipairs({ -0.5, 0, 0.5 }) do for _, far in ipairs({ 60, 102, 600 }) do
		local dx, dy = far * math.cos(turn + side), far * math.sin(turn + side)
		local u, v = api.stepMarkerProject(dx, dy, turn, tilt, zoom)
		if u and math.abs(u) < 0.9 and math.abs(v) < 0.5 then
			local t2, p2 = api.stepMarkerSolve(dx, dy, u, v, zoom)
			local miss = t2 and math.abs(math.sin((t2 - turn) / 2)) + math.abs(p2 - tilt) or 9
			worst = math.max(worst, miss)
		end
	end end
end end end
check("the camera is found again from one spot", worst < 0.005, worst)
local u = api.stepMarkerProject(100, -20, 0, -0.2, 15) -- facing north, a spot to the east
check("east of you while you look north: on the right", u > 0)
check("behind the camera: no place", api.stepMarkerProject(-100, 0, 0, -0.2, 15) == nil)
check("the main spot at your feet: no camera", api.stepMarkerSolve(3, 0, 0, 0, 15) == nil)

for _, fn in ipairs(ns.onLogin) do fn() end
local slots, count
local function tick() ticker(); if clock.shown then clock.OnUpdate(clock, 1) end slots, count = api.stepMarkers() end
-- you look north, a little down; the main spot is 200 yards north
way.position = { x = 0.3, y = 0.05 }
local function look(turn, tilt)
	local a, b = api.stepMarkerProject(way.position.x * 1000 - px, way.position.y * 1000 - py, turn, tilt, 15)
	nav.cx, nav.cy = W / 2 + a * F, H / 2 + b * F
end
look(0, -0.2)
tick()
local f = slots[1].frame
local eu, ev = api.stepMarkerProject(300 - px, 200 - py, 0, -0.2, 15)
check("step 23: one small marker, named and with its yards", count == 1 and f.shown and f.title.text == "Loot the Gloom Weed" and f.dist.text == "250 yd", f.dist.text)
check("it asks only for the step's objective", asked[1] == 5481 and asked[2][1] == true and asked[2][2] == nil)
check("it stands where the spot is", math.abs(f.point[4] * f.scale - (W / 2 + eu * F)) < 1 and math.abs(f.point[5] * f.scale - (H / 2 + ev * F)) < 1, f.point[4] * f.scale)
yardsOff = 100; tick()
check("the game's yards say another place: hidden", not f.shown)
yardsOff = 0; clamped = true; tick()
check("the main marker off the screen: hidden", not f.shown)
local np = frame({ namePlateUnitToken = "nameplate1" })
plates.nameplate1 = { np = np, name = "Weed Guard" }; tick()
check("a nameplate of the step's unit: on it, also then", f.shown and f.point[2] == np)
plates.nameplate1.dead = true; tick()
check("that unit is dead: gone", not f.shown)
plates.nameplate1 = nil; clamped = false; tick()
check("back on its spot", f.shown and f.point[1] == "CENTER")
ns.db.stepMarkers = false; tick()
check("switched off: hidden", not f.shown and not clock.shown)
ns.db.stepMarkers = nil; inside = true; tick()
check("in a dungeon: hidden", not f.shown)
inside = false; weed.elements[1].completed = true; tick()
check("the step is done: hidden", not f.shown and count == 0)
weed.elements[1].completed = nil; points = { { 7, 90, 90 } }; weed.elements[3] = { zone = 1, x = 15, y = 5, textOnly = true }
weed.elements[4] = { textOnly = true, skip = true }; tick()
check("the guide's own place comes first", f.shown and f.dist.text == "50 yd", f.dist.text)
weed.elements[3] = nil; weed.elements[4] = nil; weed.elements[2].skip = true; tick()
check("more than 400 yards away: hidden", not f.shown)
-- its step becomes the main one: the main marker asks where the small one was
weed.elements[2].skip = nil; points = { { 7, 20, 30 } }; weed.elements[1].completed = true; tick(); weed.elements[1].completed = nil; tick()
check("shown again", f.shown)
f.cx, f.cy = 700, 400; tick()
check("the main step never had a small one: nothing", api.stepMarkerTaken() == nil)
root.objectives.waypointStep = function() return weed end
local gx, gy, gs = api.stepMarkerTaken()
check("the small marker's place and size", gx == 700 * f.scale and gy == 400 * f.scale and gs == f.scale, gx)
check("the small one is gone (the other step has no place)", not f.shown)
check("only once", api.stepMarkerTaken() == nil)
print(pass and "ALL OK" or "SOME FAILED")
