-- 3.2.2 (user picked ForeverCore idea 2): gamepad-safe drawing on the world map.
--
-- Adapted from ForeverCore's UI/MapCanvas.lua, Copyright (C) 2026 cjber (https://github.com/cjber/forever-core),
-- GPL-3.0-or-later. ForeverTrackerPlus is GPL-3.0-or-later too (LICENSE).
--
-- Forever's gamepad interface runs the map's Lua from secure code and walks the map's frames. What an addon adds
-- there taints that walk, and the gamepad's later protected calls are blocked. ForeverCore's rules, as used here:
--   * frames are made with no parent, then moved under the map (the gamepad follows frames made in an open window):
--     api.mapFrameUnder(kind, parent)
--   * no script on the map's close path (a script there runs before the gamepad clears its bindings): the close is
--     heard through the panel manager's own callbacks, api.mapOnClose(fn)
--   * no script on the map's show path either: a layer's OnUpdate (it runs only while the map shows) sees a new show
--     by the time since its last frame, and a new map by its ID: api.mapWatch(layer, map, fn)
--   * pins are plain frames with OnEnter and OnLeave only (the gamepad reads a frame with a click script as a button
--     of the window); a click is a press and release over the hovered pin, seen through GLOBAL_MOUSE_DOWN/UP:
--     api.mapPinClicks(pin, onClick). Those two events are listened to only while the mouse is over such a pin.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

function api.mapFrameUnder(kind, parent, template)
	local f = CreateFrame(kind, nil, nil, template)
	if parent then f:SetParent(parent) end
	return f
end

-- the map closed: each fn runs (isolated from the hide by the panel manager)
local closers = {}
local watching = false
local function closed(_, frame)
	if frame ~= _G.WorldMapFrame then return end
	for _, fn in ipairs(closers) do
		local ok, err = pcall(fn)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end
function api.mapOnClose(fn)
	closers[#closers + 1] = fn
	if watching then return true end
	local reg = rawget(_G, "EventRegistry")
	if type(reg) ~= "table" or type(reg.RegisterCallback) ~= "function" then return false end
	watching = true
	pcall(reg.RegisterCallback, reg, "UIParentPanelManager.HideUIPanel", closed, closers)
	pcall(reg.RegisterCallback, reg, "UIParentPanelManager.ForcePanelHide", closed, closers)
	return true
end
api.mapClosedForTests = closed -- (tests)

-- layer's OnUpdate: fn("show") on the first frame after the map opens, fn("map") when another map shows, then
-- fn("frame") on every frame. One time read and one ID read a frame.
local GAP = 0.3
function api.mapWatch(layer, map, fn)
	local last, lastID = -math.huge, nil
	layer:SetScript("OnUpdate", function(_, elapsed)
		local now = GetTime()
		local what = "frame"
		if now - last > GAP + (elapsed or 0) then what = "show" end
		last = now
		local id = map.GetMapID and map:GetMapID()
		if what == "show" then lastID = id
		elseif id ~= lastID then lastID = id; what = "map" end
		fn(what)
	end)
end

-- 3.2.10 (user: "All our map pins disappear during combat"): in a fight OpenMap makes the game's canvas see-through
-- and shows its map on a canvas of its own over it (same size and places, its own scale). Our layers were on the
-- see-through one. So while that canvas is up, our layers go onto it, and back when it goes. Only our own frames are
-- moved. The canvas has no public name: it is the child with the game canvas's size, in a shown frame beside it.
local view, own -- OpenMap's view frame and its canvas, once found
local searchAt = -math.huge
local function gameCanvas()
	local m = _G.WorldMapFrame
	return m and m.ScrollContainer and m.ScrollContainer.Child, m and m.ScrollContainer, m
end
local function findOwn(sc, child)
	if type(sc.GetChildren) ~= "function" then return end
	local w, h = child:GetWidth() or 0, child:GetHeight() or 0
	for _, v in ipairs({ sc:GetChildren() }) do
		if v ~= child and v:IsShown() and type(v.GetChildren) == "function" then
			for _, c in ipairs({ v:GetChildren() }) do
				if w > 0 and math.abs((c:GetWidth() or 0) - w) < 1 and math.abs((c:GetHeight() or 0) - h) < 1 then
					view, own = v, c
					return
				end
			end
		end
	end
end
-- OpenMap's own canvas while it is up, or nil
local function ownCanvas()
	local child, sc, m = gameCanvas()
	if not (child and type(rawget(_G, "OpenMapAPI")) == "table" and m:IsShown()) then return nil end
	if view then return view:IsShown() and own or nil end
	local a = child.GetAlpha and child:GetAlpha()
	if type(a) ~= "number" or (issecretvalue and issecretvalue(a)) or a > 0.01 then return nil end
	local t = GetTime()
	if t - searchAt < 0.2 then return nil end
	searchAt = t
	local ok = pcall(findOwn, sc, child)
	return ok and view and own or nil
end
-- the canvas our layers are on now, and whether it is OpenMap's own
local host
function api.mapCanvas()
	if host then return host, true end
	return (gameCanvas()), false
end
-- the canvas scale to size pins by while on OpenMap's own canvas (the game's does not move then), or nil
function api.mapOwnScale()
	local s = host and host:GetScale()
	return type(s) == "number" and s > 0 and s or nil
