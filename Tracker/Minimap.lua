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

-- one button: name, saved key, default angle, icon, tooltip lines, click
local function make(name, dbKey, angle, icon, title, lines, onClick)
	local b = CreateFrame("Button", name, Minimap)
	b.dbKey, b.defaultAngle = dbKey, angle
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local background = b:CreateTexture(nil, "BACKGROUND")
	background:SetSize(20, 20)
	background:SetPoint("TOPLEFT", 7, -5)
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	local ic = b:CreateTexture(nil, "ARTWORK")
	ic:SetSize(20, 20)
	ic:SetPoint("TOPLEFT", 6, -5)
	ic:SetTexture(icon)
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b:SetScript("OnClick", function(_, mouse) onClick(mouse) end)
	b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", onDragUpdate) end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine(title)
		for _, l in ipairs(lines) do GameTooltip:AddLine(l, 1, 1, 1) end
		GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	position(b)
	b:SetShown(not store(dbKey).hide)
	buttons[dbKey] = b
	return b
end

local function create()
	make("ForeverTrackerPlusMinimapButton", "minimap", 225, "Interface\\AddOns\\" .. ADDON .. "\\Textures\\MapPin",
		"FTP Settings", { "Left click: settings", "Right click: lock / unlock the tracker" }, function(mouse)
			if mouse == "RightButton" then
				api.setLocked(not ns.db.locked)
				ns.say(ns.db.locked and "tracker locked" or "tracker unlocked: drag the green bar")
			elseif api.toggleConfig then
				api.toggleConfig()
			end
		end)
	-- 3.2.6 (user: "Change the minimap icon for /gear to be relevant to gearfinder."): armor, as on its /qt page
	make("ForeverTrackerPlusLootMinimapButton", "minimapLoot", 200, "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Armor",
		"FTP Gear Finder", { "Click: open or close the Gear Finder in /qt (also /gf)" }, function()
			if api.toggleLootWindow then api.toggleLootWindow() end
		end)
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
