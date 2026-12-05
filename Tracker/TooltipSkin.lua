-- ForeverTrackerPlus 3.2.6: our tooltips in the addon's own look (user picked "All of them" from the beautified
-- concepts: a dark warm body, a gold edge, a gold line along the top, blue click hints).
--
-- Our code shows its tooltips on the game's GameTooltip (other addons may add lines to it, and item tooltips need it).
-- So the GameTooltip itself is re-coloured, only while its owner is one of our frames: the owner, or a frame it sits
-- in, is named ForeverTrackerPlus* or RXPFT*, or carries ftpTip = true (frames on the game's maps). When it hides, or
-- is taken by any other frame, the game's own look comes back (GameTooltip_SetBackdropStyle, the default style).
-- Lines that start with Click, Shift, Ctrl, Alt, Right-click, Left-click or Drag turn blue (the hints).
-- Nothing is done in combat that the game forbids: colours and one texture of our own only; secret texts are skipped.
-- Option: Settings > Helpers > On screen > "Our tooltip look" (db.tooltipSkin, on by default).
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local BODY = { 0.071, 0.055, 0.035, 0.96 }
local EDGE = { 0.541, 0.416, 0.184, 1 }
local TOP = { 0.784, 0.604, 0.227, 1 }
local HINT = { 0.561, 0.753, 0.941 }
local HINT_WORDS = { "Click", "Shift", "Ctrl", "Alt", "Right-click", "Left-click", "Right click", "Left click", "Drag",
	"Hold", "Middle-click" }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function on() return not (ns.db and ns.db.tooltipSkin == false) end

-- the owner (or a frame it sits in) is ours
local function ours(owner)
	local f, depth = owner, 0
	while type(f) == "table" and depth < 12 do
		if rawget(f, "ftpTip") then return true end
		local ok, name = pcall(function() return f.GetName and f:GetName() end)
		if ok and type(name) == "string" and not isSecret(name)
			and (name:find("^ForeverTrackerPlus") or name:find("^RXPFT")) then return true end
		local okP, p = pcall(function() return f.GetParent and f:GetParent() end)
		if not okP or p == f then break end
		f, depth = p, depth + 1
	end
	return false
end
api.tooltipOwnerIsOurs = ours -- (tests)

local function nine(tip)
	local n = rawget(tip, "NineSlice")
	return type(n) == "table" and n or nil
end
local function colourHints(tip)
	local name = tip.GetName and tip:GetName()
	if type(name) ~= "string" then return end
	for i = 2, (tip.NumLines and tip:NumLines()) or 0 do
		local fs = _G[name .. "TextLeft" .. i]
		local ok, t = pcall(function() return fs and fs:GetText() end)
		if ok and type(t) == "string" and not isSecret(t) then
			local plain = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
			for _, w in ipairs(HINT_WORDS) do
				if plain:sub(1, #w) == w then pcall(fs.SetTextColor, fs, HINT[1], HINT[2], HINT[3]); break end
			end
		end
	end
end
local function skin(tip)
	local n = nine(tip)
	if n then
		if n.SetCenterColor then pcall(n.SetCenterColor, n, BODY[1], BODY[2], BODY[3], BODY[4]) end
		if n.SetBorderColor then pcall(n.SetBorderColor, n, EDGE[1], EDGE[2], EDGE[3], EDGE[4]) end
	elseif tip.SetBackdropColor then
		pcall(tip.SetBackdropColor, tip, BODY[1], BODY[2], BODY[3], BODY[4])
		if tip.SetBackdropBorderColor then pcall(tip.SetBackdropBorderColor, tip, EDGE[1], EDGE[2], EDGE[3], EDGE[4]) end
	end
	local line = rawget(tip, "ftpTopLine")
	if not line and tip.CreateTexture then
		line = tip:CreateTexture(nil, "OVERLAY")
		line:SetColorTexture(TOP[1], TOP[2], TOP[3], TOP[4])
		line:SetHeight(2)
		line:SetPoint("TOPLEFT", tip, "TOPLEFT", 3, -3)
		line:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -3, -3)
		tip.ftpTopLine = line
	end
	if line then line:Show() end
	colourHints(tip)
	tip.ftpSkinned = true
end
local function unskin(tip)
	if not rawget(tip, "ftpSkinned") then return end
	tip.ftpSkinned = nil
	local line = rawget(tip, "ftpTopLine")
	if line then line:Hide() end
	local style = rawget(_G, "GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT")
	local set = rawget(_G, "GameTooltip_SetBackdropStyle")
	if type(set) == "function" and style then
		pcall(set, tip, style)
		return
	end
	local n = nine(tip)
	local bg, edge = rawget(_G, "TOOLTIP_DEFAULT_BACKGROUND_COLOR"), rawget(_G, "TOOLTIP_DEFAULT_COLOR")
	if n and bg and edge and bg.GetRGB and edge.GetRGB then
		if n.SetCenterColor then pcall(n.SetCenterColor, n, bg:GetRGB()) end
		if n.SetBorderColor then pcall(n.SetBorderColor, n, edge:GetRGB()) end
	end
end
api.tooltipSkinForTests = { skin = skin, unskin = unskin }

local hooked = {}
local function hook(tip)
	if type(tip) ~= "table" or hooked[tip] or not hooksecurefunc then return end
	hooked[tip] = true
	hooksecurefunc(tip, "SetOwner", function(self, owner)
		self.ftpOurs = on() and ours(owner) or nil
		if not self.ftpOurs then unskin(self) end
	end)
	hooksecurefunc(tip, "Show", function(self)
		if rawget(self, "ftpOurs") and on() then skin(self) else unskin(self) end
	end)
	if tip.HookScript then
		tip:HookScript("OnHide", function(self) self.ftpOurs = nil; unskin(self) end)
	end
end
api.tooltipSkinHook = hook -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	hook(rawget(_G, "GameTooltip"))
end

-- Settings > Tooltips > General (3.2.8: Config.lua api.tooltipRows; it was on Helpers > On screen)
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "general", declare = function(k)
	k.check("Our tooltip look", function() return on() end,
		function(v) ns.db.tooltipSkin = v and true or false end)
	k.help("this addon's tooltips get a dark body, a gold edge and blue click hints; other tooltips stay as they are")
end }
