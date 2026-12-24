-- 3.2 world marker new look (Tracker/WorldMarker.lua; art from tests/make_marker.py): the diamond's symbol and colour
-- per target, size by distance, the game's own icon made see-through while ours shows, ours hidden at the screen edge,
-- the beam dimmed when you are there, the hover fade, and no error on a client without animations.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local noop = function() end

local function fake(withAnims)
	local f = { shown = true, alpha = 1, scripts = {}, mouse = false }
	return setmetatable(f, { __index = function(_, k)
		if k == "Show" then return function(self) self.shown = true end
		elseif k == "Hide" then return function(self) self.shown = false end
		elseif k == "SetShown" then return function(self, v) self.shown = v and true or false end
		elseif k == "IsShown" then return function(self) return self.shown end
		elseif k == "SetAlpha" then return function(self, a) self.alpha = a end
		elseif k == "GetAlpha" then return function(self) return self.alpha end
		elseif k == "SetScale" then return function(self, s) self.scale = s end
		elseif k == "SetPoint" then return function(self, a, rel, b, x, y) self.point = { a, rel, b, x, y } end
		elseif k == "GetCenter" and f.cx then return function(self) return self.cx, self.cy end
		elseif k == "GetWidth" and f.cx then return function(self) return self.w or 100 end
		elseif k == "GetHeight" and f.cx then return function(self) return self.h or 20 end
		elseif k == "GetEffectiveScale" and f.cx then return function() return 1 end
		elseif k == "GetStringHeight" then return function() return 12 end
		elseif k == "SetText" then return function(self, t) self.text = t end
		elseif k == "SetTexture" then return function(self, t) self.tex = t end
		elseif k == "SetVertexColor" then return function(self, r, g, b) self.color = { r, g, b } end
		elseif k == "IsMouseOver" then return function(self) return self.mouse end
		elseif k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end
		elseif k == "RegisterEvent" then return function() return true end
		elseif k == "CreateFontString" or k == "CreateTexture" then return function() return fake(withAnims) end
		elseif k == "CreateAnimationGroup" then
			if not withAnims then return nil end
			return function() return fake(withAnims) end
		elseif k == "CreateAnimation" then return function() return fake(withAnims) end end
		if type(k) == "string" and k:match("^%u") then return noop end
	end })
end

