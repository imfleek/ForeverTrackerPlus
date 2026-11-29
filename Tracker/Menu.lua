-- 3.2.2 (user: "A", for ForeverCore note 6): our own right-click menu, in the settings window's look.
-- On WoW Forever, Blizzard's menu code (Blizzard_Menu AcquireMenu) can assert, and then no menu opens. ForeverCore
-- (GPL-3.0-or-later, by cjber) draws its own menus for that reason. This file is our own small menu with the same
-- calls as MenuUtil.CreateContextMenu, so the callers change little:
--     api.contextMenu(owner, function(owner, root)
--         root:CreateTitle("Text"); root:CreateButton("Text", onClick); root:CreateDivider()
--     end)
-- One frame for all menus. It opens at the mouse, and closes on a click on a line, a click anywhere else, Escape, or
-- when its owner hides. The lines are real Buttons (the gamepad's SmartNavigation finds them).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local NAME = "ForeverTrackerPlusMenu"
local ROW_H, PAD, MIN_W = 20, 5, 150
local FALLBACK = { window = { 0.086, 0.071, 0.055 }, edge = { 0.29, 0.243, 0.184 }, on = { 0.788, 0.635, 0.29 },
	rowLabel = { 0.95, 0.92, 0.85 } }
local function colours() return api.themeKit and api.themeKit.C or FALLBACK end

local menu, rows, owner = nil, {}, nil

local function close()
	if menu then menu:Hide() end
end
api.closeContextMenu = close

local function make()
	local C = colours()
	menu = CreateFrame("Frame", NAME, UIParent)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetToplevel(true)
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	local shadow = menu:CreateTexture(nil, "BACKGROUND", nil, -8)
	shadow:SetPoint("TOPLEFT", -3, 3)
	shadow:SetPoint("BOTTOMRIGHT", 4, -5)
	shadow:SetColorTexture(0, 0, 0, 0.35)
	local bg = menu:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(C.window[1], C.window[2], C.window[3], 0.97)
	if api.themeKit and api.themeKit.border then
		api.themeKit.border(menu, C.edge, 1, "BORDER")
	else
		local edge = menu:CreateTexture(nil, "BORDER", nil, -1)
		edge:SetPoint("TOPLEFT", -1, 1)
		edge:SetPoint("BOTTOMRIGHT", 1, -1)
		edge:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 1)
	end
	-- a click anywhere else closes it (the right-click that opens it is a mouse down before this frame shows)
	menu:SetScript("OnEvent", ftpTimed("Tracker/Menu", function(self)
		if self:IsShown() and not self:IsMouseOver() then close() end
	end))
	menu:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
	menu:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN"); owner = nil end)
	-- the owner hides (the tracker fades out, a row is reused): the menu goes too
	menu:SetScript("OnUpdate", function()
		if owner and owner.IsVisible and not owner:IsVisible() then close() end
	end)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, NAME) end
	menu:Hide()
end

local function row(i)
	if rows[i] then return rows[i] end
	local C = colours()
	local r = CreateFrame("Button", nil, menu)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", -PAD, -PAD - (i - 1) * ROW_H)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.16)
	r.bar = r:CreateTexture(nil, "HIGHLIGHT")
	r.bar:SetPoint("TOPLEFT")
	r.bar:SetPoint("BOTTOMLEFT")
	r.bar:SetWidth(2)
	r.bar:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.9)
	r.line = r:CreateTexture(nil, "ARTWORK")
	r.line:SetPoint("LEFT", 4, 0)
	r.line:SetPoint("RIGHT", -4, 0)
	r.line:SetHeight(1)
	r.line:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.9)
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.text:SetPoint("LEFT", 10, 0)
	r.text:SetPoint("RIGHT", -10, 0)
	r.text:SetJustifyH("LEFT")
	if r.text.SetWordWrap then r.text:SetWordWrap(false) end
	r:SetScript("OnClick", function(self)
		local fn = self.fn
		close()
		if type(fn) == "function" then
			local ok, err = pcall(fn)
			if not ok and geterrorhandler then geterrorhandler()(err) end
		end
	end)
	rows[i] = r
	return r
end

-- the "root" the build function fills, as MenuUtil's (only what we use)
local function newRoot()
	local items = {}
	local r = {}
	function r:CreateTitle(text) items[#items + 1] = { kind = "title", text = text } end
	function r:CreateButton(text, fn) items[#items + 1] = { kind = "button", text = text, fn = fn } end
	function r:CreateDivider() items[#items + 1] = { kind = "divider" } end
	function r:SetTag() end
	return r, items
end

local function cursorPoint()
	if not (GetCursorPosition and UIParent and UIParent.GetEffectiveScale) then return 0, 0 end
	local x, y = GetCursorPosition()
	local s = UIParent:GetEffectiveScale() or 1
	if s == 0 then s = 1 end
	return (x or 0) / s, (y or 0) / s
end

function api.contextMenu(ownerFrame, build)
	if type(build) ~= "function" then return false end
	local r, items = newRoot()
	local ok, err = pcall(build, ownerFrame, r)
	if not ok then
		if geterrorhandler then geterrorhandler()(err) end
		return false
	end
	-- a divider at the start or the end is dropped
	while items[#items] and items[#items].kind == "divider" do items[#items] = nil end
	while items[1] and items[1].kind == "divider" do table.remove(items, 1) end
	if #items == 0 then return false end
	if not menu then make() end
	local C = colours()
	local width = MIN_W
	for i, item in ipairs(items) do
		local rw = row(i)
		rw.fn = item.kind == "button" and item.fn or false
		rw.text:SetText(item.text or "")
		rw.line:Hide(); rw.text:Show()
		if item.kind == "title" then
			rw.text:SetTextColor(C.on[1], C.on[2], C.on[3])
			rw:EnableMouse(false)
		elseif item.kind == "divider" then
			rw.text:Hide(); rw.line:Show()
			rw:EnableMouse(false)
		else
			rw.text:SetTextColor(C.rowLabel[1], C.rowLabel[2], C.rowLabel[3])
			rw:EnableMouse(true)
		end
		rw:Show()
		local w = rw.text.GetStringWidth and tonumber(rw.text:GetStringWidth()) or 0
		if w + 20 + PAD * 2 > width then width = w + 20 + PAD * 2 end
	end
	for i = #items + 1, #rows do rows[i]:Hide() end
	menu:SetSize(math.min(math.ceil(width), 360), PAD * 2 + #items * ROW_H)
	local x, y = cursorPoint()
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x + 2, y - 2)
	owner = ownerFrame
	menu:Show()
	menu:Raise()
	return true
end
api.contextMenuRows = function() return rows end -- (tests)
api.contextMenuFrame = function() return menu end -- (tests)

-- made at login, so it is never first made while a window is open (a ForeverCore gamepad note)
ns.onLogin[#ns.onLogin + 1] = function() if not menu then make() end end