end
local followers = {} -- { layer, fn }
local follower
local function fighting() return InCombatLockdown ~= nil and InCombatLockdown() and true or false end
local function follow()
	local want = ownCanvas()
	if want ~= host then
		host = want
		local to = want or (gameCanvas())
		if not to then return end
		for _, l in ipairs(followers) do
			l[1]:SetParent(to)
			l[1]:ClearAllPoints()
			l[1]:SetAllPoints(to)
			-- (over the map's art there, as OpenMap's own icons)
			l[1]:SetFrameStrata(want and "HIGH" or to:GetFrameStrata())
			local ok, err = pcall(l[2])
			if not ok and geterrorhandler then geterrorhandler()(err) end
		end
	end
	if not host and not fighting() then follower:Hide() end
end
api.mapFollowStep = follow -- (tests)
-- layer: one of our frames on the map's canvas; fn draws it again after a move
function api.mapFollow(layer, fn)
	followers[#followers + 1] = { layer, fn }
	if not follower then
		follower = CreateFrame("Frame")
		follower:SetScript("OnUpdate", ftpTimed("Tracker/MapSafe follow", follow))
		follower:SetScript("OnEvent", function(self) self:Show() end)
		pcall(follower.RegisterEvent, follower, "PLAYER_REGEN_DISABLED")
		if not fighting() then follower:Hide() end
	end
end

-- clicks on plain-frame pins
local hovered, pressed, pressedButton
local listener
local function listen(on)
	if not listener then
		listener = CreateFrame("Frame")
		listener:SetScript("OnEvent", ftpTimed("Tracker/MapSafe", function(_, event, button)
			if event == "GLOBAL_MOUSE_DOWN" then
				pressed, pressedButton = nil, button
				if hovered and hovered:IsVisible() and hovered:IsMouseOver() then pressed = hovered end
				return
			end
			local pin = pressed
			pressed = nil
			if pin and pin == hovered and button == pressedButton and pin:IsVisible() and pin:IsMouseOver() then
				local ok, err = pcall(pin.ftpOnClick, pin, button)
				if not ok and geterrorhandler then geterrorhandler()(err) end
			end
			if not hovered then listen(false) end
		end))
	end
	if on then
		listener:RegisterEvent("GLOBAL_MOUSE_DOWN")
		listener:RegisterEvent("GLOBAL_MOUSE_UP")
	elseif not pressed then
		listener:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		listener:UnregisterEvent("GLOBAL_MOUSE_UP")
	end
end
-- the pin's own OnEnter / OnLeave (onEnter, onLeave) run too
function api.mapPinClicks(pin, onClick, onEnter, onLeave)
	pin.ftpOnClick = onClick
	pin:EnableMouse(true)
	pin:SetScript("OnEnter", function(self)
		hovered = self
		listen(true)
		if onEnter then onEnter(self) end
	end)
	pin:SetScript("OnLeave", function(self)
		if hovered == self then hovered = nil end
		listen(false)
		if onLeave then onLeave(self) end
	end)
end
api.mapPinState = function() return hovered, pressed end -- (tests)
