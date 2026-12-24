-- 3.2.2 (user picked idea 9): our pins on the minimap: the database's tracked things and the rare you follow.
--
-- Pins on the minimap through HereBeDragons-Pins' minimap logic (HereBeDragons, by Nevcairiel, BSD licence): the
-- minimap shows a circle of C_Minimap.GetViewRadius() yards (else a table by zoom, indoors and outdoors); a pin's
-- place is its offset from you in yards over that radius, times half the minimap's size; with "Rotate minimap" the
-- offset turns with your facing; a pin past the edge hides, or slides along the edge (floatOnEdge). Our own code.
--
-- api.minimapPinsSet(owner, list): each owner's pins; an entry is { c = continent, x = north, y = west (world yards,
-- as C_Map.GetWorldPosFromMapPos), tex, size, color = { r, g, b }, float = true/false, tip = text, pulse = an animation kind,
-- glow = { r, g, b, a }: a still light behind it }.
-- 3.2.2 (user: "Yes, add pulse"): a pin with pulse gets a soft silver glow behind it that pulses, when that
-- animation is on. (speed) the game runs the pulse (an AnimationGroup): no Lua each frame; it is set only when the
-- frame gets another entry or the animation switches change.
-- api.minimapWorld(map, x, y): a map place in world yards (nil when the game gives none; never a guess).
-- (speed) the pins are placed at most 10 times a second and only when you moved, turned (rotating minimap), the zoom
-- changed or a list changed. Only pins within 2.5 view radii are looked at; that short list is made again when you
-- moved 60 yards or a list changed. At most 80 pins show. Nothing runs with no pins. Option: db.minimapPins (on).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local MAX_SHOWN, TICK, REFILTER_YARDS = 80, 0.1, 60
-- HereBeDragons-Pins' view sizes (yards across) when C_Minimap.GetViewRadius is missing
local SIZE = {
	indoor = { [0] = 300, [1] = 240, [2] = 180, [3] = 120, [4] = 80, [5] = 50 },
	outdoor = { [0] = 466 + 2 / 3, [1] = 400, [2] = 333 + 1 / 3, [3] = 266 + 2 / 6, [4] = 200, [5] = 133 + 1 / 3 },
}