local function run(withAnims)
	local frames = {}
	local plates = {}
	local nav, yards, clamped, quest, complete, fighting, wpType, where = nil, 500, false, 5, false, false, false, "none"
	local game = { Icon = fake(), DistanceText = fake(), Time = fake(), Arrow = fake() }
	local env = setmetatable({
		CreateFrame = function(_, name) local f = fake(withAnims); frames[#frames + 1] = f; if name then frames[name] = f end; return f end,
		UIParent = fake(), SuperTrackedFrame = game,
		C_Navigation = { GetFrame = function() return nav end, GetDistance = function() return yards end,
			WasClampedToScreen = function() return clamped end },
		C_SuperTrack = { GetSuperTrackedQuestID = function() return quest end, IsSuperTrackingUserWaypoint = function() return quest == 0 end },
		C_QuestLog = { GetTitleForQuestID = function() return "Wolves" end, GetLogIndexForQuestID = function() return 1 end,
			IsComplete = function() return complete end, GetNextWaypoint = function() return 1415 end },
		C_NamePlate = { GetNamePlates = function() return plates end },
		C_Map = { GetMapInfo = function() return { mapType = wpType or 3 } end }, Enum = { UIMapType = { Continent = 2, Zone = 3, Dungeon = 4 } },
		GetNumQuestLeaderBoards = function() return 1 end,
		GetQuestLogLeaderBoard = function() return "Wolf Pelt: 2/6", "item", false end,
		IsInInstance = function() return where ~= "none", where end,
		InCombatLockdown = function() return fighting end, geterrorhandler = function() return function(e) error(e, 0) end end,
		C_Timer = { NewTicker = function() return {} end, After = noop },
	}, { __index = _G })
	env._G = env
	local ns = { api = {}, onLogin = {}, db = {} }
	local root = { tracker = ns }
	assert(loadfile(dir .. "/Tracker/WorldMarker.lua", "t", env))("ForeverTrackerPlus", root)
	for _, fn in ipairs(ns.onLogin) do fn() end
	local m = frames.RXPFTWorldMarker
	local clock = frames[2] -- the marker, its body, then the clock
	for _, f in ipairs(frames) do if f.scripts.OnUpdate then clock = f end end
	local function tick(n) for _ = 1, n or 1 do clock.scripts.OnUpdate(clock, 0.6) end end
	nav = fake(); ns.api.refreshWorldMarker()
	tick()
	return { root = root, m = m, tick = tick, game = game, ns = ns, plates = plates, nav = function() return nav end,
		set = function(k, v) if k == "yards" then yards = v elseif k == "clamped" then clamped = v
			elseif k == "quest" then quest = v elseif k == "complete" then complete = v elseif k == "combat" then fighting = v elseif k == "wpType" then wpType = v elseif k == "where" then where = v end end }
end

for _, withAnims in ipairs({ true, false }) do
	local tag = withAnims and "" or " (no animations)"
	local t = run(withAnims)
	local m = t.m
	check("shown with the quest's name and next step" .. tag, m.alpha == 1 and m.title.text == "Wolves" and m.goal.text == "Wolf Pelt: 2/6")
	check("an objective: the gem, no ?" .. tag, m.gem.shown and not m.mark.shown)
	check("the diamond and the beam use our textures" .. tag, m.diamond.tex:find("MarkerDiamond") and m.beam.tex:find("MarkerBeam") and true)
	check("the game's icon and yards see-through while ours shows" .. tag, t.game.Icon.alpha == 0 and t.game.DistanceText.alpha == 0)
	check("far away (500 yd): small (0.7)" .. tag, math.abs(m.scale - 0.7) < 0.001)
	t.set("yards", 10); t.tick()
	check("close: big (1.15)" .. tag, math.abs(m.scale - 1.15) < 0.001)
	check("there: the beam dims" .. tag, m.beam.alpha < 1)
	-- 3.2 (user): a quest in a dungeon you are not in: the game says 0 yards and parks its frame at the top middle
	t.set("yards", 0); t.tick()
	check("0 yards, quest far away: hidden, the game's icon too" .. tag, m.alpha == 0 and t.game.Icon.alpha == 0)
	t.set("yards", nil); t.tick()
	check("no yards: hidden" .. tag, m.alpha == 0)
	t.ns.api.playerWorldPos = function() return { continent = 1, x = 0, y = 0 } end
	t.ns.api.questDirection = function() return 4 end
	t.set("yards", 0); t.tick()
	check("0 yards and you stand at the quest: shown" .. tag, m.alpha == 1)
	t.ns.api.questDirection = function() return 3000 end; t.tick()
	check("0 yards, our distance says 3000: hidden" .. tag, m.alpha == 0)
	t.ns.api.playerWorldPos, t.ns.api.questDirection = nil, nil
	t.set("yards", 10); t.tick()
	check("real yards again: shown" .. tag, m.alpha == 1)
	-- 3.2.2 (user: the marker under the floor on The Molten Span; the quest is done inside Blackrock Depths)
	t.ns.api.questieActionPoints = function() return {} end; t.tick()
	check("open objectives only inside a dungeon, you outside: hidden" .. tag, m.alpha == 0)
	t.ns.api.questieActionPoints = function() return { { 1, 2, 3 } } end; t.tick()
	check("an open objective outside: shown" .. tag, m.alpha == 1)
	t.ns.api.questieActionPoints = nil
	-- 3.2.2 (user's /ftp marker: Questie had only a whole-continent place): the game's own next spot is on a dungeon map
	t.set("wpType", 4); t.tick()
	check("the game's next spot is on a dungeon map, you outside: hidden" .. tag, m.alpha == 0)
	t.set("wpType", false); t.tick()
	check("the game's next spot on a zone map: shown" .. tag, m.alpha == 1)
	-- 3.2.4 (user: "Waypoints shouldn't show in battlegrounds")
	t.set("where", "pvp"); t.tick()
	check("in a battleground: ours hidden, the game's icon and arrow too" .. tag, m.alpha == 0 and t.game.Icon.alpha == 0
		and t.game.Arrow.alpha == 0)
	t.set("where", "arena"); t.tick()
	check("in an arena: hidden" .. tag, m.alpha == 0 and t.game.Arrow.alpha == 0)
	t.set("where", "none"); t.tick()
	check("out again: shown, the game's arrow back" .. tag, m.alpha == 1 and t.game.Arrow.alpha == 1)
	-- 3.2.6 (user: "Move waypoints higher on units, so it doesn't overlap their name")
	check("no nameplate: on the spot" .. tag, m.point and m.point[1] == "CENTER" and m.point[2] == t.nav())
	local navF = t.nav(); navF.cx, navF.cy = 500, 300
	local np = fake(); np.cx, np.cy = 505, 330
	local far = fake(); far.cx, far.cy = 900, 330
	t.plates[1], t.plates[2] = far, np; t.tick()
	check("a nameplate at the spot: the marker sits above it, the text too" .. tag, m.point[1] == "BOTTOM" and m.point[2] == np
		and m.point[3] == "TOP" and m.point[5] > 40)
	t.plates[1], t.plates[2] = far, nil; t.tick()
	check("the nameplate gone: on the spot again" .. tag, m.point[1] == "CENTER" and m.point[2] == navF)
	np.cy = 600; t.plates[1] = np; t.tick()
	check("a nameplate far above the spot: not used" .. tag, m.point[2] == navF)
	t.plates[1] = nil; navF.cx = nil
	t.set("complete", true); t.tick()
	check("turn in: a ? in the diamond" .. tag, m.mark.shown and not m.gem.shown and m.goal.text == "Turn in")
	check("the ? is our own centred icon (MarkerQuestion), centred on the diamond" .. tag, (m.mark.tex or ""):find("MarkerQuestion", 1, true) ~= nil)
	m.body.mouse = true; t.tick(6)
	check("the mouse over it: it fades" .. tag, m.body.alpha <= 0.31)
	m.body.mouse = false; t.tick(6)
	check("the mouse gone: back" .. tag, m.body.alpha == 1)
	t.set("clamped", true); t.tick()
	check("at the screen edge: ours hides, the game's icon is back" .. tag, m.alpha == 0 and t.game.Icon.alpha == 1)
	t.set("clamped", false); t.set("quest", 0); t.tick()
	check("a map waypoint: shown, blue" .. tag, m.alpha == 1 and m.title.text == "Waypoint" and m.glow.color[3] == 1 and m.glow.color[1] < 1)
	t.root.objectives = { waypointSummary = function() return "Kill Samuel", "Samuel's Remains: 0/1" end }; t.tick()
	check("a waypoint to a RestedXP step: what to do there" .. tag, m.title.text == "Kill Samuel" and m.goal.text == "Samuel's Remains: 0/1")
	check("that step has no number: the gem, in gold" .. tag, m.gem.shown and not m.number.shown and m.glow.color[1] == 1)
	t.root.objectives.waypointStep = function() return { index = 124 } end; t.tick()
	check("a step's number in the diamond, no gem" .. tag, m.number.shown and m.number.text == "124" and not m.gem.shown)
	t.ns.api.stepMarkerMain = function(q) return q == 5 and { index = 7 } or nil end
	t.set("quest", 5); t.set("complete", false); t.tick()
	check("a tracked quest of a step: its number too" .. tag, m.number.shown and m.number.text == "7" and not m.gem.shown)
	t.set("complete", true); t.tick()
	check("to turn in: the ?, no number" .. tag, m.mark.shown and not m.number.shown and not m.gem.shown)
	t.ns.api.stepMarkerMain, t.root.objectives.waypointStep = nil, nil; t.set("quest", 0); t.tick()
	check("no step: the gem again" .. tag, m.gem.shown and not m.number.shown)
	-- 3.3.2 a small step marker grows into this one
	local grown
	t.ns.api.animOn = function() return true end
	t.ns.api.stepMarkerTaken = function() return 300, 200, 0.5 end
	t.ns.api.animStepGrow = function(body, holder, x, y, size) grown = { body, holder, x, y, size } end
	t.root.objectives.waypointSummary = function() return "Loot the Gloom Weed" end; t.tick()
	check("the step had a small marker: it grows from there" .. tag, grown and grown[1] == m.body and grown[2] == m and grown[3] == 300
		and math.abs(grown[5] - 0.5 / m.scale * 34 / 44) < 0.001 and m.body.alpha == 1)
	grown = nil; t.tick()
	check("only once" .. tag, grown == nil)
	-- 3.3.3 the next step began, the pin still stands at the step before
	t.root.objectives.waypointSummary = function() return nil, nil, true end; t.tick()
	check("a late pin: ours hides, and the game's icon too" .. tag, m.alpha == 0 and t.game.Icon.alpha == 0)
	t.root.objectives.waypointSummary = function() return "Loot the Gloom Weed" end; t.tick()
	check("the pin came: shown, and the small marker grows into it" .. tag, m.alpha == 1 and m.title.text == "Loot the Gloom Weed" and grown ~= nil)
	t.ns.api.stepMarkerTaken = nil
	-- 3.2.2 (user: "Waypoints should show in combat")
	t.set("combat", true); t.ns.api.refreshWorldMarker(); t.tick()
	check("in combat: still shown (the new default)" .. tag, m.alpha == 1)
	t.ns.db.markerCombatHide = true; t.ns.api.refreshWorldMarker(); t.tick()
	check("in combat with the switch on: hidden" .. tag, m.alpha == 0)
	t.ns.db.markerCombatHide = nil; t.set("combat", false); t.ns.api.refreshWorldMarker(); t.tick()
	t.ns.db.worldMarker = false; t.ns.api.refreshWorldMarker()
	check("switched off: hidden, the game's icon is back" .. tag, m.alpha == 0 and t.game.Icon.alpha == 1)
end
-- 3.2.2 (user: "still isn't centered"): the "?" picture's shape sits in the exact middle of the image
do
	local d = io.open(dir .. "/Textures/MarkerQuestion.tga", "rb"):read("a"):sub(19)
	local x0, x1, y0, y1 = 64, -1, 64, -1
	for i = 0, 64 * 64 - 1 do
		if d:byte(i * 4 + 4) > 20 then
			local x, y = i % 64, i // 64
			x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
		end
	end
	check("the ? shape is in the middle of its picture (within half a pixel)", math.abs((x0 + x1) / 2 - 31.5) <= 0.5
		and math.abs((y0 + y1) / 2 - 31.5) <= 0.5)
end
print(pass and "ALL OK" or "SOME FAILED")
