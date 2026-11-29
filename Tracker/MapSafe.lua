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
