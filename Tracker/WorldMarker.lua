-- 3.1 World marker (Settings > Helpers > On screen). The idea comes from Questline (a marker on the game's navigation
-- frame); the code is our own. The game puts a frame where the super-tracked target stands in the world
-- (C_Navigation.GetFrame; NAVIGATION_FRAME_CREATED / _DESTROYED). We hang a label on it: the quest's name, its next
-- objective (or "Turn in"), the distance (C_Navigation.GetDistance, yards) and a thin light beam above the spot.
-- 3.2 new look (user: "more polished and good looking", ideas from a reference picture; our own art from
-- tests/make_marker.py): a gold diamond on the spot ("?" in it to turn in, a gem to go there), a soft glow that
-- breathes, a light beam up from it with a spark running up, and the text under it. It grows as you come closer, comes
-- in with a short pop when the target changes, fades while the mouse is over it, and its beam dims when you are there.
-- While it shows, the game's own icon and yards on that spot are made see-through (no double icon); at the screen
-- edge (the target is behind you) ours hides and the game's edge arrow shows.
--   db.worldMarker      (on)  the marker
--   db.markerCombatHide (off) hidden in combat (3.2.2: off by default, user: "Waypoints should show in combat")
--   db.markerAuto       (off) the nearest quest in the log becomes the super-tracked one by itself
--                             (C_QuestLog.GetDistanceSqToQuest). A quest you picked yourself (the map, the tracker, the
--                             focus) or a map waypoint is kept until it is done or leaves the log. Never in combat: a
--                             super-track change in combat makes the map's protected pins refresh.
-- All of C_Navigation / C_SuperTrack is checked before use and called in pcall.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function opt(key) return db and db[key] ~= false end
local function optOn(key) return db and db[key] == true end
local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
	return nil
end
local function inCombat() return InCombatLockdown and InCombatLockdown() end