function api.minimapWorld(map, x, y)
	if not (map and x and y and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
	if not (ok and continent and pos) then return nil end
	local px, py = pos.x, pos.y
	if pos.GetXY then px, py = pos:GetXY() end
	if type(px) ~= "number" or type(py) ~= "number" or isSecret(px) or isSecret(py) or isSecret(continent) then return nil end
	return continent, px, py
end

local owners = {} -- [owner] = list
local near = {} -- the short list: entries within reach
local nearN = 0
local frames = {}
local clock
local dirty = true -- a list changed: filter again
local lastFX, lastFY, lastC -- where the short list was made
local lastX, lastY, lastFacing, lastZoom, lastW, lastRadius

local function on() return db and db.minimapPins ~= false end
local segments, nearSeg = {}, {} -- 3.2.10: lines (api.minimapLinesSet), and those within reach
local function any() return next(owners) ~= nil or #segments > 0 end

local function pinFrame(i)
	local f = frames[i]
	if f then return f end
	f = CreateFrame("Frame", nil, Minimap)
	f:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 6)
	f.tex = f:CreateTexture(nil, "OVERLAY")
	f.tex:SetAllPoints()
	f.pulsing, f.glow, f.pulseGroup, f.ring, f.time, f.halo = false, false, false, false, false, false -- (made when a pulse is needed)
	f:EnableMouse(true)
	f:SetScript("OnEnter", function(self)
		if not (self.e and self.e.tip) then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.e.tip, 1, 1, 1, 1, true)
		local dead = self.e.dead and api.nodeTip and api.nodeTip(self.e.point)
		if dead then GameTooltip:AddLine(dead, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f:Hide()
	frames[i] = f
	return f
end
-- the pulse behind a pin (made the first time one is needed)
local GLOW = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\MarkerGlow"
local function setPulse(f, kind)
	local want = kind and api.animOn and api.animOn(kind) or false
	if want == (f.pulsing == true) then return end
	f.pulsing = want
	if want and not f.glow then
		f.glow = f:CreateTexture(nil, "BACKGROUND")
		f.glow:SetTexture(GLOW)
		f.glow:SetVertexColor(0.84, 0.88, 0.95, 1)
		f.glow:SetPoint("CENTER")
		f.glow:SetSize(30, 30)
		local g = f.glow.CreateAnimationGroup and f.glow:CreateAnimationGroup()
		if g then
			g:SetLooping("BOUNCE")
			local a = g:CreateAnimation("Alpha")
			a:SetFromAlpha(0.15); a:SetToAlpha(0.8); a:SetDuration(0.9); a:SetSmoothing("IN_OUT")
			local s = g:CreateAnimation("Scale")
			if s.SetScaleFrom then s:SetScaleFrom(0.8, 0.8); s:SetScaleTo(1.2, 1.2) elseif s.SetScale then s:SetScale(1.5, 1.5) end
			s:SetDuration(0.9); s:SetSmoothing("IN_OUT")
			f.pulseGroup = g
		end
	end
	if not f.glow then return end
	if want then
		f.glow:Show()
		if f.pulseGroup then f.pulseGroup:Play() end
	else
		if f.pulseGroup then f.pulseGroup:Stop() end
		f.glow:Hide()
	end
end
api.minimapPinPulse = setPulse -- (tests)

-- what a frame shows, set only when it is another entry
local function dress(f, e)
	if f.e == e then return end
	f.e = e
	setPulse(f, e.pulse)
	-- 3.3.4: a still light behind it (your step's diamond)
	if e.glow and not f.halo then
		f.halo = f:CreateTexture(nil, "BACKGROUND")
		f.halo:SetTexture(GLOW)
		f.halo:SetBlendMode("ADD")
		f.halo:SetPoint("CENTER")
	end
	if f.halo then
		f.halo:SetShown(e.glow and true or false)
		if e.glow then
			f.halo:SetVertexColor(e.glow[1], e.glow[2], e.glow[3], e.glow[4] or 1)
			f.halo:SetSize((e.size or 10) * 2.4, (e.size or 10) * 2.4)
		end
	end
	-- 3.2.10: a unit's picture (NpcFaces.lua), with a thin gold edge
	local face = e.face and SetPortraitTextureFromCreatureDisplayID and pcall(SetPortraitTextureFromCreatureDisplayID, f.tex, e.face)
	if not face then f.tex:SetTexture(e.tex) end
	if face and not f.ring then
		f.ring = f:CreateTexture(nil, "ARTWORK")
		f.ring:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleHD")
		f.ring:SetVertexColor(1, 0.82, 0.3, 1)
		f.ring:SetPoint("TOPLEFT", -1, 1)
		f.ring:SetPoint("BOTTOMRIGHT", 1, -1)
	end
	if f.ring then
		f.ring:SetShown(face and true or false)
		-- (the ring's colour says the kind, as on the world map and in the Database: Database.lua e.ring)
		local rc = e.ring
		if e.dead then f.ring:SetVertexColor(0.5, 0.5, 0.5, 1)
		elseif rc then f.ring:SetVertexColor(rc[1], rc[2], rc[3], 1)
		else f.ring:SetVertexColor(1, 0.82, 0.3, 1) end
	end
	local c = e.color
	if c then f.tex:SetVertexColor(c[1], c[2], c[3], 1) else f.tex:SetVertexColor(1, 1, 1, 1) end
	-- 3.2.10: a killed unit is grey, with its respawn time under it (NodeTimers.lua)
	f.tex:SetDesaturated(e.dead and true or false)
	if e.dead then f.tex:SetVertexColor(0.55, 0.55, 0.55, 1) end
	if e.dead and not f.time then
		f.time = f:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		f.time:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
		f.time:SetPoint("TOP", f, "BOTTOM", 0, 1)
	end
	if f.time then
		f.time:SetShown(e.dead and true or false)
		f.time:SetText(e.dead and api.nodeTimeText and api.nodeTimeText(e.point) or "")
	end
	f:SetSize(e.size or 10, e.size or 10)
end
-- units that are back: their pins glow once (NodeTimers.lua)
function api.minimapPinsBack(is)
	if not api.animNodeBack then return end
	for _, f in ipairs(frames) do
		local e = f.e
		if e and e.point and not e.dead and f:IsShown() and is(e.point) then
			api.animNodeBack(f, f.tex, function() return f.e == e end)
		end
	end
end
function api.minimapPinTimers()
	for _, f in ipairs(frames) do
		if f.time and f.e and f.e.dead and f:IsShown() then f.time:SetText(api.nodeTimeText(f.e.point)) end
	end
end

local function radius()
	local fn = C_Minimap and C_Minimap.GetViewRadius
	if fn then
		local ok, r = pcall(fn)
		if ok and type(r) == "number" and r > 0 and not isSecret(r) then return r end
	end
	local zoom = Minimap:GetZoom() or 0
	local outdoor = GetCVar and tonumber(GetCVar("minimapZoom")) == zoom
	return (SIZE[outdoor and "outdoor" or "indoor"][zoom] or 300) / 2
end

-- 3.2.10 (user: "The route should show on the minimap as well"): lines on the minimap, under the pins. A segment is
-- { c = continent, x1, y1, x2, y2 } in world yards, as the pins; the part inside the minimap's edge shows.
-- soft = true: a thinner, paler line (the way to your next RestedXP steps, StepMarkers.lua).
local EDGE = 0.95 -- of the minimap's half size
local lineFrame
local lines = {}
local function lineAt(i)
	local l = lines[i]
	if l then return l end
	if not lineFrame then
		lineFrame = CreateFrame("Frame", nil, Minimap)
		lineFrame:SetAllPoints(Minimap)
		lineFrame:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
	end
	l = { back = lineFrame:CreateLine(nil, "BACKGROUND"), front = lineFrame:CreateLine(nil, "BORDER"), shown = false }
	lines[i] = l
	return l
end
local function dressLine(l, soft)
	soft = soft and true or false
	if l.soft == soft then return end
	l.soft = soft
	l.back:SetColorTexture(0, 0, 0, soft and 0.4 or 0.55)
	if soft then l.front:SetColorTexture(0.95, 0.9, 0.78, 0.75) else l.front:SetColorTexture(1, 0.82, 0.3, 0.9) end
	l.back:SetThickness(soft and 2.5 or 3.5)
	l.front:SetThickness(soft and 1.25 or 1.75)
end
local function hideLines(from)
	for i = from, #lines do
		local l = lines[i]
		if l.shown then l.shown = false; l.back:Hide(); l.front:Hide() end
	end
end
-- the part of a line (in half minimap sizes, the middle is 0, 0) inside the edge: its start and end, 0 to 1, or nil
local function inside(ax, ay, bx, by, square)
	local dx, dy = bx - ax, by - ay
	local t0, t1 = 0, 1
	if square then
		for i = 1, 2 do
			local a, d = i == 1 and ax or ay, i == 1 and dx or dy
			if math.abs(d) < 1e-9 then
				if math.abs(a) > EDGE then return nil end
			else
				local p, q = (-EDGE - a) / d, (EDGE - a) / d
				if p > q then p, q = q, p end
				t0, t1 = math.max(t0, p), math.min(t1, q)
			end
		end
	else
		local a, b, c = dx * dx + dy * dy, 2 * (ax * dx + ay * dy), ax * ax + ay * ay - EDGE * EDGE
		if a < 1e-12 then return nil end
		local disc = b * b - 4 * a * c
		if disc <= 0 then return nil end
		disc = math.sqrt(disc)
		t0, t1 = math.max(t0, (-b - disc) / (2 * a)), math.min(t1, (-b + disc) / (2 * a))
	end
	if t0 >= t1 then return nil end
	return t0, t1
end
api.minimapLineInside = inside -- (tests)

local function hideAll()
	hideLines(1)
	for i = 1, #frames do if frames[i]:IsShown() then frames[i]:Hide() end end
end

local function refilter(me, r)
	nearN = 0
	local reach2 = (r * 2.5) ^ 2
	for _, list in pairs(owners) do
		for _, e in ipairs(list) do
			if e.c == me.continent then
				local dn, dw = e.x - me.x, e.y - me.y
				if e.float or dn * dn + dw * dw <= reach2 then
					nearN = nearN + 1
					near[nearN] = e
				end
			end
		end
	end
	for i = nearN + 1, #near do near[i] = nil end
	local k = 0
	for _, s in ipairs(segments) do
		if s.c == me.continent then
			-- the segment's nearest place to you
			local dx, dy = s.x2 - s.x1, s.y2 - s.y1
			local len2 = dx * dx + dy * dy
			local t = len2 > 0 and math.min(math.max(((me.x - s.x1) * dx + (me.y - s.y1) * dy) / len2, 0), 1) or 0
			if (s.x1 + dx * t - me.x) ^ 2 + (s.y1 + dy * t - me.y) ^ 2 <= reach2 then k = k + 1; nearSeg[k] = s end
		end
	end
	for i = k + 1, #nearSeg do nearSeg[i] = nil end
	lastFX, lastFY, lastC, dirty = me.x, me.y, me.continent, false
end

local function place(force)
	if not (on() and any()) then hideAll(); if clock then clock:Hide() end return end
	local me = api.playerWorldPos and api.playerWorldPos()
	if not me then hideAll() return end
	local r = radius()
	local w, h = (Minimap:GetWidth() or 0) / 2, (Minimap:GetHeight() or 0) / 2
	if r <= 0 or w <= 0 then return end
	local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
	local facing = rotate and GetPlayerFacing and GetPlayerFacing() or 0
	if isSecret(facing) or type(facing) ~= "number" then facing = 0 end
	if dirty or me.continent ~= lastC or (me.x - lastFX) ^ 2 + (me.y - lastFY) ^ 2 > REFILTER_YARDS ^ 2 then refilter(me, r) force = true end
	if not force and me.x == lastX and me.y == lastY and facing == lastFacing and r == lastRadius and w == lastW then return end
	lastX, lastY, lastFacing, lastRadius, lastW = me.x, me.y, facing, r, w
	local cosF, sinF = math.cos(facing), math.sin(facing)
	local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
	local used = 0
	for i = 1, nearN do
		local e = near[i]
		-- screen offset in yards: east, north
		local sx, sy = -(e.y - me.y), e.x - me.x
		if rotate then sx, sy = sx * cosF + sy * sinF, -sx * sinF + sy * cosF end
		local dx, dy = sx / r, sy / r
		local d2 = (square and math.max(dx * dx, dy * dy) or (dx * dx + dy * dy)) / 0.81
		if d2 > 1 and e.float then
			local d = math.sqrt(d2)
			dx, dy, d2 = dx / d, dy / d, 1
		end
		if d2 <= 1 and used < MAX_SHOWN then
			used = used + 1
			local f = pinFrame(used)
			dress(f, e)
			f:ClearAllPoints()
			f:SetPoint("CENTER", Minimap, "CENTER", dx * w, dy * h)
			if not f:IsShown() then f:Show() end
		end
	end
	for i = used + 1, #frames do if frames[i]:IsShown() then frames[i]:Hide() end end
	local k = 0
	for _, s in ipairs(nearSeg) do
		local ax, ay, bx, by = (me.y - s.y1) / r, (s.x1 - me.x) / r, (me.y - s.y2) / r, (s.x2 - me.x) / r
		if rotate then
			ax, ay = ax * cosF + ay * sinF, -ax * sinF + ay * cosF
			bx, by = bx * cosF + by * sinF, -bx * sinF + by * cosF
		end
		local t0, t1 = inside(ax, ay, bx, by, square)
		if t0 then
			k = k + 1
			local l = lineAt(k)
			dressLine(l, s.soft)
			local dx, dy = bx - ax, by - ay
			for _, t in ipairs({ l.back, l.front }) do
				t:SetStartPoint("CENTER", Minimap, (ax + dx * t0) * w, (ay + dy * t0) * h)
				t:SetEndPoint("CENTER", Minimap, (ax + dx * t1) * w, (ay + dy * t1) * h)
			end
			if not l.shown then l.shown = true; l.back:Show(); l.front:Show() end
		end
	end
	hideLines(k + 1)
end
api.minimapLines = function() return lines end -- (tests)
api.minimapPinsPlace = place -- (tests)
api.minimapPinFrames = function() return frames end -- (tests)

local function wake()
	if not clock then return end
	if on() and any() then
		dirty = true
		clock:Show()
		place(true)
	else
		clock:Hide()
		hideAll()
	end
end
api.refreshMinimapPins = wake
-- the Animations page changed a switch: the pulses again
function api.minimapPinsAnimChanged()
	for _, f in ipairs(frames) do if f.e then setPulse(f, f.e.pulse) end end
end

function api.minimapPinsSet(owner, list)
	if type(list) == "table" and #list > 0 then owners[owner] = list else owners[owner] = nil end
	wake()
end

-- each owner's segments: the farm route's (FarmRoute.lua, no owner given) and "steps"; an empty list or nil: none
local lineOwners = {}
function api.minimapLinesSet(list, owner)
	owner = owner or "route"
	list = type(list) == "table" and #list > 0 and list or nil
	if not list and not lineOwners[owner] then return end
	lineOwners[owner] = list
	segments = {}
	for _, own in pairs(lineOwners) do for _, s in ipairs(own) do segments[#segments + 1] = s end end
	wake()
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	if not Minimap then return end
	clock = CreateFrame("Frame")
	local wait = 0
	clock:SetScript("OnUpdate", function(_, elapsed)
		wait = wait - (elapsed or 0)
		if wait > 0 then return end
		wait = TICK
		local ok, err = pcall(place)
		if not ok then clock:Hide(); if geterrorhandler then geterrorhandler()(err) end end
	end)
	clock:Hide()
	local ev = CreateFrame("Frame")
	pcall(ev.RegisterEvent, ev, "MINIMAP_UPDATE_ZOOM")
	pcall(ev.RegisterEvent, ev, "ZONE_CHANGED_NEW_AREA")
	pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED") -- no pulses start in combat: start them after it
	ev:SetScript("OnEvent", ftpTimed("Tracker/MinimapPins", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then api.minimapPinsAnimChanged() return end
		if clock:IsShown() then dirty = true; pcall(place, true) end
	end))
	wake()
end
