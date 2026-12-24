-- Minimap buttons, no library needed. Drag either one around the minimap.
-- "FTP Settings" (3.2.6: the user's name for our first button): left click opens the settings, right click locks or
-- unlocks the tracker. db.minimap = { angle, hide }.
-- "FTP LootJournal" (3.2.6, user: "Add a separate map addon button"): left click opens or closes the loot journal.
-- db.minimapLoot = { angle, hide }.
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local atan2 = math.atan2 or math.atan
local buttons = {}

local function store(key)
	ns.db[key] = type(ns.db[key]) == "table" and ns.db[key] or {}
	return ns.db[key]
end
local function position(b)
	local angle = math.rad(store(b.dbKey).angle or b.defaultAngle)
	local radius = (Minimap:GetWidth() / 2) + 5
	b:ClearAllPoints()
	b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end
local function onDragUpdate(b)
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	local s = Minimap:GetEffectiveScale()
	cx, cy = cx / s, cy / s
	store(b.dbKey).angle = math.deg(atan2(cy - my, cx - mx)) % 360
	position(b)
end

-- one button: name, saved key, default angle, icon and its size, title, tip() -> status, lines { sign, click, what }, feet;
-- click. 3.3.4 (the Trail look): a round dark button with a gold ring that lights up under the mouse; its tip is a card
-- with a mouse sign for each click (Menu.lua api.tools.tip)
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local function art(b, layer, file, size, r, g, bl, sub)
	local t = b:CreateTexture(nil, layer, nil, sub)
	if not pcall(t.SetTexture, t, TEX .. file, "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(TEX .. file) end
	t:SetSize(size, size)
	t:SetPoint("CENTER")
	if r then t:SetVertexColor(r, g, bl) end
	return t
end
local function make(name, dbKey, angle, icon, iconSize, title, tip, onClick)
	local b = CreateFrame("Button", name, Minimap)
	b.dbKey, b.defaultAngle = dbKey, angle
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	art(b, "BACKGROUND", "CircleHD", 31, 0.04, 0.031, 0.02, 0)
	art(b, "BACKGROUND", "CircleHD", 28, 0.15, 0.12, 0.09, 1)
	b.icon = art(b, "ARTWORK", icon, iconSize)
	art(b, "OVERLAY", "TrailRing", 30, 0.788, 0.635, 0.29)
	art(b, "HIGHLIGHT", "TrailRing", 30, 0.98, 0.82, 0.45)
	art(b, "HIGHLIGHT", "TrailGlow", 45, 1, 0.84, 0.47)
	local function showTip(self)
		if not (api.tools and api.tools.tip) then return end
		local status, lines, feet = tip()
		lines[#lines + 1] = { "drag", "Drag", "move this button" }
		api.tools.tip(self, title, status, lines, feet)
	end
	b:SetScript("OnClick", function(self, mouse)
		onClick(mouse)
		if self:IsMouseOver() then showTip(self) end -- (what a click does now may be new)
	end)
	b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", onDragUpdate) end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", showTip)
	b:SetScript("OnLeave", function(self)
		if api.tools and api.tools.hideTip then api.tools.hideTip(self) end
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
	position(b)
	b:SetShown(not store(dbKey).hide)
	buttons[dbKey] = b
	return b
end

-- a small padlock on the settings button while the tracker is locked
local function paintLock()
	local b = buttons.minimap
	if not b then return end
	if not rawget(b, "lock") then
		b.lock = { art(b, "OVERLAY", "CircleHD", 14, 0.102, 0.071, 0.035, 2), art(b, "OVERLAY", "TrailRing", 14, 0.941, 0.753, 0.376, 3),
			api.tools and api.tools.sign(b, "OVERLAY", "lock", 8, { 0.941, 0.753, 0.376 }) }
		for i, t in ipairs(b.lock) do
			t:ClearAllPoints()
			t:SetPoint("CENTER", b, "BOTTOMRIGHT", -5, 6)
			if i == 3 and t.SetDrawLayer then t:SetDrawLayer("OVERLAY", 4) end
		end
	end
	for _, t in ipairs(b.lock) do t:SetShown(ns.db.locked and true or false) end
end
api.minimapLock = paintLock -- (tests)

local function create()
	make("ForeverTrackerPlusMinimapButton", "minimap", 225, "MapPin", 24, "FTP Settings", function()
		paintLock()
		local locked = ns.db.locked and true or false
		return locked and "Tracker is locked" or "Tracker is unlocked", { { "left", "Click", "open the settings" },
			{ "right", "Right-click", (locked and "unlock" or "lock") .. " the tracker" } }
	end, function(mouse)
			if mouse == "RightButton" then
				api.setLocked(not ns.db.locked)
				ns.say(ns.db.locked and "tracker locked" or "tracker unlocked: drag the green bar")
			elseif api.toggleConfig then
				api.toggleConfig()
			end
		end)
	-- 3.2.6 (user: "Change the minimap icon for /gear to be relevant to gearfinder."): armor, as on its /qt page
	make("ForeverTrackerPlusLootMinimapButton", "minimapLoot", 200, "Icons\\Armor", 18, "FTP Gear Finder", function()
		return nil, { { "left", "Click", "open or close the Gear Finder" } }, { "Also: /gf" }
	end, function()
			if api.toggleLootWindow then api.toggleLootWindow() end
		end)
	paintLock()
	-- locked or unlocked anywhere else (the settings, /qt lock, the tracker's bar)
	if hooksecurefunc and api.setLocked then hooksecurefunc(api, "setLocked", paintLock) end
end

function api.setMinimapShown(shown)
	store("minimap").hide = not shown
	if buttons.minimap then buttons.minimap:SetShown(shown) end
end
function api.setLootMinimapShown(shown)
	store("minimapLoot").hide = not shown or nil
	if buttons.minimapLoot then buttons.minimapLoot:SetShown(shown) end
end
api.minimapButtons = buttons -- (tests)

ns.onLogin[#ns.onLogin + 1] = create