local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local GOLD, BLUE = { 1, 0.80, 0.35 }, { 0.55, 0.78, 1 }
-- 3.2.2 (user: "this one is silver, with a star icon"): the rare marker (Rares.lua)
local SILVER = { 0.84, 0.88, 0.95 }
local ICON, SMALL = 44, 34 -- the diamond's size at scale 1: the main marker's, and a rare's or another step's
-- 3.3.4 the Trail look: the yards are the big line, then the name and what to do; on the way to a RestedXP step its
-- number stands in the diamond (the arrow, the minimap and the other steps' diamonds show the same numbers)
local BIG = 2.1 -- the yards, times the small text

-- an animation, set up only where the client has the calls (each one in pcall)
local function call(obj, method, ...)
	local fn = obj and obj[method]
	if type(fn) == "function" then pcall(fn, obj, ...) end
end
local function newAnim(group, kind)
	local ok, a = pcall(group.CreateAnimation, group, kind)
	return ok and a or nil
end

local marker
-- one marker frame (name: its global name, or nil); the world marker and the rare markers (Rares.lua) use it
local function make(name, size)
	local ICON = size or ICON
	local m = CreateFrame("Frame", name, UIParent)
	m:SetSize(ICON, ICON)
	m:SetFrameStrata("BACKGROUND")
	-- body: everything we draw; its alpha is the hover fade and the pop in, the m's own alpha is shown or hidden
	local body = CreateFrame("Frame", nil, m)
	body:SetAllPoints(m)
	m.body = body

	m.beam = body:CreateTexture(nil, "BACKGROUND")
	m.beam:SetTexture(TEX .. "MarkerBeam")
	m.beam:SetBlendMode("ADD")
	m.beam:SetSize(24, 230)
	m.beam:SetPoint("BOTTOM", body, "CENTER", 0, 0)
	m.spark = body:CreateTexture(nil, "BACKGROUND", nil, 1)
	m.spark:SetTexture(TEX .. "MarkerGlow")
	m.spark:SetBlendMode("ADD")
	m.spark:SetSize(12, 28)
	m.spark:SetPoint("BOTTOM", body, "CENTER", 0, 10)
	m.glow = body:CreateTexture(nil, "BORDER")
	m.glow:SetTexture(TEX .. "MarkerGlow")
	m.glow:SetBlendMode("ADD")
	m.glow:SetSize(ICON * 2.2, ICON * 2.2)
	m.glow:SetPoint("CENTER")
	m.diamond = body:CreateTexture(nil, "ARTWORK")
	m.diamond:SetTexture(TEX .. "MarkerDiamond")
	m.diamond:SetSize(ICON, ICON)
	m.diamond:SetPoint("CENTER")
	m.gem = body:CreateTexture(nil, "OVERLAY")
	m.gem:SetTexture(TEX .. "MarkerGem")
	m.gem:SetSize(ICON * 0.4, ICON * 0.4)
	m.gem:SetPoint("CENTER")
	-- 3.2.2 (user: "The ? is misaligned"): the game's own turn-in "?" icon, centred on the diamond. A "?" letter sat off
	-- the middle (a font's letter has uneven space round it); the map pins use this icon for turn-ins too
	m.mark = body:CreateTexture(nil, "OVERLAY")
	-- 3.2.2 (user: "The waypoint's icon still isn't centered"): the game's icon has its "?" off the middle of its own
	-- picture; ours (Textures/MarkerQuestion.tga, tests/make_marker.py) is drawn with the "?" in the exact middle
	m.mark:SetTexture(TEX .. "MarkerQuestion")
	m.mark:SetSize(ICON * 0.55, ICON * 0.55)
	m.mark:SetPoint("CENTER", m.diamond, "CENTER", 0, 0)
	m.number = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	m.number:SetPoint("CENTER", m.diamond, "CENTER", 0, 0)
	m.number:SetTextColor(1, 0.94, 0.77)
	m.number:SetShadowOffset(1, -1)
	m.number:Hide()
	m.size = ICON
	m.star = body:CreateTexture(nil, "OVERLAY")
	m.star:SetTexture(TEX .. "SilverStar")
	m.star:SetSize(ICON * 0.56, ICON * 0.56)
	m.star:SetPoint("CENTER", m.diamond, "CENTER", 0, 0)
	m.star:Hide()

	m.title = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	m.title:SetPoint("TOP", m.diamond, "BOTTOM", 0, -4)
	m.title:SetTextColor(1, 0.82, 0.25)
	m.title:SetShadowOffset(1, -1)
	m.goal = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.goal:SetPoint("TOP", m.title, "BOTTOM", 0, -2)
	m.goal:SetTextColor(0.92, 0.88, 0.80)
	m.goal:SetShadowOffset(1, -1)
	m.dist = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.dist:SetPoint("TOP", m.goal, "BOTTOM", 0, -2)
	m.dist:SetTextColor(0.72, 0.72, 0.72)
	m.dist:SetShadowOffset(1, -1)

	-- the glow breathes, a spark runs up the beam
	local pulse = body.CreateAnimationGroup and body:CreateAnimationGroup()
	if pulse then
		call(pulse, "SetLooping", "BOUNCE")
		local a = newAnim(pulse, "Alpha")
		if a then call(a, "SetFromAlpha", 0.45); call(a, "SetToAlpha", 0.9); call(a, "SetDuration", 1.4); call(a, "SetSmoothing", "IN_OUT") end
		call(pulse, "SetTarget", m.glow)
		if a then call(a, "SetTarget", m.glow) end
		call(pulse, "Play")
	end
	local run = body.CreateAnimationGroup and body:CreateAnimationGroup()
	if run then
		call(run, "SetLooping", "REPEAT")
		local t = newAnim(run, "Translation")
		if t then call(t, "SetOffset", 0, 170); call(t, "SetDuration", 2.4); call(t, "SetTarget", m.spark) end
		local fadeIn = newAnim(run, "Alpha")
		if fadeIn then call(fadeIn, "SetFromAlpha", 0); call(fadeIn, "SetToAlpha", 0.8); call(fadeIn, "SetDuration", 0.5); call(fadeIn, "SetTarget", m.spark) end
		local fadeOut = newAnim(run, "Alpha")
		if fadeOut then call(fadeOut, "SetFromAlpha", 0.8); call(fadeOut, "SetToAlpha", 0); call(fadeOut, "SetStartDelay", 1.4)
			call(fadeOut, "SetDuration", 1.0); call(fadeOut, "SetTarget", m.spark) end
		call(run, "Play")
		m.run = run
	end
	-- the pop in: the diamond comes in big and settles (the body fades in with it, in update)
	local pop = body.CreateAnimationGroup and body:CreateAnimationGroup()
	if pop then
		local s = newAnim(pop, "Scale")
		if s then
			call(s, "SetTarget", m.diamond)
			if s.SetScaleFrom then call(s, "SetScaleFrom", 1.8, 1.8); call(s, "SetScaleTo", 1, 1)
			else call(s, "SetFromScale", 1.8, 1.8); call(s, "SetToScale", 1, 1) end
			call(s, "SetDuration", 0.35); call(s, "SetSmoothing", "OUT")
		end
		m.pop = pop
	end
	m:Hide()
	return m
end
local function build()
	if marker then return marker end
	marker = make("RXPFTWorldMarker")
	local m = marker
	if api.trail then api.trail.big(m.dist, BIG) end
	m.dist:ClearAllPoints()
	m.dist:SetPoint("TOP", m.diamond, "BOTTOM", 0, -2)
	m.title:ClearAllPoints()
	m.title:SetPoint("TOP", m.dist, "BOTTOM", 0, -1)
	return marker
end

-- gold for quests (a "?" to turn in, a gem to go there), blue for a map waypoint, silver with a star for a rare
local function setKindOn(m, kind)
	if m.kind == kind then return end
	m.kind = kind
	local rare = kind == "rare"
	local c = kind == "waypoint" and BLUE or rare and SILVER or GOLD
	m.beam:SetVertexColor(c[1], c[2], c[3], 0.9)
	m.spark:SetVertexColor(c[1], c[2], c[3], 1)
	m.glow:SetVertexColor(c[1], c[2], c[3], 1)
	if kind == "waypoint" then m.gem:SetVertexColor(0.65, 0.85, 1) else m.gem:SetVertexColor(1, 1, 1) end
	-- the gold diamond made silver: no colour, then a cool light tint
	if m.diamond.SetDesaturated then m.diamond:SetDesaturated(rare) end
	if rare then m.diamond:SetVertexColor(1, 1, 1.08) else m.diamond:SetVertexColor(1, 1, 1) end
	m.gem:SetShown(kind ~= "turnin" and not rare and not m.numbered)
	m.mark:SetShown(kind == "turnin")
	m.star:SetShown(rare)
	if kind == "waypoint" then m.title:SetTextColor(0.7, 0.88, 1)
	elseif rare then m.title:SetTextColor(0.9, 0.92, 0.97)
	else m.title:SetTextColor(1, 0.82, 0.25) end
end
local function setKind(kind) setKindOn(marker, kind) end
-- a step's number in the diamond, in place of the gem (nil: the gem again); a turn-in keeps its "?"
local function setNumberOn(m, n)
	if m.kind == "turnin" or m.kind == "rare" then n = nil end
	if m.numbered == n then return end
	m.numbered = n
	m.number:SetShown(n ~= nil)
	m.gem:SetShown(n == nil and m.kind ~= "turnin" and m.kind ~= "rare")
	if not n then return end
	local text = tostring(n)
	local file = m.number:GetFont()
	if file then m.number:SetFont(file, m.size * (#text > 2 and 0.25 or #text > 1 and 0.32 or 0.38), "") end
	m.number:SetText(text)
end
api.worldMarkerKind = function() return marker and marker.kind end -- (tests)

-- 3.2.2 (user: "Can it be a fake waypoint?", picked A): a marker in the silver rare look, for Rares.lua to put on a
-- rare's nameplate. Only the diamond, its star, the glow and the beam: the nameplate already shows the name.
function api.newRareMarker()
	local m = make(nil, SMALL)
	setKindOn(m, "rare")
	m.title:Hide(); m.goal:Hide(); m.dist:Hide()
	m:SetScale(0.8)
	m:SetAlpha(1)
	return m
end

-- 3.3.2 (StepMarkers.lua): a smaller gold marker for a RestedXP step that is not the tracked one. With its light beam
-- (user, image: "It isn't that noticeable like the main game one is"), shorter than the main one's.
function api.newStepMarker()
	local m = make(nil, SMALL)
	setKindOn(m, "quest")
	m.goal:SetText("")
	-- its name and yards stand right of it: the trail to the next one runs under it
	m.title:ClearAllPoints()
	m.title:SetPoint("BOTTOMLEFT", m.diamond, "RIGHT", 5, 0)
	m.title:SetJustifyH("LEFT")
	m.dist:ClearAllPoints()
	m.dist:SetPoint("TOPLEFT", m.diamond, "RIGHT", 5, -1)
	m.dist:SetTextColor(0.949, 0.902, 0.784)
	m.SetNumber = setNumberOn
	m.beam:SetSize(22, 170)
	m.spark:Hide() -- (it runs as high as the main beam)
	call(m.run, "Stop")
	m:SetAlpha(1)
	return m
end

-- The game's own icon and yards on the spot: see-through while ours shows there, back when ours is gone.
local gameHidden = false
local function gameParts(hide)
	local f = SuperTrackedFrame
	if type(f) ~= "table" then return end
	local want = hide and 0 or 1
	for _, key in ipairs({ "Icon", "DistanceText", "Time" }) do
		local part = f[key]
		if type(part) == "table" and part.SetAlpha and (not part.GetAlpha or part:GetAlpha() ~= want) then
			pcall(part.SetAlpha, part, want)
		end
	end
	gameHidden = hide
end
-- 3.2.4 (user: "Waypoints shouldn't show in battlegrounds"): in a battleground or an arena, the game's own waypoint
-- (its icon, yards, time and the edge arrow) is see-through too, not only ours
local pvpHidden = false
local function gameAll(hide)
	local f = SuperTrackedFrame
	if type(f) ~= "table" then return end
	if pvpHidden ~= hide then
		pvpHidden = hide
		local arrow = f.Arrow
		if type(arrow) == "table" and arrow.SetAlpha then pcall(arrow.SetAlpha, arrow, hide and 0 or 1) end
	end
	gameParts(hide) -- (it sets only what differs)
end
local function inPvp()
	if not IsInInstance then return false end
	local _, kind = IsInInstance()
	return kind == "pvp" or kind == "arena"
end
api.worldMarkerInPvp = inPvp -- (tests)

-- the super-tracked quest's next objective, or "Turn in"
local function goalOf(questID)
	if C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) then return "Turn in", "turnin" end
	local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(questID)
	if not (index and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard) then return "", "quest" end
	for j = 1, GetNumQuestLeaderBoards(index) or 0 do
		local text, _, finished = GetQuestLogLeaderBoard(j, index)
		if not finished and type(text) == "string" and not isSecret(text) then return text, "quest" end
	end
	return "", "quest"
end

local function target()
	local quest = C_SuperTrack and try(C_SuperTrack.GetSuperTrackedQuestID)
	if quest and quest > 0 then
		local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(quest)
		if type(title) == "string" and not isSecret(title) then
			local goal, kind = goalOf(quest)
			return title, goal, kind, quest
		end
	end
	if C_SuperTrack and try(C_SuperTrack.IsSuperTrackingUserWaypoint) then
		-- 3.3.2: on the way to a RestedXP step, what the step wants (Objectives/rxp/Summary.lua)
		-- late: the pin still stands at the step before
		local title, goal, late = try(root.objectives and root.objectives.waypointSummary)
		return title or "Waypoint", goal or "", title and "step" or "waypoint", nil, not title and late == true
	end
	return nil
end

-- the number of the RestedXP step the marker stands for (StepMarkers.lua finds the step of a super-tracked quest)
local function stepNumber(quest)
	local step
	if quest then step = api.stepMarkerMain and api.stepMarkerMain(quest)
	else step = try(root.objectives and root.objectives.waypointStep) end
	local n = type(step) == "table" and step.index
	return type(n) == "number" and n or nil
end

-- bigger when close: 1.15 at 20 yards and under, down to 0.7 at 420 yards and more
local function scaleFor(yards)
	if not yards then return 0.9 end
	return math.max(0.7, math.min(1.15, 1.15 - (yards - 20) / 400 * 0.45))
end

api.worldMarkerScale = scaleFor

-- 3.1.1 speed: the clock runs only while the marker can show (switch on, a navigation frame, not hidden by combat).
-- Each tick only changes what changed: the anchor when the navigation frame is new, a text when it differs. The quest
-- name and next step are read again only after a quest log or super-track change, or every 0.5 s.
local TICK, TEXT_EVERY = 0.05, 0.5
local clock, anchoredTo
local shownText = {}
local textDirty, sinceText = true, 0
local shownTitle
local function setText(fs, key, text)
	if shownText[key] ~= text then shownText[key] = text; fs:SetText(text) end
end
local function hideMarker()
	if marker then marker.grow = nil end
	if marker and marker:GetAlpha() ~= 0 then marker:SetAlpha(0) end
	if gameHidden then gameParts(false) end
end
-- the game's yards are 0 (or none) but you are not at the quest: our own distance (Questie's spawns, the map
-- markers) says where it is; with no place known at all it counts as not here
local function noPlace(yards, quest)
	if yards and yards >= 0.5 then return false end
	if not quest then return yards == nil end
	local me = api.playerWorldPos and api.playerWorldPos()
	local d = me and api.questDirection and try(api.questDirection, quest, me)
	return not (type(d) == "number" and d < 15)
end
api.worldMarkerNoPlace = noPlace -- (tests)
-- 3.2.6 (user, image: the diamond over "Chronalis", on its name: "Move waypoints higher on units, so it doesn't
-- overlap their name"): the target stands on a unit when a nameplate is at the spot. The marker then sits above that
-- nameplate (its name in it), with the text under the diamond above it too. With no nameplate at the spot it stays on
-- the spot. Positions are compared in screen pixels (GetCenter times GetEffectiveScale); secret values: no plate.
local PLATE_EVERY = 0.2
local sincePlate, platePick = PLATE_EVERY, nil
local function screenRect(f)
	local ok, x, y = pcall(f.GetCenter, f)
	if not ok or type(x) ~= "number" or type(y) ~= "number" or isSecret(x) or isSecret(y) then return nil end
	local ok2, w, h = pcall(function() return f:GetWidth(), f:GetHeight() end)
	local ok3, s = pcall(f.GetEffectiveScale, f)
	if not ok2 or not ok3 or type(w) ~= "number" or type(h) ~= "number" or type(s) ~= "number"
		or isSecret(w) or isSecret(h) or isSecret(s) then return nil end
	return x * s, y * s, w * s, h * s
end
local function plateAt(nav)
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil end
	local nx, ny = screenRect(nav)
	if not nx then return nil end
	local list = try(C_NamePlate.GetNamePlates)
	if type(list) ~= "table" then return nil end
	local best, bestD
	for _, np in ipairs(list) do
		local x, y, w, h = screenRect(np)
		-- the spot is on the plate, or up to 120 px under it (the unit's body under its name), not far above it
		if x and math.abs(nx - x) <= w / 2 + 24 and ny <= y + h / 2 + 30 and ny >= y - h / 2 - 120 then
			local d = math.abs(nx - x) + math.abs(ny - y)
			if not bestD or d < bestD then best, bestD = np, d end
		end
	end
	return best
end
api.worldMarkerPlateAt = plateAt -- (tests)
api.worldMarkerPlate = function() return platePick end
-- the text's height under the diamond, in the marker's own units
local function textDrop()
	local h = 6
	for _, fs in ipairs({ marker.dist, marker.title, marker.goal }) do
		local ok, v = pcall(fs.GetStringHeight, fs)
		if ok and type(v) == "number" and not isSecret(v) and v > 0 then h = h + v + 2 end
	end
	return h
end
-- 3.2.2 (user, image: "The Last Element" marker under the floor on The Molten Span, outside Blackrock Depths): the
-- quest's open objectives are all inside a dungeon (Questie.lua api.questieActionPoints: an empty list) and you are
-- not in one. The game puts its spot inside the dungeon, under or above where you stand: ours hides, the game's own
-- arrow shows the way.
-- the game's own next spot for the quest: its map and that map's type (nil when the game has none)
local function waypointMap(quest)
	if not (C_QuestLog and C_QuestLog.GetNextWaypoint and C_Map and C_Map.GetMapInfo) then return nil end
	local map = try(C_QuestLog.GetNextWaypoint, quest)
	if type(map) ~= "number" or isSecret(map) then return nil end
	local ok, info = pcall(C_Map.GetMapInfo, map)
	return map, ok and type(info) == "table" and info.mapType or nil
end
local function onlyInDungeon(quest)
	if not quest or quest <= 0 then return false end
	local inside = IsInInstance and select(1, IsInInstance())
	if inside then return false end
	-- the game's own check (no Questie needed): its next spot is on a dungeon map and you are outside
	local _, t = waypointMap(quest)
	local enum = Enum and Enum.UIMapType
	if type(t) == "number" and enum and enum.Dungeon and t >= enum.Dungeon then return true end
	if not api.questieActionPoints then return false end
	local pts = try(api.questieActionPoints, quest)
	return type(pts) == "table" and #pts == 0
end
api.worldMarkerOnlyInDungeon = onlyInDungeon -- (tests)
local function update(self, elapsed)
	self.wait = (self.wait or 0) + elapsed
	if self.wait < TICK then return end
	local step = self.wait
	sinceText = sinceText + step
	self.wait = 0
	local nav = C_Navigation and try(C_Navigation.GetFrame)
	if not nav or not opt("worldMarker") or (optOn("markerCombatHide") and inCombat()) then hideMarker() return end
	if textDirty or sinceText >= TEXT_EVERY then
		textDirty, sinceText = false, 0
		local title, goal, kind, quest, late = target()
		marker.late = late
		marker.hasTarget = title and true or false
		marker.quest = quest
		marker.elsewhere = onlyInDungeon(quest)
		marker.pvp = inPvp()
		if not marker.pvp and pvpHidden then gameAll(false) end
		if title and not late then
			setText(marker.title, "title", title)
			setText(marker.goal, "goal", goal or "")
			setKind(kind)
			setNumberOn(marker, stepNumber(quest))
			if shownTitle ~= title then -- a new target: the pop in
				shownTitle = title
				-- 3.3.2 (user): it had a small marker: that one grows into this one, in place of the pop
				local x, y, size
				if api.stepMarkerTaken and api.animOn and api.animOn("stepgrow") then x, y, size = api.stepMarkerTaken() end
				marker.grow = x and { x, y, size } or nil
				marker.fade = x and 1 or 0
				if x then marker.body:SetAlpha(1)
				elseif marker.pop then call(marker.pop, "Stop"); call(marker.pop, "Play") end
			end
		end
	end
	if marker.pvp then
		if marker:GetAlpha() ~= 0 then marker:SetAlpha(0) end
		gameAll(true)
		return
	end
	-- the step before is done and the pin still stands there: hidden, the game's icon too. The new step has its small
	-- marker already (StepMarkers.lua), which grows into this one when the pin comes.
	if marker.late then
		hideMarker()
		gameParts(true)
		shownTitle = nil
		return
	end
	-- at the screen edge the game's arrow points the way; ours would only sit on the edge
	if not marker.hasTarget or marker.elsewhere == true or try(C_Navigation.WasClampedToScreen) then hideMarker() return end
	sincePlate = sincePlate + step
	if sincePlate >= PLATE_EVERY then sincePlate = 0; platePick = plateAt(nav) end
	local on = platePick or nav
	if anchoredTo ~= on then
		anchoredTo = on
		marker:ClearAllPoints()
		if platePick then
			marker:SetPoint("BOTTOM", platePick, "TOP", 0, textDrop() + 4)
		else
			marker:SetPoint("CENTER", nav, "CENTER", 0, 0)
		end
	end
	local yards = try(C_Navigation.GetDistance)
	if yards and isSecret(yards) then yards = nil end
	-- 3.2 (user, image: "For The Horde!" in Blackrock Spire shown at the top middle of the screen in Orgrimmar, "0 yd"):
	-- a target with no place in this world (a quest in a dungeon you are not in) gets 0 yards from the game, and its
	-- navigation frame sits at the top middle. Hidden then, ours and the game's icon, unless you really stand there.
	if noPlace(yards, marker.quest) then
		hideMarker()
		gameParts(true)
		return
	end
	if marker:GetAlpha() ~= 1 then marker:SetAlpha(1) end
	gameParts(true)
	local eta = yards and api.distanceEta and api.distanceEta(yards) -- 3.2 time to arrive
	setText(marker.dist, "dist", yards and (math.floor(yards + 0.5) .. " yds" .. (eta and ("  \194\183  " .. eta) or "")) or "")
	local scale = scaleFor(yards)
	if not marker.scale or math.abs(marker.scale - scale) > 0.01 then marker.scale = scale; marker:SetScale(scale) end
	local beam = yards and yards < 12 and 0.35 or 1 -- you are there: the beam dims
	-- 3.2 (user): arriving (inside 12 yards after being further than 20) bursts a gold ring out of the diamond
	if yards and yards >= 20 then marker.away = true end
	if yards and yards < 12 and marker.away then
		marker.away = nil
		if api.animArrive then api.animArrive(marker.body, marker.diamond, ICON) end
	end
	if marker.grow then
		local g = marker.grow
		marker.grow = nil
		api.animStepGrow(marker.body, marker, g[1], g[2], g[3] / scale * SMALL / ICON)
	end
	if marker.beamAlpha ~= beam then marker.beamAlpha = beam; marker.beam:SetAlpha(beam); marker.spark:SetShown(beam == 1) end
	-- the body's alpha: up to 1 after a pop, 0.3 while the mouse is over it (it never blocks what you look at)
	local want = (marker.body.IsMouseOver and marker.body:IsMouseOver(20, -60, -110, 110)) and 0.3 or 1
	local now = marker.fade or 1
	if now ~= want then
		now = now + (want - now) * math.min(1, step * 8)
		if math.abs(now - want) < 0.02 then now = want end
		marker.fade = now
		marker.body:SetAlpha(now)
	end
end
-- start or stop the clock (events, the settings switches)
local navEvents = false
local function wake()
	if not clock then return end
	textDirty = true
	local can = opt("worldMarker") and not (optOn("markerCombatHide") and inCombat())
	-- without the navigation frame events the clock cannot know when a frame comes, so it keeps running while on
	if can and navEvents then can = (C_Navigation and try(C_Navigation.GetFrame)) and true or false end
	if can then clock:Show() else clock:Hide(); hideMarker(); anchoredTo = nil; platePick = nil; sincePlate = PLATE_EVERY; shownTitle = nil end
end
api.refreshWorldMarker = wake
api.worldMarkerRunning = function() return clock and clock:IsShown() or false end -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The nearest quest, by itself
---------------------------------------------------------------------------------------------------------------------
local lastAuto
local function autoPick()
	if not (optOn("markerAuto") and C_SuperTrack and C_QuestLog.GetDistanceSqToQuest) or inCombat() then return end
	if try(C_SuperTrack.IsSuperTrackingUserWaypoint) then return end
	local current = try(C_SuperTrack.GetSuperTrackedQuestID) or 0
	local index = current > 0 and C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(current)
	local chosenByUser = current > 0 and current ~= lastAuto and index and index > 0
	if chosenByUser then return end
	local best, bestD
	local count = C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
	for i = 1, count do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader and info.questID then
			local d, onContinent = try(C_QuestLog.GetDistanceSqToQuest, info.questID)
			if d and onContinent and not isSecret(d) and (not bestD or d < bestD) then best, bestD = info.questID, d end
		end
	end
	if best and best ~= current then
		lastAuto = best
		try(C_SuperTrack.SetSuperTrackedQuestID, best)
	end
end
api.markerAutoPick = autoPick -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	-- 3.2.2 (user: "Waypoints should show in combat"): the marker shows in combat by default now; the old setting
	-- (hidden, the old default) is cleared once, so the new default takes over
	if db.markerCombatHideReset ~= 1 then db.markerCombatHide = nil; db.markerCombatHideReset = 1 end
	if not (C_Navigation and C_Navigation.GetFrame) then return end
	build():Show()
	marker:SetAlpha(0)
	clock = CreateFrame("Frame")
	clock:SetScript("OnUpdate", function(self, elapsed)
		local ok, err = pcall(update, self, elapsed)
		if not ok then self:SetScript("OnUpdate", nil); geterrorhandler()(err) end
	end)
	local events = CreateFrame("Frame")
	navEvents = pcall(events.RegisterEvent, events, "NAVIGATION_FRAME_CREATED")
		and pcall(events.RegisterEvent, events, "NAVIGATION_FRAME_DESTROYED")
	for _, e in ipairs({ "SUPER_TRACKING_CHANGED", "USER_WAYPOINT_UPDATED", "QUEST_LOG_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
		"PLAYER_ENTERING_WORLD" }) do pcall(events.RegisterEvent, events, e) end
	events:SetScript("OnEvent", ftpTimed("Tracker/WorldMarker", function(_, event)
		if event == "QUEST_LOG_UPDATE" then textDirty = true return end
		-- the navigation frame is made or dropped just after its event: look again a moment later
		wake()
		if C_Timer and C_Timer.After then C_Timer.After(0.1, wake) end
	end))
	wake()
	if C_Timer.NewTicker then C_Timer.NewTicker(3, ftpTimed("Tracker/WorldMarker timer", function() pcall(autoPick) end)) end
end

-- 3.2.2 (user: "I still see the same waypoint in the ground"): /ftp marker says what the marker sees for the quest
if api.addSlash then
	api.addSlash("marker", "what the world marker sees for your tracked quest (a dungeon-only quest hides it)", function(_, say)
		if api.stepMarkerReport then api.stepMarkerReport(say) end
		local quest = C_SuperTrack and try(C_SuperTrack.GetSuperTrackedQuestID)
		if not quest or quest <= 0 then say("no quest is super-tracked (a map waypoint, or none).") return end
		local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(quest)
		local inside = IsInInstance and select(1, IsInInstance())
		local pts = api.questieActionPoints and try(api.questieActionPoints, quest)
		say(("quest %s (%s); in an instance: %s; marker hidden as dungeon-only: %s"):format(tostring(quest),
			isSecret(title) and "?" or tostring(title), tostring(inside and true or false), tostring(onlyInDungeon(quest))))
		local wmap, wtype = waypointMap(quest)
		say(("the game's next spot: map %s, map type %s (4 or more is a dungeon)"):format(tostring(wmap), tostring(wtype)))
		say(pts == nil and "open objective places: none known (Questie off, or no spawn data): the marker shows"
			or ("open objective places outside dungeons: %d"):format(#pts))
		local areas = {}
		for _, p in ipairs(type(pts) == "table" and pts or {}) do areas[p[1]] = (areas[p[1]] or 0) + 1 end
		for area, n in pairs(areas) do
			say(("  area %s (%s): %d place%s, game map %s"):format(tostring(area), tostring(api.questieZoneName and api.questieZoneName(area)),
				n, n == 1 and "" or "s", tostring(api.questieUiMap and api.questieUiMap(area))))
		end
		local all = {}
		for _, p in ipairs(api.questiePoints and try(api.questiePoints, quest) or {}) do all[p[1]] = true end
		for area in pairs(all) do
			say(("  all places: area %s (%s), dungeon: %s"):format(tostring(area), tostring(api.questieZoneName and api.questieZoneName(area)),
				tostring(api.questieIsInstanceArea and api.questieIsInstanceArea(area))))
		end
	end)
end
