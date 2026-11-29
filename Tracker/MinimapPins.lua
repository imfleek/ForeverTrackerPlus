-- 3.2.2 (user picked idea 9): our pins on the minimap: the database's tracked things and the rare you follow.
--
-- The way GatherLite draws its nodes on the minimap (GatherLite, Copyright (c) 2019 Wuild, MIT; its distribution is
-- GPL-3.0-or-later), through HereBeDragons-Pins' minimap logic (HereBeDragons, by Nevcairiel, BSD licence): the
-- minimap shows a circle of C_Minimap.GetViewRadius() yards (else a table by zoom, indoors and outdoors); a pin's
-- place is its offset from you in yards over that radius, times half the minimap's size; with "Rotate minimap" the
-- offset turns with your facing; a pin past the edge hides, or slides along the edge (floatOnEdge). Our own code.
--
-- api.minimapPinsSet(owner, list): each owner's pins; an entry is { c = continent, x = north, y = west (world yards,
-- as C_Map.GetWorldPosFromMapPos), tex, size, color = { r, g, b }, float = true/false, tip = text, pulse = an animation kind }.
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
local function any() return next(owners) ~= nil end

local function pinFrame(i)
	local f = frames[i]
	if f then return f end
	f = CreateFrame("Frame", nil, Minimap)
	f:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 6)
	f.tex = f:CreateTexture(nil, "OVERLAY")
	f.tex:SetAllPoints()
	f.pulsing, f.glow, f.pulseGroup = false, false, false -- (made when a pulse is needed)
	f:EnableMouse(true)
	f:SetScript("OnEnter", function(self)
		if not (self.e and self.e.tip) then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.e.tip, 1, 1, 1, 1, true)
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
	f.tex:SetTexture(e.tex)
	local c = e.color
	if c then f.tex:SetVertexColor(c[1], c[2], c[3], 1) else f.tex:SetVertexColor(1, 1, 1, 1) end
	f:SetSize(e.size or 10, e.size or 10)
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

local function hideAll()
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
end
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
