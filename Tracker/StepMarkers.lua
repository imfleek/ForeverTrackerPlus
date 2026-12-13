-- 3.3.2 (user, image: RestedXP steps 23, 24 and 25 shown, the waypoint on 25 only: "Add minor fake waypoints to steps
-- that are shown, but not tracked specifically"; then "our rare marker is 'extra'": the same kind of marker): a small
-- marker (WorldMarker.lua api.newStepMarker, as the rare's) for each other active RestedXP step.
--   Where a step is done: the guide's own coordinates; without them, the nearest place of its open quest objective
--   (Questie, only the objectives the step asks for), else the quest's spot on the map. At most RANGE yards away.
--   Where that is on the screen: a nameplate of one of the step's units, when one shows; else worked out. The game
--   places only one spot on the screen, the super-tracked one, and tells addons no camera. But that one spot, its
--   place in the world, yours and the zoom give the camera's turn and tilt (solve), and those place the others
--   (project). So these markers need the main marker on the screen; with it behind you only nameplates show one.
--   The height of the ground is not known: each place counts as level with you.
-- Nothing is super-tracked and no waypoint is set. db.stepMarkers (on).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local _, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local MOST, RANGE, HERE = 4, 400, 6 -- markers; yards: the furthest, and "you are there" (hidden)
local EVERY, PLACES_KEEP = 0.5, 10 -- seconds between looks at the steps; how long a step's places are kept
local TAKEN = 1.5 -- seconds: a small marker seen this long ago can still grow into the main one
local HEAD = 2 -- yards from the feet up to the point the camera turns about
local FOV_RULE = 0.6 -- the view's height angle is this share of the cameraFov setting (54 for 90)
local SIZE = 0.62 -- of the main marker's
local atan2 = math.atan2 or math.atan
local sin, cos, abs, sqrt = math.sin, math.cos, math.abs, math.sqrt

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function num(v) return type(v) == "number" and not isSecret(v) and v == v and v or nil end
local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d = pcall(fn, ...)
	if ok then return a, b, c, d end
end
local function on()
	return db and db.worldMarker ~= false and db.stepMarkers ~= false
		and not (db.markerCombatHide == true and InCombatLockdown and InCombatLockdown())
end

---------------------------------------------------------------------------------------------------------------------
-- The camera. North is x, west is y, up is z; a turn is counted from north toward west (as GetPlayerFacing).
---------------------------------------------------------------------------------------------------------------------
-- The camera's turn and tilt, from one spot: dx, dy its yards from you, u, v its place on the screen from the middle
-- (right, up) in focal lengths, zoom the camera's yards behind you. nil when no camera fits.
local function solve(dx, dy, u, v, zoom)
	local far = sqrt(dx * dx + dy * dy)
	if far < 8 then return nil end
	local depth = far + zoom
	for _ = 1, 40 do
		local s = -u * depth / far
		if s > 0.98 or s < -0.98 then return nil end
		local ahead = far * sqrt(1 - s * s)
		-- v * (ahead cos t - HEAD sin t + zoom) = -ahead sin t - HEAD cos t, for the tilt t
		local a, b, c = v * ahead + HEAD, ahead - v * HEAD, -v * zoom
		local r = sqrt(a * a + b * b)
		if abs(c) > r then return nil end
		local tilt = atan2(b, a) - math.acos(c / r)
		local now = ahead * cos(tilt) - HEAD * sin(tilt) + zoom
		if abs(now - depth) < 0.001 then
			return atan2(dy, dx) - math.asin(s), tilt
		end
		depth = now
		if depth < 1 then return nil end
	end
end
-- where a spot dx, dy yards from you is on the screen (u, v as above), nil when it is behind the camera
local function project(dx, dy, turn, tilt, zoom)
	local ahead = dx * cos(turn) + dy * sin(turn)
	local right = dx * sin(turn) - dy * cos(turn)
	local depth = ahead * cos(tilt) - HEAD * sin(tilt) + zoom
	if depth < 2 then return nil end
	return right / depth, (-ahead * sin(tilt) - HEAD * cos(tilt)) / depth
end
api.stepMarkerSolve, api.stepMarkerProject = solve, project -- (tests)

local function centre(frame)
	local x, y = try(frame.GetCenter, frame)
	local s = num(try(frame.GetEffectiveScale, frame))
	x, y = num(x), num(y)
	if x and y and s then return x * s, y * s, s end
end

---------------------------------------------------------------------------------------------------------------------
-- Places
---------------------------------------------------------------------------------------------------------------------
local function me()
	local x, y, _, continent = try(UnitPosition, "player")
	if num(x) and num(y) and num(continent) then return continent, x, y end
	local p = api.playerWorldPos and api.playerWorldPos()
	if p then return p.continent, p.x, p.y end
end

local function questOnMap(quest)
	local map = C_Map.GetBestMapForUnit and try(C_Map.GetBestMapForUnit, "player")
	local list = num(map) and C_QuestLog.GetQuestsOnMap and try(C_QuestLog.GetQuestsOnMap, map)
	for _, info in ipairs(type(list) == "table" and list or {}) do
		if info.questID == quest and num(info.x) and num(info.y) then return api.mapToWorld(map, info.x, info.y) end
	end
end

-- the super-tracked spot in the world, and the quest when it is one
local function mainPlace()
	if not C_SuperTrack then return nil end
	if try(C_SuperTrack.IsSuperTrackingUserWaypoint) then
		local way = try(C_Map.GetUserWaypoint)
		local pos = type(way) == "table" and way.position
		if not pos or not num(pos.x) or not num(way.uiMapID) then return nil end
		return nil, api.mapToWorld(way.uiMapID, pos.x, pos.y)
	end
	local quest = num(try(C_SuperTrack.GetSuperTrackedQuestID))
	if quest and quest > 0 then return quest, questOnMap(quest) end
end

local function over(element) return element.completed or element.skip end
-- Questie's points { area, x, y } into out as { continent, x, y }. A map is a plain stretch of the world, so two of
-- its corners place every point on it.
local function addAreas(out, points)
	local maps = {}
	for _, p in ipairs(type(points) == "table" and points or {}) do
		local m = maps[p[1]]
		if m == nil then
			local map = api.questieUiMap and api.questieUiMap(p[1])
			local c, x0, y0 = nil, nil, nil
			if map then c, x0, y0 = api.mapToWorld(map, 0, 0) end
			local c2, x1, y1 = nil, nil, nil
			if c then c2, x1, y1 = api.mapToWorld(map, 1, 1) end
			-- (both corners the same: the game has no place for this map)
			m = c and c == c2 and x0 ~= x1 and { c, x0, y0, x1 - x0, y1 - y0 } or false
			maps[p[1]] = m
		end
		if m then out[#out + 1] = { m[1], m[2] + p[3] / 100 * m[4], m[3] + p[2] / 100 * m[5] } end
	end
end
local function placesOf(step)
	local out = {}
	for _, e in ipairs(step.elements) do
		local parent = type(e.parent) == "table" and e.parent
		if num(e.x) and num(e.y) and num(e.zone) and not e.hidden and not over(e) and not (parent and over(parent)) then
			local c, x, y = api.mapToWorld(e.zone, e.x / 100, e.y / 100)
			if c then out[#out + 1] = { c, x, y } end
		end
	end
	if #out > 0 then return out end
	-- no coordinates in the guide ("do this along the way"): the quests' places. Per quest, the objectives asked for.
	local quests, order = {}, {}
	for _, e in ipairs(step.elements) do
		local quest = num(e.questId)
		if quest and not e.textOnly and not over(e) and e.tag ~= "accept" and e.tag ~= "daily" then
			if quests[quest] == nil then quests[quest] = {}; order[#order + 1] = quest end
			if num(e.obj) and quests[quest] then quests[quest][e.obj] = true else quests[quest] = false end
		end
	end
	for _, quest in ipairs(order) do
		local before = #out
		local done = C_QuestLog.IsComplete and try(C_QuestLog.IsComplete, quest)
		local points
		if done then points = api.questiePoints and api.questiePoints(quest)
		else points = api.questieActionPoints and api.questieActionPoints(quest, quests[quest] or nil) end
		addAreas(out, points)
		if #out == before and points == nil then
			local c, x, y = questOnMap(quest)
			if c then out[#out + 1] = { c, x, y } end
		end
	end
	return out
end
-- what of the step is still to do: its places are looked up again when this changes
local function stateOf(step)
	local s = ""
	for i, e in ipairs(step.elements) do if over(e) then s = s .. i .. "," end end
	return s
end

---------------------------------------------------------------------------------------------------------------------
-- The markers
---------------------------------------------------------------------------------------------------------------------
local slots, count = {}, 0 -- { step, frame, spot, places, unit, plate ... }, the first `count` in use
local known = setmetatable({}, { __mode = "k" }) -- step -> { at, state, places, spot }
local mainC, mainX, mainY
local clock

local function setText(slot, key, text)
	if slot[key] ~= text then slot[key] = text; slot.frame[key]:SetText(text) end
end
local function hide(slot)
	if slot.frame and slot.shown then slot.shown = false; slot.frame:Hide() end
end
local function show(slot)
	if slot.shown then return end
	slot.shown = true
	slot.frame:Show()
	if slot.frame.pop then try(slot.frame.pop.Stop, slot.frame.pop); try(slot.frame.pop.Play, slot.frame.pop) end
end

local function isOpen(step)
	if step.completed then return false end
	for _, e in ipairs(step.elements) do if not e.textOnly and not over(e) then return true end end
	return false
end
local function hasQuest(step, quest)
	for _, e in ipairs(step.elements) do if e.questId == quest and not over(e) then return true end end
	return false
end

-- the nameplate of a unit the step names (never the rare's, which has its own marker)
local function plateFor(step, used)
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil end
	local names
	for _, e in ipairs(step.elements) do
		for _, field in ipairs({ "mobs", "unitscan", "targets" }) do
			for _, name in ipairs(type(e[field]) == "table" and e[field] or {}) do
				if type(name) == "string" then names = names or {}; names[(name:gsub("^[%+%*]+", ""))] = true end
			end
		end
	end
	if not names then return nil end
	local rare = api.rarePlateUnit and api.rarePlateUnit()
	local first, firstUnit
	for _, np in ipairs(try(C_NamePlate.GetNamePlates) or {}) do
		local unit = type(np) == "table" and not (np.IsForbidden and np:IsForbidden())
			and (np.namePlateUnitToken or (np.UnitFrame and np.UnitFrame.unit))
		if type(unit) == "string" and not isSecret(unit) and unit ~= rare and not used[np] then
			local name = try(UnitName, unit)
			local dead = UnitIsDead and try(UnitIsDead, unit)
			if type(name) == "string" and not isSecret(name) and names[name] and (isSecret(dead) or not dead) then
				if known[step] and known[step].plate == np then return np, unit end -- keep the one it is on
				if not first then first, firstUnit = np, unit end
			end
		end
	end
	return first, firstUnit
end

local function nearest(record, c, x, y)
	local best, bestD
	for _, p in ipairs(record.places) do
		if p[1] == c then
			local d = (p[2] - x) ^ 2 + (p[3] - y) ^ 2
			if not bestD or d < bestD then best, bestD = p, d end
		end
	end
	-- it stays on its spot until another is clearly nearer (no jumping between two)
	local old = record.spot
	if best and old and old[1] == c then
		local d = (old[2] - x) ^ 2 + (old[3] - y) ^ 2
		if sqrt(bestD) > 0.7 * sqrt(d) then best, bestD = old, d end
	end
	record.spot = best
	return best, bestD and sqrt(bestD)
end

-- the step the main marker stands for (quest: the super-tracked one, or nil for a waypoint)
local function mainStep(guide, steps, quest)
	if not quest then return guide.waypointStep and guide.waypointStep() end
	local main
	for _, step in ipairs(steps) do if type(step.elements) == "table" and hasQuest(step, quest) then main = step end end
	return main
end

local function look()
	count = 0
	local guide = root.objectives
	local rxp = guide and guide.rxp
	local steps = rxp and type(rxp.RXPFrame) == "table" and rxp.RXPFrame.activeSteps
	mainC = nil
	if on() and type(steps) == "table" and #steps > 1 and guide.summarizeStep and not (IsInInstance and (IsInInstance())) then
		local quest
		quest, mainC, mainX, mainY = mainPlace()
		local main = mainStep(guide, steps, quest)
		local c, x, y = me()
		local used, now = {}, GetTime()
		if api.worldMarkerPlate and api.worldMarkerPlate() then used[api.worldMarkerPlate()] = true end
		for _, step in ipairs(steps) do
			if count >= MOST then break end
			local shown = step ~= main and step.active and not step.hidewindow and not step.hidetip
				and type(step.elements) == "table" and isOpen(step)
			if shown and c then
				local record = known[step]
				local state = stateOf(step)
				if not record or record.state ~= state or now - record.at > PLACES_KEEP then
					local ok, places = pcall(placesOf, step)
					record = { at = now, state = state, places = ok and places or {},
						plate = record and record.plate, seen = record and record.seen }
					known[step] = record
				end
				local spot, yards = nearest(record, c, x, y)
				if spot and yards > RANGE then spot = nil end
				local plate, unit = plateFor(step, used)
				record.plate = plate
				if plate then used[plate] = true end
				local title = (spot or plate) and guide.summarizeStep(step)
				if title then
					count = count + 1
					local slot = slots[count] or {}
					slots[count] = slot
					if not slot.frame then slot.frame = api.newStepMarker() end
					if slot.step ~= step then hide(slot) end -- (another step: it pops in again)
					slot.step, slot.spot, slot.plate, slot.unit = step, spot, plate, unit
					setText(slot, "title", title)
				end
			end
		end
	end
	for i = count + 1, #slots do hide(slots[i]); slots[i].step, slots[i].plate, slots[i].spot = nil, nil, nil end
	clock:SetShown(count > 0)
end

-- the camera now, from the main spot: its turn and tilt, the zoom, the screen's middle and the focal length
local function camera(c, x, y)
	if not mainC or mainC ~= c or not (C_Navigation and WorldFrame) then return nil end
	local nav = try(C_Navigation.GetFrame)
	if not nav or try(C_Navigation.WasClampedToScreen) then return nil end
	if C_Navigation.HasValidScreenPosition and try(C_Navigation.HasValidScreenPosition) == false then return nil end
	local dx, dy = mainX - x, mainY - y
	-- the game's own yards must agree that this is the place
	local yards = num(try(C_Navigation.GetDistance))
	local far = sqrt(dx * dx + dy * dy)
	if yards and abs(yards - far) > 12 + far * 0.1 then return nil end
	local nx, ny = centre(nav)
	local cx, cy, scale = centre(WorldFrame)
	local w, h = num(try(WorldFrame.GetWidth, WorldFrame)), num(try(WorldFrame.GetHeight, WorldFrame))
	if not (nx and cx and w and h) then return nil end
	w, h = w * scale, h * scale
	local fov = tonumber(try((C_CVar and C_CVar.GetCVar) or GetCVar, "cameraFov")) or 90
	local focal = h / 2 / math.tan(math.rad(fov * FOV_RULE) / 2)
	local zoom = num(try(GetCameraZoom)) or 0
	local turn, tilt = solve(dx, dy, (nx - cx) / focal, (ny - cy) / focal, zoom)
	if not turn then return nil end
	return turn, tilt, zoom, cx, cy, focal, w, h, nx, ny
end

local function draw(_, elapsed)
	local c, x, y = me()
	local turn, tilt, zoom, cx, cy, focal, w, h, nx, ny
	if c then turn, tilt, zoom, cx, cy, focal, w, h, nx, ny = camera(c, x, y) end
	for i = 1, count do
		local slot = slots[i]
		local f = slot.frame
		local yards = slot.spot and slot.spot[1] == c and sqrt((slot.spot[2] - x) ^ 2 + (slot.spot[3] - y) ^ 2) or nil
		slot.sx = nil
		-- (a nameplate is used again for another unit: only while it still has this one)
		local plate = slot.plate
		if plate and (not plate:IsShown() or try(C_NamePlate.GetNamePlateForUnit, slot.unit) ~= plate) then plate, slot.plate = nil, nil end
		if plate then
			if slot.on ~= plate then
				slot.on = plate
				f:ClearAllPoints()
				f:SetScale(SIZE)
				f:SetPoint("BOTTOM", plate, "TOP", 0, (slot.title or ""):find("\n") and 44 or 30) -- (its text fits between)
				slot.scale = SIZE
			end
			setText(slot, "dist", "")
			show(slot)
		elseif yards and turn and yards > HERE then
			local u, v = project(slot.spot[2] - x, slot.spot[3] - y, turn, tilt, zoom)
			local sx, sy = u and cx + u * focal, u and cy + v * focal
			if sx and abs(sx - cx) < w / 2 - 20 and abs(sy - cy) < h / 2 - 20 then
				-- clear of the main marker and the ones before it: a step up, taken softly
				local lift = 0
				if abs(sx - nx) < 80 and abs(sy - ny) < 50 then lift = ny + 50 - sy end
				for j = 1, i - 1 do
					local o = slots[j]
					if o.sx and abs(sx - o.sx) < 80 and abs(sy + lift - o.sy) < 36 then lift = o.sy + 36 - sy end
				end
				slot.lift = slot.shown and slot.lift and slot.lift + (lift - slot.lift) * math.min(1, (elapsed or 1) * 8) or lift
				slot.sx, slot.sy = sx, sy + lift
				local scale = SIZE * api.worldMarkerScale(yards)
				if not slot.scale or abs(slot.scale - scale) > 0.01 then slot.scale = scale; f:SetScale(scale); slot.on = nil end
				local own = num(try(f.GetEffectiveScale, f)) or 1
				local px, py = sx / own, (sy + slot.lift) / own
				if slot.on ~= "screen" or abs(px - slot.px) > 0.2 or abs(py - slot.py) > 0.2 then
					if slot.on ~= "screen" then f:ClearAllPoints() end
					slot.on, slot.px, slot.py = "screen", px, py
					f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", px, py)
				end
				setText(slot, "dist", math.floor(yards + 0.5) .. " yd")
				show(slot)
			else
				hide(slot)
			end
		else
			hide(slot)
		end
		-- where it is now, for when its step becomes the main one
		local record = slot.shown and known[slot.step]
		local fx, fy = nil, nil
		if record then fx, fy = centre(f) end
		if fx then
			local seen = record.seen or {}
			record.seen = seen
			seen.x, seen.y, seen.scale, seen.at = fx, fy, slot.scale or SIZE, GetTime()
		end
	end
end
-- The main marker has a new target (WorldMarker.lua): where the small marker of that step was a moment ago (screen
-- x, y and its size), or nil when it had none. The small one goes away.
function api.stepMarkerTaken()
	if not clock or clock.dead then return nil end
	local guide = root.objectives
	local steps = guide and guide.rxp and type(guide.rxp.RXPFrame) == "table" and guide.rxp.RXPFrame.activeSteps
	if type(steps) ~= "table" then return nil end
	local main = mainStep(guide, steps, (mainPlace()))
	local seen = main and known[main] and known[main].seen
	if not seen or GetTime() - seen.at > TAKEN then return nil end
	known[main].seen = nil
	api.refreshStepMarkers()
	return seen.x, seen.y, seen.scale
end
api.stepMarkers = function() return slots, count end -- (tests)

local function guarded(fn)
	return function(...)
		local ok, err = pcall(fn, ...)
		if ok then return end
		-- one error ends these markers for the session, not an error each frame
		clock.dead = true
		clock:Hide()
		for _, slot in ipairs(slots) do hide(slot) end
		geterrorhandler()(err)
	end
end
function api.refreshStepMarkers()
	if clock and not clock.dead then guarded(look)() end
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	if not (C_Navigation and C_Navigation.GetFrame and C_Timer and C_Timer.NewTicker and api.newStepMarker and api.mapToWorld) then return end
	clock = CreateFrame("Frame")
	clock:Hide()
	clock:SetScript("OnUpdate", guarded(draw))
	C_Timer.NewTicker(EVERY, ftpTimed("Tracker/StepMarkers", function() api.refreshStepMarkers() end))
end
