-- 3.2.2 (user: "A", for ForeverCore note 6): our own right-click menu, in the settings window's look.
-- On WoW Forever, Blizzard's menu code (Blizzard_Menu AcquireMenu) can assert, and then no menu opens. ForeverCore
-- (GPL-3.0-or-later, by cjber) draws its own menus for that reason. This file is our own small menu with the same
-- calls as MenuUtil.CreateContextMenu, so the callers change little:
--     api.contextMenu(owner, function(owner, root)
--         root:CreateTitle("Text"); root:CreateButton("Text", onClick); root:CreateDivider()
--     end)
-- One frame for all menus. It opens at the mouse, and closes on a click on a line, a click anywhere else, Escape, or
-- when its owner hides. The lines are real Buttons (the gamepad's SmartNavigation finds them).
-- 3.3.4 (the Trail look, user picked the concept art): the menu is a near black card; a line can have a sign, a note on
-- the right and a colour: CreateButton(text, fn, { icon = sign name, note = "Ctrl+click", color = , iconColor = }),
-- CreateTitle(text, a quiet second line). root.items is the list itself (QuestMenu.lua puts the quest menu in order).
-- api.tools: the parts all our small windows share (group finder, bug report, copy box, debug, conflict question):
--   tools.sign(parent, layer, name, size, color)   a line sign of Textures/ToolSigns.tga (tests/make_toolsigns.py)
--   tools.text(parent, scale, color)               text in the settings window's font and size
--   tools.button(parent, label, width, fn, main)   dark button; main = gold (the one we advise)
--   tools.key(parent, "Ctrl")                      a key cap        tools.field(frame)   a dark text field behind a frame
--   tools.window(name, w, h, title, icon, escape)  gold edged window with a title bar and an X; .top = where it begins
--   tools.tip(owner, title, status, rows, feet)    a card that lists each click: rows = { { sign, "Click", "what" }, ... }
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local NAME = "ForeverTrackerPlusMenu"
local PAD, MIN_W, MAX_W = 6, 150, 360
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local FALLBACK = { window = { 0.086, 0.071, 0.055 }, edge = { 0.541, 0.416, 0.184 }, on = { 0.788, 0.635, 0.29 },
	titleTop = { 0.176, 0.153, 0.122 }, titleBottom = { 0.102, 0.082, 0.067 }, titleLine = { 0.353, 0.267, 0.125 },
	gold = { 0.941, 0.753, 0.376 }, headText = { 0.949, 0.902, 0.784 }, label = { 0.86, 0.83, 0.77 },
	subLabel = { 0.6, 0.573, 0.522 }, rowLabel = { 0.95, 0.92, 0.85 }, value = { 0.847, 0.812, 0.749 },
	panelEdge = { 0.231, 0.192, 0.157 }, ctrlTop = { 0.173, 0.149, 0.125 }, ctrlBottom = { 0.082, 0.067, 0.055 },
	ctrlEdge = { 0.353, 0.298, 0.227 }, onKnob = { 0.102, 0.071, 0.035 } }
local QUIET, CARD, CARD_LINE = { 0.725, 0.737, 0.769 }, { 0.055, 0.059, 0.071 }, { 0.24, 0.25, 0.27 }
local FIELD, KEY_TEXT = { 0.039, 0.031, 0.027 }, { 1, 0.906, 0.69 }
local function kit() return api.themeKit end
local function colours() return kit() and kit().C or FALLBACK end
local function num(v, or_) return type(v) == "number" and v or or_ end

---------------------------------------------------------------------------------------------------------------------
-- The shared parts
---------------------------------------------------------------------------------------------------------------------
local tools = {}
api.tools = tools
local function scale() return kit() and kit().ts and kit().ts() or 1 end
tools.scale = scale -- (the settings window's text size: rows grow with it)

local function solid(parent, layer, c, a, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end
local function gradient(t, top, bottom)
	if kit() and kit().gradient then kit().gradient(t, top, bottom) else t:SetColorTexture(top[1], top[2], top[3], 1) end
end
local function edges(parent, c, layer, a)
	for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = solid(parent, layer or "BORDER", c, a)
		t:SetPoint(e[1])
		t:SetPoint(e[2])
		t:SetSize(1, 1)
	end
end

local CELL = { group = 0, focus = 1, map = 2, book = 3, share = 4, link = 5, hide = 6, trash = 7, left = 8, right = 9,
	drag = 10, close = 11, lock = 12 }
local function setSign(t, name)
	local n = CELL[name]
	if not n then t:Hide() return end
	local x, y = n % 4, math.floor(n / 4)
	t:SetTexCoord(x / 4, (x + 1) / 4, y / 4, (y + 1) / 4)
	t:Show()
end
function tools.sign(parent, layer, name, size, c)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	if not pcall(t.SetTexture, t, TEX .. "ToolSigns", nil, nil, "TRILINEAR") then t:SetTexture(TEX .. "ToolSigns") end
	t:SetSize(size, size)
	if c then t:SetVertexColor(c[1], c[2], c[3]) end
	setSign(t, name)
	return t
end

function tools.text(parent, k, c)
	local fs
	if kit() and kit().text then
		fs = kit().text(parent, "GameFontHighlight", k or 1, c)
		-- the player's font and size at once (Config.lua keeps it in its list for later changes)
		local font, size, flags = fs:GetFont()
		if font and size then pcall(fs.SetFont, fs, api.fontPath and api.fontPath() or font, size * scale(), flags) end
	else
		fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		if c then fs:SetTextColor(c[1], c[2], c[3]) end
	end
	fs:SetJustifyH("LEFT")
	return fs
end
function tools.width(fs) return num(fs.GetStringWidth and fs:GetStringWidth(), 0) end
function tools.height(fs) return num(fs.GetStringHeight and fs:GetStringHeight(), 14) end

function tools.field(f)
	solid(f, "BACKGROUND", FIELD):SetAllPoints()
	edges(f, colours().panelEdge)
end

function tools.button(parent, label, width, onClick, main)
	local C = colours()
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 26)
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	if main then gradient(bg, { 0.851, 0.698, 0.337 }, { 0.663, 0.502, 0.196 }) else gradient(bg, C.ctrlTop, C.ctrlBottom) end
	edges(b, main and C.gold or C.ctrlEdge)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, main and 0.25 or 0.12)
	b.label = tools.text(b, 1, main and C.onKnob or C.headText)
	if main and b.label.SetShadowColor then b.label:SetShadowColor(0, 0, 0, 0) end -- (dark on gold)
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	b:SetScript("OnClick", onClick)
	-- as wide as its words need at any font and size
	function b:Fit() self:SetSize(math.max(width, math.ceil(tools.width(self.label)) + 20), math.ceil(26 * scale())) end
	b:SetScript("OnShow", b.Fit) -- (the text size may be new)
	return b
end

function tools.key(parent, label)
	local C = colours()
	local f = CreateFrame("Frame", nil, parent)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	gradient(bg, { 0.227, 0.192, 0.157 }, { 0.118, 0.098, 0.078 })
	edges(f, C.edge)
	f.label = tools.text(f, 0.95, KEY_TEXT)
	f.label:SetPoint("CENTER")
	f.label:SetText(label)
	function f:Fit() self:SetSize(math.ceil(tools.width(self.label)) + 12, math.ceil(18 * scale())) end
	f:SetScript("OnShow", f.Fit)
	f:Fit()
	return f
end

-- a card (T.card) behind a frame: call it again when the size changes
local function cardOf(f)
	local T = api.trail
	if T and T.card then return (T.card(f)) end
	solid(f, "BACKGROUND", CARD, 0.96, -8):SetAllPoints()
	edges(f, CARD_LINE)
	return function() end
end

function tools.window(name, w, h, title, icon, escape)
	local C = colours()
	local f = CreateFrame("Frame", name, UIParent)
	f:SetSize(w, h)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	solid(f, "BACKGROUND", C.window, 0.98, -7):SetAllPoints()
	if kit() and kit().border then kit().border(f, C.edge, 1, "BORDER") else edges(f, C.edge) end
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 4, -4)
	bar:SetPoint("TOPRIGHT", -4, -4)
	bar:SetHeight(30)
	local bg = bar:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	gradient(bg, C.titleTop, C.titleBottom)
	local line = solid(bar, "BORDER", C.titleLine)
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	line:SetHeight(1)
	bar.icon = bar:CreateTexture(nil, "ARTWORK")
	bar.icon:SetSize(20, 20)
	bar.icon:SetPoint("LEFT", 8, 0)
	if icon then bar.icon:SetTexture(TEX .. icon) end
	f.title = tools.text(bar, 1.2, C.gold)
	f.title:SetPoint("LEFT", icon and 36 or 10, 0)
	f.title:SetPoint("RIGHT", -34, 0)
	f.title:SetWordWrap(false)
	f.title:SetText(title)
	local x = CreateFrame("Button", nil, bar)
	x:SetSize(26, 26)
	x:SetPoint("RIGHT", -2, 0)
	tools.sign(x, "ARTWORK", "close", 14, C.label):SetPoint("CENTER")
	tools.sign(x, "HIGHLIGHT", "close", 14, C.gold):SetPoint("CENTER")
	x:SetScript("OnClick", function() f:Hide() end)
	f.close = x
	f.top = 42
	if escape and type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, name) end
	f:Hide()
	return f
