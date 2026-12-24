-- 3.3.2 (user, image: RestedXP steps 23, 24 and 25 shown, the waypoint on 25 only: "Add minor fake waypoints to steps
-- that are shown, but not tracked specifically"; then "our rare marker is 'extra'": the same kind of marker): a small
-- marker (WorldMarker.lua api.newStepMarker, as the rare's) for each other active RestedXP step.
--   Where a step is done: the guide's own coordinates; without them, the nearest place of its open quest objective
--   (Questie, only the objectives the step asks for), else the quest's spot on the map. At most RANGE yards away.
--   Where that is on the screen: a nameplate of one of the step's units, when one shows; else worked out. The game
--   places only one spot on the screen, the super-tracked one, and tells addons no camera. But that one spot, its
--   place in the world, yours and the zoom give the camera's turn and tilt (solve), and those place the others
--   (project). With the main marker off the screen, or at your feet, the way you face tells the camera's turn: it
--   keeps its offset to you, the right mouse button turns you both, and only a left-button look around on its own
--   loses it (aim). The tilt is then the last one known, so a marker can be too high or too low until the main one is
--   on the screen again.
--   The height of the ground is not known: each place counts as level with you.
-- 3.3.4 the Trail look: each marker has its step's number in it, and small dots join the ones on the screen in the
-- steps' order; the minimap shows the same places as diamonds with a line (MinimapPins.lua, owner "steps").
-- Nothing is super-tracked and no waypoint is set. db.stepMarkers (on);
-- db.stepMarkersAll (on): every mob of such a step is marked, off: one;
-- db.stepMarkersMain (on): the mobs of the main step get diamonds too.
-- db.dungeonMarks (on): in a dungeon or raid, the mobs of your quests (see questPlates); no guide needed.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local MARKS = 12 -- gold diamonds on the other mobs, at most
local MOST, RANGE, HERE = 4, 400, 2 -- markers; yards: the furthest, and "you are there" (hidden)
-- Speed (user: "I think this new feature is causing lag"): Questie is asked once for a quest's places, until what is
-- left to do changes; at most one step is looked up per look; each frame only reads what moves with the camera.
local EVERY, TEXT_KEEP, EMPTY_KEEP = 0.5, 5, 15 -- seconds: between looks; a step's text is kept; "no place" is kept
local TAKEN = 1.5 -- seconds: a small marker seen this long ago can still grow into the main one
local GAP, DOT_EVERY, DOTS = 30, 22, 8 -- pixels: a marker's room at a trail's end, between two dots; dots at most
local HEAD = 2 -- yards from the feet up to the point the camera turns about
local FOV_RULE = 0.6 -- the view's height angle is this share of the cameraFov setting (54 for 90)
local SIZE, LEAST = 0.88, 0.72 -- of the main marker's; far away it gets no smaller than this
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
-- (least: the nearest spot that is good enough, 8 yards when not given)
local function solve(dx, dy, u, v, zoom, least)
	local far = sqrt(dx * dx + dy * dy)
	if far < (least or 8) then return nil end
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
local slowPos, slowAt -- the map's answer, for a client that keeps UnitPosition secret: asked 20 times a second at most
local function me()
	local x, y, _, continent = try(UnitPosition, "player")
	if num(x) and num(y) and num(continent) then return continent, x, y end
	local now = GetTime()
	if not slowAt or now - slowAt >= 0.05 then slowAt = now; slowPos = api.playerWorldPos and api.playerWorldPos() end
	local p = slowPos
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
		-- an item to collect: where the item is. Its quest can be one you do not have yet, with other places (the item
		-- starts it, like Chen's Empty Keg).
		if e.tag == "collect" and num(e.id) and not e.textOnly and not over(e) and api.questieItemPoints then
			local points = api.questieItemPoints(e.id)
			if points then addAreas(out, points); quest = nil end
		end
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
local lookedAt, measuredAt = 0, -1 -- looks so far; the look the screen was last measured at
local active = false -- a guide with steps is followed, out in the world
local placeDirty = false -- the super-tracked spot changed: read it again before the next draw
local clock

-- how far a marker's text reaches to its right (its own units; read again for a new title only)
local function textWidth(slot)
	if not slot.wide then
		local title = slot.frame.title
		slot.wide = math.max(num(try(title.GetStringWidth, title)) or 0, 40)
	end
	return slot.wide * (slot.own or 1)
end
-- two markers at the same height, their texts right of them: do they run into each other
local function meet(x, wide, x2, wide2) return x - 20 < x2 + 20 + wide2 and x2 - 20 < x + 20 + wide end

local function setText(slot, key, text)
	if slot[key] ~= text then slot[key] = text; slot.frame[key]:SetText(text) end
end
-- on a nameplate: no text (user, image: it lay over the mob's name, which says the same)
local function setBare(slot, bare)
	if slot.bare == bare then return end
	slot.bare = bare
	slot.frame.title:SetShown(not bare)
	slot.frame.dist:SetShown(not bare)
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

-- 3.3.3 (user: "Do the game waypoints work in dungeons? If not, can our fake ones?", "Yes, add them"): the game gives
-- addons no place and no facing in a dungeon, and can keep the mobs' names secret. Nameplates still stand where the
-- mobs are, and the game itself says whether a unit is for one of your quests.
local function dungeonOn()
	return db and db.worldMarker ~= false and db.dungeonMarks ~= false and C_QuestLog.UnitIsRelatedToActiveQuest ~= nil
		and not (db.markerCombatHide == true and InCombatLockdown and InCombatLockdown())
end
local function inDungeon()
	if not IsInInstance then return false end
	local _, kind = IsInInstance()
	return kind == "party" or kind == "raid"
end
-- the quest mobs' nameplates { nameplate, unit }, and for /ftp marker: all nameplates, and the answers kept secret
local dungeonPick -- the one marked when only one is (db.stepMarkersAll off)
local function questPlates()
	local found, all, secret, pick = {}, 0, 0, nil
	local rare = api.rarePlateUnit and api.rarePlateUnit()
	for _, np in ipairs(C_NamePlate and try(C_NamePlate.GetNamePlates) or {}) do
		local unit = type(np) == "table" and not (np.IsForbidden and np:IsForbidden())
			and (np.namePlateUnitToken or (np.UnitFrame and np.UnitFrame.unit))
		if type(unit) == "string" and not isSecret(unit) and unit ~= rare then
			all = all + 1
			local mine = try(C_QuestLog.UnitIsRelatedToActiveQuest, unit)
			if isSecret(mine) then secret = secret + 1
			elseif mine then
				local dead, taken = UnitIsDead and try(UnitIsDead, unit), UnitIsTapDenied and try(UnitIsTapDenied, unit)
				local foe = true
				if UnitCanAttack then foe = try(UnitCanAttack, "player", unit) end
				if (isSecret(dead) or not dead) and (isSecret(taken) or not taken) and (isSecret(foe) or foe) then
					found[#found + 1] = { np, unit }
					if np == dungeonPick then pick = found[#found] end
				end
			end
		end
	end
	if db.stepMarkersAll == false then
		pick = pick or found[1]
		dungeonPick = pick and pick[1]
		found = { pick }
	end
	return found, all, secret
end

-- where it is now, for when its step becomes the main one (on a nameplate: at each look, as asking a frame for its
-- place makes the game lay it out)
local function remember(slot, x, y)
	local record = known[slot.step]
	if not record then return end
	if not x then x, y = centre(slot.frame) end
	if not x then return end
	local seen = record.seen or {}
	record.seen = seen
	seen.x, seen.y, seen.scale, seen.at = x, y, slot.scale or SIZE, GetTime()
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

local UNITS, MOBS = { "mobs", "unitscan", "targets" }, { "mobs", "unitscan" }
local function namesOf(step, fields)
	local names
	for _, e in ipairs(step.elements) do
		for _, field in ipairs(fields) do
			for _, name in ipairs(type(e[field]) == "table" and e[field] or {}) do
				if type(name) == "string" then names = names or {}; names[(name:gsub("^[%+%*]+", ""))] = true end
			end
		end
	end
	return names or false
end
-- The step's other mobs (user, image: "Why doesn't both mobs have a fake waypoint?", "mark every mob"): a diamond
-- and its beam (user: "Where's the lightbeam?"), no text, on each further nameplate of a unit the step names. One frame per nameplate, used again later.
local marks, spare, seenLook = {}, {}, 0 -- nameplate -> { frame, unit, look }
local function dropMark(np)
	local m = marks[np]
	if not m then return end
	marks[np] = nil
	hide(m)
	m.frame:ClearAllPoints()
	spare[#spare + 1] = m
end
local function markPlates(list)
	seenLook = seenLook + 1
	for i = 1, math.min(#list, MARKS) do
		local np, unit = list[i][1], list[i][2]
		local m = marks[np]
		if not m then
			m = table.remove(spare)
			if not m then
				m = { frame = api.newStepMarker() }
				m.frame.title:Hide(); m.frame.dist:Hide()
				m.frame:SetScale(SIZE)
			end
			marks[np] = m
			m.frame:SetPoint("BOTTOM", np, "TOP", 0, 22)
		end
		m.unit, m.look = unit, seenLook
		show(m)
	end
	for np, m in pairs(marks) do if m.look ~= seenLook then dropMark(np) end end
end
api.stepMarkerMarks = function() return marks end -- (tests)

-- the nameplate of a unit the step names (never the rare's, which has its own marker); plates: the ones
-- there are; more: gets the step's other ones
local function plateFor(record, step, plates, used, more)
	if #plates == 0 then return nil end
	if record.names == nil then record.names = namesOf(step, record.main and MOBS or UNITS) end
	local names = record.names
	if not names then return nil end
	local rare = api.rarePlateUnit and api.rarePlateUnit()
	local found, pick = {}, 1
	for _, np in ipairs(plates) do
		local unit = type(np) == "table" and not (np.IsForbidden and np:IsForbidden())
			and (np.namePlateUnitToken or (np.UnitFrame and np.UnitFrame.unit))
		if type(unit) == "string" and not isSecret(unit) and unit ~= rare and not used[np] then
			local name = try(UnitName, unit)
			local dead = UnitIsDead and try(UnitIsDead, unit)
			-- another player hit it first (a grey bar): it does not count for you (user, image: the mark was on that one)
			local taken = UnitIsTapDenied and try(UnitIsTapDenied, unit)
			if type(name) == "string" and not isSecret(name) and names[name] and (isSecret(dead) or not dead)
				and (isSecret(taken) or not taken) then
				found[#found + 1] = { np, unit }
				if record.plate == np then pick = #found end -- keep the one it is on
			end
		end
	end
	for i, f in ipairs(found) do
		used[f[1]] = true
		if i ~= pick then more[#more + 1] = f end
	end
	if found[pick] then return found[pick][1], found[pick][2] end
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

function api.stepMarkerMain(quest)
	local guide = root.objectives
	local steps = guide and guide.rxp and type(guide.rxp.RXPFrame) == "table" and guide.rxp.RXPFrame.activeSteps
	return type(steps) == "table" and mainStep(guide, steps, quest) or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The trail: the markers in their steps' order, joined by dots on the screen and by a line on the minimap
---------------------------------------------------------------------------------------------------------------------
local chain, chainN, mainLink = {}, 0, { main = true } -- the markers by step number: slots, and one for the main marker
local function link(entry, step)
	local n = type(step) == "table" and num(step.index)
	if not n then return end
	entry.number = n
	local at = chainN + 1
	while at > 1 and chain[at - 1].number > n do chain[at] = chain[at - 1]; at = at - 1 end
	chain[at] = entry
	chainN = chainN + 1
end

local dotFrame
local pieces = {} -- one per pair of markers: { its dots, shown = how many, ax, ay, bx, by }
local function hidePiece(p)
	if p.shown == 0 then return end
	for i = 1, p.shown do p[i]:Hide() end
	p.shown, p.ax = 0, nil
end
local function drawPiece(p, ax, ay, bx, by)
	if p.ax and abs(p.ax - ax) + abs(p.ay - ay) + abs(p.bx - bx) + abs(p.by - by) < 1 then return end
	p.ax, p.ay, p.bx, p.by = ax, ay, bx, by
	local dx, dy = bx - ax, by - ay
	local far = sqrt(dx * dx + dy * dy)
	local n = math.max(math.min(math.floor((far - 2 * GAP) / DOT_EVERY), DOTS), 0)
	local s = dotFrame.scale
	for i = 1, n do
		local d = p[i]
		if not d then
			d = dotFrame:CreateTexture(nil, "BACKGROUND")
			d:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleHD")
			d:SetVertexColor(0.914, 0.867, 0.761, 0.85)
			d:SetSize(5, 5)
			p[i] = d
		end
		local t = GAP / far + (1 - 2 * GAP / far) * (n > 1 and (i - 1) / (n - 1) or 0.5)
		d:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (ax + dx * t) / s, (ay + dy * t - far * 0.24 * t * (1 - t)) / s)
		if i > p.shown then d:Show() end
	end
	for i = n + 1, p.shown do p[i]:Hide() end
	p.shown = n
end
-- mx, my: the main marker on the screen (nil: not there)
local function drawTrail(mx, my)
	if chainN > 1 and not dotFrame then
		dotFrame = CreateFrame("Frame", nil, UIParent)
		dotFrame:SetFrameStrata("BACKGROUND")
		dotFrame:SetFrameLevel(0)
	end
	if dotFrame then dotFrame.scale = num(try(UIParent.GetEffectiveScale, UIParent)) or 1 end
	for i = 1, math.max(chainN - 1, #pieces) do
		local p = pieces[i]
		if not p then p = { shown = 0 }; pieces[i] = p end
		local a, b = i < chainN and chain[i], i < chainN and chain[i + 1]
		local ax, ay, bx, by
		if a then
			if a.main then ax, ay = mx, my else ax, ay = a.sx, a.sy end
			if b.main then bx, by = mx, my else bx, by = b.sx, b.sy end
		end
		if ax and bx then drawPiece(p, ax, ay, bx, by) else hidePiece(p) end
	end
end
api.stepMarkerTrail = function() return pieces end -- (tests)

local mapKey = ""
local PIN = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\MarkerDiamond"
local PIN_GLOW = { 1, 0.8, 0.38, 0.6 }
local function syncMinimap()
	if not api.minimapPinsSet then return end
	local key = ""
	for i = 1, chainN do
		local e = chain[i]
		local c, x, y
		if e.main then c, x, y = mainC, mainX, mainY elseif e.spot then c, x, y = e.spot[1], e.spot[2], e.spot[3] end
		e.c, e.x, e.y = c, x, y
		if c then key = key .. ("%d:%d:%.0f:%.0f:%s;"):format(e.number, c, x, y, e.main and "main" or e.title or "") end
	end
	if key == mapKey then return end
	mapKey = key
	local pins, lines, last = {}, {}, nil
	for i = 1, chainN do
		local e = chain[i]
		if e.c then
			local words = not e.main and e.title and e.title:gsub("\n", " ")
			pins[#pins + 1] = { c = e.c, x = e.x, y = e.y, tex = PIN, size = e.main and 18 or 12, float = true,
				glow = e.main and PIN_GLOW or nil, tip = "Step " .. e.number .. (words and (": " .. words) or "") }
			if last and last.c == e.c then
				lines[#lines + 1] = { c = e.c, x1 = last.x, y1 = last.y, x2 = e.x, y2 = e.y, soft = true }
			end
			last = e
		end
	end
	api.minimapPinsSet("steps", pins)
	if api.minimapLinesSet then api.minimapLinesSet(lines, "steps") end
end

local pending = false -- a step was left for the next look
local function look()
	count, chainN = 0, 0
	pending = false
	local more = {}
	active = false
	lookedAt = lookedAt + 1
	local mainMobs, mainPlates, mainUsed
	local guide = root.objectives
	local rxp = guide and guide.rxp
	local steps = rxp and type(rxp.RXPFrame) == "table" and rxp.RXPFrame.activeSteps
	mainC = nil
	if on() and type(steps) == "table" and #steps > 0 and guide.summarizeStep and not (IsInInstance and (IsInInstance())) then
		active = true
		local quest
		quest, mainC, mainX, mainY = mainPlace()
		local main = mainStep(guide, steps, quest)
		if mainC then link(mainLink, main) end
		local c, x, y = me()
		local used, now, asked = {}, GetTime(), false
		local plates = C_NamePlate and try(C_NamePlate.GetNamePlates) or {}
		if api.worldMarkerPlate and api.worldMarkerPlate() then used[api.worldMarkerPlate()] = true end
		if main and db.stepMarkersMain ~= false and main.active and type(main.elements) == "table" and isOpen(main) then
			mainMobs, mainPlates, mainUsed = main, plates, used
		end
		for _, step in ipairs(steps) do
			if count >= MOST then break end
			local shown = step ~= main and step.active and not step.hidewindow and not step.hidetip
				and type(step.elements) == "table" and isOpen(step)
			if shown and c then
				local record = known[step]
				local state = stateOf(step)
				if not record then record = { places = {} }; known[step] = record end
				if record.main then record.main, record.names, record.plate = nil, nil, nil end
				local new = record.state ~= state
				if asked and new then pending = true end
				if not asked and (new or #record.places == 0 and now - record.at > EMPTY_KEEP) then
					asked = true -- (the other steps: at the next looks)
					local ok, places = pcall(placesOf, step)
					record.at, record.state, record.places, record.textAt = now, state, ok and places or {}, nil
					record.spot = nil -- (the old place may be done)
				end
				local spot, yards = nearest(record, c, x, y)
				if spot and yards > RANGE then spot = nil end
				local plate, unit = plateFor(record, step, plates, used, more)
				record.plate = plate
				local title
				if spot or plate then
					if not record.textAt or now - record.textAt > TEXT_KEEP then
						record.textAt, record.names = now, nil -- (RestedXP can fill in a name later)
						record.title = guide.summarizeStep(step)
					end
					title = record.title
				end
				if title then
					count = count + 1
					local slot = slots[count] or {}
					slots[count] = slot
					if not slot.frame then slot.frame = api.newStepMarker() end
					if slot.step ~= step then hide(slot) end -- (another step: it pops in again)
					slot.step, slot.spot, slot.plate, slot.unit = step, spot, plate, unit
					if slot.title ~= title then slot.wide = nil end
					setText(slot, "title", title)
					if slot.frame.SetNumber then slot.frame:SetNumber(num(step.index)) end
					link(slot, step)
					if slot.shown and slot.bare then remember(slot) end
				end
			end
		end
	end
	if inDungeon() and dungeonOn() then
		active = true
		more = questPlates()
	end
	if db.stepMarkersAll == false and not (inDungeon() and dungeonOn()) then more = {} end -- (user: "Add an option to mark all or one")
	-- the main step's mobs (user: "mark main step mobs too"): after the others, so a mob of both keeps its beam
	if mainMobs then
		local record = known[mainMobs]
		if not record then record = { places = {} }; known[mainMobs] = record end
		if not record.main then record.main, record.names, record.plate = true, nil, nil end
		if not record.namesAt or GetTime() - record.namesAt > TEXT_KEEP then record.namesAt, record.names = GetTime(), nil end
		local others = {}
		local plate, unit = plateFor(record, mainMobs, mainPlates, mainUsed, others)
		record.plate = plate
		if plate then table.insert(more, 1, { plate, unit }) end -- (first, so a big camp never leaves it out)
		if db.stepMarkersAll ~= false then for _, o in ipairs(others) do more[#more + 1] = o end end
	end
	for i = count + 1, #slots do hide(slots[i]); slots[i].step, slots[i].plate, slots[i].spot = nil, nil, nil end
	markPlates(more)
	for i = chainN + 1, #chain do chain[i] = nil end
	syncMinimap()
	clock:SetShown(count > 0)
	if count == 0 then drawTrail() end
end

-- the screen's middle, the focal length, and the world's width and height on the screen: read at each look only
local screen = {}
local function measure()
	screen.cx = nil
	if not WorldFrame then return end
	local cx, cy, scale = centre(WorldFrame)
	local w, h = num(try(WorldFrame.GetWidth, WorldFrame)), num(try(WorldFrame.GetHeight, WorldFrame))
	if not (cx and w and h) then return end
	w, h = w * scale, h * scale
	local fov = tonumber(try((C_CVar and C_CVar.GetCVar) or GetCVar, "cameraFov")) or 90
	screen.cx, screen.cy, screen.w, screen.h = cx, cy, w, h
	screen.focal = h / 2 / math.tan(math.rad(fov * FOV_RULE) / 2)
end

-- the camera now, from the main spot: its turn and tilt, and where the main marker is on the screen
local aimOffset, aimTilt, aimFrom = 0, -0.3, "none" -- (after a loading screen the camera is right behind you)
local aimRough = false -- the offset is from a main marker close by: taken again until there is a better one
local function camera(c, x, y, zoom)
	if not mainC or mainC ~= c or not C_Navigation then return nil end
	local nav = try(C_Navigation.GetFrame)
	if not nav or try(C_Navigation.WasClampedToScreen) then return nil end
	if C_Navigation.HasValidScreenPosition and try(C_Navigation.HasValidScreenPosition) == false then return nil end
	local dx, dy = mainX - x, mainY - y
	-- the game's own yards must agree that this is the place
	local yards = num(try(C_Navigation.GetDistance))
	local far = sqrt(dx * dx + dy * dy)
	if yards and abs(yards - far) > 12 + far * 0.1 then return nil end
	local nx, ny = centre(nav)
	if not nx then return nil end
	local u, v = (nx - screen.cx) / screen.focal, (ny - screen.cy) / screen.focal
	local turn, tilt = solve(dx, dy, u, v, zoom)
	if not turn and (aimRough or not aimOffset) then
		-- (user, image: no marker over Chen's Empty Keg, the main one 5 yards away) too close to be exact, but the
		-- camera's turn is not known otherwise: better a little off than none. Its tilt is no good from there.
		local facing, rough = num(try(GetPlayerFacing)), solve(dx, dy, u, v, zoom, 3)
		if facing and rough then aimOffset, aimRough = rough - facing, true end
	end
	return turn, tilt, nx, ny
end

-- the camera without the main spot: your own facing and the camera's offset to it
local function aim(turn, tilt)
	local facing = num(try(GetPlayerFacing))
	if turn then
		aimTilt, aimFrom = tilt, "main marker"
		if facing then aimOffset, aimRough = turn - facing, false end
		return turn, tilt
	end
	aimFrom = "none"
	if try(IsMouselooking) then
		if try(IsMouseButtonDown, "RightButton") then aimOffset, aimRough = 0, false
		elseif try(IsMouseButtonDown, "LeftButton") and not aimRough then aimOffset = nil end
	end
	if not (facing and aimOffset) then return nil end
	aimFrom = "facing"
	return facing + aimOffset, aimTilt
end

local function draw(_, elapsed)
	local c, x, y = me()
	if placeDirty then placeDirty = false; mainC = nil; local _; _, mainC, mainX, mainY = mainPlace() end
	if not screen.cx or lookedAt ~= measuredAt then measuredAt = lookedAt; measure() end
	local cx, cy, focal, w, h = screen.cx, screen.cy, screen.focal, screen.w, screen.h
	local turn, tilt, nx, ny
	local zoom = num(try(GetCameraZoom)) or 0
	if c and cx then
		turn, tilt, nx, ny = camera(c, x, y, zoom)
		turn, tilt = aim(turn, tilt)
	end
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
				f:SetPoint("BOTTOM", plate, "TOP", 0, 22) -- (above the name)
				slot.scale = SIZE
			end
			setBare(slot, true)
			show(slot)
		elseif yards and turn and yards > HERE then
			local u, v = project(slot.spot[2] - x, slot.spot[3] - y, turn, tilt, zoom)
			local sx, sy = u and cx + u * focal, u and cy + v * focal
			if sx and abs(sx - cx) < w / 2 - 20 and abs(sy - cy) < h / 2 - 20 then
				-- clear of the main marker and the ones before it: a step up, taken softly
				local lift = 0
				-- (its text is under it, 90 pixels to each side)
				local wide = textWidth(slot)
				if nx and sx - 20 < nx + 90 and nx - 90 < sx + 20 + wide and sy - ny < 62 and ny - sy < 80 then lift = ny + 62 - sy end
				for j = 1, i - 1 do
					local o = slots[j]
					if o.sx and meet(sx, wide, o.sx, textWidth(o)) and abs(sy + lift - o.sy) < 56 then lift = o.sy + 56 - sy end
				end
				slot.lift = slot.shown and slot.lift and slot.lift + (lift - slot.lift) * math.min(1, (elapsed or 1) * 8) or lift
				slot.sx, slot.sy = sx, sy + lift
				local scale = math.max(LEAST, SIZE * api.worldMarkerScale(yards))
				if not slot.scale or abs(slot.scale - scale) > 0.01 then slot.scale = scale; f:SetScale(scale); slot.on = nil end
				local own = num(try(f.GetEffectiveScale, f)) or 1
				slot.own = own
				local px, py = sx / own, (sy + slot.lift) / own
				if slot.on ~= "screen" or abs(px - slot.px) > 0.2 or abs(py - slot.py) > 0.2 then
					if slot.on ~= "screen" then f:ClearAllPoints() end
					slot.on, slot.px, slot.py = "screen", px, py
					f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", px, py)
				end
				setBare(slot, false)
				remember(slot, sx, sy + slot.lift)
				setText(slot, "dist", math.floor(yards + 0.5) .. " yds")
				show(slot)
			else
				hide(slot)
			end
		else
			hide(slot)
		end
	end
	if api.worldMarkerPlate and api.worldMarkerPlate() then nx = nil end -- (it stands over a nameplate, not on its spot)
	drawTrail(nx, ny)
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
-- /ftp marker: what each shown step got, and why one has no marker
function api.stepMarkerReport(say)
	if not clock or clock.dead then say("small step markers: " .. (clock and "stopped by an error" or "not on this client")) return end
	if inDungeon() then
		if not dungeonOn() then say("quest mobs in dungeons: off, or not on this client") return end
		local found, all, secret = questPlates()
		say(("quest mobs in dungeons: %d marked, of %d nameplates; the game kept its answer secret for %d"):format(#found, all, secret))
		return
	end
	local guide = root.objectives
	local steps = guide and guide.rxp and type(guide.rxp.RXPFrame) == "table" and guide.rxp.RXPFrame.activeSteps
	if not on() or type(steps) ~= "table" then say("small step markers: off, or no RestedXP guide") return end
	api.refreshStepMarkers()
	local quest, pc, px, py = mainPlace()
	local c, x, y = me()
	local yards = C_Navigation and num(try(C_Navigation.GetDistance))
	say(("small step markers: %d; the camera from: %s; main spot %s yd by the map, %s yd by the game; offset %s, tilt %.2f, zoom %s")
		:format(count, aimFrom, pc and pc == c and tostring(math.floor(sqrt((px - x) ^ 2 + (py - y) ^ 2) + 0.5)) or "?",
		yards and tostring(math.floor(yards + 0.5)) or "?", aimOffset and ("%.2f"):format(aimOffset) or "lost", aimTilt,
		tostring(num(try(GetCameraZoom)))))
	local main = mainStep(guide, steps, quest)
	for _, step in ipairs(steps) do
		if type(step.elements) == "table" then
			local record, text = known[step], nil
			if step == main then text = "the main marker"
			elseif not step.active or step.hidewindow or step.hidetip then text = "not shown in the guide"
			elseif not isOpen(step) then text = "nothing left to do"
			elseif not record then text = "not looked up (a dungeon, too many steps, or your place is not known)"
			elseif record.plate then text = "on a nameplate"
			elseif not record.spot then text = "no place known"
			else
				local far = math.floor(sqrt((record.spot[2] - x) ^ 2 + (record.spot[3] - y) ^ 2) + 0.5)
				text = ("%d places, the nearest %d yds"):format(#record.places, far)
				if far > RANGE then text = text .. " (too far)" end
				for i = 1, count do
					if slots[i].step == step then text = text .. (slots[i].shown and ", shown" or ", not on the screen") end
				end
			end
			say(("  step %s: %s"):format(tostring(step.index), text))
		end
	end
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
		for _, m in pairs(marks) do hide(m) end
		for _, p in ipairs(pieces) do hidePiece(p) end
		if api.minimapPinsSet then api.minimapPinsSet("steps", nil) end
		if api.minimapLinesSet then api.minimapLinesSet(nil, "steps") end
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
	local events = CreateFrame("Frame")
	for _, e in ipairs({ "USER_WAYPOINT_UPDATED", "SUPER_TRACKING_CHANGED" }) do pcall(events.RegisterEvent, events, e) end
	-- a nameplate that goes loses its marker at once; a new one is looked at a moment later (many come together)
	for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do pcall(events.RegisterEvent, events, e) end
	-- a step was done or begun, or the waypoint moved: look right away, and again until each new step was looked up
	local queued = false
	local function soonLook(wait)
		if queued or not on() then return end
		queued = true
		C_Timer.After(wait, function()
			queued = false
			api.refreshStepMarkers()
			if pending then soonLook(0.05) end
		end)
	end
	local guide = root.objectives
	if guide and guide.onStepChange then
		guide.onStepChange(function()
			if api.refreshWorldMarker then api.refreshWorldMarker() end
			soonLook(0)
		end)
	end
	local soon = false
	events:SetScript("OnEvent", function(_, event, unit)
		if event == "NAME_PLATE_UNIT_REMOVED" then
			if isSecret(unit) then return end
			for np, m in pairs(marks) do if m.unit == unit then dropMark(np) end end
		elseif event == "NAME_PLATE_UNIT_ADDED" then
			if soon or not active or not (on() or dungeonOn()) then return end
			soon = true
			C_Timer.After(0.15, function() soon = false; api.refreshStepMarkers() end)
		else
			placeDirty = true
			soonLook(0)
		end
	end)
	C_Timer.NewTicker(EVERY, ftpTimed("Tracker/StepMarkers", function() api.refreshStepMarkers() end))
end
