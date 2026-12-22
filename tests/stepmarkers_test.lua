-- 3.3.2 small markers for the RestedXP steps that are not the tracked one (Tracker/StepMarkers.lua): the camera from
-- one spot, the places of a step, the nameplate, and when they hide.
local dir = arg[1]
local pass = true
local function check(l, c, got) print((c and "ok   " or "FAIL ") .. l .. (c and "" or "  got: " .. tostring(got))); pass = pass and c end
local noop = function() end
local frame
function frame(t)
	t = t or {}
	t.shown = t.shown ~= false
	return setmetatable(t, { __index = {
		Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end, IsShown = function(s) return s.shown end,
		SetShown = function(s, v) s.shown = v end, SetText = function(s, v) s.text = v end, SetScale = function(s, v) s.scale = v end,
		SetPoint = function(s, ...) s.point = { ... } end, ClearAllPoints = noop, SetFrameStrata = noop, SetFrameLevel = noop, SetTexture = noop, SetVertexColor = noop, SetSize = noop,
		CreateTexture = function() return frame({ shown = false }) end, SetNumber = function(s, n) s.number = n end, SetScript = function(s, k, fn) s[k] = fn end,
		GetCenter = function(s) return s.cx, s.cy end, GetEffectiveScale = function(s) return s.scale or 1 end,
		GetWidth = function(s) return s.w end, GetHeight = function(s) return s.h end } })
end