end

-- the card that lists each click. With "Our tooltip look" off: the game's tooltip with the same words (LayerButton.lua)
local tip
local function makeTip()
	local C = colours()
	tip = CreateFrame("Frame", "ForeverTrackerPlusClickTip", UIParent)
	tip:SetFrameStrata("TOOLTIP")
	tip:SetClampedToScreen(true)
	tip.fit = cardOf(tip)
	tip.title = tools.text(tip, 1.15, C.gold)
	tip.title:SetPoint("TOPLEFT", 12, -9)
	tip.status = tools.text(tip, 0.92, QUIET)
	tip.status:SetPoint("TOPRIGHT", -12, -11)
	tip.rows, tip.feet = {}, {}
	tip:Hide()
end
local function tipRow(i)
	local C = colours()
	local r = tip.rows[i]
	if not r then
		r = { sign = tools.sign(tip, "ARTWORK", "left", 17), head = tools.text(tip, 1, C.headText), text = tools.text(tip, 1, C.label) }
		tip.rows[i] = r
	end
	return r
end
function tools.tip(owner, title, status, rows, feet)
	if ns.db and ns.db.tooltipSkin == false and api.plainTip then
		if tip then tip:Hide() end
		api.plainTip(owner, title, status, rows, feet)
		return
	end
	local C = colours()
	if not tip then makeTip() end
	for i = 1, #rows do tipRow(i) end
	for i = #tip.feet + 1, #(feet or {}) do
		tip.feet[i] = tools.text(tip, 0.92, QUIET)
		if tip.feet[i].SetWordWrap then tip.feet[i]:SetWordWrap(false) end
	end
	local k = scale()
	tip.title:SetText(title)
	tip.status:SetText(status or "")
	local headW, width, y = 0, tools.width(tip.title) + 24 + tools.width(tip.status) + (status and 20 or 0), 9 + math.ceil(22 * k)
	for i, row in ipairs(rows) do
		local r = tip.rows[i]
		setSign(r.sign, row[1])
		r.head:SetText(row[2]); r.text:SetText(row[3])
		local c = row[4] or C.label
		r.text:SetTextColor(c[1], c[2], c[3])
		headW = math.max(headW, tools.width(r.head))
	end
	local rowH = math.ceil(20 * k)
	for i, r in ipairs(tip.rows) do
		local on = rows[i] ~= nil
		r.sign:SetShown(on); r.head:SetShown(on); r.text:SetShown(on)
		if on then
			for _, p in ipairs({ { r.sign, 10 }, { r.head, 32 }, { r.text, 32 + headW + 12 } }) do
				p[1]:ClearAllPoints()
				p[1]:SetPoint("LEFT", tip, "TOPLEFT", p[2], -y - rowH / 2)
			end
			width = math.max(width, 32 + headW + 12 + tools.width(r.text) + 12)
			y = y + rowH
		end
	end
	if feet and #feet > 0 then y = y + 4 end
	for i, fs in ipairs(tip.feet) do
		local text = feet and feet[i]
		fs:SetShown(text ~= nil)
		if text then
			fs:SetText(text)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", 12, -y)
			width = math.max(width, tools.width(fs) + 24)
			y = y + math.ceil(15 * k)
		end
	end
	width, y = math.ceil(width), y + 9
	tip:SetSize(width, y)
	tip.fit(width, y)
	tip:ClearAllPoints()
	-- beside the button, on the side with more room
	local s = owner.GetEffectiveScale and num(owner:GetEffectiveScale(), 1) or 1
	local us = UIParent.GetEffectiveScale and num(UIParent:GetEffectiveScale(), 1) or 1
	local x, screen = owner.GetCenter and num((owner:GetCenter()), nil), num(UIParent.GetWidth and UIParent:GetWidth(), 0)
	if x and x * s < screen * us / 2 then tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 8, 4)
	else tip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -8, 4) end
	tip.owner = owner
	tip:Show()