local W, H = 1365, 768
local F = H / 2 / math.tan(math.rad(54) / 2)
local px, py = 100, 50
local nav = frame({ cx = 0, cy = 0 })
local way = { uiMapID = 1, position = { x = 0, y = 0 } }
local pins, lines, pinSets
local events, facing, button, stepChanged
local kind = "party"
local SECRET = {}
local now, asks, cvars, texts = 0, 0, 0, 0
local plates, clamped, clock, ticker, inside, yardsOff = {}, false, nil, nil, false, 0
local points, asked = { { 7, 20, 30 } }, nil
local env = setmetatable({
	UIParent = frame(), WorldFrame = frame({ cx = W / 2, cy = H / 2, w = W, h = H }),
	CreateFrame = function() local f = frame(); f.RegisterEvent = function() events = f end; if not clock then clock = f end return f end,
	UnitPosition = function() return px, py, 0, 0 end, UnitName = function(u) return plates[u] and plates[u].name end,
	UnitIsTapDenied = function(u) return plates[u] and plates[u].taken end,
	UnitIsDead = function(u) return plates[u] and plates[u].dead end, GetTime = function() return now end,
	GetPlayerFacing = function() return facing end, IsMouselooking = function() return button ~= nil end,
	IsMouseButtonDown = function(b) return b == button end,
	GetCameraZoom = function() return 15 end, GetCVar = function() cvars = cvars + 1 return "90" end, InCombatLockdown = function() return false end,
	IsInInstance = function() return inside, inside and kind or "none" end, geterrorhandler = function() return function(e) error(e, 0) end end,
	C_Timer = { After = function(_, fn) fn() end, NewTicker = function(_, fn) ticker = fn end },
	C_Map = { GetUserWaypoint = function() return way end, GetBestMapForUnit = function() return 1 end },
	issecretvalue = function(v) return v == SECRET end,
	UnitCanAttack = function(_, u) return not plates[u].friend end,
	C_QuestLog = { UnitIsRelatedToActiveQuest = function(u) return plates[u].quest end }, C_SuperTrack = { IsSuperTrackingUserWaypoint = function() return true end },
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
	questieUiMap = function(a) return a end, questieActionPoints = function(q, want) asked = { q, want }; asks = asks + 1 return points end,
	worldMarkerScale = function() return 1 end,
	minimapPinsSet = function(owner, l) assert(owner == "steps"); pins = l; pinSets = (pinSets or 0) + 1 end,
	minimapLinesSet = function(l, owner) assert(owner == "steps"); lines = l end,
	newStepMarker = function() local f = frame({ shown = false }); f.title, f.dist, f.beam = frame(), frame(), frame() return f end,
}
local ns = { api = api, db = {}, onLogin = {} }
local root = { tracker = ns, objectives = { rxp = { RXPFrame = { activeSteps = steps } },
	onStepChange = function(fn) stepChanged = fn end,
	waypointStep = function() return main end, summarizeStep = function() texts = texts + 1 return "Loot the Gloom Weed" end } }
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
local function tick() now = now + 0.5; ticker(); if clock.shown then clock.OnUpdate(clock, 1) end slots, count = api.stepMarkers() end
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
check("step 23: one small marker, named and with its yards", count == 1 and f.shown and f.title.text == "Loot the Gloom Weed" and f.dist.text == "250 yds", f.dist.text)
local function dots() local n = 0; for _, p in ipairs(api.stepMarkerTrail()) do for _, d in ipairs(p) do if d.shown then n = n + 1 end end end return n end
check("its step's number is in it", f.number == 23, f.number)
check("the minimap has both steps' places, the main one with a light, and the way between them", #pins == 2 and pins[1].x == 300 and pins[1].y == 200
	and pins[1].tip == "Step 23: Loot the Gloom Weed" and not pins[1].glow and pins[2].glow and math.abs(pins[2].y - 50) < 0.01 and #lines == 1 and lines[1].soft, #pins)
do
	local first = api.stepMarkerTrail()[1][1]
	check("dots join the two on the screen", dots() > 1 and dots() <= 8 and first.point[4] < math.max(nav.cx, f.point[4] * f.scale) and first.point[4] > math.min(nav.cx, f.point[4] * f.scale), dots())
end
do local before = pinSets; tick(); check("nothing changed: the minimap is not told again", pinSets == before) end
check("it asks only for the step's objective", asked[1] == 5481 and asked[2][1] == true and asked[2][2] == nil)
check("it stands where the spot is", math.abs(f.point[4] * f.scale - (W / 2 + eu * F)) < 1 and math.abs(f.point[5] * f.scale - (H / 2 + ev * F)) < 1, f.point[4] * f.scale)
yardsOff = 100; tick()
check("the game's yards say another place: hidden", not f.shown)
yardsOff = 0; clamped = true; tick()
check("the main marker off the screen: hidden", not f.shown)
check("and no dots", dots() == 0)
local np = frame({ namePlateUnitToken = "nameplate1" })
plates.nameplate1 = { np = np, name = "Weed Guard" }; tick()
check("a nameplate of the step's unit: on it, also then", f.shown and f.point[2] == np)
check("no text over the mob's name", not f.title.shown and not f.dist.shown)
plates.nameplate1.dead = true; tick()
check("that unit is dead: gone", not f.shown)
plates.nameplate1 = nil; clamped = false; tick()
check("back on its spot, with its text", f.title.shown and f.dist.shown and f.shown and f.point[1] == "CENTER")
ns.db.stepMarkers = false; tick()
check("switched off: hidden", not f.shown and not clock.shown)
check("switched off: no dots, nothing on the minimap", dots() == 0 and #pins == 0 and #lines == 0)
ns.db.stepMarkers = nil; inside = true; tick()
check("in a dungeon: hidden", not f.shown)
inside = false; weed.elements[1].completed = true; tick()
check("the step is done: hidden", not f.shown and count == 0)
weed.elements[1].completed = nil; points = { { 7, 90, 90 } }; weed.elements[3] = { zone = 1, x = 15, y = 5, textOnly = true }
weed.elements[4] = { textOnly = true, skip = true }; tick()
check("the guide's own place comes first", f.shown and f.dist.text == "50 yds", f.dist.text)
weed.elements[3] = nil; weed.elements[4] = nil; weed.elements[2].skip = true; tick()
check("more than 400 yards away: hidden", not f.shown)
-- its step becomes the main one: the main marker asks where the small one was
weed.elements[2].skip = nil; points = { { 7, 20, 30 } }; weed.elements[1].completed = true; tick(); weed.elements[1].completed = nil; tick()
check("shown again", f.shown)
f.cx, f.cy = 700, 400; tick()
check("the main step never had a small one: nothing", api.stepMarkerTaken() == nil)
root.objectives.waypointStep = function() return weed end
local gx, gy, gs = api.stepMarkerTaken()
check("the small marker's place and size", math.abs(gx - f.point[4] * f.scale) < 1 and math.abs(gy - f.point[5] * f.scale) < 1 and gs == f.scale, gx)
check("the small one is gone (the other step has no place)", not f.shown)
check("only once", api.stepMarkerTaken() == nil)
-- the main marker off the screen: your facing tells where the camera looks
root.objectives.waypointStep = function() return main end
facing = 0.3; clamped = false; tick()
local shownX = f.point[4] * f.scale
clamped = true; tick()
check("the main marker off the screen: it stays on its spot", f.shown and math.abs(f.point[4] * f.scale - shownX) < 1)
facing = 0.5; tick()
check("you turn left: it moves right", f.shown and f.point[4] * f.scale > shownX + 100)
facing = 0; button = "RightButton"; tick()
check("the right button: the camera looks where you face", f.shown and math.abs(f.point[4] * f.scale - shownX) < 1)
button = "LeftButton"; tick(); button = nil; tick()
check("a look around with the left button: not known, hidden", not f.shown)
clamped = false; tick()
check("the main marker is back: shown", f.shown)
-- the main marker 5 yards away, the camera turned with the left button: the small one still shows (Chen's Empty Keg)
button = "LeftButton"; clamped = true; tick(); button = nil; clamped = false
local far = way
way = { uiMapID = 1, position = { x = 0.1048, y = 0.0514 } } -- 5 yards, a little to the west
local near = { api.stepMarkerProject(4.8, 1.4, 0, -0.2, 15) }
nav.cx, nav.cy = W / 2 + near[1] * F, H / 2 + near[2] * F
tick()
check("the main marker at 5 yards: the small one shows, near its place", f.shown and math.abs(f.point[4] * f.scale - shownX) < 60, f.shown and f.point[4] * f.scale - shownX)
weed.elements[3] = { zone = 1, x = 10.4, y = 5, textOnly = true }; weed.elements[4] = { textOnly = true, skip = true }; tick()
check("its spot 4 yards away: shown, clear of the main marker", f.shown and f.point[5] * f.scale - nav.cy > 55, f.shown and f.point[5] * f.scale - nav.cy)
weed.elements[3] = nil; weed.elements[4] = nil
way = far; look(0, -0.2)
weed.elements[2].skip = true; tick(); weed.elements[2].skip = nil; tick()
check("the main marker far away again: exact again", f.shown and math.abs(f.point[4] * f.scale - shownX) < 1, f.point[4] * f.scale - shownX)
-- RestedXP goes on to a new step: its marker is there at once, without waiting for the half second
do
	local new = { active = true, index = 26, elements = { { tag = "complete" }, { zone = 1, x = 30, y = 8, textOnly = true } } }
	local keep = { steps[1], steps[2] }
	steps[1], steps[2] = new, nil
	root.objectives.waypointStep = function() return nil, true end
	stepChanged(); clock.OnUpdate(clock, 1)
	slots, count = api.stepMarkers()
	check("a new step: its small marker shows at once", count == 1 and slots[1].step == new and slots[1].frame.shown)
	steps[1], steps[2] = { active = true, index = 27, elements = { { tag = "complete" }, { zone = 1, x = 30, y = 2, textOnly = true } } }, { active = true, index = 28, elements = { { tag = "complete" }, { zone = 1, x = 30, y = 9, textOnly = true } } }
	stepChanged()
	slots, count = api.stepMarkers()
	check("two new steps: both looked up right away", count == 2)
	steps[1], steps[2] = keep[1], keep[2]
	root.objectives.waypointStep = function() return main end
	tick()
end
-- an item that starts a quest: the item's own place, not the places of the quest it starts
do
	local keep = weed.elements
	weed.elements = { { tag = "collect", id = 4926, questId = 819 }, { textOnly = true }, { completed = true } } -- (a new state: looked up again)
	local item
	api.questieItemPoints = function(id) item = id return { { 7, 20, 30 } } end
	asks = 0; tick()
	check("an item to collect: the item's place", item == 4926 and asks == 0 and f.shown, asks)
	api.questieItemPoints = function() return nil end
	weed.elements = { { tag = "collect", id = 4926, questId = 819 }, { completed = true } }; tick()
	check("the item is not known: the quest's places", asks == 1 and f.shown, asks)
	weed.elements = keep; api.questieItemPoints = nil; tick()
end
-- the guide moves its waypoint: the new place is read before the next draw
way = { uiMapID = 1, position = { x = 0.3, y = 0.15 } }; look(0, -0.2)
events.OnEvent(); clock.OnUpdate(clock, 1)
check("a new waypoint: no wrong place in between", f.shown and math.abs(f.point[4] * f.scale - shownX) < 1)
local said = {}
api.stepMarkerReport(function(t) said[#said + 1] = t end)
check("/ftp marker tells about each step", said[2]:find("step 23: 1 places, the nearest 250 yds, shown", 1, true) and said[3]:find("the main marker", 1, true) and true, table.concat(said, " | "))
-- every mob of the step
local function marked() local n = 0; for _, m in pairs(api.stepMarkerMarks()) do if m.frame.shown then n = n + 1 end end return n end
local function mob(i, name) plates["nameplate" .. i] = { np = frame({ namePlateUnitToken = "nameplate" .. i }), name = name } end
for i = 1, 3 do mob(i, "Weed Guard") end
mob(4, "Wolf"); tick()
check("3 mobs of the step: one marker and 2 more diamonds", count == 1 and slots[1].plate and marked() == 2, marked())
local one = slots[1].plate; tick()
check("the beam stays on its mob", slots[1].plate == one)
local bare = true
for np, m in pairs(api.stepMarkerMarks()) do bare = bare and m.frame.beam.shown and not m.frame.title.shown and m.frame.point[2] == np and np ~= one end
check("the diamonds have a beam and no text, and sit on the other mobs", bare)
local gone
for _, m in pairs(api.stepMarkerMarks()) do gone = m.unit end
plates[gone] = nil; events.OnEvent(nil, "NAME_PLATE_UNIT_REMOVED", gone)
check("a nameplate goes: its diamond goes at once", marked() == 1)
mob(5, "Weed Guard"); events.OnEvent(nil, "NAME_PLATE_UNIT_ADDED", "nameplate5")
check("a new mob: marked", marked() == 2)
plates.nameplate5.dead = true; tick()
check("a dead mob: not marked", marked() == 1)
for i = 10, 40 do mob(i, "Weed Guard") end
tick()
check("a big camp: at most 12 diamonds", marked() == 12, marked())
-- the main step's mobs
main.elements[2] = { textOnly = true, mobs = { "Rotting Dead", "Weed Guard" }, targets = { "Elreth" } }
for k in pairs(plates) do plates[k] = nil end
mob(1, "Rotting Dead"); mob(2, "Rotting Dead"); mob(3, "Weed Guard"); mob(4, "Elreth"); now = now + 6; tick() -- (a step's names are kept for 5 seconds)
check("the main step's mobs get diamonds; a mob of both steps keeps the beam; no friend", marked() == 2 and slots[1].plate == plates.nameplate3.np
	and not api.stepMarkerMarks()[plates.nameplate4.np], marked())
local function beams() local n = 0; for _, m in pairs(api.stepMarkerMarks()) do if m.frame.beam.shown then n = n + 1 end end return n end
check("every main mob has the beam", beams() == 2, beams())
plates.nameplate1.taken = true; tick()
check("another player hit it first: not marked", marked() == 1 and not api.stepMarkerMarks()[plates.nameplate1.np])
plates.nameplate1.taken = nil; tick()
check("it is free again: marked", marked() == 2)
ns.db.stepMarkersAll = false; tick()
check("the option on one: one main mob, with the beam", marked() == 1 and beams() == 1)
ns.db.stepMarkersAll = nil; ns.db.stepMarkersMain = false; tick()
check("the main option off: none", marked() == 0)
ns.db.stepMarkersMain = nil
steps[1], steps[2] = main, nil; tick()
check("only the main step in the guide: its mobs are marked", count == 0 and marked() == 3, marked())
main.elements[1].completed = true; tick()
check("the main step is done: none", marked() == 0)
main.elements[1].completed = nil; main.elements[2] = nil; steps[1], steps[2] = weed, main; now = now + 6
for k in pairs(plates) do plates[k] = nil end
for i = 10, 40 do mob(i, "Weed Guard") end
tick()
ns.db.stepMarkersAll = false; tick()
check("the option on one: only the marker with the beam", marked() == 0 and count == 1 and slots[1].frame.shown and slots[1].plate)
ns.db.stepMarkersAll = nil; tick()
check("the option on all: the diamonds are back", marked() == 12)
ns.db.stepMarkers = false; tick()
check("switched off: no diamonds", marked() == 0)
ns.db.stepMarkers = nil
for k in pairs(plates) do plates[k] = nil end
tick()

-- in a dungeon: the quests' mobs, by the game's own answer (names are secret, no place, no guide)
do
	inside = true
	local names = { true, true, SECRET, false, true, true }
	for i = 1, 6 do mob(i, SECRET); plates["nameplate" .. i].quest = names[i] end
	plates.nameplate5.friend = true; plates.nameplate6.dead = true
	local frames = root.objectives.rxp.RXPFrame
	root.objectives.rxp.RXPFrame = nil; tick()
	check("a dungeon: the mobs of your quests are marked, no friend, no dead one, no secret answer", marked() == 2 and count == 0
		and api.stepMarkerMarks()[plates.nameplate1.np] and api.stepMarkerMarks()[plates.nameplate2.np], marked())
	local lines = {}
	api.stepMarkerReport(function(t) lines[#lines + 1] = t end)
	check("/ftp marker in a dungeon", lines[1]:find("2 marked, of 6 nameplates", 1, true) and lines[1]:find("secret for 1", 1, true) and true, lines[1])
	mob(7, SECRET); plates.nameplate7.quest = true; events.OnEvent(nil, "NAME_PLATE_UNIT_ADDED", "nameplate7")
	check("a new mob in the dungeon: marked at once", marked() == 3)
	ns.db.stepMarkersAll = false; tick()
	local only = next(api.stepMarkerMarks()); tick()
	check("only one when you want one, and it stays", marked() == 1 and next(api.stepMarkerMarks()) == only)
	ns.db.stepMarkersAll = nil; ns.db.stepMarkers = false; tick()
	check("it has its own switch", marked() == 3)
	ns.db.stepMarkers = nil; ns.db.dungeonMarks = false; tick()
	check("switched off: none", marked() == 0)
	ns.db.dungeonMarks = nil; kind = "pvp"; tick()
	check("a battleground: none", marked() == 0)
	kind = "party"; tick(); inside = false; root.objectives.rxp.RXPFrame = frames; tick()
	check("out again: none of them", marked() == 0)
	for k in pairs(plates) do plates[k] = nil end
	tick()
end

-- speed: a minute of standing there, 60 frames a second
asks, cvars, texts = 0, 0, 0
for _ = 1, 120 do tick(); for _ = 1, 29 do clock.OnUpdate(clock, 1 / 60) end end
check("a minute: Questie is not asked again", asks == 0, asks)
check("a minute: the settings are read at looks only, the text every 5 seconds", cvars <= 121 and texts <= 13, cvars .. " " .. texts)
weed.elements[1].completed = true; tick(); weed.elements[1].completed = nil; tick()
check("the step changes: still right", f.shown)
print(pass and "ALL OK" or "SOME FAILED")