end
function tools.hideTip(owner)
	if tip and (not owner or tip.owner == owner) then tip:Hide() end
end
tools.tipFrame = function() return tip end -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The menu
---------------------------------------------------------------------------------------------------------------------
local menu, rows, owner = nil, {}, nil

local function close()
	if menu then menu:Hide() end
end
api.closeContextMenu = close

local function make()
	menu = CreateFrame("Frame", NAME, UIParent)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetToplevel(true)
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	menu.fit = cardOf(menu)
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
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	if kit() and kit().hGradient then kit().hGradient(r.hl, C.on, 0.42, 0.12) else r.hl:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.2) end
	edges(r, C.gold, "HIGHLIGHT", 0.55)
	r.line = solid(r, "ARTWORK", CARD_LINE)
	r.line:SetHeight(1)
	r.icon = tools.sign(r, "ARTWORK", "group", 14)
	r.icon:SetPoint("LEFT", 9, 0)
	r.text = tools.text(r, 1)
	if r.text.SetWordWrap then r.text:SetWordWrap(false) end
	r.sub = tools.text(r, 0.9, QUIET)
	if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
	r.sub:SetPoint("LEFT", 10, 0)
	r.sub:SetPoint("RIGHT", -10, 0)
	r.note = tools.text(r, 0.88, { 0.89, 0.827, 0.659 })
	r.note:SetPoint("RIGHT", -10, 0)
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
	local r = { ftpMenu = true, items = items }
	function r:CreateTitle(text, sub) items[#items + 1] = { kind = "title", text = text, sub = sub } end
	function r:CreateButton(text, fn, o)
		o = o or {}
		items[#items + 1] = { kind = "button", text = text, fn = fn, icon = o.icon, note = o.note, color = o.color, iconColor = o.iconColor }
	end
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
	for i = 1, #items do row(i) end
	local k, signs = scale(), false
	for _, item in ipairs(items) do signs = signs or item.icon ~= nil end
	local left = signs and 32 or 10
	local width, y = MIN_W, PAD
	for i, item in ipairs(items) do
		local rw, title, button = rows[i], item.kind == "title", item.kind == "button"
		rw.fn = button and item.fn or false
		rw.text:SetText(item.text or "")
		rw.sub:SetText(title and item.sub or "")
		rw.note:SetText(button and item.note or "")
		rw.text:SetShown(item.kind ~= "divider")
		rw.sub:SetShown(title and item.sub ~= nil)
		rw.note:SetShown(button and item.note ~= nil)
		if button and item.icon then
			setSign(rw.icon, item.icon)
			local c = item.iconColor or item.color or { 0.788, 0.749, 0.659 }
			rw.icon:SetVertexColor(c[1], c[2], c[3])
		else
			rw.icon:Hide()
		end
		rw:EnableMouse(button)
		local h = math.ceil(23 * k)
		rw.line:ClearAllPoints()
		if title then
			h = math.ceil(22 * k) + (item.sub and math.ceil(15 * k) or 0) + 7
			rw.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			rw.line:SetPoint("BOTTOMLEFT", 6, 3)
			rw.line:SetPoint("BOTTOMRIGHT", -6, 3)
			-- a line under the title, unless the menu puts its own divider there
			rw.line:SetShown(items[i + 1] ~= nil and items[i + 1].kind ~= "divider")
		elseif button then
			local c = item.color or C.rowLabel
			rw.text:SetTextColor(c[1], c[2], c[3])
			rw.line:Hide()
		else
			h = 9
			rw.line:SetPoint("LEFT", 6, 0)
			rw.line:SetPoint("RIGHT", -6, 0)
			rw.line:Show()
		end
		local x = title and 10 or left
		local noteW = button and item.note and tools.width(rw.note) + 16 or 0
		rw.text:ClearAllPoints()
		local up = title and (math.ceil(11 * k) - h / 2) or 0 -- (the title sits at the top of its row)
		rw.text:SetPoint("LEFT", x, -up)
		rw.text:SetPoint("RIGHT", -10 - noteW, -up)
		if title then
			local down = h / 2 - math.ceil(22 * k) - math.ceil(7 * k)
			rw.sub:SetPoint("LEFT", 10, down)
			rw.sub:SetPoint("RIGHT", -10, down)
		end
		rw:ClearAllPoints()
		rw:SetPoint("TOPLEFT", PAD, -y)
		rw:SetPoint("TOPRIGHT", -PAD, -y)
		rw:SetHeight(h)
		rw:Show()
		y = y + h
		width = math.max(width, tools.width(rw.text) + x + 12 + noteW + PAD * 2, title and tools.width(rw.sub) + 22 + PAD * 2 or 0)
	end
	for i = #items + 1, #rows do rows[i]:Hide() end
	width, y = math.min(math.ceil(width), MAX_W), y + PAD
	menu:SetSize(width, y)
	menu.fit(width, y)
	local cx, cy = cursorPoint()
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx + 2, cy - 2)
	owner = ownerFrame
	menu:Show()
	menu:Raise()
	return true
end
api.contextMenuRows = function() return rows end -- (tests)
api.contextMenuFrame = function() return menu end -- (tests)

-- made at login, so it is never first made while a window is open (a ForeverCore gamepad note)
ns.onLogin[#ns.onLogin + 1] = function() if not menu then make() end end
