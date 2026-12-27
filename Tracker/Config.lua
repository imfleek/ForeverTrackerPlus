-- Settings window: /qt or /qt config, or the minimap button.
--
-- Look (accepted mock-up "Option A: Classic Options", after WoW Forever's own Options window, with Option B's on/off
-- switches and colour swatches):
--   title bar with the addon name and Forever's red close button; a category list on the left (gold group headers
--   Quest Tracker / RXP Tracker / Settings window, gold page names, the open page highlighted); a search box above
--   a dark page panel with the page title, a red "Defaults" button, and label-left / control-right rows: on/off
--   switches, < value > pickers that also open a list, sliders with a diamond thumb and step arrows, colour swatches
--   with a custom-colour button. 3.1.2: the version, the window's opacity and the search box sit in the title bar;
--   no bottom bar.
-- 3.3.4 (user picked the concept art): the category list shows one group open, the others in one line with their number
--   of sections, and the profile at the bottom. A page's groups are lines that say in words how they are set; one is
--   open at a time. Beside the quest pages a live preview (ConfigPreview.lua: our own sample list, never the real
--   tracker) shows each change; the part a setting changes lights up. A changed setting has an arrow that puts it back.
--   The search shows every match with its own control. The Animations page has a stage that plays an effect.
-- Artwork is drawn with plain textures (colours from the mock-up); buttons, the close button, the search box and the
-- scroll frame are Forever's native templates, each with a plain fallback if a template is missing.
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local frame, panel, scroll, content, scrollbar, searchBox, pageTitle, defaultsButton
local items = {}
local loading = false
local sweepReset = false -- 3.2: "Defaults" was pressed: sliders slide back (buildSlider)
local glowList, lastGlowQuery = {}, "" -- 3.2: the search's matching names, and the search they last flashed for
local activePage = "questlist"
local declaringPage = "questlist"
local MIN_W, MIN_H, MAX_W, MAX_H = 720, 480, 1400, 1100
local DEFAULT_W, DEFAULT_H = 1000, 700 -- (room for the preview)
local SIDEBAR_W = 190

-- colours from the accepted mock-up
local C = {
	-- 3.2.6 (user picked "All of them" from the beautified concepts): a gold edge with a dark gold line inside it, a
	-- gold line under the title bar; every window in this look gets them (border() below draws the inner line)
	window = { 0.086, 0.071, 0.055 }, edge = { 0.541, 0.416, 0.184 }, inner = { 0.227, 0.173, 0.086 },
	titleTop = { 0.176, 0.153, 0.122 }, titleBottom = { 0.102, 0.082, 0.067 }, titleLine = { 0.353, 0.267, 0.125 },
	gold = { 0.941, 0.753, 0.376 }, hint = { 0.561, 0.753, 0.941 },
	headTop = { 0.2, 0.169, 0.129 }, headBottom = { 0.106, 0.086, 0.071 }, headEdge = { 0.31, 0.259, 0.196 },
	headText = { 0.949, 0.902, 0.784 },
	panel = { 0.059, 0.047, 0.039 }, panelEdge = { 0.231, 0.192, 0.157 },
	-- 3.2 (user: the grey text "is hard to see and read"; the hint lines may stay grey): names brighter
	label = { 0.86, 0.83, 0.77 }, subLabel = { 0.6, 0.573, 0.522 }, rowLabel = { 0.95, 0.92, 0.85 }, pageTitle = { 0.941, 0.902, 0.824 },
	value = { 0.847, 0.812, 0.749 },
	ctrlTop = { 0.173, 0.149, 0.125 }, ctrlBottom = { 0.082, 0.067, 0.055 }, ctrlEdge = { 0.353, 0.298, 0.227 },
	arrow = { 0.784, 0.69, 0.478 },
	track = { 0.082, 0.067, 0.051 }, trackEdge = { 0.302, 0.255, 0.2 }, thumb = { 0.71, 0.58, 0.39 },
	on = { 0.788, 0.635, 0.29 }, onKnob = { 0.102, 0.071, 0.035 }, off = { 0.22, 0.188, 0.153 },
	offKnob = { 0.56, 0.525, 0.463 }, ring = { 0.953, 0.875, 0.659 },
	rowLine = { 0.165, 0.137, 0.11 }, -- 3.3.4: between a page's lines
	list = { 0.02, 0.016, 0.012 }, listText = { 0.941, 0.902, 0.824 },
}
-- preset colours offered next to the custom-colour button
local SWATCHES = {
	{ "Green", { 0.2, 0.85, 0.55 } }, { "Gold", { 1, 0.82, 0 } }, { "Blue", { 0.31, 0.64, 1 } },
	{ "Purple", { 0.69, 0.53, 1 } }, { "White", { 1, 1, 1 } },
}
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow" -- points right

---------------------------------------------------------------------------------------------------------------------
-- Drawing helpers
---------------------------------------------------------------------------------------------------------------------
local function create(kind, name, parent, template)
	if template then
		local ok, f = pcall(CreateFrame, kind, name, parent, template)
		if ok and f then return f, true end
	end
	return CreateFrame(kind, name, parent), false
end

local function solid(parent, layer, c, a, sub)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end

-- vertical gradient (top colour, bottom colour); a flat middle colour where gradients are missing
local function gradient(t, top, bottom, alphaTop, alphaBottom)
	t:SetColorTexture(1, 1, 1, 1)
	local ok = false
	if t.SetGradient and CreateColor then
		ok = pcall(t.SetGradient, t, "VERTICAL",
			CreateColor(bottom[1], bottom[2], bottom[3], alphaBottom or 1), CreateColor(top[1], top[2], top[3], alphaTop or 1))
	end
	if not ok then
		t:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, alphaTop or 1)
	end
end
local function hGradient(t, c, alphaLeft, alphaRight)
	t:SetColorTexture(1, 1, 1, 1)
	local ok = false
	if t.SetGradient and CreateColor then
		ok = pcall(t.SetGradient, t, "HORIZONTAL", CreateColor(c[1], c[2], c[3], alphaLeft), CreateColor(c[1], c[2], c[3], alphaRight))
	end
	if not ok then t:SetColorTexture(c[1], c[2], c[3], (alphaLeft + alphaRight) / 2) end
end

local function border(parent, c, size, layer, a)
	local list = {}
	local function edge(p1, p2, w, h)
		local t = parent:CreateTexture(nil, layer or "BORDER")
		t:SetColorTexture(c[1], c[2], c[3], a or 1)
		t:SetPoint(p1)
		t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		list[#list + 1] = t
	end
	size = size or 1
	edge("TOPLEFT", "TOPRIGHT", nil, size)
	edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, size)
	edge("TOPLEFT", "BOTTOMLEFT", size, nil)
	edge("TOPRIGHT", "BOTTOMRIGHT", size, nil)
	-- 3.2.6: a window's gold edge (C.edge) gets a dark gold line 2 px inside it (the concepts' double frame)
	if c == C.edge and size == 1 then
		local ic, inset = C.inner, 3
		local function inner(p1, x1, y1, p2, x2, y2, w, h)
			local t = parent:CreateTexture(nil, layer or "BORDER")
			t:SetColorTexture(ic[1], ic[2], ic[3], a or 1)
			t:SetPoint(p1, parent, p1, x1, y1)
			t:SetPoint(p2, parent, p2, x2, y2)
			if w then t:SetWidth(w) end
			if h then t:SetHeight(h) end
			list[#list + 1] = t
		end
		inner("TOPLEFT", inset, -inset, "TOPRIGHT", -inset, -inset, nil, 1)
		inner("BOTTOMLEFT", inset, inset, "BOTTOMRIGHT", -inset, inset, nil, 1)
		inner("TOPLEFT", inset, -inset, "BOTTOMLEFT", inset, inset, 1, nil)
		inner("TOPRIGHT", -inset, -inset, "BOTTOMRIGHT", -inset, inset, 1, nil)
	end
	return list
end

-- A filled circle: the addon's anti-aliased 256 px circle (Textures/CircleHD.tga, white), tinted by paint. Drawn with
-- trilinear filtering so it stays smooth at any size; the game's 64 px portrait mask made jagged edges.
local CIRCLE_HD = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleHD"
local CIRCLE_SHADOW = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleShadow"
local function tinted(parent, file, layer, sub)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
	if not pcall(t.SetTexture, t, file, "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(file) end
	t.qtsTinted = true
	return t
end
local function circle(parent, layer, sub) return tinted(parent, CIRCLE_HD, layer, sub) end
local function paint(t, c, a)
	if t.qtsTinted then t:SetVertexColor(c[1], c[2], c[3], a or 1) else t:SetColorTexture(c[1], c[2], c[3], a or 1) end
end

-- control background: dark gradient with an edge, as on the Options window's pickers
local function controlBg(f)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	gradient(bg, C.ctrlTop, C.ctrlBottom)
	border(f, C.ctrlEdge, 1, "BORDER")
	local hl = f:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.08)
end

local function arrowTexture(parent, left, size)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetTexture(ARROW)
	t:SetSize(size, size)
	t:SetVertexColor(C.arrow[1], C.arrow[2], C.arrow[3])
	if left then t:SetTexCoord(1, 0, 0, 1) end
	return t
end

local function sound(on)
	if not (PlaySound and SOUNDKIT) then return end
	local id = on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
	if id then (root.playSound or pcall)(PlaySound, id) end
end

-- Settings text size: every label registers with its own base font; the size option scales them all and the rows
-- grow with them.
local fontList = {}
-- the window's text size, 80-125 % (larger sizes no longer fit the window's layout)
local TEXT_MIN, TEXT_MAX = 0.8, 1.25
local function ts()
	local k = tonumber(ns.db and ns.db.configTextSize) or 1
	return math.min(math.max(k, TEXT_MIN), TEXT_MAX)
end
local function reg(fs)
	local font, size, flags = fs:GetFont()
	if font and size then fontList[#fontList + 1] = { fs = fs, font = font, size = size, flags = flags } end
	return fs
end
local function text(parent, template, scale, c, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY", template or "GameFontHighlight")
	local font, size, flags = fs:GetFont()
	if font and size and scale and scale ~= 1 then fs:SetFont(font, size * scale, flags) end
	if c then fs:SetTextColor(c[1], c[2], c[3]) end
	return reg(fs)
end

-- Buttons grow to fit their label at any text size or font (no "..." cut-off).
local allButtons = {}
local function fitButton(button)
	local fs = rawget(button, "qtsText") or (button.GetFontString and button:GetFontString())
	if type(fs) ~= "table" then fs = nil end
	local textW = fs and fs.GetStringWidth and tonumber(fs:GetStringWidth()) or 0
	button:SetWidth(math.max(button.qtsBaseWidth or 0, math.ceil(textW + 28)))
end
-- 3.3.4 (the concept art): a dark button with a bronze edge; button.setGold(true): the gold one, for the main action
local BUTTON_GOLD = { top = { 0.851, 0.698, 0.353 }, bottom = { 0.663, 0.498, 0.18 }, edge = { 0.941, 0.816, 0.514 }, text = { 0.102, 0.071, 0.035 } }
local function makeButton(parent, label, width, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, 24)
	button.qtsBaseWidth = width
	allButtons[#allButtons + 1] = button
	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	gradient(bg, C.ctrlTop, C.ctrlBottom)
	local edges = border(button, C.ctrlEdge, 1, "BORDER")
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 0.9, 0.6, 0.12)
	local t = button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	t:SetPoint("CENTER")
	t:SetWordWrap(false)
	button.qtsText = t
	if button.SetFontString then button:SetFontString(t) end
	if button.SetPushedTextOffset then button:SetPushedTextOffset(1, -1) end
	local gold, on = false, true
	local function colour()
		local c = gold and BUTTON_GOLD.text or C.headText
		t:SetTextColor(c[1], c[2], c[3])
		button:SetAlpha(on and 1 or 0.45)
	end
	function button.setGold(v)
		gold = v and true or false
		if gold then gradient(bg, BUTTON_GOLD.top, BUTTON_GOLD.bottom) else gradient(bg, C.ctrlTop, C.ctrlBottom) end
		local e = gold and BUTTON_GOLD.edge or C.ctrlEdge
		for _, x in ipairs(edges) do x:SetColorTexture(e[1], e[2], e[3], 1) end
		t:SetShadowColor(0, 0, 0, gold and 0 or 1)
		colour()
	end
	colour()
	button:SetScript("OnEnable", function() on = true; colour() end)
	button:SetScript("OnDisable", function() on = false; colour() end)
	button:SetScript("OnClick", onClick)
	button:SetText(label)
	if label ~= "" then fitButton(button) end
	return button
end

-- The window's look for other windows of this addon (the prerequisites window, Prereqs.lua)
-- A standalone on/off switch in the settings' pill style (the Prerequisite Journal uses it): height h px; get() ->
-- on; set(on) after a click. Returns the button; button.redraw() after the state changes elsewhere.
local function makeSwitch(parent, h, get, set)
	local sw = CreateFrame("Button", nil, parent)
	local function pill(layer, sub)
		return { left = circle(sw, layer, sub), right = circle(sw, layer, sub), mid = sw:CreateTexture(nil, layer, nil, sub) }
	end
	local edge, fill = pill("BORDER", 0), pill("ARTWORK", 0)
	local knob = circle(sw, "OVERLAY")
	local function placePill(p, inset, c)
		local d = h - 2 * inset
		p.left:SetSize(d, d); p.left:ClearAllPoints(); p.left:SetPoint("LEFT", inset, 0)
		p.right:SetSize(d, d); p.right:ClearAllPoints(); p.right:SetPoint("RIGHT", -inset, 0)
		p.mid:ClearAllPoints()
		p.mid:SetPoint("TOPLEFT", inset + d / 2, -inset)
		p.mid:SetPoint("BOTTOMRIGHT", -(inset + d / 2), inset)
		paint(p.left, c); paint(p.right, c); paint(p.mid, c)
	end
	h = 2 * math.floor(h / 2 + 0.5)
	local w = math.floor(h * 40 / 22 + 0.5)
	sw:SetSize(w, h)
	function sw.redraw()
		local on = get() and true or false
		placePill(edge, 0, on and { 0.55, 0.43, 0.18 } or C.ctrlEdge)
		placePill(fill, 1, on and C.on or C.off)
		local ks = h - 6
		knob:SetSize(ks, ks)
		local kx = on and ((sw:GetWidth() or 40) - 3 - ks) or 3
		if api.animKnob then api.animKnob(knob, sw, kx)
		else knob:ClearAllPoints(); knob:SetPoint("LEFT", sw, "LEFT", kx, 0) end
		local kc = on and C.onKnob or C.offKnob
		if sw.qtsHover and not on then kc = C.value end
		paint(knob, kc)
	end
	sw:SetScript("OnClick", function()
		local v = not (get() and true or false)
		if PlaySound and SOUNDKIT then
			local _ = (root.playSound or pcall)(PlaySound, v and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		end
		set(v)
		sw.redraw()
	end)
	sw:HookScript("OnEnter", function(self) self.qtsHover = true; self.redraw() end)
	sw:HookScript("OnLeave", function(self) self.qtsHover = false; self.redraw() end)
	sw.redraw()
	return sw
end

api.themeKit = { C = C, create = create, solid = solid, gradient = gradient, border = border, makeButton = makeButton,
	text = text, makeSwitch = makeSwitch }

local function applyFonts()
	local k = ts()
	local chosen = api.fontPath and api.fontPath() -- the font chosen under Text and font (nil: as built)
	for _, entry in ipairs(fontList) do entry.fs:SetFont(chosen or entry.font, entry.size * k, entry.flags) end
	for _, button in ipairs(allButtons) do
		local fs = button.GetFontString and button:GetFontString()
		if fs and button.qtsBaseWidth then
			local _, size, flags = fs:GetFont()
			if chosen and size then pcall(fs.SetFont, fs, chosen, size, flags) end
		end
		if button.qtsBaseWidth and button:GetText() ~= "" then fitButton(button) end
	end
	-- the Prerequisite Journal follows the same text size and font
	if api.refreshPrereqsFonts then api.refreshPrereqsFonts() end
end
-- for the statistics widgets, the setup window and other windows in this look
api.themeKit.ts = ts
api.themeKit.refreshFonts = applyFonts
api.themeKit.circle = circle
api.themeKit.paint = paint
api.themeKit.hGradient = hGradient
api.themeKit.controlBg = controlBg
api.themeKit.arrow = arrowTexture
api.applyConfigFonts = function()
	if not frame then return end
	applyFonts()
	if frame.qtsArrangeOpacity then frame.qtsArrangeOpacity() end
	if frame.qtsArrangeSidebar then frame.qtsArrangeSidebar() end
end

---------------------------------------------------------------------------------------------------------------------
-- Pages and items (declared in display order; widgets are created once and re-positioned on every layout)
---------------------------------------------------------------------------------------------------------------------
-- 3.0 "Codex" layout (accepted option A): the category list holds sections (an icon, a name and a grey line of what
-- is in it) under small gold group names; a section's pages are tabs at the top of the page panel; each page is made
-- of cards (one per heading) that fold, and the fine-tune cards start folded.
local GROUPS = {
	{ key = "general", title = "GENERAL" },
	{ key = "quests", title = "QUESTS" },
	-- 3.2 (user): groups of their own for what is not about the quest list: instances (dungeons, battlegrounds) and
	-- collections (checklists to read and track)
	{ key = "instances", title = "INSTANCES" },
	{ key = "collections", title = "COLLECTIONS" },
	{ key = "guide", title = "RESTEDXP" },
	{ key = "stats", title = "STATISTICS" },
	{ key = "addon", title = "ADDON" },
}
-- 3.3.4: how the category list shows a group: its name and picture
local GROUP_LOOK = {
	general = { "General", "Icons\\Gear" }, quests = { "Quests", "Icons\\Scroll" }, instances = { "Instances", "Icons\\Gate" },
	collections = { "Collections", "Icons\\Armor" }, guide = { "RestedXP", "Book" }, stats = { "Statistics", "Icons\\Hourglass" },
	addon = { "Profile", "Icons\\Palette" },
}
-- 3.2 (user): RESTEDXP goes above QUESTS while RestedXP Guides is loaded, else above ADDON
local function groupOrder()
	local rxp = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("RXPGuides")
	local out, guide = {}, nil
	for _, g in ipairs(GROUPS) do if g.key == "guide" then guide = g end end
	for _, g in ipairs(GROUPS) do
		if g ~= guide then
			if guide and g.key == (rxp and "quests" or "addon") then out[#out + 1] = guide end
			out[#out + 1] = g
		end
	end
	return out
end
local SECTIONS = {
	{ key = "basics", group = "general", title = "Basics", sub = "Lock, minimap, setup", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Gear" },
	{ key = "look", group = "general", title = "Look", sub = "Text, size, background", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Palette" },
	-- 3.2 (user): every animation, each with its own switch
	{ key = "animations", group = "general", title = "Animations", sub = "Every effect, on or off", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Sparkle" },
	-- 3.2.8 (user: "Add a new tooltips section under "Animations" in /qt, and put all tooltip settings in that section";
	-- "Tooltip settings that get added going forward should also be put in this section"): new ones are added with
	-- api.tooltipRows (tab "general" or "items"; quest tooltips: the Quests tab below)
	{ key = "tooltips", group = "general", title = "Tooltips", sub = "Every tooltip setting", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Note" },
	{ key = "questlist", group = "quests", title = "Quest list", sub = "Scroll, count, headers", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Note" },
	{ key = "questlines", group = "quests", title = "Quest lines", sub = "Distance, rewards, icons", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Scroll" },
	{ key = "tracking", group = "quests", title = "Tracking", sub = "What shows, which order", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Map" },
	{ key = "helpers", group = "quests", title = "Helpers", sub = "Bags, items, NPCs, flights", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Bag" },
	-- 3.2 (user): the old Guides section is the COLLECTIONS group: challenges, and quest chains with their lists
	-- 3.2.6 (user: "Move the gear finder into /qt under COLLECTIONS, above the Challenges section."; LootWindow.lua)
	{ key = "gearfinder", group = "collections", title = "Gear Finder", sub = "Upgrades for your spec", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Armor" },
	{ key = "challenges", group = "collections", title = "Challenges", sub = "Legacy Challenges", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book" },
	{ key = "chains", group = "collections", title = "Quest chains", sub = "Chains, books, writs, secrets", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Note" },
	-- 3.2 (user): INSTANCES: dungeons (out of Helpers) and the Battleground section of our own tracker
	{ key = "dungeons", group = "instances", title = "Dungeons", sub = "Cards, bosses, loot", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Key" },
	{ key = "battleground", group = "instances", title = "Battleground", sub = "Timers, queues, flags", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\BannerBlue" },
	-- 3.1.2: Tracker has RestedXP's logo (the book while RestedXP is not loaded), Orphaned quests is a section of its
	-- own with the book, and the arrow is drawn as RestedXP's arrow (our slate body and gold edge, Objectives/arrow)
	{ key = "guidesteps", group = "guide", title = "Tracker", sub = "RestedXP steps", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book",
		rxpIcon = "Interface\\AddOns\\RXPGuides\\Textures\\rxp_logo-64" },
	-- 3.2 (user): the arrow is RestedXP's purple and blue arrow (Textures/RxpArrow, tests/make_rxparrow.py); Orphaned
	-- quests comes after it, with the Prerequisite Journal's book (Forever's Adventure Guide button; the icon without it)
	{ key = "arrow", group = "guide", title = "Arrow", sub = "Waypoint arrow", icon = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\RxpArrow",
		whole = true },
	{ key = "orphans", group = "guide", title = "Orphaned quests", sub = "Quests the guide left behind", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book",
		atlas = "UI-HUD-MicroMenu-AdventureGuide-Up" },
	{ key = "overview", group = "stats", title = "Overview", sub = "Your quests in numbers", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\CoinGold" },
	{ key = "run", group = "stats", title = "Run analysis", sub = "Where the time went", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Watch" },
	{ key = "splits", group = "stats", title = "Level splits", sub = "Time per level", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Hourglass" },
	-- 3.2 (user): run history (DungeonRuns.lua)
	{ key = "dungeonruns", group = "stats", title = "Dungeon runs", sub = "Best times, last runs", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Gate" },
	{ key = "profiles", group = "addon", title = "Profiles", sub = "Save, share, import", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book" },
}
local sectionByKey = {}
for _, s in ipairs(SECTIONS) do sectionByKey[s.key] = s end
-- which section each page is a tab of
local PAGE_SECTION = {
	main = "basics",
	animations = "animations", -- 3.2 (user)
	text = "look", sizing = "look", background = "look",
	questlist = "questlist", zoneheaders = "questlist",
	titles = "questlines", questlogtags = "questlines", -- 3.2
	tooltipgeneral = "tooltips", tooltips = "tooltips", tooltipitems = "tooltips", -- 3.2.8 (user)
	tracking = "tracking",
	helpers = "helpers", onscreen = "helpers", automation = "helpers", world = "helpers",
	reminders = "helpers", rewards = "helpers", itembar = "helpers", -- 3.2
	corpserun = "helpers", -- 3.2 (user idea 31)
	hardcore = "helpers", -- 3.3.4 (Hardcore.lua)
	dungeonextras = "dungeons", -- 3.2 (user): INSTANCES
	gearfinder = "gearfinder", -- 3.2.6 (user): COLLECTIONS > Gear Finder (LootWindow.lua)
	legacy = "challenges", -- 3.2 (user): COLLECTIONS (Unexplored areas removed, user)
	attunements = "chains", classquests = "chains", profquests = "chains", t05chain = "chains", tier1 = "chains", dungeonquests = "chains", books = "chains", writs = "chains", secrets = "chains", -- 3.2 (user): Sleeping bag is in Secrets
	guidetracker = "guidesteps", guide = "guidesteps", orphans = "orphans",
	arrow = "arrow",
	statsoverview = "overview", statsoptions = "overview",
	statsrun = "run",
	statssplits = "splits",
	statsdungeons = "dungeonruns", -- 3.2 (user)
	profiles = "profiles",
	battleground = "battleground",
}
local pages, pageByKey = {}, {}
-- group: the older group name ("quests", "guide", "window", "stats"), still what db.configTab holds
local function page(key, group, title)
	local p = { key = key, group = group, title = title, section = PAGE_SECTION[key] or "basics" }
	pages[#pages + 1] = p
	pageByKey[key] = p
	declaringPage = key
end

local declared = {}
local settingChanged -- (below: the groups' words, the arrows and the preview follow a change)
local function declare(item)
	item.page = declaringPage
	if type(item.set) == "function" and item.kind ~= "input" then
		local set = item.set
		item.set = function(...)
			set(...)
			if settingChanged then settingChanged(item) end
		end
	end
	declared[#declared + 1] = item
end
-- a card inside a page (e.g. "Upcoming steps"); folded: starts folded (fine-tune settings)
-- words: how a closed group says it is set, fn(rows) -> text (nil: groupWords makes them)
local function heading(label, folded, words)
	declare({ kind = "heading", label = label, full = true, foldDefault = folded and true or nil, words = words })
end
-- a grey help line under the last row's name
local function help(text) local item = declared[#declared]; if item then item.sub = text end end
-- a widget drawn by another file (the statistics): make(holder, kit) -> { draw(width) -> height, refresh() }
local function custom(label, make, live) declare({ kind = "custom", label = label, make = make, live = live, full = true }) end
-- an on/off switch; sub: an optional grey second line under the label
local function check(label, get, set, enabled, indent, sub)
	declare({ kind = "check", label = label, get = get, set = set, enabled = enabled, indent = indent, sub = sub })
end
-- alpha: the opacity used when the saved colour has none (older saves)
local function color(label, get, set, enabled, indent, alpha)
	declare({ kind = "color", label = label, get = get, set = set, enabled = enabled, indent = indent, alpha = alpha })
end
local function slider(label, min, max, step, format, get, set, enabled, indent)
	declare({ kind = "slider", label = label, min = min, max = max, step = step, format = format,
		get = get, set = set, enabled = enabled, indent = indent })
end
-- full-width rows: a paragraph, a live status box, a row of buttons
local function note(label) declare({ kind = "note", label = label, full = true }) end
local function statusBox(label, read) declare({ kind = "status", label = label, read = read, full = true }) end
-- a < value > picker: options() -> { { value, label }, ... }
local function choice(label, options, get, set, enabled, indent, fontPreview)
	declare({ kind = "choice", label = label, options = options, get = get, set = set, enabled = enabled, indent = indent,
		fontPreview = fontPreview })
end
local function buttons(label, list, enabled) declare({ kind = "buttons", label = label, list = list, enabled = enabled, full = true }) end
-- a text box: label above, one line or several (lines > 1: scrolls); get() -> text, set(text) as it is typed
local function input(label, get, set, lines, hint)
	declare({ kind = "input", label = label, get = get, set = set, lines = lines or 1, hint = hint, full = true })
end
-- A scale/size slider in whole percent: stores a factor, shows "115%".
local function percent(label, min, max, get, set, enabled, indent, applyOnRelease)
	slider(label, min, max, 1, "%d%%", function() return math.floor((get() or 1) * 100 + 0.5) end,
		function(v) set(v / 100) end, enabled, indent)
	if applyOnRelease then declared[#declared].applyOnRelease = true end
end

---------------------------------------------------------------------------------------------------------------------
-- Rows: label on the left, control on the right
---------------------------------------------------------------------------------------------------------------------
local function indentOf(item) return item.indent and math.floor(math.min(item.indent, 48) * 0.75 + 0.5) or 0 end

local function rowLabel(item, parent)
	local fs = text(parent, "GameFontHighlight", 1.15, item.indent and C.label or C.rowLabel)
	fs:SetJustifyH("LEFT")
	fs:SetJustifyV("TOP")
	fs:SetWordWrap(true)
	fs:SetText(item.label)
	item.text = fs
	if item.sub then
		local sub = text(parent, "GameFontDisableSmall", 1.05)
		sub:SetJustifyH("LEFT")
		sub:SetJustifyV("TOP")
		sub:SetWordWrap(true)
		sub:SetText(item.sub)
		item.subText = sub
	end
	return fs
end

-- 3.2 (user: "no tooltips on anything in /qt"): hover a setting's label: a tooltip with its name and its help line.
-- One hover area a row, over the label; layout hides them all first, placeRow shows the ones it places.
local rowHovers = {}
local previewFrame, stage -- 3.3.4: ConfigPreview.lua's sample list and the Animations page's stage
local itemPart
local function rowPointed(item, inside)
	if api.animRowLight then api.animRowLight(item.light, inside) end
	if previewFrame and previewFrame:IsShown() then previewFrame:Light(inside and itemPart(item) or nil) end
	if inside and item.animKind and stage and stage:IsShown() then stage:Play(item.animKind, item.label) end
end
-- while searching: the name with the match in gold, and the page it is on under it
local searching -- the text searched for, or nil
local function marked(label, q)
	local low = label:lower()
	local a, b = low:find(q, 1, true)
	if not a then return label end
	return label:sub(1, a - 1) .. "|cfff0c060" .. label:sub(a, b) .. "|r" .. label:sub(b + 1)
end
api.searchMarked = marked -- (tests)
-- the arrow that puts a changed setting back to its default
local itemChanged, resetItem
local function rowReset(item, parent)
	if item.back then return item.back end
	local b = CreateFrame("Button", nil, parent)
	local t = tinted(b, "Interface\\AddOns\\" .. ADDON .. "\\Textures\\TrailReset", "ARTWORK")
	t:SetAllPoints()
	paint(t, C.gold)
	b:SetScript("OnEnter", function(self)
		paint(t, { 1, 0.95, 0.75 })
		rowPointed(item, true)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Back to default", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		paint(t, C.gold)
		rowPointed(item, false)
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
	b:SetScript("OnClick", function() sound(true); resetItem(item) end)
	item.back = b
	return b
end
local function rowHover(item, parent)
	if item.hover then return item.hover end
	local h = CreateFrame("Frame", nil, parent)
	h:EnableMouse(true)
	-- 3.2 (user): a soft light behind the whole row while the mouse is on it (Animations.lua animRowLight)
	-- 3.3.4: and its part of the preview lights up, or its effect plays on the stage (rowPointed)
	item.light = parent:CreateTexture(nil, "BACKGROUND", nil, -3)
	item.light:SetColorTexture(1, 0.9, 0.6, 0.06)
	item.light:Hide()
	h:SetScript("OnEnter", function(self)
		rowPointed(item, true)
		if not (GameTooltip and item.text and item.text:IsVisible()) then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(tostring(item.label or ""), 1, 0.82, 0, true)
		if type(item.sub) == "string" and item.sub ~= "" then GameTooltip:AddLine(item.sub, 1, 1, 1, true) end
		if item.enabled and not item.enabled() then
			GameTooltip:AddLine("Off for now: a setting above turns it on.", 0.6, 0.6, 0.6, true)
		end
		GameTooltip:Show()
	end)
	h:SetScript("OnLeave", function(self)
		if GameTooltip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
		rowPointed(item, false)
	end)
	h:Hide()
	item.hover = h
	rowHovers[#rowHovers + 1] = h
	return h
end

-- Places the label (left) and the control (ctrl, ctrlW x ctrlH, on the right) of a row at (x, y) in a page of width w;
-- sets item.height. item.outdent: its group's switch stands in the group's line, so the rows under it move left.
local BACK_W = 18
local function placeRow(item, parent, x, y, w, ctrl, ctrlW, ctrlH)
	local k = ts()
	local indent = searching and 0 or math.max(indentOf(item) - (item.outdent or 0), 0)
	local lead = 0
	-- the Animations page: a play sign before an effect the stage can play (the others keep its room)
	if item.animKind and api.animDemos and not searching then
		indent = 0
		if api.animDemos[item.animKind] and not item.playSign then
			item.playSign = tinted(parent, "Interface\\AddOns\\" .. ADDON .. "\\Textures\\TrailPlay", "ARTWORK")
			paint(item.playSign, C.subLabel)
		end
		lead = math.floor(18 * k + 0.5)
	end
	local gap = math.floor((BACK_W + 10) * k + 0.5)
	local labelW = math.max(w - ctrlW - gap, 60)
	local fs, sub = item.text, item.subText
	if searching then
		fs:SetText(marked(item.label, searching))
		if not item.whereText then
			item.whereText = text(parent, "GameFontDisableSmall", 1.05, C.subLabel)
			item.whereText:SetJustifyH("LEFT")
			item.whereText:SetWordWrap(false)
			-- a click on the page's name opens the setting there
			item.whereButton = CreateFrame("Button", nil, parent)
			item.whereButton:SetAllPoints(item.whereText)
			item.whereButton:SetScript("OnEnter", function() item.whereText:SetTextColor(C.hint[1], C.hint[2], C.hint[3]) end)
			item.whereButton:SetScript("OnLeave", function() item.whereText:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3]) end)
			item.whereButton:SetScript("OnClick", function() if api.openSetting then api.openSetting(item) end end)
		end
		item.whereText:SetText(item.where or "")
		item.whereText:Show()
		item.whereButton:Show()
		if sub then sub:Hide() end
		sub = item.whereText
	else
		if item.whereText then
			item.whereText:Hide()
			item.whereButton:Hide()
			fs:SetText(item.label)
		end
		if item.tipOnly and sub then sub:Hide(); sub = nil elseif sub then sub:Show() end
	end
	fs:SetWidth(labelW - indent - lead)
	fs:SetHeight(0)
	local textH = fs:GetStringHeight() or 14
	if sub then
		sub:SetWidth(labelW - indent - lead)
		sub:SetHeight(0)
		textH = textH + 2 + (sub:GetStringHeight() or 10)
	end
	local h = math.max(textH, ctrlH, 22 * k)
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x + indent + lead, -y - math.floor((h - textH) / 2))
	if sub then
		sub:ClearAllPoints()
		sub:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
	end
	if item.playSign then
		item.playSign:SetShown(lead > 0 and stage ~= nil)
		item.playSign:SetSize(12 * k, 12 * k)
		item.playSign:ClearAllPoints()
		item.playSign:SetPoint("LEFT", parent, "TOPLEFT", x + indent, -y - h / 2)
	end
	ctrl:ClearAllPoints()
	ctrl:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + w, -y - math.floor((h - ctrlH) / 2))
	if itemChanged and itemChanged(item) then
		local back = rowReset(item, parent)
		back:SetSize(14 * k, 14 * k)
		back:ClearAllPoints()
		back:SetPoint("RIGHT", ctrl, "LEFT", -6 * k, 0)
		back:Show()
	elseif item.back then item.back:Hide() end
	local hover = rowHover(item, parent)
	hover:ClearAllPoints()
	hover:SetPoint("TOPLEFT", parent, "TOPLEFT", x + indent, -y)
	hover:SetSize(math.max(labelW - indent, 1), h)
	hover:Show()
	if item.light then
		item.light:ClearAllPoints()
		item.light:SetPoint("TOPLEFT", parent, "TOPLEFT", x - 10, -y + 4 * k)
		item.light:SetSize(w + 20, h + 8 * k)
	end
	-- the control lights the row too
	if ctrl.HookScript and not ctrl.qtsLightHook and item.light then
		ctrl.qtsLightHook = true
		pcall(ctrl.HookScript, ctrl, "OnEnter", function() rowPointed(item, true) end)
		pcall(ctrl.HookScript, ctrl, "OnLeave", function() rowPointed(item, false) end)
	end
	item.height = h + 8 * k
	item.ctrlMaxW = w - math.min(math.max(math.floor(w * 0.42), 110), 300 * k) - 12
end
-- what a row shows beside its control goes with it
local function hideExtras(item)
	if item.back then item.back:Hide() end
	if item.playSign then item.playSign:Hide() end
	if item.whereText then item.whereText:Hide(); item.whereButton:Hide() end
end

local function rowEnabled(item, on, ...)
	local a = on and 1 or 0.4
	item.text:SetAlpha(a)
	if item.subText then item.subText:SetAlpha(a) end
	for i = 1, select("#", ...) do
		local f = select(i, ...)
		if f.SetEnabled then f:SetEnabled(on) end
		f:SetAlpha(a)
	end
end

-- On/off switch (Option B): a gold pill with a dark knob on the right when on; a dark pill, grey knob when off.
local function buildCheck(item, parent)
	rowLabel(item, parent)
	local sw = CreateFrame("Button", nil, parent)
	-- a pill: two circles and the rectangle between them; the edge pill sits 1 px outside the fill pill
	local function pill(layer, sub)
		return { left = circle(sw, layer, sub), right = circle(sw, layer, sub), mid = sw:CreateTexture(nil, layer, nil, sub) }
	end
	local edge, fill = pill("BORDER", 0), pill("ARTWORK", 0)
	local shade = tinted(sw, CIRCLE_SHADOW, "ARTWORK", 5)
	local knob = circle(sw, "OVERLAY")
	local shine = circle(sw, "OVERLAY", 1) -- a soft highlight on the knob's upper half
	local state = false
	local function placePill(p, w, h, inset, c)
		local d = h - 2 * inset
		p.left:SetSize(d, d); p.left:ClearAllPoints(); p.left:SetPoint("LEFT", inset, 0)
		p.right:SetSize(d, d); p.right:ClearAllPoints(); p.right:SetPoint("RIGHT", -inset, 0)
		p.mid:ClearAllPoints()
		p.mid:SetPoint("TOPLEFT", inset + d / 2, -inset)
		p.mid:SetPoint("BOTTOMRIGHT", -(inset + d / 2), inset)
		paint(p.left, c); paint(p.right, c); paint(p.mid, c)
	end
	local function draw()
		local k = ts()
		-- whole pixels, even height, so the round ends and the middle meet exactly
		local h = 2 * math.floor(11 * k + 0.5)
		local w = math.floor(h * 40 / 22 + 0.5)
		sw:SetSize(w, h)
		placePill(edge, w, h, 0, state and { 0.55, 0.43, 0.18 } or C.ctrlEdge)
		placePill(fill, w, h, 1, state and C.on or C.off)
		local ks = h - 6
		knob:SetSize(ks, ks)
		-- 3.2 (user): the knob slides across (Animations.lua animKnob)
		local kx = state and (w - 3 - ks) or 3
		if api.animKnob then api.animKnob(knob, sw, kx)
		else knob:ClearAllPoints(); knob:SetPoint("LEFT", sw, "LEFT", kx, 0) end
		local kc = state and C.onKnob or C.offKnob
		if sw.qtsHover and not state then kc = C.value end
		paint(knob, kc)
		shade:SetSize(ks + 4, ks + 4)
		shade:ClearAllPoints()
		shade:SetPoint("CENTER", knob, "CENTER", 0, -1)
		paint(shade, { 0, 0, 0 }, 0.45)
		shine:SetSize(ks * 0.6, ks * 0.6)
		shine:ClearAllPoints()
		shine:SetPoint("CENTER", knob, "CENTER", 0, ks * 0.14)
		paint(shine, { 1, 1, 1 }, state and 0.08 or 0.14)
	end
	local function toggle()
		if loading then return end
		local v = not (item.get() and true or false)
		sound(v)
		item.set(v)
		api.refreshConfig()
		if api.animSaved then api.animSaved(sw) end -- 3.2 (user)
	end
	sw:SetScript("OnClick", toggle)
	sw:SetScript("OnEnter", function(self) self.qtsHover = true; draw() end)
	sw:SetScript("OnLeave", function(self) self.qtsHover = false; draw() end)
	-- clicking the label toggles too
	local hit = CreateFrame("Button", nil, parent)
	hit:SetPoint("TOPLEFT", item.text, "TOPLEFT", -2, 2)
	hit:SetPoint("BOTTOMRIGHT", item.text, "BOTTOMRIGHT", 2, -2)
	hit:SetScript("OnClick", toggle)
	item.frame = sw
	item.refresh = function() state = item.get() and true or false; draw() end
	item.setEnabled = function(on) rowEnabled(item, on, sw, hit) end
	item.place = function(x, y, w)
		draw()
		placeRow(item, parent, x, y, w, sw, sw:GetWidth(), sw:GetHeight())
	end
	item.setShown = function(on)
		sw:SetShown(on); hit:SetShown(on); item.text:SetShown(on)
		if item.subText then item.subText:SetShown(on) end
	end
end

local SLIDER_THUMB = { 0.86, 0.71, 0.41 }
-- Slider: a thin track, gold up to a round thumb, the value (it can be typed in) on the right. The step arrows at both
-- ends show while the mouse is on the slider.
local function buildSlider(item, parent)
	rowLabel(item, parent)
	local holder = CreateFrame("Frame", nil, parent)
	local minus = CreateFrame("Button", nil, holder)
	local plus = CreateFrame("Button", nil, holder)
	local minusArrow, plusArrow = arrowTexture(minus, true, 12), arrowTexture(plus, false, 12)
	minusArrow:SetPoint("CENTER"); plusArrow:SetPoint("CENTER")
	minusArrow:SetAlpha(0); plusArrow:SetAlpha(0)
	local s = CreateFrame("Slider", nil, holder)
	s:SetOrientation("HORIZONTAL")
	local trackBg = s:CreateTexture(nil, "BACKGROUND")
	trackBg:SetPoint("LEFT"); trackBg:SetPoint("RIGHT"); trackBg:SetHeight(6)
	paint(trackBg, C.trackEdge)
	local track = s:CreateTexture(nil, "BORDER")
	track:SetPoint("LEFT", 1, 0); track:SetPoint("RIGHT", -1, 0); track:SetHeight(4)
	paint(track, C.track)
	local thumb = circle(s, "OVERLAY", 2)
	thumb:SetSize(14, 14)
	paint(thumb, SLIDER_THUMB)
	s:SetThumbTexture(thumb)
	local rim = circle(s, "OVERLAY", 1) -- a dark edge round the thumb
	rim:SetPoint("CENTER", thumb, "CENTER")
	paint(rim, C.onKnob)
	local fill = s:CreateTexture(nil, "ARTWORK")
	fill:SetHeight(4)
	fill:SetPoint("LEFT", track, "LEFT")
	fill:SetPoint("RIGHT", thumb, "CENTER")
	fill:SetColorTexture(C.on[1], C.on[2], C.on[3], 1)
	s:EnableMouse(true)
	s:SetMinMaxValues(item.min, item.max)
	s:SetValueStep(item.step)
	if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
	item.sliderFrame = s
	-- the value can also be typed: click it, enter a number, press Enter (Escape cancels)
	local value = CreateFrame("EditBox", nil, holder)
	value:SetAutoFocus(false)
	value:SetFontObject("GameFontHighlight")
	reg(value)
	value:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	value:SetJustifyH("RIGHT")
	value:SetTextInsets(2, 3, 0, 0)
	-- 3.3.4: the value is plain gold text (the concept art); its box shows under the mouse and while typing
	local IDLE, ACTIVE = 0, 0.7
	local valueHl = value:CreateTexture(nil, "BACKGROUND")
	valueHl:SetAllPoints()
	valueHl:SetColorTexture(0, 0, 0, IDLE)
	local valueEdge = border(value, C.trackEdge, 1, "BORDER")
	local function edgeColor(c) for _, t in ipairs(valueEdge) do t:SetColorTexture(c[1], c[2], c[3], 1); t:SetShown(c ~= C.trackEdge) end end
	edgeColor(C.trackEdge)
	local function boxed(on)
		valueHl:SetColorTexture(0, 0, 0, on and ACTIVE or IDLE)
		edgeColor(on and C.ctrlEdge or C.trackEdge)
	end
	local function arrows(on) minusArrow:SetAlpha(on and 1 or 0); plusArrow:SetAlpha(on and 1 or 0); rowPointed(item, on) end
	for _, part in ipairs({ s, minus, plus }) do
		part:HookScript("OnEnter", function() arrows(true) end)
		part:HookScript("OnLeave", function() arrows(false) end)
	end
	value:SetScript("OnEnter", function() boxed(true); rowPointed(item, true) end)
	value:SetScript("OnLeave", function() if not value:HasFocus() then boxed(false) end; rowPointed(item, false) end)

	local function show(v)
		if value:HasFocus() then return end
		local f = item.format
		value:SetText(type(f) == "function" and f(v) or f:format(v))
	end
	local function snap(v)
		v = math.min(math.max(v, item.min), item.max)
		return math.floor(v / item.step + 0.5) * item.step
	end
	local function commit(self)
		local t = self:GetText() or ""
		local number = tonumber((t:gsub(",", ".")):match("[-+]?%d*%.?%d+"))
		if t:lower():find("auto", 1, true) then number = 0 end
		self:ClearFocus()
		if number then
			s:SetValue(snap(number))
			if api.animSaved then api.animSaved(holder) end
		end
		show(s:GetValue())
	end
	value:SetScript("OnEditFocusGained", function(self)
		self:SetText(snap(s:GetValue()) .. "")
		self:HighlightText()
		valueHl:SetColorTexture(0, 0, 0, ACTIVE)
		edgeColor(C.thumb)
	end)
	value:SetScript("OnEnterPressed", commit)
	value:SetScript("OnEscapePressed", function(self) self:ClearFocus(); show(s:GetValue()) end)
	value:SetScript("OnEditFocusLost", function()
		show(s:GetValue())
		valueHl:SetColorTexture(0, 0, 0, IDLE)
		edgeColor(C.trackEdge)
	end)
	-- applyOnRelease: while the left mouse button is held (dragging the thumb or holding on the track) only the shown
	-- value follows; the setting changes once the button is released. The button state is read directly: the game
	-- sends the slider no mouse-down when its thumb is grabbed (3.4.1 waited for one, and the loop went on).
	local pending
	local watcher
	local function applyPending()
		if pending == nil then return end
		local v = pending
		pending = nil
		item.set(v)
	end
	-- 3.2 (user): when the mouse lets go of a dragged slider, its value glows and bounces (Animations.lua)
	local releaseWatch
	local function watchRelease()
		if not (api.animSliderDone and IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then return end
		if not releaseWatch then
			releaseWatch = CreateFrame("Frame", nil, s)
			releaseWatch:SetScript("OnUpdate", function(self)
				if IsMouseButtonDown("LeftButton") then return end
				self:Hide()
				api.animSliderDone(value)
				if api.animSaved then api.animSaved(holder) end
			end)
		end
		releaseWatch:Show()
	end
	s:SetScript("OnValueChanged", function(_, v)
		v = snap(v)
		show(v)
		if loading then return end
		watchRelease()
		if item.applyOnRelease and IsMouseButtonDown("LeftButton") then
			pending = v
			if not watcher then
				watcher = CreateFrame("Frame", nil, s)
				watcher:SetScript("OnUpdate", function(self)
					if IsMouseButtonDown("LeftButton") then return end
					self:Hide()
					applyPending()
				end)
			end
			watcher:Show()
			return
		end
		item.set(v)
	end)
	if item.applyOnRelease then
		s:HookScript("OnHide", function()
			if watcher then watcher:Hide() end
			applyPending()
		end)
	end
	minus:SetScript("OnClick", function() s:SetValue(snap(s:GetValue() - item.step)) end)
	plus:SetScript("OnClick", function() s:SetValue(snap(s:GetValue() + item.step)) end)
	-- mouse wheel over the slider steps it (the page scrolls everywhere else)
	s:EnableMouseWheel(true)
	s:SetScript("OnMouseWheel", function(_, delta) s:SetValue(snap(s:GetValue() + delta * item.step)) end)

	item.frame = holder
	item.refresh = function()
		local v = item.get()
		-- 3.2 (user): after "Defaults" the thumb slides back to the default (Animations.lua animResetSweep)
		if sweepReset and api.animResetSweep and type(v) == "number" and s:GetValue() ~= v then
			api.animResetSweep(s, s:GetValue(), v, function(x)
				local was = loading
				loading = true
				s:SetValue(x)
				loading = was
			end)
			return
		end
		s:SetValue(v)
		show(v)
	end
	item.setEnabled = function(on)
		rowEnabled(item, on, minus, plus)
		s:EnableMouse(on and true or false)
		value:EnableMouse(on and true or false)
		holder:SetAlpha(on and 1 or 0.4)
	end
	-- the value's room: the widest of the lowest, the highest and the special first value ("Auto", "Game's rule")
	local ruler = text(holder, "GameFontHighlight", 1)
	ruler:Hide()
	local function valueWidth()
		local widest = 0
		for _, v in ipairs({ item.min, item.min + item.step, item.max, math.min(math.max(0, item.min), item.max) }) do
			local f = item.format
			local ok, str = pcall(function() return type(f) == "function" and f(v) or f:format(v) end)
			if ok then
				ruler:SetText(str)
				widest = math.max(widest, tonumber(ruler:GetStringWidth()) or 0)
			end
		end
		return math.ceil(widest + 10)
	end
	item.place = function(x, y, w)
		local k = ts()
		local h = math.floor(22 * k + 0.5)
		local arrowW = math.floor(12 * k + 0.5)
		local valueW = math.max(valueWidth(), math.floor(44 * k))
		local trackW = math.floor(math.min(math.max(w * 0.26, 60), 170 * k))
		local all = arrowW + 2 + trackW + 2 + arrowW + 4 + valueW
		placeRow(item, parent, x, y, w, holder, all, h)
		holder:SetSize(all, h)
		minus:SetSize(arrowW, h); minus:ClearAllPoints(); minus:SetPoint("LEFT")
		s:SetSize(trackW, h); s:ClearAllPoints(); s:SetPoint("LEFT", minus, "RIGHT", 2, 0)
		plus:SetSize(arrowW, h); plus:ClearAllPoints(); plus:SetPoint("LEFT", s, "RIGHT", 2, 0)
		value:SetSize(valueW, h); value:ClearAllPoints(); value:SetPoint("LEFT", plus, "RIGHT", 4, 0)
		thumb:SetSize(math.floor(14 * k), math.floor(14 * k))
		rim:SetSize(math.floor(14 * k) + 3, math.floor(14 * k) + 3)
	end
	item.setShown = function(on)
		holder:SetShown(on); item.text:SetShown(on)
		if item.subText then item.subText:SetShown(on) end
	end
end

-- Colour picker: Blizzard's ColorPickerFrame (new SetupColorPickerAndShow API, or the older field-based API).
local function openPicker(r, g, b, onChange)
	local picker = ColorPickerFrame
	if not picker then return end
	local function current()
		local nr, ng, nb = picker:GetColorRGB()
		onChange(nr, ng, nb)
	end
	local function cancel(previous)
		if type(previous) == "table" then
			onChange(previous.r or previous[1] or r, previous.g or previous[2] or g, previous.b or previous[3] or b)
		else
			onChange(r, g, b)
		end
	end
	if picker.SetupColorPickerAndShow then
		picker:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = current, cancelFunc = cancel })
	else
		picker.hasOpacity = false
		picker.previousValues = { r = r, g = g, b = b }
		picker.func = current
		picker.cancelFunc = cancel
		picker:SetColorRGB(r, g, b)
		picker:Hide()
		picker:Show()
	end
	if picker.SetFrameStrata then picker:SetFrameStrata("FULLSCREEN_DIALOG") end
end

local function sameColor(a, b)
	return math.abs(a[1] - b[1]) < 0.01 and math.abs(a[2] - b[2]) < 0.01 and math.abs(a[3] - b[3]) < 0.01
end

-- Colour swatches (Option B) plus a custom-colour button: a ring marks the current colour; a colour that is none of
-- the presets shows in the custom button.
local function buildColor(item, parent)
	rowLabel(item, parent)
	local holder = CreateFrame("Frame", nil, parent)
	local dots, presetOf = {}, {}
	local function makeDot(name, onClick)
		local b = CreateFrame("Button", nil, holder)
		b.ring = circle(b, "BACKGROUND")
		b.ring:SetAllPoints()
		b.gap = circle(b, "BORDER") -- a dark gap between ring and colour, as on the game's swatches
		b.fill = circle(b, "ARTWORK")
		b.shine = circle(b, "ARTWORK", 2)
		b:SetScript("OnClick", onClick)
		b:SetScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(name, 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
		dots[#dots + 1] = b
		return b
	end
	-- the colour's opacity (its 4th value): kept when another colour is picked
	local function alphaOf(c) return tonumber(c and c[4]) or item.alpha or 1 end
	local function choose(c, a)
		if loading then return end
		item.set({ c[1], c[2], c[3], a or alphaOf(item.get()) })
		item.refresh()
	end
	for _, preset in ipairs(SWATCHES) do
		local c = preset[2]
		local b = makeDot(preset[1], function() sound(true); choose(c) end)
		presetOf[b] = c
	end
	local custom = makeDot("Custom colour...", function()
		local c = item.get()
		openPicker(c[1], c[2], c[3], function(r, g, b) choose({ r, g, b }) end)
	end)
	custom.plus = custom:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	custom.plus:SetPoint("CENTER", 0, 1)
	custom.plus:SetText("+")

	-- Opacity, under the swatches: a short slider (5-100 %) and its value
	local opacityLabel = text(holder, "GameFontHighlightSmall", 1.1, C.label)
	opacityLabel:SetText("Opacity")
	local opacity = CreateFrame("Slider", nil, holder)
	opacity:SetOrientation("HORIZONTAL")
	opacity:SetMinMaxValues(5, 100)
	opacity:SetValueStep(5)
	if opacity.SetObeyStepOnDrag then opacity:SetObeyStepOnDrag(true) end
	local otrackBg = opacity:CreateTexture(nil, "BACKGROUND")
	otrackBg:SetPoint("LEFT"); otrackBg:SetPoint("RIGHT"); otrackBg:SetHeight(6)
	paint(otrackBg, C.trackEdge)
	local otrack = opacity:CreateTexture(nil, "BORDER")
	otrack:SetPoint("LEFT", 1, 0); otrack:SetPoint("RIGHT", -1, 0); otrack:SetHeight(4)
	paint(otrack, C.track)
	local othumb = opacity:CreateTexture(nil, "OVERLAY")
	othumb:SetSize(11, 11)
	paint(othumb, C.thumb)
	if othumb.SetRotation then pcall(othumb.SetRotation, othumb, math.rad(45)) end
	opacity:SetThumbTexture(othumb)
	opacity:EnableMouseWheel(true)
	opacity:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * 5) end)
	local opacityValue = text(holder, "GameFontHighlightSmall", 1.1, C.value)
	opacityValue:SetJustifyH("LEFT")
	opacity:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v / 5 + 0.5) * 5
		opacityValue:SetText(v .. "%")
		if loading or item.qtsDrawing then return end
		local c = item.get()
		item.set({ c[1], c[2], c[3], v / 100 })
		item.qtsDrawing = true
		item.refresh()
		item.qtsDrawing = false
	end)

	local function draw()
		local k = ts()
		local size = math.floor(22 * k + 0.5)
		local current = item.get()
		local matched = false
		for i, b in ipairs(dots) do
			b:SetSize(size, size)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", holder, "TOPLEFT", (i - 1) * (size + 6), 0)
			b.gap:ClearAllPoints()
			b.gap:SetPoint("TOPLEFT", 2, -2)
			b.gap:SetPoint("BOTTOMRIGHT", -2, 2)
			paint(b.gap, C.list)
			b.fill:ClearAllPoints()
			b.fill:SetPoint("TOPLEFT", 3, -3)
			b.fill:SetPoint("BOTTOMRIGHT", -3, 3)
			local inner = size - 6
			b.shine:SetSize(inner * 0.55, inner * 0.55)
			b.shine:ClearAllPoints()
			b.shine:SetPoint("CENTER", b, "CENTER", -inner * 0.12, inner * 0.14)
			paint(b.shine, { 1, 1, 1 }, 0.12)
			local selected
			local preset = presetOf[b]
			if preset then
				selected = sameColor(preset, current)
				if selected then matched = true end
				paint(b.fill, preset)
			end
			b.selected = selected
		end
		-- the custom button: the current colour when it is not a preset, else dark with a "+"
		custom.selected = not matched
		if matched then paint(custom.fill, C.off) else paint(custom.fill, current) end
		custom.plus:SetShown(matched)
		-- each swatch shows the opacity too
		local a = alphaOf(current)
		for _, b in ipairs(dots) do
			if b.selected then paint(b.ring, C.ring) else paint(b.ring, C.ctrlEdge) end
			b.fill:SetAlpha(b == custom and matched and 1 or math.max(a, 0.15))
		end
		local rowW = #dots * (size + 6)
		local lineH = math.floor(18 * k + 0.5)
		opacityLabel:ClearAllPoints()
		opacityLabel:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(size + math.floor(10 * k + 0.5)))
		opacityLabel:SetHeight(lineH)
		local labelW = math.ceil(opacityLabel:GetStringWidth() or 40)
		opacity:ClearAllPoints()
		opacity:SetPoint("LEFT", opacityLabel, "LEFT", labelW + 8, 0)
		opacity:SetSize(math.max(rowW - labelW - 8 - 44 * k, 60), lineH)
		opacityValue:ClearAllPoints()
		opacityValue:SetPoint("LEFT", opacity, "RIGHT", 8, 0)
		if not item.qtsDrawing then
			item.qtsDrawing = true -- showing the saved value is not a change
			opacity:SetValue(math.floor(a * 100 / 5 + 0.5) * 5)
			item.qtsDrawing = false
		end
		opacityValue:SetText(math.floor(a * 100 / 5 + 0.5) * 5 .. "%")
		holder:SetSize(math.max(rowW, labelW + 8 + 60 + 52 * k), size + math.floor(10 * k + 0.5) + lineH)
	end
	item.frame = holder
	item.refresh = draw
	item.setEnabled = function(on)
		rowEnabled(item, on, unpack(dots))
		opacity:EnableMouse(on and true or false)
		local a = on and 1 or 0.4
		opacity:SetAlpha(a); opacityLabel:SetAlpha(a); opacityValue:SetAlpha(a)
	end
	item.place = function(x, y, w)
		draw()
		placeRow(item, parent, x, y, w, holder, holder:GetWidth(), holder:GetHeight())
	end
	item.setShown = function(on) holder:SetShown(on); item.text:SetShown(on) end
end

-- Picker (Option A): [<] value [>]; the arrows step through the choices, the value opens the list below it. The list is
-- its own top-level frame (the page is clipped by its scroll frame) and closes on a choice, a second click, or when
-- the picker is hidden.
local openPopup
local function buildChoice(item, parent)
	rowLabel(item, parent)
	local holder = CreateFrame("Frame", nil, parent)
	local prev = CreateFrame("Button", nil, holder)
	local nxt = CreateFrame("Button", nil, holder)
	controlBg(prev); controlBg(nxt)
	local pa, na = arrowTexture(prev, true, 14), arrowTexture(nxt, false, 14)
	pa:SetPoint("CENTER"); na:SetPoint("CENTER")
	local box = CreateFrame("Button", nil, holder)
	controlBg(box)
	local label = text(box, "GameFontHighlight", 1.1, C.value)
	label:SetPoint("LEFT", 8, 0)
	label:SetPoint("RIGHT", -8, 0)
	label:SetJustifyH("CENTER")
	label:SetWordWrap(true)

	local popup
	local function labelFont() return label:GetFont() end
	local function closePopup()
		if popup and popup.typed then popup.typed:ClearFocus() end
		if popup then popup:Hide() end
		if openPopup == popup then openPopup = nil end
	end
	local function labelFor(value)
		for _, option in ipairs(item.options()) do if option[1] == value then return option[2] end end
		return tostring(value)
	end
	local function pick(value)
		closePopup()
		if loading then return end
		sound(true)
		item.set(value)
		api.refreshConfig()
		if api.animSaved then api.animSaved(holder) end -- 3.2 (user)
	end
	local function step(delta)
		local options = item.options()
		local index = 1
		for i, option in ipairs(options) do if option[1] == item.get() then index = i end end
		index = ((index - 1 + delta) % #options) + 1
		if options[index] then pick(options[index][1]) end
	end
	prev:SetScript("OnClick", function() step(-1) end)
	nxt:SetScript("OnClick", function() step(1) end)
	-- Long lists (fonts) get a type box at the top: typed letters filter the list and the first choice that starts
	-- with them is filled in (the rest highlighted); Enter picks it, Escape closes.
	local TYPE_AHEAD_MIN = 8
	local function typeAhead() return item.fontPreview or #item.options() >= TYPE_AHEAD_MIN end
	local filter, firstMatch = "", nil
	local fillRows -- below
	local function buildPopup()
		popup = CreateFrame("Frame", nil, UIParent)
		popup:SetFrameStrata("FULLSCREEN_DIALOG")
		popup:SetClampedToScreen(true)
		popup:EnableMouse(true)
		local bg = popup:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		paint(bg, C.list, 0.97)
		border(popup, C.ctrlEdge)
		popup.rows = {}
		-- the type box (shown for long lists)
		local typed = CreateFrame("EditBox", nil, popup)
		typed:SetAutoFocus(false)
		typed:SetFontObject("GameFontHighlight")
		typed:SetTextInsets(8, 8, 0, 0)
		local tbg = typed:CreateTexture(nil, "BACKGROUND")
		tbg:SetAllPoints()
		paint(tbg, { 0.047, 0.039, 0.031 })
		border(typed, C.trackEdge)
		local hint = typed:CreateFontString(nil, "OVERLAY", "GameFontDisable")
		hint:SetPoint("LEFT", 8, 0)
		hint:SetText("Type to search...")
		typed.hint = hint
		local lastLen = 0
		typed:SetScript("OnTextChanged", function(self, userInput)
			if not userInput then return end
			local text = self:GetText() or ""
			-- the part the user typed: the text before a highlighted suggestion (the cursor sits at its end)
			local cursor = self:GetCursorPosition() or #text
			local mine = text:sub(1, cursor)
			hint:SetShown(mine == "")
			filter = mine
			fillRows()
			-- suggest the rest of the first choice that starts with what was typed (not while deleting)
			if #mine > lastLen and firstMatch and firstMatch:lower():sub(1, #mine) == mine:lower() and #firstMatch > #mine then
				self:SetText(firstMatch) -- the choice's own spelling; the untyped rest is highlighted
				self:SetCursorPosition(#mine)
				self:HighlightText(#mine, #firstMatch)
			end
			lastLen = #mine
		end)
		typed:SetScript("OnEnterPressed", function(self)
			self:ClearFocus()
			if popup.firstValue ~= nil then pick(popup.firstValue) else closePopup() end
		end)
		typed:SetScript("OnEscapePressed", function(self) self:ClearFocus(); closePopup() end)
		typed:SetScript("OnEditFocusGained", function() lastLen = 0 end)
		popup.typed = typed
		popup.scroll = CreateFrame("ScrollFrame", nil, popup)
		popup.child = CreateFrame("Frame", nil, popup.scroll)
		popup.child:SetSize(1, 1)
		popup.scroll:SetScrollChild(popup.child)
		-- the list's scrollbar (Forever look, ScrollSkin.lua): a rail inside the list's right edge, with room for its
		-- arrows above and below
		local BAR_W, ARROW_ROOM = 6, 8
		popup.track = CreateFrame("Frame", nil, popup)
		popup.track:SetWidth(BAR_W)
		popup.track:SetFrameLevel(popup.scroll:GetFrameLevel() + 5)
		popup.track:Hide()
		popup.thumb = popup.track:CreateTexture(nil, "OVERLAY")
		popup.thumb:SetWidth(BAR_W)
		local function scrollBy(dir)
			local range = popup.scroll:GetVerticalScrollRange() or 0
			local value = popup.scroll:GetVerticalScroll() + dir * 44 * ts()
			popup.scroll:SetVerticalScroll(math.min(math.max(value, 0), range))
			if popup.placeThumb then popup.placeThumb() end
		end
		root.scrollSkin.bar(popup.track, popup.thumb, scrollBy)
		local function placeThumb()
			local range = popup.scroll:GetVerticalScrollRange() or 0
			local shown = range > 0.5
			popup.track:SetShown(shown)
			if not shown then return end
			popup.track:ClearAllPoints()
			popup.track:SetPoint("TOPRIGHT", popup.scroll, "TOPRIGHT", -3, -ARROW_ROOM)
			popup.track:SetPoint("BOTTOMRIGHT", popup.scroll, "BOTTOMRIGHT", -3, ARROW_ROOM)
			local viewH = popup.scroll:GetHeight()
			local trackH = viewH - 2 * ARROW_ROOM
			local thumbH = math.max(16, trackH * viewH / (viewH + range))
			local pos = (popup.scroll:GetVerticalScroll() / range) * (trackH - thumbH)
			popup.thumb:SetHeight(thumbH)
			popup.thumb:ClearAllPoints()
			popup.thumb:SetPoint("TOPRIGHT", popup.track, "TOPRIGHT", 0, -pos)
		end
		popup.placeThumb = placeThumb
		popup:EnableMouseWheel(true)
		popup:SetScript("OnMouseWheel", function(_, delta)
			local range = popup.scroll:GetVerticalScrollRange() or 0
			local value = popup.scroll:GetVerticalScroll() - delta * 44 * ts()
			popup.scroll:SetVerticalScroll(math.min(math.max(value, 0), range))
			placeThumb()
		end)
	end

	-- the rows for the current filter; sizes and places the popup
	function fillRows()
		local options = item.options()
		local width = box:GetWidth()
		local k = ts()
		local useType = typeAhead()
		local typeH = useType and math.floor(26 * k + 0.5) or 0
		local needle = filter:lower()
		local listH, shown = 4, 0
		popup.currentTop, popup.firstValue, firstMatch = nil, nil, nil
		for _, option in ipairs(options) do
			local label = tostring(option[2])
			local lower = label:lower()
			if needle == "" or lower:find(needle, 1, true) then
				shown = shown + 1
				-- prefer a choice that starts with what was typed for Enter and the suggestion
				if needle ~= "" and lower:sub(1, #needle) == needle and not firstMatch then
					firstMatch, popup.firstValue = label, option[1]
				end
				local row = popup.rows[shown]
				if not row then
					row = CreateFrame("Button", nil, popup.child)
					row.sel = row:CreateTexture(nil, "BACKGROUND")
					row.sel:SetAllPoints()
					hGradient(row.sel, { 1, 0.82, 0 }, 0.22, 0.02)
					local hl = row:CreateTexture(nil, "HIGHLIGHT")
					hl:SetAllPoints()
					hl:SetColorTexture(1, 0.9, 0.6, 0.1)
					row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
					row.text:SetPoint("LEFT", 12, 0)
					row.text:SetPoint("RIGHT", -12, 0)
					row.text:SetJustifyH("LEFT")
					row.text:SetWordWrap(true)
					popup.rows[shown] = row
				end
				local current = item.get() == option[1]
				local font, size, flags = labelFont()
				if item.fontPreview and option.path then font = option.path end
				if font and size then pcall(row.text.SetFont, row.text, font, size, flags) end
				row.text:SetText(label)
				local tc = current and { 1, 1, 1 } or C.listText
				row.text:SetTextColor(tc[1], tc[2], tc[3])
				row.sel:SetShown(current)
				row:SetScript("OnClick", function() pick(option[1]) end)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", popup.child, "TOPLEFT", 1, -listH)
				row.text:SetHeight(0)
				local rowH = math.max(22 * k, math.ceil((row.text:GetStringHeight() or 12) + 8))
				row:SetHeight(rowH)
				if current then popup.currentTop = listH end
				listH = listH + rowH
				row:Show()
			end
		end
		if needle ~= "" and not firstMatch and shown > 0 then
			-- no choice starts with it: Enter takes the first one that contains it
			for _, option in ipairs(options) do
				if tostring(option[2]):lower():find(needle, 1, true) then popup.firstValue = option[1] break end
			end
		end
		for i = shown + 1, #popup.rows do popup.rows[i]:Hide() end
		-- at most about 12 rows or 60 % of the screen
		local screenH = UIParent:GetHeight() or 768
		local maxList = math.min(math.floor(screenH * 0.6) - typeH, math.floor(12 * 22 * k + 8))
		local fullH = math.max(listH + 4, math.floor(22 * k) + 8)
		local listView = math.min(fullH, maxList)
		local scrolls = fullH > maxList
		for i = 1, shown do popup.rows[i]:SetWidth(width - 2 - (scrolls and 10 or 0)) end
		popup.child:SetSize(width, fullH)
		popup.typed:SetShown(useType)
		popup.typed:ClearAllPoints()
		if useType then
			popup.typed:SetPoint("TOPLEFT", 4, -4)
			popup.typed:SetPoint("TOPRIGHT", -4, -4)
			popup.typed:SetHeight(typeH - 4)
		end
		popup.scroll:ClearAllPoints()
		popup.scroll:SetPoint("TOPLEFT", 0, -typeH)
		popup.scroll:SetPoint("BOTTOMRIGHT", 0, 0)
		popup:SetSize(width, listView + typeH)
		popup.scroll:UpdateScrollChildRect()
		local range = math.max(fullH - listView, 0)
		local target = 0
		if scrolls and needle == "" and popup.currentTop then
			target = math.min(math.max(popup.currentTop - listView / 2, 0), range)
		end
		popup.scroll:SetVerticalScroll(target)
		popup.placeThumb()
		popup.scrolls = scrolls
	end

	local function openList()
		if openPopup and openPopup ~= popup then openPopup:Hide() end
		if not popup then buildPopup() end
		filter = ""
		popup.typed:SetText("")
		popup.typed.hint:Show()
		fillRows()
		-- below the box, or above it when there is more room there
		local screenH = UIParent:GetHeight() or 768
		popup:ClearAllPoints()
		local scale = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local below = (box:GetBottom() or 0) * scale
		local above = screenH - (box:GetTop() or 0) * scale
		local up = below < popup:GetHeight() + 8 and above > below
		if up then
			popup:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 0, 2)
		else
			popup:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
		end
		popup:Show()
		if api.animUnfold then api.animUnfold(popup, up) end -- 3.2 (user)
		if typeAhead() then popup.typed:SetFocus() end
		openPopup = popup
	end
	box:SetScript("OnClick", function()
		if popup and popup:IsShown() then closePopup() else openList() end
	end)
	box:HookScript("OnHide", closePopup)

	item.frame = holder
	item.refresh = function()
		label:SetText(labelFor(item.get()))
		if item.fontPreview then
			for _, option in ipairs(item.options()) do
				if option[1] == item.get() and option.path then
					local _, size, flags = label:GetFont()
					pcall(label.SetFont, label, option.path, size, flags)
				end
			end
		end
	end
	item.setEnabled = function(on)
		rowEnabled(item, on, prev, nxt, box)
		if not on then closePopup() end
	end
	item.place = function(x, y, w)
		local k = ts()
		local arrowW = math.floor(26 * k + 0.5)
		-- the box is as wide as the longest choice needs (up to the room there is), and grows down when it wraps
		placeRow(item, parent, x, y, w, holder, 10, 26 * k)
		local boxW = math.max(math.min(item.ctrlMaxW - 2 * (arrowW + 4), 260 * k), 100)
		label:SetWidth(boxW - 16)
		label:SetHeight(0)
		local h = math.max(math.floor(26 * k + 0.5), math.ceil((label:GetStringHeight() or 12) + 8))
		prev:SetSize(arrowW, math.floor(26 * k + 0.5))
		nxt:SetSize(arrowW, math.floor(26 * k + 0.5))
		box:SetSize(boxW, h)
		prev:ClearAllPoints(); prev:SetPoint("LEFT", holder, "LEFT", 0, 0)
		box:ClearAllPoints(); box:SetPoint("LEFT", prev, "RIGHT", 4, 0)
		nxt:ClearAllPoints(); nxt:SetPoint("LEFT", box, "RIGHT", 4, 0)
		holder:SetSize(arrowW * 2 + 8 + boxW, h)
		-- re-centre now that the real height is known
		placeRow(item, parent, x, y, w, holder, holder:GetWidth(), h)
	end
	item.setShown = function(on)
		holder:SetShown(on); item.text:SetShown(on)
		if item.subText then item.subText:SetShown(on) end
		if not on then closePopup() end
	end
end

local function buildHeading(item, parent)
	local fs = text(parent, "GameFontHighlightLarge", 1.2, C.pageTitle)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	fs:SetText(item.label)
	item.place = function(x, y, w)
		local top = y > 0 and 14 * ts() or 0
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y - top)
		fs:SetWidth(math.max(w, 40))
		fs:SetHeight(0)
		item.height = top + (fs:GetStringHeight() or 18) + 10 * ts()
	end
	item.setShown = function(on) fs:SetShown(on) end
	item.refresh = function() end
	item.setEnabled = function() end
end

local function buildNote(item, parent)
	local fs = text(parent, "GameFontHighlight", 1.1, C.subLabel)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	fs:SetText(item.label)
	item.place = function(x, y, w)
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y - 2)
		fs:SetWidth(math.max(w - 8, 40))
		fs:SetHeight(0)
		item.height = math.max(fs:GetStringHeight() or 14, 14) + 12
	end
	item.setShown = function(on) fs:SetShown(on) end
	item.refresh = function() end
	item.setEnabled = function() end
end

-- A widget of another file (Stats.lua): it draws itself in a holder as wide as the card
local function buildCustom(item, parent)
	local holder = CreateFrame("Frame", nil, parent)
	local ok, widget = pcall(item.make, holder, api.themeKit)
	if not ok then geterrorhandler()(widget); widget = nil end
	widget = type(widget) == "table" and widget or { draw = function() return 1 end }
	item.place = function(x, y, w)
		holder:ClearAllPoints()
		holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
		local okDraw, h = pcall(widget.draw, w)
		if not okDraw then geterrorhandler()(h); h = 1 end
		h = math.max(tonumber(h) or 1, 1)
		holder:SetSize(math.max(w, 1), h)
		item.height = h + 8
	end
	item.setShown = function(on) holder:SetShown(on) end
	item.refresh = function() if widget.refresh then pcall(widget.refresh) end end
	item.setEnabled = function() end
end

-- Label/value rows read from item.read() on every refresh (and once a second while its page is shown).
local function buildStatus(item, parent)
	local holder = CreateFrame("Frame", nil, parent)
	local bg = holder:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	gradient(bg, C.ctrlTop, C.ctrlBottom)
	border(holder, C.ctrlEdge)
	local rows, count = {}, 0
	local function row(i)
		if not rows[i] then
			local l = text(holder, "GameFontHighlight", 1.05, C.label)
			local v = text(holder, "GameFontHighlight", 1.05)
			l:SetJustifyH("LEFT")
			v:SetJustifyH("LEFT")
			v:SetWordWrap(true)
			rows[i] = { label = l, value = v }
		end
		return rows[i]
	end
	local function arrange()
		local k = ts()
		local width = holder:GetWidth() or 200
		local y = 10
		for i = 1, count do
			local r = rows[i]
			r.label:ClearAllPoints()
			r.label:SetPoint("TOPLEFT", holder, "TOPLEFT", 12, -y)
			r.label:SetWidth(90 * k)
			r.value:ClearAllPoints()
			r.value:SetPoint("TOPLEFT", holder, "TOPLEFT", 12 + 96 * k, -y)
			r.value:SetWidth(math.max(width - 120 * k, 40))
			r.value:SetHeight(0)
			y = y + math.max(r.value:GetStringHeight() or 0, 13 * k) + 6
		end
		return y + 4
	end
	item.refresh = function()
		local list = item.read() or {}
		count = #list
		for i, pair in ipairs(list) do
			local r = row(i)
			r.label:SetText(pair[1])
			r.value:SetText(pair[2])
			local c = pair[3]
			if c then r.value:SetTextColor(c[1], c[2], c[3]) else r.value:SetTextColor(1, 1, 1) end
			r.label:Show()
			r.value:Show()
		end
		for i = count + 1, #rows do rows[i].label:Hide(); rows[i].value:Hide() end
		holder:SetHeight(arrange())
	end
	item.setEnabled = function() end
	item.place = function(x, y, w)
		holder:ClearAllPoints()
		holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
		holder:SetWidth(w - 8)
		holder:SetHeight(arrange())
		item.height = holder:GetHeight() + 10
	end
	item.setShown = function(on) holder:SetShown(on) end
	item.frame = holder
end

-- A row of red panel buttons: item.list = { { label, onClick, width }, ... }
local function buildInput(item, parent)
	local label = text(parent, "GameFontHighlight", 1.15, C.label)
	label:SetJustifyH("LEFT")
	label:SetText(item.label)
	local holder = CreateFrame("Frame", nil, parent)
	local bg = holder:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.45)
	local edge = border(holder, C.trackEdge, 1, "BORDER")
	local function edgeColor(c) for _, t in ipairs(edge) do t:SetColorTexture(c[1], c[2], c[3], 1) end end
	local multi = (item.lines or 1) > 1
	local box = CreateFrame("EditBox", nil, multi and nil or holder)
	box:SetAutoFocus(false)
	box:SetFontObject("ChatFontNormal")
	box:SetMaxLetters(0)
	box:SetTextInsets(6, 6, 4, 4)
	local scrollFrame
	if multi then
		box:SetMultiLine(true)
		scrollFrame = CreateFrame("ScrollFrame", nil, holder)
		scrollFrame:SetPoint("TOPLEFT", 2, -2)
		scrollFrame:SetPoint("BOTTOMRIGHT", -2, 2)
		box:SetParent(scrollFrame)
		scrollFrame:SetScrollChild(box)
		scrollFrame:EnableMouseWheel(true)
		scrollFrame:SetScript("OnMouseWheel", function(self, delta)
			local range = self:GetVerticalScrollRange() or 0
			self:SetVerticalScroll(math.min(math.max((self:GetVerticalScroll() or 0) - delta * 20, 0), range))
		end)
		-- a click anywhere in the box starts typing
		holder:EnableMouse(true)
		holder:SetScript("OnMouseDown", function() box:SetFocus() end)
		box:SetScript("OnCursorChanged", function(_, _, y, _, h)
			local view = scrollFrame:GetHeight() or 0
			local at = scrollFrame:GetVerticalScroll() or 0
			y = -y
			if y < at then scrollFrame:SetVerticalScroll(y) elseif y + h > at + view then scrollFrame:SetVerticalScroll(y + h - view) end
		end)
	else
		box:SetAllPoints()
	end
	local hint = item.hint and text(holder, "GameFontDisable", 1.05)
	if hint then
		hint:SetPoint("TOPLEFT", 8, -6)
		hint:SetText(item.hint)
	end
	local function showHint() if hint then hint:SetShown((box:GetText() or "") == "" and not box:HasFocus()) end end
	box:SetScript("OnTextChanged", function(self, user)
		if user and item.set then item.set(self:GetText()) end
		showHint()
	end)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	if not multi then box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end) end
	box:SetScript("OnEditFocusGained", function(self) edgeColor(C.thumb); showHint(); if item.selectAll then self:HighlightText() end end)
	box:SetScript("OnEditFocusLost", function() edgeColor(C.trackEdge); showHint() end)
	item.edit = box
	item.refresh = function()
		if item.get and not box:HasFocus() then box:SetText(item.get() or "") end
		showHint()
	end
	item.place = function(x, y, w)
		local k = ts()
		label:ClearAllPoints()
		label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y - 4)
		label:SetWidth(w - 8)
		local labelH = math.ceil(label:GetStringHeight() or 14) + 6
		local lineH = math.floor(16 * k + 0.5)
		local boxH = multi and (lineH * item.lines + 10) or math.floor(26 * k + 0.5)
		holder:ClearAllPoints()
		holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y - 4 - labelH)
		holder:SetSize(w - 8, boxH)
		if multi then box:SetWidth(w - 12) end
		item.height = 4 + labelH + boxH + 8
	end
	item.setShown = function(on) label:SetShown(on); holder:SetShown(on) end
	item.setEnabled = function(on)
		box:SetEnabled(on)
		holder:SetAlpha(on and 1 or 0.4)
	end
	item.frame = holder
end

local function buildButtons(item, parent)
	local list = {}
	for _, def in ipairs(item.list) do
		list[#list + 1] = makeButton(parent, def[1], def[3] or 150, function() def[2](); api.refreshConfig() end)
	end
	-- in a row, wrapping onto the next line when the page is too narrow for all of them
	item.place = function(x, y)
		local left, top, rows = x, y, 1
		local room = (parent:GetWidth() or 0) - 8
		for _, b in ipairs(list) do
			local w = b:GetWidth() or 0
			if left > x and room > 0 and left + w > room then
				left, top, rows = x, top + 32, rows + 1
			end
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", parent, "TOPLEFT", left, -top - 6)
			left = left + w + 8
		end
		item.height = 38 + (rows - 1) * 32
	end
	item.setShown = function(on) for _, b in ipairs(list) do b:SetShown(on) end end
	-- 3.2 (user): a button with glow() glows while it returns true (the What's new button; Animations.lua)
	item.refresh = function()
		for i, def in ipairs(item.list) do
			if def.glow and api.animNewsGlow then api.animNewsGlow(list[i], def.glow() and true or false) end
		end
	end
	item.setEnabled = function(on)
		for _, b in ipairs(list) do
			if b.SetEnabled then b:SetEnabled(on) end
			b:SetAlpha(on and 1 or 0.4)
		end
	end
end

-- Orphaned quests (Guide): RestedXP's list of quests in your log the current guide does not use. Hover a quest
-- for its Abandon button; "Cleanup orphaned quests" abandons them all. Both ask once more (click again within 4 s):
-- abandoning cannot be undone.
local CONFIRM_SECONDS = 4
-- A quest's difficulty colour for you (grey, green, yellow, orange, red): the game's own GetQuestDifficultyColor, else
-- the same rule worked out from the level difference (green down to api.greyRange levels below you)
local DIFFICULTY = { red = { 1, 0.1, 0.1 }, orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 },
	grey = { 0.5, 0.5, 0.5 } }
local function questDifficultyColor(level)
	if type(level) ~= "number" or level <= 0 then return C.value end
	if api.questDifficultyRGB then
		local r, g, b = api.questDifficultyRGB(level)
		if r then return { r, g, b } end
	end
	if GetQuestDifficultyColor then
		local ok, c = pcall(GetQuestDifficultyColor, level)
		if ok and type(c) == "table" and type(c.r) == "number" then return { c.r, c.g, c.b } end
	end
	local diff = level - (UnitLevel and UnitLevel("player") or level)
	if diff >= 5 then return DIFFICULTY.red end
	if diff >= 3 then return DIFFICULTY.orange end
	if diff >= -2 then return DIFFICULTY.yellow end
	if -diff <= (api.greyRange and api.greyRange() or 8) then return DIFFICULTY.green end
	return DIFFICULTY.grey
end
local function buildOrphans(item, parent)
	local g = root.objectives and root.objectives.settings
	local holder = CreateFrame("Frame", nil, parent)
	local bg = holder:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	gradient(bg, C.ctrlTop, C.ctrlBottom)
	border(holder, C.ctrlEdge)
	local summary = text(holder, "GameFontHighlight", 1.05, C.label)
	summary:SetJustifyH("LEFT")
	summary:SetWordWrap(true)
	local rows, list, signature, busy = {}, {}, nil, false
	local cleanup
	-- a button that asks once more before it acts: label, the "sure?" label, and what it does
	local function confirming(button, label, sureLabel, act)
		local token = 0
		local function reset()
			token = token + 1
			button.qtsSure = false
			button:SetText(label)
			if rawget(button, "qtsText") then button.qtsText:SetText(label) end
			fitButton(button)
		end
		button.qtsReset = reset
		button.qtsLabel = function(newLabel, newSure) label, sureLabel = newLabel, newSure or sureLabel; reset() end
		button:SetScript("OnClick", function()
			if button.qtsSure then reset(); act() return end
			button.qtsSure = true
			button:SetText(sureLabel)
			if rawget(button, "qtsText") then button.qtsText:SetText(sureLabel) end
			fitButton(button)
			token = token + 1
			local mine = token
			C_Timer.After(CONFIRM_SECONDS, function() if token == mine and button.qtsSure then reset() end end)
		end)
		reset()
	end
	local function finished()
		busy = false
		signature = nil
		item.refresh()
		if api.refreshConfig then api.refreshConfig() end
	end
	local function hoverOff(row)
		if row:IsMouseOver() then return end
		row.hl:Hide()
		if not row.abandon.qtsSure then row.abandon:Hide() end
	end
	local function row(i)
		local r = rows[i]
		if r then return r end
		r = CreateFrame("Frame", nil, holder)
		r:EnableMouse(true)
		r.hl = solid(r, "BACKGROUND", C.thumb, 0.14)
		r.hl:SetAllPoints()
		r.hl:Hide()
		r.zone = text(r, "GameFontHighlight", 1.05, C.label)
		r.zone:SetJustifyH("LEFT")
		r.zone:SetWordWrap(false)
		r.label = text(r, "GameFontHighlight", 1.05, C.value)
		r.label:SetJustifyH("LEFT")
		r.label:SetWordWrap(false)
		r.abandon = makeButton(r, "Abandon", 80, function() end)
		r.abandon:SetHeight(20)
		r.abandon:Hide()
		confirming(r.abandon, "Abandon", "Sure? Click again", function()
			if busy or not r.questID then return end
			busy = true
			g.abandonOrphans({ r.questID }, finished)
		end)
		r:SetScript("OnEnter", function() r.hl:Show(); r.abandon:Show() end)
		r:SetScript("OnLeave", function() hoverOff(r) end)
		r.abandon:HookScript("OnLeave", function() C_Timer.After(0, function() hoverOff(r) end) end)
		r.abandon:HookScript("OnHide", function() if r.abandon.qtsSure then r.abandon.qtsReset() end end)
		rows[i] = r
		return r
	end
	local function arrange()
		local k = ts()
		local width = holder:GetWidth() or 300
		local y = 10
		summary:ClearAllPoints()
		summary:SetPoint("TOPLEFT", holder, "TOPLEFT", 12, -y)
		summary:SetWidth(math.max(width - 24, 40))
		summary:SetHeight(0)
		y = y + math.max(summary:GetStringHeight() or 0, 13 * k) + 8
		local h = math.floor(22 * k + 0.5)
		for i, q in ipairs(list) do
			local r = rows[i]
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", holder, "TOPLEFT", 6, -y)
			r:SetSize(math.max(width - 12, 40), h)
			r.abandon:ClearAllPoints()
			r.abandon:SetPoint("RIGHT", r, "RIGHT", -4, 0)
			-- the zone in a column on the left, the quest after it
			local zoneW = math.floor(math.min(math.max(width * 0.3, 110 * k), 190 * k) + 0.5)
			r.zone:ClearAllPoints()
			r.zone:SetPoint("LEFT", r, "LEFT", 8, 0)
			r.zone:SetWidth(zoneW)
			r.label:ClearAllPoints()
			r.label:SetPoint("LEFT", r, "LEFT", 8 + zoneW + 8, 0)
			r.label:SetPoint("RIGHT", r, "RIGHT", -96 * k, 0)
			y = y + h + 2
		end
		if cleanup then
			cleanup:ClearAllPoints()
			cleanup:SetPoint("TOPLEFT", holder, "TOPLEFT", 12, -(y + 4))
			if #list > 0 then y = y + 34 end
		end
		return y + 6
	end
	cleanup = makeButton(holder, "Cleanup orphaned quests", 190, function() end)
	confirming(cleanup, "Cleanup orphaned quests", "Abandon them all? Click again", function()
		if busy or #list == 0 then return end
		local ids = {}
		for _, q in ipairs(list) do ids[#ids + 1] = q.questID end
		busy = true
		g.abandonOrphans(ids, function(count)
			local say = root.objectives and root.objectives.say
			if say then say(("cleanup: %d orphaned quest%s abandoned."):format(count, count == 1 and "" or "s")) end
			finished()
		end)
	end)
	item.refresh = function()
		local addon = root.objectives and root.objectives.rxp
		local guide = addon and addon.currentGuide
		local now, why
		if g and g.orphans and guide then now, why = g.orphans() end
		now = now or {}
		-- sorted as chosen above the list: difficulty (level, low first), name, or zone; optionally reversed
		local db = ns.db or {}
		local by, reverse = db.orphanSort or "level", db.orphanReverse and true or false
		local function lower(v) return tostring(v or ""):lower() end
		local function before(x, y)
			local lx, ly = tonumber(x.level) or 0, tonumber(y.level) or 0
			local nx, ny = lower(x.title), lower(y.title)
			if by == "zone" then
				local zx, zy = lower(x.zone), lower(y.zone)
				if zx ~= zy then return zx < zy end
			elseif by == "name" then
				if nx ~= ny then return nx < ny end
			end
			if lx ~= ly then return lx < ly end
			if nx ~= ny then return nx < ny end
			return (x.questID or 0) < (y.questID or 0)
		end
		table.sort(now, function(x, y) if reverse then return before(y, x) end return before(x, y) end)
		local keys = {}
		for _, q in ipairs(now) do keys[#keys + 1] = q.questID end
		-- your level too: the difficulty colours change when you level up
		local sig = (guide and tostring(guide.key or guide.name) or "-") .. ":" .. table.concat(keys, ",") .. "@"
			.. tostring(UnitLevel and UnitLevel("player") or "") .. "/" .. by .. (reverse and "-" or "+") .. tostring(why)
		if sig == signature then return end
		signature = sig
		list = now
		if not guide then
			summary:SetText("Load a RestedXP guide to find orphaned quests.")
		elseif #list == 0 and why == "scanning" then
			summary:SetText("Looking for orphaned quests... (not in combat)")
		elseif #list == 0 and why == "unknown" then
			summary:SetText("RestedXP cannot tell which quests are orphaned in this guide, or on a Hardcore character.")
		elseif #list == 0 then
			summary:SetText("No orphaned quests: every unfinished quest in your log is part of " .. tostring(guide.name or "this guide") .. ".")
		else
			summary:SetText(("%d quest%s in your log %s not part of %s. Hover a quest to abandon just that one."):format(#list,
				#list == 1 and "" or "s", #list == 1 and "is" or "are", tostring(guide.name or "this guide")))
		end
		for i, q in ipairs(list) do
			local r = row(i)
			r.questID = q.questID
			r.zone:SetText(q.zone or "-")
			r.label:SetText((q.level and ("[%d] "):format(q.level) or "") .. q.title)
			local c = questDifficultyColor(q.level)
			r.label:SetTextColor(c[1], c[2], c[3])
			r:Show()
		end
		for i = #list + 1, #rows do rows[i].questID = nil; rows[i]:Hide() end
		cleanup.qtsLabel(("Cleanup orphaned quests (%d)"):format(#list), ("Abandon all %d? Click again"):format(#list))
		cleanup:SetShown(#list > 0 and holder:IsShown())
		holder:SetHeight(arrange())
	end
	item.setEnabled = function() end
	item.place = function(x, y, w)
		holder:ClearAllPoints()
		holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
		holder:SetWidth(w - 8)
		holder:SetHeight(arrange())
		item.height = holder:GetHeight() + 10
	end
	item.setShown = function(on)
		holder:SetShown(on)
		if cleanup then cleanup:SetShown(on and #list > 0) end
	end
	item.frame = holder
end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 Pages drawn by another file (the Statistics, the lists of the Collections):
--   api.pageDrawers = api.pageDrawers or {}      -- each file makes the table itself, load order does not matter
--   api.pageDrawers[pageKey] = function(parent) return frame end   -- called once, on the page's first show
--   frame:Refresh(width) -> height               -- when the page shows, its data refreshes or the window changes size
-- The frame stands at the top of the page, across its width; the page's settings rows come under it. The rows it
-- stands for are left out: every widget ("custom"), status box and paragraph (note), and a row marked
-- declared[#declared].drawn = true; .drawn = false keeps one of them. An error in a drawer: the page's plain rows.
---------------------------------------------------------------------------------------------------------------------
api.pageDrawers = api.pageDrawers or {}
local DRAWN_KINDS = { custom = true, status = true, note = true }
local pageDrawn = {} -- page key -> its frame, or false after an error
local function drawnFrame(key)
	if pageDrawn[key] == nil then
		local make = api.pageDrawers[key]
		if not make then return nil end
		local ok, f = pcall(make, content)
		if not ok then geterrorhandler()(f) end
		pageDrawn[key] = ok and type(f) == "table" and type(f.Refresh) == "function" and f or false
	end
	return pageDrawn[key] or nil
end
local PAD = 18 -- the page's left edge: the title, the tabs and the rows
-- the drawn page's height at this width; nil: no drawer, or it failed (the plain rows show)
local function drawPage(key, width)
	local f = drawnFrame(key)
	if not f then return nil end
	-- under the page's title, not against the category list (the rows below go from edge to edge)
	width = math.max(width - PAD - 4, 1)
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", content, "TOPLEFT", PAD - 1, 0)
	f:SetWidth(width)
	local ok, h = pcall(f.Refresh, f, width)
	if not ok then
		geterrorhandler()(h)
		f:Hide()
		pageDrawn[key] = false
		return nil
	end
	h = math.max(tonumber(h) or 1, 1)
	f:SetHeight(h)
	f:Show()
	return h
end
local function hideDrawn(except)
	for key, f in pairs(pageDrawn) do if f and key ~= except then f:Hide() end end
end
local function standsFor(item) -- the drawn page shows this row's content itself
	if item.drawn ~= nil then return item.drawn end
	return DRAWN_KINDS[item.kind] or false
end

---------------------------------------------------------------------------------------------------------------------
-- Layout: the open page, or every matching setting while searching (under its page's name)
---------------------------------------------------------------------------------------------------------------------
local function matches(item, query)
	return query == "" or (item.label or ""):lower():find(query, 1, true) ~= nil
end

local nav = {} -- section key -> its button in the category list
local selectPage
-- the pages with the live preview beside them (what they change shows on the sample list)
local PREVIEW_PAGES = { questlist = true, zoneheaders = true, titles = true, tracking = true, text = true, sizing = true, background = true }
local sidebarFrame
local layout
local function query()
	return (searchBox and searchBox:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
end

-- 3.3.4 Groups (the concept art): a page's groups are lines: an arrow, the name and, while closed, a few words that say
-- how it is set. One group of settings is open at a time (db.configOpen[page]; false: none; nil: the first one that is
-- not a fine-tune group). A group that shows something to read (a list, a status box) folds on its own, as before
-- (db.configFolded["page:heading"]). When a group's first switch turns the rest of it on and off, that switch stands
-- in the group's line. Drawn on the scroll child itself; the line is a see-through button.
local cardPool, cardsUsed = {}, 0
local unfolding -- 3.2: the group just opened by a click (its rows fade in)
local groupTops = {} -- label -> where its line is on the page now
local READ_KINDS = { custom = true, status = true, orphans = true }
local itemDefault, groupWords, changedCount -- (below, by the Defaults)
local function foldKey(pageKey, label) return tostring(pageKey) .. ":" .. tostring(label) end
local function isFolded(pageKey, label, default)
	local saved = ns.db and type(ns.db.configFolded) == "table" and ns.db.configFolded[foldKey(pageKey, label)]
	if saved == nil then return default and true or false end
	return saved and true or false
end
local function setFolded(pageKey, label, on)
	if not ns.db then return end
	if type(ns.db.configFolded) ~= "table" then ns.db.configFolded = {} end
	ns.db.configFolded[foldKey(pageKey, label)] = on and true or false
end
local function setOpenGroup(pageKey, label)
	if not ns.db then return end
	if type(ns.db.configOpen) ~= "table" then ns.db.configOpen = {} end
	ns.db.configOpen[pageKey] = label
end
-- the open group's label, or nil
local function openGroupOf(pageKey, groups)
	local saved = ns.db and type(ns.db.configOpen) == "table" and ns.db.configOpen[pageKey]
	if ns.db and type(ns.db.configOpen) == "table" and ns.db.configOpen[pageKey] == false then return nil end
	if type(saved) == "string" then
		for _, g in ipairs(groups) do if g.label == saved and not g.reads then return saved end end
	end
	for _, g in ipairs(groups) do if not g.reads and not g.fineTune then return g.label end end
	return nil
end
-- the page's rows as groups: { label, rows, reads, fineTune, words, master, alone }
local function groupRows(list, title)
	local groups, g = {}, nil
	for _, item in ipairs(list) do
		if item.kind == "heading" then
			g = { label = item.label, rows = {}, fineTune = item.foldDefault, words = item.words }
			groups[#groups + 1] = g
		else
			if not g then g = { label = title, rows = {}, implicit = true }; groups[#groups + 1] = g end
			g.rows[#g.rows + 1] = item
			if READ_KINDS[item.kind] then g.reads = true end
		end
	end
	for i = #groups, 1, -1 do if #groups[i].rows == 0 then table.remove(groups, i) end end
	for _, x in ipairs(groups) do
		local first = x.rows[1]
		if first.kind == "check" and not first.indent and #x.rows > 1 and not x.implicit then
			local least
			for i = 2, #x.rows do
				local r = x.rows[i]
				if not (r.indent and r.enabled) then least = nil break end
				least = math.min(least or r.indent, r.indent)
			end
			if least then x.master, x.outdent = first, indentOf({ indent = least }) end
		end
	end
	-- a page of one unnamed group needs no line of its own: the page's title says it
	if #groups == 1 and groups[1].implicit then groups[1].alone = true end
	return groups
end
api.configGroupRows = groupRows -- (tests)

local function getCard(i)
	local c = cardPool[i]
	if c then return c end
	c = {}
	c.bg = content:CreateTexture(nil, "BACKGROUND", nil, -6)
	gradient(c.bg, { 0.165, 0.133, 0.098 }, { 0.11, 0.09, 0.071 })
	c.top = content:CreateTexture(nil, "BACKGROUND", nil, -5)
	c.bottom = content:CreateTexture(nil, "BACKGROUND", nil, -5)
	c.title = text(content, "GameFontNormalLarge", 1, C.label)
	c.titleOpen = text(content, "GameFontNormalLarge", 1.18, C.gold)
	for _, fs in ipairs({ c.title, c.titleOpen }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
	c.say = text(content, "GameFontHighlight", 1, C.subLabel)
	c.say:SetJustifyH("RIGHT")
	c.say:SetWordWrap(false)
	c.chevron = arrowTexture(content, false, 14)
	c.button = CreateFrame("Button", nil, content)
	local hl = c.button:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.05)
	c.button:SetScript("OnClick", function()
		local g = c.group
		if not g then return end
		local opens = c.folded
		if g.reads then setFolded(c.pageKey, g.label, not opens)
		else setOpenGroup(c.pageKey, opens and g.label or false) end
		-- 3.2: the rows of a group that opens fade in (layout collects them)
		if opens then unfolding = { page = c.pageKey, label = g.label } end
		sound(opens)
		layout()
		-- the group that closed above it moved this line up: keep it in view
		local at = groupTops[g.label]
		if opens and at and at < (scroll:GetVerticalScroll() or 0) then scroll:SetVerticalScroll(math.max(at, 0)) end
	end)
	c.switch = makeSwitch(content, 22, function() return c.group and c.group.master and c.group.master.get() end, function(v)
		if not (c.group and c.group.master) then return end
		c.group.master.set(v)
		api.refreshConfig()
	end)
	c.switch:SetFrameLevel((c.button:GetFrameLevel() or 1) + 2)
	c.switch:HookScript("OnEnter", function(self)
		local m = c.group and c.group.master
		if not m then return end
		rowPointed(m, true)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(tostring(m.label), 1, 0.82, 0, true)
		if type(m.sub) == "string" and m.sub ~= "" then GameTooltip:AddLine(m.sub, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	c.switch:HookScript("OnLeave", function(self)
		if c.group and c.group.master then rowPointed(c.group.master, false) end
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)
	cardPool[i] = c
	return c
end
local function hideCards(from)
	for i = from, #cardPool do
		local c = cardPool[i]
		c.group = nil
		for _, part in ipairs({ c.bg, c.top, c.bottom, c.title, c.titleOpen, c.say, c.chevron, c.button, c.switch }) do part:Hide() end
	end
end
-- the words at the right of a group's line: how it is set (closed), or how many settings are changed (open)
local function sayGroup(c)
	local g = c.group
	if not (g and groupWords) then return end
	local fs = c.folded and c.title or c.titleOpen
	local room = c.width - PAD - c.nameAt - (tonumber(fs:GetStringWidth()) or 80) - 16
	if not c.folded then
		if g.master then room = room - (c.switch:GetWidth() or 40) - 10 end
		local n = changedCount(g)
		c.say:SetText(n > 0 and (n .. " changed") or "")
	else
		-- the first text that fits: never a cut one
		c.say:SetText("")
		for _, str in ipairs(groupWords(g)) do
			c.say:SetText(str)
			if (tonumber(c.say:GetStringWidth()) or 0) <= room then return end
		end
		c.say:SetText("")
		return
	end
	if (tonumber(c.say:GetStringWidth()) or 0) > room then c.say:SetText("") end
end
-- a group's line at y (its body is sized by closeCard); returns the line's height
local function openCard(i, pageKey, g, folded, y, w)
	local c = getCard(i)
	local k = ts()
	local hh = math.floor((folded and 34 or 38) * k + 0.5)
	c.group, c.pageKey, c.at, c.width, c.headH, c.folded = g, pageKey, y, w, hh, folded
	groupTops[g.label] = y
	c.nameAt = math.floor(PAD + 20 * k)
	local fs = folded and c.title or c.titleOpen
	c.title:SetShown(folded)
	c.titleOpen:SetShown(not folded)
	fs:SetText(tostring(g.label or ""))
	fs:ClearAllPoints()
	fs:SetPoint("LEFT", content, "TOPLEFT", c.nameAt, -y - hh / 2)
	c.chevron:SetSize(14 * k, 14 * k)
	c.chevron:ClearAllPoints()
	c.chevron:SetPoint("CENTER", content, "TOPLEFT", PAD + 5 * k, -y - hh / 2)
	local cc = folded and C.subLabel or C.gold
	c.chevron:SetVertexColor(cc[1], cc[2], cc[3])
	if api.animRotate then api.animRotate(c.chevron, folded and 0 or -math.pi / 2)
	elseif c.chevron.SetRotation then pcall(c.chevron.SetRotation, c.chevron, folded and 0 or -math.pi / 2) end
	c.button:ClearAllPoints()
	c.button:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	c.button:SetSize(w, hh)
	local withSwitch = not folded and g.master ~= nil
	c.switch:SetShown(withSwitch)
	if withSwitch then
		c.switch:ClearAllPoints()
		c.switch:SetPoint("RIGHT", content, "TOPLEFT", w - PAD, -y - hh / 2)
		c.switch.redraw()
	end
	c.say:ClearAllPoints()
	if withSwitch then c.say:SetPoint("RIGHT", c.switch, "LEFT", -10, 0)
	else c.say:SetPoint("RIGHT", content, "TOPLEFT", w - PAD, -y - hh / 2) end
	c.say:Show()
	sayGroup(c)
	c.chevron:Show(); c.button:Show()
	return hh
end
local function closeCard(i, bottom)
	local c = cardPool[i]
	local open = not c.folded
	c.bg:ClearAllPoints()
	c.bg:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -c.at)
	c.bg:SetSize(c.width, math.max(bottom - c.at, 1))
	c.bg:SetShown(open)
	local t = open and C.edge or C.rowLine
	c.top:SetColorTexture(t[1], t[2], t[3], 1)
	c.top:ClearAllPoints()
	c.top:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -c.at)
	c.top:SetSize(c.width, 1)
	c.top:Show()
	c.bottom:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
	c.bottom:ClearAllPoints()
	c.bottom:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -bottom + 1)
	c.bottom:SetSize(c.width, 1)
	c.bottom:SetShown(open)
end

-- the search's lines that open a page or a group (a list has no control to show here)
local linkPool, linksUsed = {}, 0
local function placeLink(y, w, name, where, go)
	linksUsed = linksUsed + 1
	local b = linkPool[linksUsed]
	if not b then
		b = CreateFrame("Button", nil, content)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.9, 0.6, 0.06)
		b.name = text(b, "GameFontHighlight", 1.15, C.rowLabel)
		b.name:SetJustifyH("LEFT")
		b.name:SetWordWrap(false)
		b.where = text(b, "GameFontDisableSmall", 1.05, C.subLabel)
		b.where:SetJustifyH("LEFT")
		b.where:SetWordWrap(false)
		b.chevron = arrowTexture(b, false, 14)
		b:SetScript("OnClick", function(self) if self.go then self.go() end end)
		linkPool[linksUsed] = b
	end
	local k = ts()
	b.go = go
	b.name:SetText(marked(name, searching or ""))
	b.where:SetText(where or "")
	b.name:ClearAllPoints()
	b.name:SetPoint("TOPLEFT", PAD, -4)
	b.name:SetPoint("RIGHT", -PAD - 20, 0)
	b.where:ClearAllPoints()
	b.where:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
	b.where:SetPoint("RIGHT", -PAD - 20, 0)
	b.chevron:ClearAllPoints()
	b.chevron:SetPoint("RIGHT", -PAD, 0)
	local h = math.ceil((b.name:GetStringHeight() or 14) + (b.where:GetStringHeight() or 10) + 10 + 2 * k)
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	b:SetSize(w, h)
	b:Show()
	return h
end
-- thin lines between the search's rows
local rulePool, rulesUsed = {}, 0
local function placeRule(y, w)
	rulesUsed = rulesUsed + 1
	local t = rulePool[rulesUsed]
	if not t then
		t = content:CreateTexture(nil, "BACKGROUND", nil, -5)
		t:SetColorTexture(C.rowLine[1], C.rowLine[2], C.rowLine[3], 1)
		rulePool[rulesUsed] = t
	end
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	t:SetSize(w, 1)
	t:Show()
end

layout = function()
	if not frame or not content then return end
	for _, h in ipairs(rowHovers) do h:Hide() end
	local q = query()
	searching = q ~= "" and q or nil
	linksUsed, rulesUsed = 0, 0
	wipe(groupTops)
	if frame.qtsArrangeTabs then frame.qtsArrangeTabs(q == "") end -- (first: it says how wide the page is)
	local width = math.max((scroll:GetWidth() or 400) - 2, 200)
	local y = 0
	local cardsShown = 0
	-- hide only what leaves the view (hiding a shown picker would close its open list)
	local visible = {}
	local drawnH = q == "" and drawPage(activePage, width) or nil
	hideDrawn(drawnH and activePage or nil)
	local links = {} -- the search's lines that open something: { page, name, group or nil }
	if q == "" then
		local head -- a heading whose rows are all in the drawn page goes too
		for _, item in ipairs(items) do
			if item.page == activePage and not item.pageHead then
				if not drawnH then visible[item] = true
				elseif item.kind == "heading" then head = item
				elseif not standsFor(item) then
					visible[item] = true
					if head then visible[head] = true; head = nil end
				end
			end
		end
		if drawnH then y = drawnH + 12 end
	else
		for _, p in ipairs(pages) do
			local whole = p.title:lower():find(q, 1, true) ~= nil
			local listed = false
			for _, item in ipairs(items) do
				if item.page == p.key and not item.pageHead and (whole or matches(item, q)) then
					if READ_KINDS[item.kind] then
						if not listed then links[#links + 1] = { page = p, name = p.title } end
						listed = true
					elseif item.kind == "heading" then
						if matches(item, q) then links[#links + 1] = { page = p, name = item.label, group = item.label } end
					else visible[item] = true end
				end
			end
		end
	end
	for _, item in ipairs(items) do if not visible[item] then item.setShown(false); hideExtras(item) end end
	if q == "" then
		local p = pageByKey[activePage]
		local s = p and sectionByKey[p.section]
		pageTitle:SetText(s and s.title or (p and p.title) or "")
		if frame.qtsPageSub then frame.qtsPageSub:SetText("") end
		local k = ts()
		local fadeIn = {}
		-- 3.2 (user: "use space better ... these options could go right beside each other"): two switches (or two
		-- sliders on a wide page) one after the other, at the same indent, share a line, half the width each. Not when
		-- the second has its own sub-options under it (they belong right under it), nor across a heading. 3.3.4: also on
		-- a narrow page, when both are switches whose names fit their half in one line and have no grey line
		local PAIR_MIN = { check = 600 * k, slider = 820 * k }
		local GAP = math.floor(24 * k + 0.5)
		local function fitsHalf(item, colW)
			if item.kind ~= "check" or (item.subText and not item.tipOnly) then return false end
			local fs = item.text
			local wide = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
			return (tonumber(wide) or 999) + (76 * k) <= colW
		end
		local function canPair(a, b, c, inner)
			local min = PAIR_MIN[a.kind]
			if not (min and b and b.kind == a.kind) then return false end
			local ia, ib = a.indent or 0, b.indent or 0
			if ia ~= ib or a.animKind then return false end
			if c and (c.indent or 0) > ib then return false end
			if inner >= min then return true end
			local colW = math.floor((inner - GAP) / 2)
			return fitsHalf(a, colW) and fitsHalf(b, colW)
		end
		local list = {}
		for _, item in ipairs(items) do if visible[item] then list[#list + 1] = item end end
		local groups = groupRows(list, p and (p.cardTitle or p.title) or "")
		local openLabel = openGroupOf(activePage, groups)
		for _, item in ipairs(list) do if item.kind == "heading" then item.setShown(false) end end
		for _, g in ipairs(groups) do
			local folded = not g.alone and g.label ~= openLabel
			if g.reads and not g.alone then folded = isFolded(activePage, g.label, g.fineTune) end
			local fades = unfolding ~= nil and unfolding.page == activePage and unfolding.label == g.label
			if g.alone then y = y + math.floor(6 * k) else
				cardsShown = cardsShown + 1
				y = y + openCard(cardsShown, activePage, g, folded, y, width)
				if not folded then y = y + 2 end
			end
			local left = g.alone and PAD or cardPool[cardsShown].nameAt
			local inner = width - left - PAD
			local i = 1
			while i <= #g.rows do
				local item, nextItem = g.rows[i], g.rows[i + 1]
				item.outdent = g.outdent
				if folded or item == g.master then
					item.setShown(false)
					hideExtras(item)
					i = i + 1
				elseif canPair(item, nextItem, g.rows[i + 2], inner) then
					nextItem.outdent = g.outdent
					local colW = math.floor((inner - GAP) / 2)
					item.setShown(true); nextItem.setShown(true)
					if fades then fadeIn[#fadeIn + 1] = item.frame; fadeIn[#fadeIn + 1] = nextItem.frame end
					item.place(left, y, colW)
					nextItem.place(left + colW + GAP, y, colW)
					y = y + math.max(item.height, nextItem.height)
					i = i + 2
				else
					item.setShown(true)
					if fades then fadeIn[#fadeIn + 1] = item.frame end
					item.place(left, y, inner)
					y = y + item.height
					i = i + 1
				end
			end
			if not g.alone then
				if not folded then y = y + 6 end
				closeCard(cardsShown, y)
			end
		end
		if unfolding then
			unfolding = nil
			local shown = {}
			for _, f in pairs(fadeIn) do if type(f) == "table" and f.SetAlpha then shown[#shown + 1] = f end end
			if api.animFadeIn then api.animFadeIn("cardfade", shown) end
		end
	else
		-- 3.3.4: one line a match: the name with the match in gold, its page under it, and its own control
		glowList = {}
		pageTitle:SetText("Search results")
		local n = 0
		for _, p in ipairs(pages) do
			local s = sectionByKey[p.section]
			local where = s and s.title ~= p.title and (s.title .. " > " .. p.title) or p.title
			for _, l in ipairs(links) do
				if l.page == p then
					placeRule(y, width)
					y = y + placeLink(y, width, l.name, l.group and where or (s and s.title or p.title), function()
						if l.group then setOpenGroup(p.key, l.group); setFolded(p.key, l.group, false) end
						selectPage(p.key)
					end)
					n = n + 1
				end
			end
			for _, item in ipairs(items) do
				if item.page == p.key and visible[item] then
					item.where = where
					item.outdent = nil
					placeRule(y, width)
					y = y + 4
					item.setShown(true)
					item.place(PAD, y, width - 2 * PAD)
					y = y + item.height
					n = n + 1
					if item.text then glowList[#glowList + 1] = item.text end
				end
			end
		end
		if n == 0 then pageTitle:SetText("No settings match") end
		if frame.qtsPageSub then frame.qtsPageSub:SetText(n > 0 and "Change a setting right here, or click its page's name to go there" or "") end
		-- 3.2 (user): the matches flash once for each new search (Animations.lua animSearchGlow)
		if q ~= lastGlowQuery and api.animSearchGlow then
			for _, fs in ipairs(glowList) do api.animSearchGlow(fs) end
		end
		lastGlowQuery = q
	end
	hideCards(cardsShown + 1)
	cardsUsed = cardsShown
	for i = linksUsed + 1, #linkPool do linkPool[i]:Hide() end
	for i = rulesUsed + 1, #rulePool do rulePool[i]:Hide() end
	content:SetSize(width, math.max(y + 8, 10))
	local range = math.max(y + 8 - scroll:GetHeight(), 0)
	if scrollbar and scrollbar.qtsOwn then
		scrollbar:SetMinMaxValues(0, range)
		scrollbar:SetShown(range > 0)
	elseif scroll.UpdateScrollChildRect then
		scroll:UpdateScrollChildRect()
	end
	-- no scrollbar on a page with nothing to scroll
	if scrollbar and scrollbar.SetShown then scrollbar:SetShown(range > 0.5) end
	if scroll:GetVerticalScroll() > range then scroll:SetVerticalScroll(range) end
	-- "Defaults" resets the settings the open page shows (pageKeys)
	local p = pageByKey[activePage]
	if defaultsButton then defaultsButton:SetShown(q == "" and p ~= nil and p.reset ~= nil) end
	if q == "" then lastGlowQuery = "" end
end

local layoutPending
local function scheduleLayout()
	if layoutPending then return end
	layoutPending = true
	C_Timer.After(0, function() layoutPending = nil; layout() end)
end

---------------------------------------------------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------------------------------------------------
-- "Track": the tracking modes, plus "Only quests in my zone" (all quests by zone, other zones hidden)
local TRACK_OPTIONS = {
	{ "game", "Game default" },
	{ "all", "All quests" },
	{ "allzones", "All quests, with zone headers" },
	{ "myzone", "Only quests in my zone" },
	{ "manual", "Manually tracked" },
	{ "manualzones", "Manually tracked, with zone headers" },
}
local function trackGet(db)
	if db.zoneFilter then return "myzone" end
	if api.modeIs("all", true) then return "allzones" end
	if api.modeIs("all", false) then return "all" end
	if api.modeIs("manual", true) then return "manualzones" end
	if api.modeIs("manual", false) then return "manual" end
	return "game"
end
local function trackSet(db, v)
	if v == "myzone" then
		api.setMode("all", true)
		if api.setZoneFilter then api.setZoneFilter(true) end
		return
	end
	if db.zoneFilter and api.setZoneFilter then api.setZoneFilter(false) end
	if v == "all" then api.setMode("all", false)
	elseif v == "allzones" then api.setMode("all", true)
	elseif v == "manual" then api.setMode("manual", false)
	elseif v == "manualzones" then api.setMode("manual", true)
	else api.setMode(nil, false) end
end

-- Which saved settings a page shows: each of its controls is read once while the two settings tables record the names
-- read (their values sit aside for that moment and go straight back), so the page's Defaults resets only those.
local questDb
local function recordReads(tbl, fn)
	if type(tbl) ~= "table" then fn() return {} end
	local values, seen, meta = {}, {}, getmetatable(tbl)
	for k, v in pairs(tbl) do values[k] = v end
	for k in pairs(values) do tbl[k] = nil end
	setmetatable(tbl, {
		__index = function(_, k) seen[k] = true return values[k] end,
		__newindex = function(_, k, v) values[k] = v end,
	})
	local ok = pcall(fn)
	setmetatable(tbl, meta)
	for k, v in pairs(values) do tbl[k] = v end
	return seen, ok
end
local function pageKeys(key)
	local guideDb = root.objectives and root.objectives.db
	local questKeys, guideKeys = {}, {}
	questKeys = recordReads(questDb, function()
		guideKeys = recordReads(guideDb, function()
			for _, item in ipairs(declared) do
				if item.page == key and type(item.get) == "function" then pcall(item.get) end
			end
		end)
	end)
	return questKeys, guideKeys
end
api.pageKeys = pageKeys

-- 3.3.4: one row's default: its control is read once more while its own settings hold their defaults (put right back).
-- nil: not one of our settings (a Questie or RestedXP switch, a picked profile).
local SETTING_KINDS = { check = true, slider = true, choice = true, color = true }
local function copyValue(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copyValue(x) end
	return out
end
local function sameValue(a, b)
	if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.0005 end
	if type(a) == "table" and type(b) == "table" then
		for i = 1, 4 do
			local x, y = tonumber(a[i]) or 1, tonumber(b[i]) or 1
			if math.abs(x - y) > 0.004 then return false end
		end
		return true
	end
	if type(a) == "boolean" or a == nil or type(b) == "boolean" or b == nil then return (a and true or false) == (b and true or false) end
	return a == b
end
api.sameSetting = sameValue -- (tests)
local function itemKeys(item)
	if item.keys then return item.keys end
	local keys = { quest = {}, guide = {} }
	item.keys = keys
	if not SETTING_KINDS[item.kind] or type(item.get) ~= "function" then return keys end
	local guideDb = root.objectives and root.objectives.db
	keys.quest = recordReads(questDb, function()
		keys.guide = recordReads(guideDb, function() pcall(item.get) end)
	end)
	return keys
end
itemDefault = function(item)
	if item.default ~= nil then return item.default ~= false and item.default or nil end
	item.default = false
	local keys = itemKeys(item)
	if not (next(keys.quest) or next(keys.guide)) then return nil end
	for k in pairs(keys.quest) do if api.notASetting and api.notASetting(k) then return nil end end
	local saved, n = {}, 0
	local function swap(tbl, list, defaults)
		for k in pairs(list) do
			n = n + 1
			saved[n] = { tbl, k, rawget(tbl, k) }
			rawset(tbl, k, copyValue(defaults and defaults[k]))
		end
	end
	swap(questDb, keys.quest, api.DEFAULTS)
	if next(keys.guide) then swap(root.objectives.db, keys.guide, root.objectives.DEFAULTS) end
	local ok, value = pcall(item.get)
	value = copyValue(value)
	for i = n, 1, -1 do rawset(saved[i][1], saved[i][2], saved[i][3]) end
	if not ok then return nil end
	item.default = { value }
	return item.default
end
itemChanged = function(item)
	local d = itemDefault(item)
	if not d then return false end
	local ok, now = pcall(item.get)
	return ok and not sameValue(now, d[1])
end
resetItem = function(item)
	local d = itemDefault(item)
	if not d then return end
	local v = copyValue(d[1])
	if item.kind == "check" then v = v and true or false end
	item.set(v)
	api.refreshConfig()
	layout()
end
api.configItemDefault, api.configItemChanged = itemDefault, itemChanged -- (tests)
changedCount = function(g)
	local n = 0
	for _, item in ipairs(g.rows) do if itemChanged(item) then n = n + 1 end end
	return n
end

-- the preview's part a row's settings belong to
itemPart = function(item)
	if item.part == nil then
		item.part = false
		for k in pairs(itemKeys(item).quest) do
			item.part = api.previewPart and api.previewPart(k) or item.part
		end
		-- a colour or a switch may read its group's main switch too: its own setting says more
		for k in pairs(itemKeys(item).quest) do
			if k ~= "questDistance" and k ~= "progressBars" and api.previewPart and api.previewPart(k) then item.part = api.previewPart(k) end
		end
	end
	return item.part or nil
end

-- How a closed group says it is set: texts from the longest to the shortest (the line shows the first that fits).
-- Switches: "Both on", "All on", "Off", else the names of those that are on, or "3 of 5 on".
local SHORT = {
	["Word wrap titles and objectives"] = "Word wrap", ["Outline quest titles"] = "Outlined titles",
	["Outline quest objectives"] = "Outlined objectives", ["Dungeon card at the top"] = "Dungeon card",
	["Tracked reputation at the top"] = "Reputation", ["Extra length"] = "Length",
	["Quest count on the header (N/40)"] = "Quest count", ["Ctrl+click a quest: find a group"] = "Group finder",
	["Hover an objective: show its 3D model"] = "3D models", ["Rares near your quests"] = "Rares",
}
groupWords = function(g)
	if g.words then
		local ok, str = pcall(g.words, g.rows)
		if ok and type(str) == "string" then return { str } end
	end
	local on, names, checks, choice, controls = 0, {}, 0, nil, 0
	for _, item in ipairs(g.rows) do
		if SETTING_KINDS[item.kind] then
			controls = controls + 1
			local ok, v = pcall(item.get)
			v = ok and v
			if item.kind == "check" then
				if item == g.rows[1] and g.master and not v then return { "Off" } end
				if not (item.enabled and not item.enabled()) and item ~= g.master then
					checks = checks + 1
					if v then on = on + 1; names[#names + 1] = SHORT[item.label] or item.label end
				end
			elseif item.kind == "choice" and choice == nil then
				choice = false
				for _, o in ipairs(item.options() or {}) do if o[1] == v then choice = tostring(o[2]) end end
			end
		end
	end
	if controls == 0 then return {} end
	local changed = changedCount(g)
	local plain = changed == 0 and "Default" or (changed .. " changed")
	if g.fineTune then return { plain } end
	if checks > 0 then
		if on == checks then return { checks == 1 and "On" or checks == 2 and "Both on" or "All on" } end
		if on == 0 and g.master then return { "On" } end
		if on == 0 then return { checks == 1 and "Off" or "All off" } end
		local out = {}
		if on <= 2 then out[1] = table.concat(names, ", ") end
		out[#out + 1] = on .. " of " .. checks .. " on"
		return out
	end
	if choice then return { choice, plain } end
	return { plain }
end
api.configGroupWords = groupWords -- (tests)

-- a setting changed: the preview, the groups' words and the row's arrow follow (once a frame, also while dragging)
local changePending
settingChanged = function(item)
	if not (frame and frame:IsShown()) or loading then return end
	if item then
		local now = itemChanged(item)
		if now ~= item.wasChanged then item.wasChanged = now; scheduleLayout() end
	end
	if changePending then return end
	changePending = true
	C_Timer.After(0, function()
		changePending = nil
		if not frame:IsShown() then return end
		if previewFrame and previewFrame:IsShown() then previewFrame:Refresh() end
		for i = 1, cardsUsed do
			local c = cardPool[i]
			sayGroup(c)
			if c.group and c.group.master and not c.folded then c.switch.redraw() end
		end
	end)
end
-- 3.3.4: a page's Defaults: the settings without an entry in DEFAULTS too (Core.lua isUnlisted). Those have nothing that
-- applies them all, so each row whose value changed is set once to its default, as if you had clicked it.
function api.resetPage(key, title)
	local questKeys, guideKeys = pageKeys(key)
	local guide = root.objectives and root.objectives.settings
	local rows = {}
	for _, item in ipairs(declared) do
		if item.page == key and type(item.get) == "function" and type(item.set) == "function"
			and (item.kind == "check" or item.kind == "slider" or item.kind == "choice") then
			for k in pairs((recordReads(questDb, function() pcall(item.get) end))) do
				if api.isUnlisted and api.isUnlisted(k) then
					local ok, value = pcall(item.get)
					if ok then rows[#rows + 1] = { item, value } end
					break
				end
			end
		end
	end
	if next(guideKeys) and guide and guide.reset then guide.reset(guideKeys) end
	if next(questKeys) then
		if not api.resetDefaults(questKeys, '"' .. tostring(title or key) .. '"') then return end -- (in a fight)
		for _, r in ipairs(rows) do
			local ok, value = pcall(r[1].get)
			if ok and value ~= nil and value ~= r[2] then
				local okS, err = pcall(r[1].set, value)
				if not okS then geterrorhandler()(err) end
			end
		end
	elseif next(guideKeys) then
		DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r \"" .. tostring(title or key) .. "\" settings reset to defaults")
	end
end

local function declareItems(db)
	questDb = db
	wipe(pages); wipe(pageByKey)
	local resetQuests = function() api.resetDefaults() end

	-- Basics --------------------------------------------------------------------------------------------------------
	page("main", "window", "Main")
	check("Lock tracker position", function() return db.locked end, function(v) api.setLocked(v) end,
		nil, nil, "unlocked: drag the tracker like an Edit Mode frame")
	check("Show the FTP Settings minimap button", function() return not db.minimap.hide end,
		function(v) if api.setMinimapShown then api.setMinimapShown(v) end end)
	help("left-click it to open this window")
	-- 3.2.6 (user: "Add a separate map addon button \"FTP LootJournal\"")
	check("Show the FTP Gear Finder minimap button", function() return not (type(db.minimapLoot) == "table" and db.minimapLoot.hide) end,
		function(v) if api.setLootMinimapShown then api.setLootMinimapShown(v) end end)
	help("click it to open the Gear Finder (also /ftp gear)")
	-- 3.2.10 (user added a BiS button to the character window, then: "Yes, fix and add")
	check("Show the BiS button on the character window", function() return db.bisButton ~= false end,
		function(v) db.bisButton = v and true or false; if api.bisButtonUpdate then api.bisButtonUpdate() end end)
	help("click it to open the Gear Finder; right-click locks it; drag it to move it")
	-- 3.3.2 (user: "add a dropdown to select a talent preset", "ask the user to confirm every level")
	check("Talent presets in the talent window", function() return db.talentPresets ~= false end, function(v)
		db.talentPresets = v and true or false
		if not v and api.talentTakeBack then api.talentTakeBack() end
		if api.talentPresetRefresh then api.talentPresetRefresh() end
	end)
	help("a menu left of its search box: pick a build from Wowhead, wowtbc.gg or WoWSims; your points go into its next talents")
	check("Show the preset's planned talents", function() return db.talentPlan ~= false end, function(v)
		db.talentPlan = v and true or false
		if api.talentPresetRefresh then api.talentPresetRefresh() end
	end, function() return db.talentPresets ~= false end, 16)
	help("in the talent window: a blue ring and the planned rank on each talent to come, an arrow on the next one")
	check("Ask to apply the next talent at each new level", function() return db.talentAsk ~= false end,
		function(v) db.talentAsk = v and true or false end, function() return db.talentPresets ~= false end, 16)
	help("a window with an \"Apply Changes\" button: you need not open the talent window")
	check("Remind me to pick a talent preset at each new level", function() return db.talentPickAsk ~= false end,
		function(v) db.talentPickAsk = v and true or false end, function() return db.talentPresets ~= false and db.talentAsk ~= false end, 16)
	help("when you have a free point and no preset: a window with the preset menu")
	-- 3.3.2 (user: "Stop this talent notification from showing")
	check("Hide the game's \"unspent Talent points\" bubble", function() return db.talentBubble ~= true end, function(v)
		db.talentBubble = not v and true or nil
		if api.talentBubbles then api.talentBubbles() end
	end)
	-- 3.2.8 (user: "Add an option to choose between Auctionator or TSM Auction Price source.")
	choice("Auction prices from", function()
		-- 3.2.10 (user: "use the most recently updated price source by default, TSM or Auctionator")
		return { { "newest", "The newest prices (TSM or Auctionator)" }, { "tsm", "TSM (Recent Value, else Market Value)" }, { "auctionator", "Auctionator" } }
	end, function() return db.auctionSource or "newest" end, function(v) db.auctionSource = v; if api.lootChanged then api.lootChanged() end end)
	-- (user: "If user doesnt have either addon, add a hint to install one of the addons."): checked when the window is built
	help("for the auction and craft prices in the Gear Finder, the Gold Journal and the dungeon run values. The newest: the source scanned last (TSM: its app download; Auctionator: its last scan). A source that is not loaded falls back to the other one"
		.. ((api.auctionSource and api.auctionSource()) and "" or
			". |cffff7060No price addon found: install TSM (TradeSkillMaster) or Auctionator to see auction and craft prices|r"))
	-- 3.2 (user): one switch for every sound of the addon (Bootstrap.lua root.playSound)
	check("Sounds", function() return db.sounds ~= false end, function(v) db.sounds = v and true or false end)
	help("off: the addon plays no sound at all - alerts (rares, battleground bases, low breath, layer swap ready, quest items, secrets) and clicks")
	heading("Setup and help")
	buttons("Run the setup again", {
		{ "Run the setup again", function() if api.showSetup then api.showSetup(true) end end, 180 },
	})
	-- 3.2: the What's new window after an update (Tracker/WhatsNew.lua)
	check("Show what's new after an update", function() return not db.whatsNewOff end,
		function(v) db.whatsNewOff = not v or nil end)
	help("shows the changes once after each update; /ftp news opens it")
	-- 3.2.1 (user: "Version notice"; Tracker/VersionCheck.lua)
	check("Tell me when a newer version is out", function() return not db.versionNoticeOff end,
		function(v) db.versionNoticeOff = not v or nil end)
	help("one chat line, once a session, when someone in your group or guild has a newer ForeverTrackerPlus. Off: your version is not sent either")
	-- 3.2.3 (user: the map search bar was hidden on a dungeon map, then "Get rid of the database searchbar now that we
	-- have tab"; Tracker/MapTab.lua)
	check("Database tab on the quest log", function() return db.mapTab ~= false end,
		function(v) db.mapTab = v and true or false; if api.applyMapTab then api.applyMapTab() end end)
	help("a Database tab right of the world map's quest log: search and click a match to show it on the map. Needs Questie")
	-- 3.2.2 (user picked idea 9): Tracker/MinimapPins.lua
	check("Pins on the minimap", function() return db.minimapPins ~= false end,
		function(v) db.minimapPins = v and true or false; if api.refreshMinimapPins then api.refreshMinimapPins() end end)
	help("the database's tracked things and the rare you follow (a silver star, on the edge when far) on the minimap")
	-- 3.2.10 (user: "routing between nodes for farming", "a 2d picture of the unit instead"): FarmRoute.lua, NpcFaces.lua
	check("Farm route on the world map", function() return db.farmRoute == true end,
		function(v) if api.setFarmRoute then api.setFarmRoute(v) end end)
	help("a gold line, also on the minimap: the shortest loop through all units and objects the database shows on the map. Alt-click a pin does the same. Ctrl-click a pin takes that spot out of the route. The line follows the real walking paths, round mountains and water")
	check("Unit pictures on the map", function() return db.unitPictures ~= false end,
		function(v) db.unitPictures = v and true or false; if api.dbPicturesReady then api.dbPicturesReady() end end)
	help("the database's units show their picture on the world map and the minimap. Off: red dots")
	check("Respawn timers on the map", function() return db.respawnTimers ~= false end,
		function(v) if api.setNodeTimers then api.setNodeTimers(v) end end)
	help("kill a unit from the database and its pin turns grey, with the time until it is back. \"~\" is a guess (5 minutes): the game does not tell. A rare counts up")
	buttons("What's new", {
		{ "What's new", function() if api.showWhatsNew then api.showWhatsNew(true) end end, 140,
			glow = function() return api.whatsNewUnread and api.whatsNewUnread() end },
	})
	-- 3.2 (user idea 24): all a bug report needs, in a box to copy (Tracker/BugReport.lua)
	buttons("Make a bug report", {
		{ "Make a bug report", function() if api.showBugReport then api.showBugReport() end end, 170 },
	})
	help("the version, your addons, our last errors (needs BugSack) and changed settings, to paste on CurseForge or Discord; /ftp bug")
	note("The setup walks through every feature and lets you turn each on or off. Type |cffffd100/ftp setup|r to open it from chat, |cffffd100/ftp help|r for every command.")
	pageByKey.main.reset = resetQuests
	pageByKey.main.cardTitle = "Main settings"

	-- Animations (3.2, user: "an on/off dial for every animation we've added, and will add"): drawn from
	-- api.animKinds (Animations.lua), so a new animation shows here by itself
	page("animations", "window", "Animations")
	check("All animations", function() return db.animations ~= false end, function(v) db.animations = v and true or false; if api.minimapPinsAnimChanged then api.minimapPinsAnimChanged() end
		if api.dungeonBossesRepaint then api.dungeonBossesRepaint() end end)
	help("short effects, less than a second; never in combat. Off: none of the ones below")
	local animsOn = function() return db.animations ~= false end
	for _, k in ipairs(api.animKinds or {}) do
		if k.area then
			heading(k.area)
		else
			local kind = k.key
			check(k.label, function() return not (type(db.animOff) == "table" and db.animOff[kind]) end, function(v)
				if type(db.animOff) ~= "table" then db.animOff = {} end
				db.animOff[kind] = (not v) or nil
				if not next(db.animOff) then db.animOff = nil end
				if api.minimapPinsAnimChanged then api.minimapPinsAnimChanged() end -- 3.2.2: the minimap rare pulse
				if api.dungeonBossesRepaint then api.dungeonBossesRepaint() end -- 3.2.6: the 3D boss portraits stand still
			end, animsOn, 16, k.sub)
			declared[#declared].animKind = kind -- (pointed at: it plays on the stage)
		end
		if k.area == "Statistics" then
			-- the banner has its own setting (also on Statistics > Options); it is not cut by the switch above
			check("Level-up banner", function() return db.levelBanner ~= false end,
				function(v) db.levelBanner = v and true or false end, nil, 16,
				"a gold banner at the top of the screen on a new level (/ftp levelup: a test)")
		end
	end
	pageByKey.animations.reset = function()
		db.animations, db.animOff, db.levelBanner = nil, nil, nil
		if api.refreshConfig then api.refreshConfig() end
	end
	pageByKey.animations.cardTitle = "Animations"

	-- Quest Tracker ------------------------------------------------------------------------------------------------
	page("questlist", "quests", "List")
	heading("Scrolling")
	slider("Extra length", 0, 1500, 1, function(v) return v == 0 and "Auto" or ("%d px"):format(v) end,
		function() return db.height end, function(v) db.height = v; api.applyLayout() end)
	note("Extra length sets how tall the quest list is; 0 is automatic.")
	check("Show scrollbar", function() return db.scrollbar end, function(v) api.setScrollbarShown(v) end)
	check("Only on mouseover", function() return db.scrollbarMouseover end,
		function(v) api.setScrollbarMouseover(v) end, function() return db.scrollbar end, 24)
	slider("Scrollbar width", 2, 30, 1, "%d px", function() return db.scrollbarWidth or 10 end,
		function(v) if api.setScrollbarWidth then api.setScrollbarWidth(v) end end, function() return db.scrollbar end, 24)
	check("Usable quest items on the left", function() return db.itemsLeft ~= false end, function(v) api.setItemsLeft(v) end)
	help("the quest's item button goes left of its title; off: on the right")
	heading("Quest count")
	-- the "31/40" quest count on the "Quests" header (Own/Frame.lua)
	local function countChanged() if api.refreshQuests then api.refreshQuests() end end
	local function countOn() return db.questCount ~= false end
	check("Quest count on the header (N/40)", countOn, function(v) db.questCount = v and true or false; countChanged() end)
	slider("Quest count size", 0, 24, 1, function(v) return v == 0 and "Header's" or ("%d px"):format(v) end,
		function() return db.questCountSize or 0 end, function(v) db.questCountSize = v; countChanged() end, countOn, 24)
	check("Custom quest count colour", function() return db.questCountCustom end,
		function(v) db.questCountCustom = v and true or false; countChanged() end, countOn, 24,
		"replaces the green, yellow, orange and red colours that show how full your quest log is")
	-- its opacity always applies; its colour only with the custom colour on
	color("Quest count colour and opacity", function() return db.questCountColor or { 1, 1, 1, 1 } end,
		function(v) db.questCountColor = v; countChanged() end, countOn, 24, 1)
	-- the "Quests" header's own colours (Extras.lua applyQuestsHeaderLook)
	local function headerLook()
		if api.applyQuestsHeaderLook then
			local ok, err = pcall(api.applyQuestsHeaderLook)
			if not ok then geterrorhandler()(err) end
		end
	end
	heading("\"Quests\" header", true)
	-- 3.2 (user): a layer swap button on the header; 3.2.6 (user): for LayerSwap or Layer Anarchy, whichever is
	-- loaded (LayerButton.lua; the settings keep their old names, so your choices stay)
	if api.layerSwapLoaded and api.layerSwapLoaded() then
		local nm = api.layerSwapName and api.layerSwapName() or "LayerSwap"
		local isLS = nm == "LayerSwap"
		check(nm .. " button", function() return db.layerSwapButton ~= false end,
			function(v) db.layerSwapButton = v and true or false; if api.applyLayerSwapButton then api.applyLayerSwapButton() end end)
		help(nm .. "'s icon right of \"Quests\": a click presses its Swap button; a right-click turns its Host on or off")
		check(nm .. " text", function() return db.layerSwapText ~= false end,
			function(v) db.layerSwapText = v and true or false; if api.applyLayerSwapButton then api.applyLayerSwapButton() end end)
		help("its layer and status right of its icon, for example \"Layer B\" over \"Ready to swap\"")
		check(isLS and "Hide LayerSwap's mini bar" or "Hide Layer Anarchy's window", function() return db.layerSwapHideMini ~= false end,
			function(v) db.layerSwapHideMini = v and true or false; if api.applyLayerSwapButton then api.applyLayerSwapButton() end end)
		help(isLS and "LayerSwap fills its mini bar's text only while the bar is on: we turn it on for you, make it invisible and show its text here. Right-click the text to open the LayerSwap window"
			or "Layer Anarchy fills its text only while its window is on: we keep it on, make it invisible and show its text here. Right-click the text to see the window")
	end
	-- 3.2.10 (user): the gold bag (GoldFarm.lua): the Gold per Hour card and the Gold Journal
	check("Gold bag button", function() return db.goldButton ~= false end,
		function(v) db.goldButton = v and true or false; if api.applyLayerSwapButton then api.applyLayerSwapButton() end end)
	help("a loot bag on the header, out in the world: a click shows the Gold per Hour card; a right-click opens the Gold Journal (/ftp gold)")
	color("\"Quests\" header and collapse button", function()
		return type(db.questsHeaderColor) == "table" and db.questsHeaderColor or { 1, 0.82, 0, 1 }
	end, function(v) db.questsHeaderColor = v; headerLook() end, nil, nil, 1)
	color("Line under \"Quests\" header", function()
		return type(db.questsLineColor) == "table" and db.questsLineColor or { 1, 1, 1, 1 }
	end, function(v) db.questsLineColor = v; headerLook() end, nil, nil, 1)
	buttons("Game's header colours", {
		{ "Game's header colours", function() db.questsHeaderColor, db.questsLineColor = false, false; headerLook() end, 170 },
	})
	slider("\"Quests\" header padding", -50, 40, 1, "%+d px", function() return db.questsPadY or 0 end,
		function(v) db.questsPadY = v; if api.applyQuestsPad then api.applyQuestsPad() end end)
	-- 3.2 (user: only our own tracker): the classic tracker's "Keep the Quests header at the top" and Professions box
	-- settings were removed (ours keeps its header at the top and has its own Professions section)
	heading("Position")
	slider("Scroll speed", 10, 200, 1, "%d px", function() return db.step end, function(v) db.step = v end)
	help("how far one turn of the mouse wheel scrolls")
	buttons("Reset position Scroll to top", {
		{ "Reset position", function() api.resetPosition() end, 120 },
		{ "Scroll to top", function() SlashCmdList.ALLTRACKERRXP("reset") end, 120 },
	})
	pageByKey.questlist.reset = resetQuests

	page("zoneheaders", "quests", "Zone headers")
	local sortOn = function() return db.zoneSort end
	note("Zone headers show when Track (Tracking and sorting) is set to a choice with zone headers.")
	check("Outline the zone header text", function() return db.zoneHeaderOutline end,
		function(v) db.zoneHeaderOutline = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	color("Zone header colour", function() return db.zoneHeaderColor or { 0.94, 0.75, 0.38 } end,
		function(v) db.zoneHeaderColor = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	check("Line under each zone header", function() return db.zoneHairline ~= false end,
		function(v) db.zoneHairline = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	slider("Space above zone headers", -30, 40, 1, "%d px", function() return db.zoneHeaderPadY or 6 end,
		function(v) db.zoneHeaderPadY = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	percent("Zone header size", 70, 200, function() return db.zoneHeaderScale end,
		function(v) db.zoneHeaderScale = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	heading("Fine-tune", true)
	slider("Zone header horizontal position", -20, 150, 1, "%+d px", function() return db.zoneHeaderX end,
		function(v) db.zoneHeaderX = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	-- moves the header text only; "Space above zone headers" makes room for it
	slider("Zone header vertical position", -20, 40, 1, "%+d px", function() return db.zoneHeaderY or 0 end,
		function(v) db.zoneHeaderY = v; if api.applyZoneHeaders then api.applyZoneHeaders() end end, sortOn)
	-- 3.2: "Explored 7/12" after your zone's name (Chains.lua; was on the Unexplored areas page, removed: user)
	check("Explored count on the zone's header", function() return db.zoneExplored ~= false end,
		function(v) db.zoneExplored = v and true or false; if api.refreshExploredTag then api.refreshExploredTag() end end)
	help("\"Explored 7/12\" after your zone's name in the tracker")
	-- 3.2 (user idea 34)
	check("Turn-ins on the zone's header", function() return db.turnInBundle ~= false end,
		function(v) db.turnInBundle = v and true or false; if api.applyLayout then api.applyLayout() end end)
	help("\"3 turn-ins\" when two or more of your finished quests are taken in in that zone (needs Questie)")
	pageByKey.zoneheaders.reset = resetQuests

	page("titles", "quests", "Lines")
	heading("Text")
	check("Word wrap titles and objectives", function() return db.wordWrap end,
		function(v) db.wordWrap = v; if api.applyWrap then api.applyWrap() end end)
	-- R106-48: a dark edge around the text (Fonts.lua keeps it like the font)
	check("Outline quest titles", function() return db.titleOutline end,
		function(v) db.titleOutline = v and true or false; if api.applyFont then api.applyFont() end end, nil, nil,
		"a thin dark edge around the quest titles")
	check("Outline quest objectives", function() return db.objectiveOutline end,
		function(v) db.objectiveOutline = v and true or false; if api.applyFont then api.applyFont() end end, nil, nil,
		"a thin dark edge around the objective lines")
	-- (words: how the closed group says it is set)
	heading("Distance", nil, function()
		if db.questDistance == false then return "Off" end
		local list = {}
		if db.distanceText ~= false then list[1] = "yards" end
		if db.distanceArrow ~= false then list[#list + 1] = "arrow" end
		if db.distanceEta == true then list[#list + 1] = "time" end
		local str = table.concat(list, ", ")
		return str == "" and "Off" or str:sub(1, 1):upper() .. str:sub(2)
	end)
	check("Distance and direction after quest titles", function() return db.questDistance ~= false end,
		function(v) db.questDistance = v; if api.applyQuestDistance then api.applyQuestDistance() end
			if api.refreshQuests then api.refreshQuests() end end, nil, nil,
		"how far away the quest is, with an arrow pointing at it (not in instances)")
	local distanceOn = function() return db.questDistance ~= false end
	local function applyDistance()
		if api.applyQuestDistance then api.applyQuestDistance() end
		if api.refreshQuests then api.refreshQuests() end
	end
	-- R106-63: the yards and the arrow each on or off
	check("Show distance", function() return db.distanceText ~= false end,
		function(v) db.distanceText = v and true or false; applyDistance() end, distanceOn, 24, "how far away, like \"120 yds\"")
	declared[#declared].tipOnly = true -- (the preview shows it: the grey line is only in the tooltip)
	check("Show arrow", function() return db.distanceArrow ~= false end,
		function(v) db.distanceArrow = v and true or false; applyDistance() end, distanceOn, 24, "points to the quest")
	declared[#declared].tipOnly = true
	check("Follow the way on foot", function() return db.walkArrows ~= false end,
		function(v) db.walkArrows = v and true or false; applyDistance() end, distanceOn, 24,
		"the yards and the arrow go round mountains and walls, and take short jumps down cliffs (never for a Hardcore character). Off: straight at the quest")
	check("Go round towns of the other faction", function() return db.pathFoes ~= false end,
		function(v) db.pathFoes = v and true or false; applyDistance() end, function() return distanceOn() and db.walkArrows ~= false end, 48,
		"the way on foot keeps out of their towns and camps, unless you go there or the way round is much longer. Also for the farm route")
	percent("Arrow size", 50, 200, function() return db.distArrowScale or 1 end,
		function(v) db.distArrowScale = v; applyDistance() end, distanceOn, 24)
	percent("Arrow opacity", 10, 100, function() return db.distArrowAlpha or 1 end,
		function(v) db.distArrowAlpha = v; applyDistance() end, distanceOn, 24)
	-- 3.2: only the closest quests get the yards and the arrow
	slider("Closest quests with distance", 0, 10, 1, function(v) return v == 0 and "All" or tostring(v) end,
		function() local n = tonumber(db.distanceClosest); if n == nil then return 3 end return n end,
		function(v) db.distanceClosest = v; applyDistance() end, distanceOn, 24)
	help("only this many of the closest quests show yards and an arrow; 0: all")
	check("Time to arrive", function() return db.distanceEta == true end,
		function(v) db.distanceEta = v and true or false; applyDistance() end, distanceOn, 24,
		"after the yards: how long it takes to get there at your speed, like \"1:20\"")
	-- R106-84: the dungeon card at the top (Dungeon.lua), with DungeonJournal's run tracker inside it
	heading("Dungeon and reputation")
	check("Dungeon card at the top", function() return db.dungeonCard ~= false end,
		function(v) if api.setDungeonCard then api.setDungeonCard(v) end end, nil, nil,
		"in a dungeon or raid: its name, group size, deaths and DungeonJournal's tracker")
	-- R106-116: the card's "Dungeon" / "Raid" header and the line under it
	check("Dungeon header and its line", function() return db.dungeonHeader ~= false end,
		function(v) db.dungeonHeader = v and true or false; api.applyLayout() end,
		function() return db.dungeonCard ~= false end, 16,
		"the \"Dungeon\" or \"Raid\" header with its line and collapse button; off: hidden, and the card stays open")
	-- 3.2.10 (user): gold per hour on the dungeon card (GoldFarm.lua)
	check("Ask to track gold per hour", function() return db.dungeonGoldAsk ~= false end,
		function(v) db.dungeonGoldAsk = v and true or false; api.applyLayout() end,
		function() return db.dungeonCard ~= false end, 16,
		"in a dungeon, the dungeon card asks if you want to track gold per hour; yes: it shows on the card")
	-- R106-100: the card's instance line (InstanceCap.lua)
	check("Instances this hour and saved lockout", function() return db.instanceCap ~= false end,
		function(v) db.instanceCap = v and true or false; api.applyLayout() end,
		function() return db.dungeonCard ~= false end, 16,
		"on the dungeon card: instances entered this hour (limit 5) and this dungeon's lockout")
	-- R106-74: the watched reputation at the top of the quest list (Reputation.lua), the game's bar hidden meanwhile
	check("Tracked reputation at the top", function() return db.repTrack ~= false end,
		function(v) if api.setRepTrack then api.setRepTrack(v) end end, nil, nil,
		"the faction you watch, with its bar, above the quests; the game's reputation bar hides while it shows")
	heading("Progress bars", nil, function()
		if db.progressBars == false then return "Off" end
		return (db.progressBarBlue and "Blue" or "Gold") .. ", " .. (db.progressBarUnder and "under the text" or "on the card")
	end)
	-- 3.2
	check("Hide done objectives", function() return db.hideDoneObjectives == true end,
		function(v) db.hideDoneObjectives = v and true or false; if api.applyProgressBars then api.applyProgressBars() end end,
		nil, nil, "a finished objective (\"8/8\") is removed; the quest's other lines stay")
	check("Progress bars on objectives", function() return db.progressBars ~= false end,
		function(v) db.progressBars = v; if api.applyProgressBars then api.applyProgressBars() end
			if api.refreshQuests then api.refreshQuests() end end, nil, nil,
		"a small bar for each objective of the nearest quest, on its card")
	check("Blue bars", function() return db.progressBarBlue end,
		function(v) db.progressBarBlue = v; if api.applyProgressBars then api.applyProgressBars() end
			if api.refreshQuests then api.refreshQuests() end end,
		function() return db.progressBars ~= false end, 24,
		"always blue; off: gold, then green when done")
	check("Card for the nearest quest", function() return db.nearCard ~= false end,
		function(v) db.nearCard = v and true or false; if api.applyExtras then api.applyExtras() end end, nil, nil,
		"the closest quest stands on a card with its bars; off: a plain quest like the others")
	check("Under the objective", function() return db.progressBarUnder end,
		function(v) db.progressBarUnder = v; if api.applyProgressBars then api.applyProgressBars() end
			if api.refreshQuests then api.refreshQuests() end end,
		function() return db.progressBars ~= false end, 24, "the other quests get their bars too, under each objective")
	heading("Rewards", nil, function()
		return db.showXP and db.showGold and "Experience, gold" or db.showXP and "Experience" or db.showGold and "Gold" or "Off"
	end)
	check("Experience reward after titles", function() return db.showXP end, function(v) api.setReward("xp", v) end)
	help("the quest's experience, after its title")
	color("Experience colour", function() return db.xpColor or { 0.69, 0.53, 1 } end,
		function(v) db.xpColor = v; if api.applyExtras then api.applyExtras() end end, function() return db.showXP end, 24)
	check("Show xp orb", function() return db.xpOrb end,
		function(v) db.xpOrb = v; if api.applyExtras then api.applyExtras() end end, function() return db.showXP end, 24)
	check("Gold reward after titles", function() return db.showGold end, function(v) api.setReward("gold", v) end)
	help("the quest's money, after its title")
	check("Show coins instead", function() return db.goldCoins end,
		function(v) db.goldCoins = v; if api.applyExtras then api.applyExtras() end end, function() return db.showGold end, 24)
	-- 3.2 (user): the coins' size on quest titles
	percent("Coin size", 50, 200, function() return db.coinScale or 1 end,
		function(v) db.coinScale = v; if api.applyExtras then api.applyExtras() end
			if api.refreshQuests then api.refreshQuests() end end, function() return db.showGold and db.goldCoins end, 24)
	-- the green check left of a finished quest's title (Extras.lua placeCheck)
	local function checksOn() return db.completeCheck ~= false end
	heading("Finished quests", nil, function()
		if not checksOn() then return "Off" end
		return type(db.completeCheckColor) == "table" and "Check in your colour" or "Orange check"
	end)
	check("Checks on finished quests", checksOn,
		function(v) db.completeCheck = v; if api.applyExtras then api.applyExtras() end
			if api.refreshQuests then api.refreshQuests() end end, nil, nil, "an orange check left of the title; big on the nearest quest's card")
	percent("Check scale", 50, 250, function() return db.completeCheckScale or 1 end,
		function(v) db.completeCheckScale = v; if api.applyExtras then api.applyExtras() end
			if api.refreshQuests then api.refreshQuests() end end, checksOn, 24)
	local function applyChecks()
		if api.applyExtras then api.applyExtras() end
		if api.refreshQuests then api.refreshQuests() end
	end
	color("Check colour and opacity", function()
		if api.checkColor then local r, g, b, a = api.checkColor(); return { r, g, b, a } end
		return { 0.27, 0.87, 0.47, 1 }
	end, function(v) db.completeCheckColor = v; applyChecks() end, checksOn, 24, 1)
	check("Outline the check", function() return db.completeCheckOutline end,
		function(v) db.completeCheckOutline = v; applyChecks() end, checksOn, 24, "a thin dark edge, like the zone header outline")
	heading("Icons", nil, function(rows)
		if not db.condense then return "Off" end
		local all = true
		for _, item in ipairs(rows) do if item.kind == "check" and not item.get() then all = false end end
		return ("%s, %d%%"):format(all and "All on" or "Some on", math.floor((db.iconScale or 1) * 100 + 0.5))
	end)
	check("Icon Classifications", function() return db.condense end,
		function(v) db.condense = v; if api.applyExtras then api.applyExtras() end end, nil, nil,
		"elite, group, dungeon, raid, PvP and new in WoW Forever")
	-- R106-68: the Forever "W" on quests new to WoW Forever, on or off
	check("Icon on quests new to Forever", function() return db.foreverIcon ~= false end,
		function(v) db.foreverIcon = v and true or false; if api.applyExtras then api.applyExtras() end
			if api.refreshQuests then api.refreshQuests() end end,
		function() return db.condense end, 24, "the Forever \"W\"")
	if api.questieLoaded and api.questieLoaded() then -- raid attunement quests, from Questie's quest chains
		check("Star on raid attunement quests", function() return db.attunementStar ~= false end,
			function(v) db.attunementStar = v; if api.applyExtras then api.applyExtras() end
				if api.refreshQuests then api.refreshQuests() end end,
			function() return db.condense and db.questie ~= false end, 24, "from Questie")
		-- 3.2 (user idea 35; DeadEnd.lua)
		check("Dead-end alert", function() return db.deadEnd ~= false end,
			function(v) db.deadEnd = v and true or false; if api.refreshQuests then api.refreshQuests() end end,
			function() return db.condense and db.questie ~= false end, 24,
			"a cross on grey quests that lead nowhere and give no item or reputation; a chat line when you accept one")
	end
	percent("Icon size", 50, 250, function() return db.iconScale or 1 end,
		function(v) db.iconScale = v; if api.applyExtras then api.applyExtras() end end,
		function() return db.condense end, 24)
	percent("Icon opacity", 10, 100, function() return db.iconAlpha or 1 end,
		function(v) db.iconAlpha = v; if api.applyExtras then api.applyExtras() end
			if api.refreshQuests then api.refreshQuests() end end,
		function() return db.condense end, 24)
	heading("Fine-tune", true)
	slider("Spacing between quests", -10, 30, 1, "%+d px", function() return db.spacing end,
		function(v) db.spacing = v; if api.applyExtras then api.applyExtras() end end)
	slider("Quest titles horizontal position", -20, 150, 1, "%+d px", function() return db.questTitleX or 0 end,
		function(v) db.questTitleX = v; if api.applyExtras then api.applyExtras() end
			if api.applyZoneHeaders then api.applyZoneHeaders() end end)
	-- 3.2 (user): the objective lines on their own, from the title's left edge (our own tracker: the classic tracker's
	-- lines are Blizzard's, moving them would taint)
	slider("Objectives horizontal position", -10, 60, 1, "%+d px", function() return db.objectiveX or 0 end,
		function(v) db.objectiveX = v; if api.applyExtras then api.applyExtras() end end)
	pageByKey.titles.reset = resetQuests

	page("tooltips", "quests", "Quests")
	check("Tooltips on quests", function() return db.tooltips end, function(v) db.tooltips = v end, nil, nil,
		"overview, gold and rewards")
	check("Show party progress", function() return db.partyProgress ~= false end, function(v) db.partyProgress = v end,
		function() return db.tooltips end, 24)
	check("Coin icons instead of g, s, c", function() return db.tooltipCoins end, function(v) db.tooltipCoins = v end,
		function() return db.tooltips end, 24)
	check("Experience orb instead of \"experience\"", function() return db.tooltipXpOrb end,
		function(v) db.tooltipXpOrb = v end, function() return db.tooltips end, 24)
	if api.questieLoaded and api.questieLoaded() then -- only with Questie installed and enabled
		heading("Questie")
		check("Use Questie data", function() return db.questie ~= false end,
			function(v) db.questie = v; if api.applyQuestie then api.applyQuestie() end end, nil, nil,
			"quest giver, turn-in, objective locations, chains, closest-quest sorting")
		local questieTips = function() return db.tooltips and db.questie ~= false end
		check("Follow-up quest and chain", function() return db.questieChain ~= false end,
			function(v) db.questieChain = v end, questieTips, 24, "hold Ctrl on the tooltip for the whole chain")
		check("Chain's final reward and totals", function() return db.questieChainReward end,
			function(v) db.questieChainReward = v end,
			function() return questieTips() and db.questieChain ~= false end, 48)
		check("What finishing the quest or its chain unlocks", function() return db.questieUnlocks ~= false end,
			function(v) db.questieUnlocks = v end, questieTips, 24, "hold Ctrl: the quests it opens, and new chains")
	end
	pageByKey.tooltips.reset = resetQuests

	-- 3.2 (user): the Battleground section's own settings (Tracker/Own/Battleground.lua)
	page("battleground", "quests", "Battleground")
	local function bgShown() return db.ownBg ~= false end
	local function bgSet(key) return function(v) db[key] = v and true or false; if api.ownBgChanged then api.ownBgChanged() end end end
	local function bgGet(key) return function() return db[key] ~= false end end
	heading("Section")
	check("Show the Battleground section", bgGet("ownBg"), bgSet("ownBg"), nil, nil,
		"in a battleground and while you are queued")
	heading("Timer bars")
	check("Battle begins", bgGet("bgStart"), bgSet("bgStart"), bgShown, 24, "the countdown before the gates open")
	check("Node captures", bgGet("bgNodes"), bgSet("bgNodes"), bgShown, 24, "a base, graveyard or tower being taken, until it is captured")
	check("Flag respawns", bgGet("bgFlag"), bgSet("bgFlag"), bgShown, 24, "in Warsong Gulch, Eye of the Storm and Darkspear Islands")
	check("Resurrection", bgGet("bgRez"), bgSet("bgRez"), bgShown, 24, "when the spirit healer raises the dead next")
	check("Who wins", bgGet("bgScore"), bgSet("bgScore"), bgShown, 24, "the final score and when it is reached, based on the bases held")
	check("Time left", bgGet("bgTime"), bgSet("bgTime"), bgShown, 24, "when the game shows a match timer")
	check("Queues", bgGet("bgQueues"), bgSet("bgQueues"), bgShown, 24, "time waited, and the time left to enter after an invite")
	check("Icons left of the bars", bgGet("bgIcons"), bgSet("bgIcons"), bgShown, 24, "like the icons left of the quest titles")
	heading("Flags and warnings")
	check("Flag carriers", bgGet("bgCarriers"), bgSet("bgCarriers"), bgShown, 24, "who holds each flag")
	check("Node warnings", bgGet("ownBgWarn"), bgSet("ownBgWarn"), nil, 24,
		"a chat line and a sound when the enemy takes one of your nodes, and again 10 s before you lose it")

	page("tracking", "quests", "Tracking and sorting")
	heading("What shows")
	choice("Track", function() return TRACK_OPTIONS end, function() return trackGet(db) end,
		function(v) trackSet(db, v) end)
	help("which quests the tracker lists")
	choice("Sort zones", function()
		return { { "closest", "Closest quest first" }, { "alpha", "Alphabetical (A to Z)" } }
	end, function() return db.zoneOrder or "closest" end,
		function(v) if api.setZoneOrder then api.setZoneOrder(v) end end, function() return db.zoneSort end)
	-- 3.2
	choice("Sort quests in a zone", function()
		return { { "distance", "Closest first" }, { "level", "Lowest level first" }, { "progress", "Most done first" } }
	end, function() return db.questOrder or "distance" end,
		function(v) db.questOrder = v; if api.sortNow then api.sortNow() end
			if api.refreshQuests then api.refreshQuests() end end, function() return db.zoneSort end)
	slider("Grey quests from", 0, 20, 1, function(v) return v == 0 and "Game's rule" or (v .. " levels below") end,
		function() return tonumber(db.greyLevels) or 0 end,
		function(v) db.greyLevels = v; if api.refreshQuests then api.refreshQuests() end end)
	help("quests this many levels below you show grey in More quests and the journals; 0: the game decides")
	-- R106-86: only the player's zone open; the other zones folded in More quests (click a zone to open it)
	check("Expand current zone only", function() return db.expandCurrentZone end,
		function(v)
			db.expandCurrentZone = v and true or false
			if api.sortNow then api.sortNow() end
			if api.refreshQuests then api.refreshQuests() end
		end,
		function() return db.trackMode == "all" and db.zoneSort and not db.zoneFilter end, nil,
		"other zones fold under their header; click a zone to open it")
	-- R106-95: Ctrl+left-click a quest: General message + Looking For Group listing (GroupFinder.lua)
	heading("Extras")
	check("Ctrl+click a quest: find a group", function() return db.questGroupFinder ~= false end,
		function(v) db.questGroupFinder = v and true or false end, nil, nil,
		"asks where: LFM in General chat, a Looking For Group listing, or both; others whisper 'inv' to join")
	-- R106-99: hover an objective naming an NPC or an object: its 3D model beside the tracker (NpcPanel.lua)
	check("Hover an objective: show its 3D model", function() return db.npcPanelQuests ~= false end,
		function(v) db.npcPanelQuests = v and true or false; if not v and api.hideNpcPanel then api.hideNpcPanel() end end,
		nil, nil, "an NPC or object the objective names, as in the guide steps")
	-- R106-101: a rare spotted in your zone, on its zone header (Rares.lua)
	check("Rares near your quests", function() return db.rareAlert ~= false end,
		function(v) if api.setRareAlert then api.setRareAlert(v) end end, nil, nil,
		"a rare in your zone shows on the zone header with its distance; hover: 3D model; click: waypoint")
	-- 3.2.2 (user: "Add a waypoint on rare mobs"): Rares.lua, the world marker in silver with a star
	check("Waypoint to rares", function() return db.rareWaypoint ~= false end,
		function(v) if api.setRareWaypoint then api.setRareWaypoint(v) else db.rareWaypoint = v and true or false end end,
		function() return db.rareAlert ~= false end, 1,
		"a silver star arrow points to a rare on your map; close up, a silver star marker sits on it. Your own waypoints stay")
	-- 3.2 (user)
	check("Rare message on screen", function() return db.rareMessage ~= false end,
		function(v) db.rareMessage = v and true or false end, function() return db.rareAlert ~= false end, 1,
		"a raid-warning style message in the middle of the screen, with its sound")
	-- Questie's own "hide untracked quest icons", the other way round (Questie.lua): with it on, these quests have no
	-- map markers
	if api.questieLoaded and api.questieLoaded() and api.questieShowsUntracked then
		check("Show them on the map (Questie)", function() return api.questieShowsUntracked() end,
			function(v) api.setQuestieShowsUntracked(v) end,
			function() return db.trackMode == "all" end, nil,
			"world map and minimap markers; the same as Questie's \"Hide untracked quest icons\", turned the other way")
	end
	pageByKey.tracking.reset = resetQuests
	-- Zone headers: greyed while Track has no zone headers (still opens)
	pageByKey.zoneheaders.dimmed = function() return not db.zoneSort end

	-- RXP Tracker: every /rt option and command (Objectives/Settings.lua) ----------------------------------------
	local g = root.objectives.settings
	if not g then
		page("guidetracker", "guide", "Steps")
		note("RestedXP Guides is not available, so the guide settings cannot be shown.")
	else
		local resetGuide = function() g.reset() end
		local function arrowOn() return g.get("arrowButton") end
		page("guidetracker", "guide", "Steps")
		check("Show RestedXP steps in the tracker", function() return g.get("enabled") end,
			function(v) g.setEnabled(v) end, nil, nil, "off: RestedXP's own windows come back")
		check("RestedXP's other NPC automation while it is hidden", function() return g.get("hiddenAutomation") end,
			function(v) g.setFlag("hiddenAutomation", v) end, function() return g.get("enabled") end, 24,
			"chat choices, flights, hearthstone, buying, spirit healer and training (accepting, turning in and chat skipping are in Helpers > NPCs)")
		-- R106-87: the target buttons ping what they target (Objectives/Core.lua ns.pingLine)
		check("Ping what you target", function() return g.get("targetPing") ~= false end,
			function(v) g.setFlag("targetPing", v) end, function() return g.get("enabled") end, 24,
			"the step's target buttons /ping their unit for your group: Attack for enemies, Assist for friends")
		note("Keys for the first four target buttons, top to bottom: Key Bindings > AddOns > RXP Tracker: target unit 1 to 4.")
		note("Keys for the guide: Key Bindings > AddOns > RXP guide: next step, previous step, mark the step done.")
		check("Own window", function() return db.guideDetached end,
			function(v) if api.setGuideDetached then api.setGuideDetached(v) end end,
			function() return g.get("enabled") end, 24, "outside the quest tracker; drag its bar to move it")
		buttons("Window position", {
			{ "Reset window position", function() if api.resetGuideWindow then api.resetGuideWindow() end end, 170 },
		}, function() return db.guideDetached and g.get("enabled") end)
		-- one past the top number is "All"
		local allSteps = g.allSteps or g.maxSteps
		local function stepsFormat(v) return v >= allSteps and "All" or ("%d"):format(v) end
		slider("Steps shown ahead", 0, allSteps, 1, stepsFormat,
			function() return g.get("followingSteps") end, function(v) g.setSteps(v) end)
		help("how many next steps are listed under the current one")
		slider("Steps shown at once", 1, allSteps, 1, stepsFormat, function() return g.get("upcomingShown") or 2 end,
			function(v) g.setUpcoming("upcomingShown", v) end)
		help("the rest scroll with the mouse wheel")
		-- the "N/M" step counter in the header (Header.lua)
		local function countOn() return g.get("stepCountShown") ~= false end
		check("Step counter (N/total)", countOn, function(v) g.setUpcoming("stepCountShown", v and true or false) end,
			nil, nil, "in the RXP Tracker's header")
		slider("Step counter size", 0, 24, 1, function(v) return v == 0 and "Header's" or ("%d px"):format(v) end,
			function() return g.get("stepCountSize") or 0 end, function(v) g.setUpcoming("stepCountSize", v) end, countOn, 24)
		check("Custom step counter colour", function() return type(g.get("stepCountColor")) == "table" end,
			function(v) g.setUpcoming("stepCountColor", v and { 0.85, 0.85, 0.85, 1 } or false) end, countOn, 24)
		color("Step counter colour", function()
			local c = g.get("stepCountColor")
			return type(c) == "table" and c or { 0.85, 0.85, 0.85, 1 }
		end, function(v) g.setUpcoming("stepCountColor", v) end,
			function() return countOn() and type(g.get("stepCountColor")) == "table" end, 48, 1)
		-- size and place of each group of steps (Rows.lua groupLook)
		local R = g.RANGES or {}
		local function lookSliders(prefix, name)
			local scaleR, xR, yR = R[prefix .. "Scale"] or { 0.5, 2 }, R[prefix .. "X"] or { -60, 120 }, R[prefix .. "Y"] or { -40, 60 }
			slider(name .. " scale", scaleR[1] * 100, scaleR[2] * 100, 5, "%d%%",
				function() return math.floor((g.get(prefix .. "Scale") or 1) * 100 + 0.5) end,
				function(v) g.setUpcoming(prefix .. "Scale", v / 100) end)
			slider(name .. " horizontal position", xR[1], xR[2], 1, "%+d px", function() return g.get(prefix .. "X") or 0 end,
				function(v) g.setUpcoming(prefix .. "X", v) end)
			slider(name .. " vertical position", yR[1], yR[2], 1, "%+d px", function() return g.get(prefix .. "Y") or 0 end,
				function(v) g.setUpcoming(prefix .. "Y", v) end)
		end
		heading("Current step(s)", true)
		lookSliders("current", "Current step")
		-- upcoming steps scroll (Rows.lua): this many at once, the mouse wheel over them shows the rest
		heading("Upcoming steps", true)
		lookSliders("upcoming", "Upcoming steps")
		check("Scrollbar", function() return g.get("upcomingScrollbar") ~= false end,
			function(v) g.setUpcoming("upcomingScrollbar", v) end, nil, nil, "beside the upcoming steps when there are more to scroll")
		check("Only on mouseover", function() return g.get("upcomingScrollbarMouseover") end,
			function(v) g.setUpcoming("upcomingScrollbarMouseover", v) end,
			function() return g.get("upcomingScrollbar") ~= false end, 24)
		slider("Scrollbar width", 1, 12, 1, "%d px", function() return g.get("upcomingScrollbarWidth") or 3 end,
			function(v) g.setUpcoming("upcomingScrollbarWidth", v) end,
			function() return g.get("upcomingScrollbar") ~= false end, 24)
		note("Scroll the mouse wheel over the upcoming steps to see the rest.")
		note("Step buttons: Ctrl+drag to move them, Ctrl+right-drag to resize them (out of combat). Prerequisite Journal: the book icon before the guide name, or Ctrl+right-click the RXP Tracker.")
		buttons("Reset step buttons", {
			{ "Reset step buttons", function() g.resetCircles() end, 170 },
		})
		pageByKey.guidetracker.reset = resetGuide

		page("arrow", "guide", "Waypoint arrow")
		check("Use RestedXP's arrow as the objective button", arrowOn, function(v) g.setFlag("arrowButton", v) end)
		help("click it to use the step's item or target")
		check("Small objective buttons around the arrow", function() return g.get("arrowSatellites") end,
			function(v) g.setFlag("arrowSatellites", v) end, arrowOn, 24)
		check("Collapse two or more into one +N badge", function() return g.get("arrowCollapse") end,
			function(v) g.setFlag("arrowCollapse", v) end, function() return arrowOn() and g.get("arrowSatellites") end, 48,
			"the badge opens when you hover it")
		if g.setArrowScale then
			slider("Arrow scale", 20, 200, 5, "%d%%", function() return math.floor(g.getArrowScale() * 100 + 0.5) end,
				function(v) g.setArrowScale(v / 100) end)
		end
		-- colour of the arrow's body (the theme's when not chosen) and its opacity
		heading("Colour and lock")
		check("Custom arrow colour", function() return type(g.get("arrowColor")) == "table" end,
			function(v) g.setUpcoming("arrowColor", v and { 0.45, 0.55, 0.62, 1 } or false) end)
		color("Arrow colour", function()
			local c = g.get("arrowColor")
			return type(c) == "table" and c or { 0.45, 0.55, 0.62, 1 }
		end, function(v) g.setUpcoming("arrowColor", v) end, function() return type(g.get("arrowColor")) == "table" end, 24)
		slider("Arrow opacity", 10, 100, 5, "%d%%", function() return math.floor((g.get("arrowAlpha") or 1) * 100 + 0.5) end,
			function(v) g.setUpcoming("arrowAlpha", v / 100) end)
		check("Lock the arrow in place", function() return g.get("arrowLocked") or g.lockedByRestedXP() end,
			function(v) g.setFlag("arrowLocked", v) end, function() return arrowOn() and not g.lockedByRestedXP() end)
		pageByKey.arrow.reset = resetGuide

		-- 3.1.2: Forever Style is the only look of the RXP Tracker, so the page has no theme choice any more
		page("guide", "guide", "Tracker")
		statusBox("Guide status", function()
			local s = g.status()
			local progress
			if s.counter then
				progress = s.counter .. ", " .. s.active .. " active, " .. s.ahead .. " ahead"
			elseif not s.enabled then
				progress = "Turn on \"Show RestedXP steps\" to show them."
			elseif not s.guide then
				progress = "No RestedXP guide loaded."
			else
				progress = "No steps left to show."
			end
			return {
				{ "Status", s.enabled and "on, steps shown in the tracker" or "off, RestedXP's own windows shown",
					s.enabled and { 0.2, 1, 0.6 } or { 1, 0.5, 0.25 } },
				{ "Guide", s.guide or "none" },
				{ "Progress", progress },
				{ "Arrow", s.arrow },
			}
		end)
		if StaticPopupDialogs and not StaticPopupDialogs.FOREVERTRACKERPLUS_RESET_PROGRESS then
			StaticPopupDialogs.FOREVERTRACKERPLUS_RESET_PROGRESS = {
				text = "Clear your place in every RestedXP guide for this character? Each guide will start from its first step.",
				button1 = YES, button2 = NO, timeout = 0, whileDead = true, hideOnEscape = true,
				OnAccept = function() g.resetAllProgress() end,
			}
		end
		local row = {
			{ "Choose a guide...", function() g.showWelcome() end, 150 },
			{ "Print status to chat", function() g.printStatus() end, 160 },
		}
		if g.restartGuide then
			row[#row + 1] = { "Restart this guide", function() g.restartGuide() end, 150 }
			row[#row + 1] = { "Reset all guides", function() if StaticPopup_Show then StaticPopup_Show("FOREVERTRACKERPLUS_RESET_PROGRESS") end end, 140 }
		end
		buttons("Choose a guide Print status to chat Restart this guide Reset all guides", row)
		if g.restartGuide then
			note("RestedXP returns to your saved place whenever a guide loads, so a guide that once ran to its end opens at its end again. Restart it here, or reset every guide.")
		end
		pageByKey.guide.reset = resetGuide
		-- its own page under Guide: how the list is sorted, then the list
		if g.orphansAvailable and g.orphansAvailable() then
			page("orphans", "guide", "Orphaned quests")
			note("The same list as RestedXP's \"Cleanup Orphaned Quests\": quests in your log that the current guide does not use and no later guide turns in. Finished quests are never listed. Abandoning cannot be undone.")
			choice("Sort by", function()
				return { { "level", "Difficulty (level)" }, { "name", "Name (A-Z)" }, { "zone", "Zone (A-Z)" } }
			end, function() return db.orphanSort or "level" end, function(v) db.orphanSort = v; api.refreshConfig() end)
			check("Reverse the order", function() return db.orphanReverse and true or false end,
				function(v) db.orphanReverse = v and true or false; api.refreshConfig() end)
			declare({ kind = "orphans", label = "Orphaned quests abandon cleanup", full = true })
			pageByKey.orphans.reset = resetQuests
		end
	end

	-- Settings window ------------------------------------------------------------------------------------------------
	-- RXP Tracker pages: greyed when RestedXP Guides is not installed and loaded (they still open)
	local function noRestedXP()
		return not (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("RXPGuides"))
	end
	for _, p in ipairs(pages) do
		if p.group == "guide" then p.dimmed = noRestedXP end
	end

	page("text", "window", "Text and font")
	-- applied when the thumb is released (it resizes this very slider: live it jumped under the cursor)
	percent("Text size", TEXT_MIN * 100, TEXT_MAX * 100, function() return ts() end,
		function(v)
			if db.configTextSize == v then return end
			db.configTextSize = v; applyFonts()
			if frame and frame.qtsFitText then frame.qtsFitText() end
			if sidebarFrame then sidebarFrame.arrange() end
			if frame and frame.qtsArrangeOpacity then frame.qtsArrangeOpacity() end
			scheduleLayout()
		end, nil, nil, true)
	-- one font for the quest tracker, the RXP Tracker and this window (Fonts.lua)
	choice("Font", function() return api.fontOptions() end,
		function() return db.font or "default" end, function(v) api.setFont(v); scheduleLayout() end, nil, nil, true)
	note("The font is used by the quest tracker, the RXP Tracker and this window.")
	pageByKey.text.reset = resetQuests

	page("sizing", "window", "Size and layer")
	percent("General scale", 50, 150, function() return db.scale end, function(v) db.scale = v; api.applyScale() end)
	-- both multiply the general scale (100% = same size as the general scale)
	percent("RXP Tracker scale", 50, 150, function() return db.guideScale or 1 end,
		function(v) db.guideScale = v; api.applyGuideScale() end, nil, 24)
	percent("Quest Tracker scale", 50, 150, function() return db.questScale or 1 end,
		function(v) db.questScale = v; api.applyQuestScale() end, nil, 24)
	slider("General opacity", 10, 100, 5, "%d%%", function() return math.floor((db.trackerAlpha or 1) * 100 + 0.5) end,
		function(v) if api.setTrackerAlpha then api.setTrackerAlpha(v / 100, "trackerAlpha") end end)
	-- both multiply the general opacity (100% = the general opacity), as the two scales do
	slider("RXP Tracker opacity", 10, 100, 5, "%d%%", function() return math.floor((db.guideAlpha or 1) * 100 + 0.5) end,
		function(v) if api.setTrackerAlpha then api.setTrackerAlpha(v / 100, "guideAlpha") end end, nil, 24)
	slider("Quest Tracker opacity", 10, 100, 5, "%d%%", function() return math.floor((db.questAlpha or 1) * 100 + 0.5) end,
		function(v) if api.setTrackerAlpha then api.setTrackerAlpha(v / 100, "questAlpha") end end, nil, 24)
	slider("Extra width", 0, 300, 1, "+%d px", function() return db.widthExtra end,
		function(v) db.widthExtra = v; api.applyWidth() end)
	note("Extra width widens the tracker's frame. |cffff5a3cTo make text bigger or smaller use the scale sliders above (and the RXP Tracker's step scales in Tracker settings) instead, and turn on \"Word wrap titles and objectives\" (Quest titles) so long quest text wraps instead of being cut off.|r")
	-- 3.2: fade or hide the tracker in combat or in a raid group
	heading("Combat and raids")
	local fadeModes = function() return { { "off", "Normal" }, { "fade", "Fade" }, { "hide", "Hide" } } end
	choice("In combat", fadeModes, function() return db.combatFade or "off" end,
		function(v) db.combatFade = v; if api.applySituationAlpha then api.applySituationAlpha() end end)
	help("Fade: see-through while you fight. Hide: gone until the fight ends.")
	choice("In a raid group", fadeModes, function() return db.raidFade or "off" end,
		function(v) db.raidFade = v; if api.applySituationAlpha then api.applySituationAlpha() end end)
	slider("Faded opacity", 5, 100, 5, "%d%%", function() return math.floor((db.combatFadeAlpha or 0.3) * 100 + 0.5) end,
		function(v) db.combatFadeAlpha = v / 100; if api.applySituationAlpha then api.applySituationAlpha() end end,
		function() return (db.combatFade or "off") == "fade" or (db.raidFade or "off") == "fade" end, 24)
	-- last on the page: it changes how the tracker stacks with every other window
	heading("Layer", true)
	note("|cffff5a3cWarning: only change this if you know what you're doing.|r It sets which windows the tracker draws above or below; a wrong value can hide the tracker behind other frames or put it over windows you need. 1-25 behind the minimap, 51-75 normal, 76 and up on top. The Defaults button on this page puts it back.")
	slider("Layer", 1, 100, 1, "%d", function() return db.layer or api.currentLayerValue() end,
		function(v) db.layer = v; api.applyLevel() end)
	pageByKey.sizing.reset = resetQuests

	page("background", "window", "Background")
	check("Show a background behind the trackers", function() return db.background end,
		function(v) db.background = v and true or false; if api.applyBackground then api.applyBackground() end end, nil, nil,
		"behind the RXP Tracker and the quest list, down to the last quest")
	color("Background colour", function() return db.backgroundColor or { 0, 0, 0, 0.4 } end,
		function(v) db.backgroundColor = v; if api.applyBackground then api.applyBackground() end end,
		function() return db.background end, nil, 0.4)
	slider("Space around the trackers", 0, 30, 1, "%d px", function() return db.backgroundPad or 6 end,
		function(v) db.backgroundPad = v; if api.applyBackground then api.applyBackground() end end,
		function() return db.background end)
	pageByKey.background.reset = resetQuests

	-- Settings Window > Profiles (Profiles.lua) ---------------------------------------------------------------------
	page("profiles", "window", "Profiles")
	do
		local selected, newName, exportText, importText, importName, lastMessage = nil, "", "", "", "", nil
		local function names() return api.profileNames and api.profileNames() or {} end
		local function pick()
			local list = names()
			for _, n in ipairs(list) do if n == selected then return selected end end
			selected = api.activeProfile and api.activeProfile() or list[1]
			return selected
		end
		local function tell(ok, message)
			lastMessage = message and { message, ok and { 0.6, 0.9, 0.6 } or { 1, 0.45, 0.35 } } or nil
			if message then print("|cff33ff99ForeverTrackerPlus|r " .. message) end
		end
		-- loading or deleting asks first: loading reloads the interface to apply every setting
		StaticPopupDialogs["RXPFT_LOAD_PROFILE"] = {
			text = "Load the profile \"%s\"?\n\nYour current settings stay saved in \"%s\". The interface reloads to apply the profile.",
			button1 = YES or "Yes", button2 = NO or "No", timeout = 0, whileDead = 1, hideOnEscape = 1,
			OnAccept = function(_, name)
				local ok, err = api.loadProfile(name)
				if ok then ReloadUI() else tell(false, err) end
			end,
		}
		StaticPopupDialogs["RXPFT_DELETE_PROFILE"] = {
			text = "Delete the profile \"%s\"? This cannot be undone.",
			button1 = YES or "Yes", button2 = NO or "No", timeout = 0, whileDead = 1, hideOnEscape = 1,
			OnAccept = function(_, name)
				tell(api.deleteProfile(name))
				selected = nil
				api.refreshConfig()
			end,
		}
		statusBox("Profiles", function()
			local rows = {
				{ "Active", api.activeProfile and api.activeProfile() or "Default", { 1, 0.82, 0 } },
				{ "Saved", tostring(#names()) },
			}
			if lastMessage then rows[#rows + 1] = { "Last", lastMessage[1], lastMessage[2] } end
			return rows
		end)
		note("Settings are kept in the active profile as you change them. Loading another profile reloads the interface. Profiles are shared by all your characters.")
		choice("Profile", function()
			local out = {}
			for _, n in ipairs(names()) do
				out[#out + 1] = { n, n .. (n == (api.activeProfile and api.activeProfile()) and "  (active)" or "") }
			end
			return out
		end, pick, function(v) selected = v end)
		buttons("Profile actions", {
			{ "Load", function()
				local name = pick()
				if name == api.activeProfile() then tell(true, "\"" .. name .. "\" is already the active profile.") return end
				local dialog = StaticPopup_Show("RXPFT_LOAD_PROFILE", name, api.activeProfile())
				if dialog then dialog.data = name end
			end, 110 },
			{ "Save over", function() tell(api.saveProfile(pick())) end, 120 },
			{ "Delete", function()
				local name = pick()
				if name == api.activeProfile() then tell(false, "The active profile cannot be deleted: load another one first.") return end
				local dialog = StaticPopup_Show("RXPFT_DELETE_PROFILE", name)
				if dialog then dialog.data = name end
			end, 110 },
			{ "Export", function()
				local text, err = api.exportProfile(pick())
				exportText = text or ""
				tell(text ~= nil, text and ("Exported \"" .. pick() .. "\": copy the string below with Ctrl+C.") or err)
			end, 110 },
		})
		heading("New profile")
		input("Name", function() return newName end, function(v) newName = v end, 1, "e.g. Raid, Questing, Alt")
		buttons("Save as new", {
			{ "Save current settings as new profile", function()
				local ok, message = api.saveProfile(newName)
				tell(ok, message)
				if ok then selected = newName:gsub("^%s+", ""):gsub("%s+$", ""); newName = "" end
			end, 290 },
		})
		heading("Export")
		input("Profile string (choose a profile above and press Export, then Ctrl+C)", function() return exportText end,
			function() end, 4)
		declared[#declared].selectAll = true
		heading("Import")
		input("Paste a profile string (Ctrl+V)", function() return importText end, function(v) importText = v end, 4)
		input("Save it as (empty: its own name)", function() return importName end, function(v) importName = v end, 1)
		buttons("Import", {
			{ "Import", function()
				local ok, message, name = api.importProfile(importText, importName)
				tell(ok, message)
				if ok then selected, importText, importName = name, "", "" end
			end, 120 },
		})
	end

	-- Helpers and statistics (Helpers.lua, Stats.lua) -------------------------------------------------------------
	local declareKit = { page = page, heading = heading, check = check, help = help, note = note, buttons = buttons,
		choice = choice, slider = slider, custom = custom, input = input, statusBox = statusBox, pageByKey = pageByKey,
		declared = declared, reset = resetQuests, refresh = function() api.refreshConfig(); scheduleLayout() end }
	if api.declareHelperPages then api.declareHelperPages(declareKit) end
	if api.declareScreenPage then api.declareScreenPage(declareKit) end
	if api.declareAutoQuestPage then api.declareAutoQuestPage(declareKit) end
	if api.declareGuidePages then api.declareGuidePages(declareKit) end
	if api.declareStatsPages then api.declareStatsPages(declareKit) end
	-- 3.2.8 (user): Tooltips > General and Items: every file's tooltip rows (api.tooltipRows)
	page("tooltipgeneral", "window", "General")
	for _, r in ipairs(api.tooltipRows or {}) do if r.tab == "general" then r.declare(declareKit) end end
	pageByKey.tooltipgeneral.reset = resetQuests
	page("tooltipitems", "window", "Items")
	for _, r in ipairs(api.tooltipRows or {}) do if r.tab == "items" then r.declare(declareKit) end end
	pageByKey.tooltipitems.reset = resetQuests
	-- 3.2: pages of the newer files (Journal, Reminders, Rewards, DungeonPlus, Chains), in load order
	for _, declarePages in ipairs(api.pageDeclarers or {}) do declarePages(declareKit) end

	-- page names, shown above each page's settings while searching
	for _, p in ipairs(pages) do
		declaringPage = p.key
		local head = { kind = "heading", label = p.title, pageHead = true, full = true }
		declare(head)
		p.headItem = head
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------------------------------------------------
local function groupOf(key) local p = pageByKey[key]; return p and p.group end

-- the category list grows with the text size (above 100 %), so its names don't crowd into extra lines
local function sidebarWidth() return math.floor(SIDEBAR_W * math.max(ts(), 1) + 0.5) end

local function buildSidebar(f, top)
	local sidebar = CreateFrame("Frame", nil, f)
	sidebar:SetPoint("TOPLEFT", f, "TOPLEFT", 2, top)
	sidebar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2, 2)
	sidebar:SetWidth(sidebarWidth())
	solid(sidebar, "BACKGROUND", { 0.071, 0.055, 0.043 }):SetAllPoints()
	local side = solid(sidebar, "BORDER", C.panelEdge)
	side:SetPoint("TOPRIGHT"); side:SetPoint("BOTTOMRIGHT"); side:SetWidth(1)
	-- When the window is too short for the whole list it scrolls with the mouse wheel or its thin scrollbar (in the
	-- gap right of the list, shown only while the list does not fit), and a row that does not fit in full is hidden
	-- until it does. That is checked when the window is resized (and when the
	-- list scrolls or is laid out again), never every frame.
	local scroller = CreateFrame("ScrollFrame", nil, sidebar)
	scroller:SetPoint("TOPLEFT", 0, -6)
	scroller:SetPoint("BOTTOMRIGHT", 0, 6) -- (arrange: above the profile)
	local content = CreateFrame("Frame", nil, scroller)
	content:SetSize(sidebarWidth(), 1)
	scroller:SetScrollChild(content)
	sidebar.scroller, sidebar.content = scroller, content
	-- 3.3.4 (the concept art): the groups are lines with a picture; the open page's group shows its sections under it,
	-- the others the number of theirs. The profile (group "addon") has its own place at the bottom.
	local headers, entries = {}, {}
	local rows = {} -- every line that shows, with its place in the list: { frame, top, bottom }
	local openGroup
	local footer
	local FILES = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
	local function click()
		if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then (root.playSound or pcall)(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
	end
	-- a line of the list: the light of the open one, its gold bar, the light under the mouse
	local function lineButton(parent)
		local b = CreateFrame("Button", nil, parent)
		b.sel = b:CreateTexture(nil, "BACKGROUND")
		b.sel:SetAllPoints()
		hGradient(b.sel, { 1, 0.78, 0.3 }, 0.26, 0)
		b.bar = b:CreateTexture(nil, "ARTWORK")
		b.bar:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
		b.bar:SetPoint("TOPLEFT")
		b.bar:SetPoint("BOTTOMLEFT")
		b.bar:SetWidth(3)
		b.sel:Hide(); b.bar:Hide()
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hGradient(hl, { 1, 0.9, 0.6 }, 0.1, 0.0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		-- 3.2 (user): the icon tilts a little under the mouse (Animations.lua animTilt)
		b:HookScript("OnEnter", function(self) if api.animTilt then api.animTilt(self.icon) end end)
		return b
	end
	-- a section's picture: a picture of our own, an atlas when the game has it, or RestedXP's own logo when it is loaded
	local function sectionIcon(icon, s)
		icon:SetTexture(s.icon)
		icon:SetTexCoord(0, 1, 0, 1)
		if s.atlas and icon.SetAtlas and C_Texture and C_Texture.GetAtlasInfo then
			local okA, info = pcall(C_Texture.GetAtlasInfo, s.atlas)
			if okA and info then pcall(icon.SetAtlas, icon, s.atlas) end
		end
		if s.rxpIcon and C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("RXPGuides") then
			icon:SetTexture(s.rxpIcon)
			icon:SetTexCoord(0, 1, 0, 1)
		end
	end
	for _, group in ipairs(groupOrder()) do
		local list = {}
		for _, s in ipairs(SECTIONS) do
			if s.group == group.key then
				for _, p in ipairs(pages) do
					if p.section == s.key then list[#list + 1] = s break end
				end
			end
		end
		if #list > 0 then
			local look = GROUP_LOOK[group.key]
			local atBottom = group.key == "addon"
			local head = lineButton(atBottom and sidebar or content)
			head.group = group.key
			if look then head.icon:SetTexture(FILES .. look[2]) end
			head.text = text(head, "GameFontNormal", atBottom and 1.1 or 1.3, C.label)
			head.text:SetJustifyH("LEFT")
			head.text:SetWordWrap(false)
			head.text:SetText(look and look[1] or group.title)
			head.chevron = arrowTexture(head, false, 14)
			if atBottom then
				-- the profile in use; a click opens the Profiles page
				footer = head
				local s = list[1]
				head.section = s
				head.sub = text(head, "GameFontDisableSmall", 1.0, C.subLabel)
				head.sub:SetText(look[1])
				local line = solid(head, "BORDER", C.panelEdge)
				line:SetPoint("TOPLEFT"); line:SetPoint("TOPRIGHT"); line:SetHeight(1)
				head:SetScript("OnClick", function() click(); selectPage(s.key) end)
				head.isDim = function() return false end
				head.setSelected = function(on)
					head.selected = on
					head.sel:SetShown(on)
					head.bar:SetShown(on)
					head.text:SetText(tostring(api.activeProfile and api.activeProfile() or "Default"))
				end
				nav[s.key] = head
			else
				head.count = text(head, "GameFontHighlightSmall", 1.1, C.subLabel)
				head.count:SetText(tostring(#list))
				-- a click opens the group on the page you saw last there; on the open group it folds or unfolds it
				head:SetScript("OnClick", function()
					click()
					if openGroup == group.key then
						head.shut = not head.shut
						sidebar.arrange()
					else selectPage(sidebar.lastIn[group.key] or list[1].key) end
				end)
				headers[#headers + 1] = head
				for _, s in ipairs(list) do
					local b = lineButton(content)
					sectionIcon(b.icon, s)
					b.text = text(b, "GameFontNormal", 1.15)
					b.text:SetJustifyH("LEFT")
					b.text:SetWordWrap(false)
					b.text:SetText(s.title)
					b.sub = text(b, "GameFontDisableSmall", 1.0)
					b.sub:SetJustifyH("LEFT")
					b.sub:SetWordWrap(false)
					b.sub:SetText(s.sub or "")
					b:SetScript("OnClick", function() click(); selectPage(s.key) end)
					-- greyed (still clickable) when none of its pages applies now (p.dimmed())
					b.isDim = function()
						local any, all = false, true
						for _, p in ipairs(pages) do
							if p.section == s.key then
								any = true
								if not (p.dimmed and p.dimmed()) then all = false end
							end
						end
						return any and all
					end
					b.setSelected = function(on)
						b.selected = on
						b.sel:SetShown(on)
						b.bar:SetShown(on)
						local dim = b.isDim()
						if dim then b.text:SetTextColor(0.5, 0.5, 0.5)
						elseif on then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(C.label[1], C.label[2], C.label[3]) end
						if b.icon.SetDesaturated then b.icon:SetDesaturated(dim and true or false) end
						b.icon:SetAlpha(dim and 0.5 or 1)
					end
					b.section = s
					nav[s.key] = b
					entries[#entries + 1] = { frame = b, head = head }
				end
			end
		end
	end
	sidebar.lastIn = {} -- group -> the section you saw last there
	-- the open page's group unfolds (selectPage)
	sidebar.show = function(sectionKey)
		local s = sectionByKey[sectionKey]
		if not s then return end
		if s.group ~= "addon" then sidebar.lastIn[s.group] = sectionKey end
		if openGroup ~= s.group then
			openGroup = s.group
			for _, h in ipairs(headers) do h.shut = nil end
		end
		sidebar.arrange()
	end
	sidebar.arrange = function()
		wipe(rows)
		local k = ts()
		local sw = sidebarWidth()
		sidebar:SetWidth(sw)
		local y = 0
		local iconSize = math.floor(20 * k + 0.5)
		local function line(b, x, size, h)
			b:SetSize(sw, h)
			b.icon:SetSize(size, size)
			b.icon:ClearAllPoints()
			b.icon:SetPoint("LEFT", x, 0)
		end
		for _, head in ipairs(headers) do
			local open = head.group == openGroup and not head.shut
			local hh = math.floor(36 * k + 0.5)
			line(head, 12, iconSize, hh)
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
			head.text:ClearAllPoints()
			head.text:SetPoint("LEFT", 12 + iconSize + 9, 0)
			head.text:SetPoint("RIGHT", -28 * k, 0)
			local c = head.group == openGroup and C.gold or C.label
			head.text:SetTextColor(c[1], c[2], c[3])
			head.count:ClearAllPoints()
			head.count:SetPoint("RIGHT", -14, 0)
			head.count:SetShown(not open)
			head.chevron:SetSize(14 * k, 14 * k)
			head.chevron:ClearAllPoints()
			head.chevron:SetPoint("RIGHT", -11, 0)
			if head.chevron.SetRotation then pcall(head.chevron.SetRotation, head.chevron, -math.pi / 2) end
			head.chevron:SetShown(open)
			rows[#rows + 1] = { head, y, y + hh }
			y = y + hh
			for _, e in ipairs(entries) do
				if e.head == head then
					local b = e.frame
					if open then
						local small = math.floor(15 * k + 0.5)
						local textH = (b.text:GetStringHeight() or 14) + 1 + (b.sub:GetStringHeight() or 10)
						local bh = math.ceil(textH + 9 * k)
						line(b, 15, small, bh)
						local x = 12 + iconSize + 9
						b.text:ClearAllPoints()
						b.text:SetPoint("TOPLEFT", b, "TOPLEFT", x, -math.floor((bh - textH) / 2))
						b.text:SetPoint("RIGHT", -6, 0)
						b.sub:ClearAllPoints()
						b.sub:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -1)
						b.sub:SetPoint("RIGHT", -6, 0)
						b:ClearAllPoints()
						b:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
						rows[#rows + 1] = { b, y, y + bh }
						y = y + bh
					else b:Hide() end
				end
			end
			if open then y = y + 6 end
		end
		local bottom = 6
		if footer then
			local fh = math.floor(42 * k + 0.5)
			line(footer, 12, iconSize, fh)
			footer:ClearAllPoints()
			footer:SetPoint("BOTTOMLEFT", 0, 0)
			footer:SetWidth(sw - 1)
			local x = 12 + iconSize + 9
			footer.sub:ClearAllPoints()
			footer.sub:SetPoint("BOTTOMLEFT", footer, "LEFT", x, 1)
			footer.text:ClearAllPoints()
			footer.text:SetPoint("TOPLEFT", footer, "LEFT", x, -1)
			footer.text:SetPoint("RIGHT", -26 * k, 0)
			footer.chevron:SetSize(14 * k, 14 * k)
			footer.chevron:ClearAllPoints()
			footer.chevron:SetPoint("RIGHT", -11, 0)
			bottom = fh + 4
		end
		scroller:ClearAllPoints()
		scroller:SetPoint("TOPLEFT", 0, -6)
		scroller:SetPoint("BOTTOMRIGHT", 0, bottom)
		content:SetSize(sw, math.max(y, 1))
		sidebar.fit()
	end
	-- grey the sections that do not apply now
	sidebar.refreshDim = function()
		for _, e in ipairs(entries) do
			local b = e.frame
			if b.setSelected then b.setSelected(b.selected and true or false) end
		end
		if footer then footer.setSelected(footer.selected and true or false) end
	end
	-- keep the scroll within the list, and show only the rows that fit in full
	sidebar.fit = function()
		local viewH = scroller:GetHeight() or 0
		if viewH <= 1 then -- not laid out yet (first build): everything shows, the window's first size runs this again
			for _, row in ipairs(rows) do row[1]:Show() end
			return
		end
		local listH = content:GetHeight() or 0
		local maxScroll = math.max(listH - viewH, 0)
		local offset = math.min(math.max(scroller:GetVerticalScroll() or 0, 0), maxScroll)
		if math.abs((scroller:GetVerticalScroll() or 0) - offset) > 0.5 then scroller:SetVerticalScroll(offset) end
		for _, row in ipairs(rows) do
			row[1]:SetShown(row[2] >= offset - 0.5 and row[3] <= offset + viewH + 0.5)
		end
	end
	-- the list's own height changing is the moment to check (the window's OnSizeChanged runs before its children's
	-- sizes are updated, so a check there used the old height: rows hidden in a short window stayed hidden after
	-- making it taller)
	scroller:SetScript("OnSizeChanged", function() sidebar.fit() end)
	-- the scrollbar: a 6 px track with a draggable thumb, as the Prerequisite Journal's guide list has
	local BAR_W = 6
	local bar = CreateFrame("Frame", nil, sidebar)
	-- (Forever look, ScrollSkin.lua; inset so its arrows fit above and below)
	bar:SetPoint("TOPRIGHT", scroller, "TOPRIGHT", -3, -8)
	bar:SetPoint("BOTTOMRIGHT", scroller, "BOTTOMRIGHT", -3, 8)
	bar:SetFrameLevel((content:GetFrameLevel() or 1) + 5)
	bar:SetWidth(BAR_W)
	bar:Hide()
	local thumb = CreateFrame("Frame", nil, bar)
	thumb:SetWidth(BAR_W)
	thumb:EnableMouse(true)
	sidebar.bar = bar
	local function range() return math.max((content:GetHeight() or 0) - (scroller:GetHeight() or 0), 0) end
	root.scrollSkin.bar(bar, thumb, function(dir)
		scroller:SetVerticalScroll(math.min(math.max((scroller:GetVerticalScroll() or 0) + dir * 30, 0), range()))
		if sidebar.fit then sidebar.fit() end
	end)
	local function placeThumb()
		local viewH, listH, max = scroller:GetHeight() or 0, content:GetHeight() or 0, range()
		if max <= 0.5 or viewH <= 1 then bar:Hide() return end
		bar:Show()
		local trackH = bar:GetHeight() or viewH
		local thumbH = math.max(16, trackH * viewH / listH)
		thumb:SetHeight(thumbH)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOP", bar, "TOP", 0, -((scroller:GetVerticalScroll() or 0) / max) * (trackH - thumbH))
	end
	local function scrollTo(value)
		scroller:SetVerticalScroll(math.min(math.max(value, 0), range()))
		sidebar.fit()
	end
	local fitRows = sidebar.fit
	sidebar.fit = function()
		fitRows()
		placeThumb()
	end
	thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local scale = self:GetEffectiveScale()
		local startY, startScroll = select(2, GetCursorPosition()) / scale, scroller:GetVerticalScroll() or 0
		self:SetScript("OnUpdate", function()
			if not IsMouseButtonDown("LeftButton") then self:SetScript("OnUpdate", nil) return end
			local trackH, thumbH = bar:GetHeight() or 1, self:GetHeight() or 1
			local moved = startY - select(2, GetCursorPosition()) / scale
			scrollTo(startScroll + moved * range() / math.max(trackH - thumbH, 1))
		end)
	end)
	thumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	thumb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
	scroller:EnableMouseWheel(true)
	scroller:SetScript("OnMouseWheel", function(self, delta)
		if range() <= 0 then return end
		local step = math.floor(26 * ts() + 0.5)
		scrollTo((self:GetVerticalScroll() or 0) - delta * step)
	end)
	return sidebar
end

local function build()
	local db = ns.db
	local f = create("Frame", "ForeverTrackerPlusConfig", UIParent)
	frame = f
	local size = db.configSize
	-- sizes saved by the older, narrower window are too small for the category list: start at the new size then
	if not (size and size[1] and size[1] >= MIN_W and size[2] and size[2] >= MIN_H) then size = nil end
	f:SetSize(size and size[1] or DEFAULT_W, size and size[2] or DEFAULT_H)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:SetResizable(true)
	-- the smallest window grows with the text size, so larger text gets more room instead of running out of it; a
	-- window smaller than that is enlarged (within the screen)
	local function fitText()
		local k = math.max(ts(), 1)
		local screenW, screenH = tonumber(UIParent:GetWidth()) or 0, tonumber(UIParent:GetHeight()) or 0
		if screenW < 200 then screenW = MAX_W + 20 end -- not known yet
		if screenH < 200 then screenH = MAX_H + 20 end
		local minW = math.min(math.ceil(MIN_W * k), MAX_W, math.floor(screenW - 20))
		local minH = math.min(math.ceil(MIN_H * k), MAX_H, math.floor(screenH - 20))
		f.qtsMinW, f.qtsMinH = minW, minH
		if f.SetResizeBounds then
			f:SetResizeBounds(minW, minH, MAX_W, MAX_H)
		else
			if f.SetMinResize then f:SetMinResize(minW, minH) end
			if f.SetMaxResize then f:SetMaxResize(MAX_W, MAX_H) end
		end
		local w, h = f:GetWidth() or minW, f:GetHeight() or minH
		if w < minW or h < minH then f:SetSize(math.max(w, minW), math.max(h, minH)) end
	end
	f.qtsFitText = fitText
	fitText()
	f:EnableMouse(true)
	f:SetClampedToScreen(false) -- may be dragged partly off screen
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	tinsert(UISpecialFrames, "ForeverTrackerPlusConfig") -- Esc closes it

	-- window: dark body, bronze edge with a black inner line (no shadow outside the edge)
	local body = solid(f, "BACKGROUND", C.window, 0.98, -7)
	body:SetAllPoints()
	border(f, C.edge, 2, "BORDER")
	local inner = CreateFrame("Frame", nil, f)
	inner:SetPoint("TOPLEFT", 2, -2)
	inner:SetPoint("BOTTOMRIGHT", -2, 2)
	border(inner, { 0, 0, 0 }, 1, "BORDER")

	-- title bar
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(32)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	gradient(barBg, C.titleTop, C.titleBottom)
	local barLine = solid(bar, "BORDER", C.titleLine)
	barLine:SetPoint("BOTTOMLEFT")
	barLine:SetPoint("BOTTOMRIGHT")
	barLine:SetHeight(1)
	-- the title: the wordmark in the game font at a fixed size with a shadow, the addon's logo before it
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local titleFont = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	if titleFont then title:SetFont(titleFont, 17, "") end
	title:SetShadowColor(0, 0, 0, 1)
	title:SetShadowOffset(1, -1)
	-- 3.1.2: "ForeverTrackerPlus", with the addon's logo (Textures/MapPin.tga, also the toc and minimap icon)
	title:SetText("|cffffd100Forever|r|cfff0cf86Tracker|r|cfff2e6c8Plus|r")
	local logo = bar:CreateTexture(nil, "OVERLAY")
	logo:SetSize(22, 22)
	logo:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\MapPin")
	local hasLogo = true
	-- logo + gap + text, centred together
	local logoW = hasLogo and (22 + 6) or 0
	title:SetPoint("CENTER", bar, "CENTER", logoW / 2, 0)
	logo:SetPoint("RIGHT", title, "LEFT", -6, 0)
	local close = create("Button", nil, f, "UIPanelCloseButton")
	close:SetSize(28, 28)
	close:SetPoint("TOPRIGHT", -3, -4)
	close:SetFrameLevel(bar:GetFrameLevel() + 5)
	-- 3.2 (user): the window fades out when closed (Animations.lua animWindowClose; Esc still closes it at once)
	close:SetScript("OnClick", function()
		if api.animWindowClose then api.animWindowClose(f, function() f:Hide() end) else f:Hide() end
	end)

	-- items (declared first: the category list is built from the pages)
	wipe(declared)
	wipe(nav)
	declareItems(db)

	-- 3.1.2: the version, the window's opacity and the search box are in the title bar, so the list and the page start
	-- right under it
	local top = -(32 + 2)
	sidebarFrame = buildSidebar(f, top)
	sidebarFrame.arrange()
	f.qtsArrangeSidebar = function() sidebarFrame.arrange(); scheduleLayout() end

	-- search box (Forever's SearchBoxTemplate) in the title bar, left of the close button
	local SEARCH_W = 180
	local nativeSearch
	searchBox, nativeSearch = create("EditBox", "ForeverTrackerPlusConfigSearch", f, "SearchBoxTemplate")
	searchBox:SetSize(SEARCH_W, 22)
	searchBox:SetPoint("RIGHT", close, "LEFT", -6, 0)
	searchBox:SetFrameLevel(bar:GetFrameLevel() + 5)
	searchBox:SetAutoFocus(false)
	if nativeSearch then
		if searchBox.Instructions then searchBox.Instructions:SetText("Search") end
	else
		searchBox:SetFontObject("ChatFontNormal")
		searchBox:SetTextInsets(10, 8, 0, 0)
		local sbg = searchBox:CreateTexture(nil, "BACKGROUND")
		sbg:SetAllPoints()
		paint(sbg, { 0.047, 0.039, 0.031 })
		border(searchBox, C.trackEdge)
		local hint = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisable")
		hint:SetPoint("LEFT", 10, 0)
		hint:SetText("Search")
		searchBox:HookScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == "") end)
		searchBox:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
		searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	end
	searchBox:HookScript("OnTextChanged", function()
		if scroll then scroll:SetVerticalScroll(0) end
		scheduleLayout()
	end)

	-- the addon's version, top left in the title bar
	local versionText = text(bar, "GameFontHighlightSmall", 1.1, C.subLabel)
	do
		local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
		versionText:SetText(version and ("v" .. version) or "")
		versionText:SetPoint("LEFT", bar, "LEFT", 12, 0)
	end

	-- the window's own opacity (10-100 %), in the title bar right of the version; only this window
	do
		local MIN_ALPHA = 0.1
		local function windowAlpha()
			local v = tonumber(db.configAlpha) or 1
			return math.min(math.max(v, MIN_ALPHA), 1)
		end
		local holder = CreateFrame("Frame", nil, bar)
		holder:SetPoint("LEFT", versionText, "RIGHT", 14, 0)
		holder:SetHeight(20)
		local label = text(holder, "GameFontHighlightSmall", 1.1, C.label)
		label:SetText("Opacity")
		label:SetPoint("LEFT", holder, "LEFT", 0, 0)
		local slider = CreateFrame("Slider", nil, holder)
		slider:SetOrientation("HORIZONTAL")
		slider:SetMinMaxValues(MIN_ALPHA * 100, 100)
		slider:SetValueStep(5)
		if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
		slider:SetSize(80, 18)
		local trackBg = slider:CreateTexture(nil, "BACKGROUND")
		trackBg:SetPoint("LEFT"); trackBg:SetPoint("RIGHT"); trackBg:SetHeight(6)
		paint(trackBg, C.trackEdge)
		local track = slider:CreateTexture(nil, "BORDER")
		track:SetPoint("LEFT", 1, 0); track:SetPoint("RIGHT", -1, 0); track:SetHeight(4)
		paint(track, C.track)
		local thumb = slider:CreateTexture(nil, "OVERLAY")
		thumb:SetSize(11, 11)
		paint(thumb, C.thumb)
		if thumb.SetRotation then pcall(thumb.SetRotation, thumb, math.rad(45)) end
		slider:SetThumbTexture(thumb)
		local value = text(holder, "GameFontHighlightSmall", 1.1, C.value)
		value:SetJustifyH("LEFT")
		local function arrange()
			local labelW = math.ceil(label:GetStringWidth() or 40)
			slider:ClearAllPoints()
			slider:SetPoint("LEFT", holder, "LEFT", labelW + 8, 0)
			value:ClearAllPoints()
			value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
			value:SetWidth(math.ceil(40 * ts()))
			holder:SetWidth(labelW + 8 + slider:GetWidth() + 8 + value:GetWidth())
		end
		local setting = false
		slider:SetScript("OnValueChanged", function(_, v)
			v = math.floor(v / 5 + 0.5) * 5
			value:SetText(v .. "%")
			f:SetAlpha(v / 100)
			if not setting then db.configAlpha = v / 100 end
		end)
		slider:EnableMouseWheel(true)
		slider:SetScript("OnMouseWheel", function(self, delta) self:SetValue(self:GetValue() + delta * 5) end)
		setting = true
		slider:SetValue(math.floor(windowAlpha() * 100 / 5 + 0.5) * 5)
		setting = false
		f:SetAlpha(windowAlpha())
		arrange()
		f.qtsArrangeOpacity = arrange -- the text size changes the label's width
		f:HookScript("OnSizeChanged", function()
			-- once more on the next frame, when every size inside the window has followed
			C_Timer.After(0, function() if sidebarFrame and sidebarFrame.fit then sidebarFrame.fit() end end)
		end)
		-- the first time it opens its size is known only once it shows
		f:HookScript("OnShow", function()
			C_Timer.After(0, function() if sidebarFrame and sidebarFrame.fit then sidebarFrame.fit() end end)
		end)
	end

	-- page panel
	panel = CreateFrame("Frame", nil, f)
	-- beside the category list, whatever its width
	panel:SetPoint("TOPLEFT", sidebarFrame, "TOPRIGHT", 0, 0)
	panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
	-- 3.3.4: the live preview, right of the quest pages (ConfigPreview.lua; without that file: no preview)
	local side
	if api.configPreview then
		side = CreateFrame("Frame", nil, panel)
		side:SetPoint("TOPRIGHT")
		side:SetPoint("BOTTOMRIGHT")
		side:Hide()
		solid(side, "BACKGROUND", { 0.043, 0.035, 0.027 }, 1, -8):SetAllPoints()
		if api.trail then
			-- a dungeon's picture stands in for the world behind the list
			side.art = api.trail.picture(side)
			side.art:SetAllPoints()
			side.art:SetAlpha(0.5)
		end
		local edge = solid(side, "ARTWORK", C.edge)
		edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT"); edge:SetWidth(1)
		-- the words stand above the picture's own frame
		local over = CreateFrame("Frame", nil, side)
		over:SetAllPoints()
		over:SetFrameLevel((side:GetFrameLevel() or 1) + 5)
		local dot = circle(over, "ARTWORK")
		dot:SetSize(8, 8)
		dot:SetPoint("LEFT", side, "TOPLEFT", 16, -26)
		paint(dot, { 0.45, 0.95, 0.45 })
		local name = text(over, "GameFontNormalLarge", 1, C.headText)
		name:SetPoint("LEFT", dot, "RIGHT", 8, 0)
		name:SetText("Live preview")
		side.hint = text(over, "GameFontHighlightSmall", 1.1, C.label)
		side.hint:SetPoint("BOTTOMLEFT", 16, 14)
		side.hint:SetPoint("BOTTOMRIGHT", -18, 14)
		side.hint:SetJustifyH("LEFT")
		side.hint:SetWordWrap(true)
		side.hint:SetText("Sample quests. Point at a setting and its part lights up. Click a part to open its settings.")
		previewFrame = api.configPreview(side, { click = function(part)
			local at = api.PREVIEW_PARTS[part]
			if at then api.openSettingGroup(at[1], at[2]) end
		end })
		previewFrame:SetPoint("TOPLEFT", 8, -44)
		previewFrame:SetFrameLevel((side:GetFrameLevel() or 1) + 5)
	end
	pageTitle = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	do
		local font, sz, flags = pageTitle:GetFont()
		if font and sz then pageTitle:SetFont(font, math.max(sz, 23), flags) end
	end
	reg(pageTitle)
	pageTitle:SetTextColor(C.pageTitle[1], C.pageTitle[2], C.pageTitle[3])
	pageTitle:SetPoint("TOPLEFT", PAD, -13)
	pageTitle:SetJustifyH("LEFT")
	pageTitle:SetWordWrap(false)
	-- a grey line under the title, while searching
	local pageSub = text(panel, "GameFontHighlightSmall", 1.1, C.subLabel)
	pageSub:SetPoint("TOPLEFT", pageTitle, "BOTTOMLEFT", 0, -4)
	pageSub:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	pageSub:SetJustifyH("LEFT")
	pageSub:SetWordWrap(false)
	f.qtsPageSub = pageSub
	-- the section's pages as tabs: their names, the open one gold with a gold line under it.
	-- 3.3.4 (user picked the concept art): this replaces the gold pills of 3.2
	local tabs = {}
	local tabRow = CreateFrame("Frame", nil, panel)
	tabRow:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -48)
	tabRow:SetWidth(100)
	tabRow:SetHeight(24)
	-- 3.2: a gold line under the open tab; it glides to a newly picked tab (Animations.lua)
	local tabMark = tabRow:CreateTexture(nil, "ARTWORK")
	tabMark:SetHeight(3)
	tabMark:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
	tabMark:Hide()
	local tabMarkSection
	local function tabButton(i)
		if tabs[i] then return tabs[i] end
		local b = CreateFrame("Button", nil, tabRow)
		b.label = text(b, "GameFontNormal", 1.12)
		b.label:SetPoint("CENTER", 0, 0)
		b.paint = function()
			local c = b.active and C.gold or (b.hover and C.headText or C.subLabel)
			b.label:SetTextColor(c[1], c[2], c[3])
		end
		b:SetScript("OnEnter", function(self) self.hover = true; self.paint() end)
		b:SetScript("OnLeave", function(self) self.hover = false; self.paint() end)
		b:SetScript("OnClick", function(self)
			if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then (root.playSound or pcall)(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_TAB) end
			if self.pageKey then selectPage(self.pageKey) end
		end)
		tabs[i] = b
		return b
	end
	-- 3.2.6 (user: "header pills go out of window"): tabs that do not fit wrap to a new row; the page moves down.
	-- 3.3.4: this also gives the page, the preview and the Animations page's stage their places
	local lastPlace
	f.qtsArrangeTabs = function(show)
		local p = pageByKey[activePage]
		local k = ts()
		local panelW, panelH = panel:GetWidth() or 0, panel:GetHeight() or 0
		-- the preview: beside the quest pages, when there is room for both
		local sideW = 0
		if side and show and p and PREVIEW_PAGES[p.key] and panelW >= 610 * math.max(k, 0.95) then
			sideW = math.floor(math.min(math.max(panelW * 0.43, 280), 340 * k) + 0.5)
		end
		local pageW = panelW - sideW
		pageTitle:SetWidth(math.max(pageW - 2 * PAD - (defaultsButton and defaultsButton:GetWidth() or 110) - 10, 60))
		if defaultsButton then
			defaultsButton:ClearAllPoints()
			defaultsButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -sideW - PAD, -14)
		end
		local list = {}
		if show and p then
			for _, other in ipairs(pages) do if other.section == p.section then list[#list + 1] = other end end
		end
		local shown = #list > 1
		local rowW = pageW - 2 * PAD
		tabRow:SetWidth(math.max(rowW, 1))
		if rowW < 50 then rowW = math.huge end
		local titleH = math.ceil(tonumber(pageTitle:GetStringHeight()) or 23)
		tabRow:ClearAllPoints()
		tabRow:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -(13 + titleH + 6))
		local h = math.floor(20 * k + 0.5)
		local gap, between = math.floor(4 * k + 0.5), math.floor(20 * k + 0.5)
		local x, y, rowsN = 0, 0, 1
		for i, other in ipairs(list) do
			local b = tabButton(i)
			b.pageKey = other.key
			b.label:SetText(other.title)
			local w = math.ceil(b.label:GetStringWidth() or 60)
			if x > 0 and x + w > rowW then x, y, rowsN = 0, y - h - gap, rowsN + 1 end
			b:SetSize(w, h)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", tabRow, "TOPLEFT", x, y)
			b.x = x
			b.active = other.key == activePage
			b.paint()
			b:SetShown(shown)
			x = x + w + between
		end
		local rowH = rowsN * h + (rowsN - 1) * gap
		tabRow:SetHeight(rowH)
		for i = #list + 1, #tabs do tabs[i]:Hide() end
		tabMark:SetShown(shown and rowsN == 1) -- (wrapped: the gold name alone shows the open tab)
		if shown and rowsN == 1 then
			if tabMarkSection ~= p.section then tabMarkSection, tabMark.qtsAt = p.section, nil end
			for i in ipairs(list) do
				local b = tabs[i]
				if b.active then
					if api.animTabMark then api.animTabMark(tabMark, b.x, math.max(b:GetWidth(), 4))
					else tabMark:SetPoint("BOTTOMLEFT", tabRow, "BOTTOMLEFT", b.x, -6); tabMark:SetWidth(math.max(b:GetWidth(), 4)) end
				end
			end
		end
		-- the page starts under the tabs, or right under the title without them
		local top = 13 + titleH + (shown and 6 + rowH + 12 or 12)
		if not show then top = 13 + titleH + 4 + math.ceil(12 * k) + 10 end -- (the search's grey line)
		-- the Animations page: its stage stays at the top while the list scrolls
		local staged = show and p and p.key == "animations" and api.configStage
		if staged and not stage then
			local ok, made = pcall(api.configStage, panel)
			if not ok then geterrorhandler()(made) end
			stage = ok and made or nil
		end
		if stage then
			stage:SetShown(staged and true or false)
			if staged then
				stage:ClearAllPoints()
				stage:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -top)
				stage:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -top)
				top = top + stage:GetHeight()
			end
		end
		if side then
			side:SetShown(sideW > 0)
			if sideW > 0 then
				side:SetWidth(sideW)
				local hintH = math.ceil(tonumber(side.hint:GetStringHeight()) or 24) + 24
				local size = sideW .. "x" .. math.floor(panelH)
				if side.size ~= size then
					side.size = size
					if side.art then side.art:SetPlace("TheBlackmawHold") end
				end
				previewFrame:Refresh(sideW - 18, math.max(panelH - 44 - hintH, 60))
			end
		end
		local place = top .. ":" .. sideW
		if lastPlace ~= place then
			lastPlace = place
			scroll:ClearAllPoints()
			scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -top)
			scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -sideW - 18, 6)
			scheduleLayout()
		end
	end
	defaultsButton = makeButton(panel, "Defaults", 110, function()
		-- only the settings this page shows
		local p = pageByKey[activePage]
		if p and p.reset then
			api.resetPage(activePage, p.title)
		end
		sweepReset = true
		api.refreshConfig()
		sweepReset = false
		scheduleLayout()
	end)
	defaultsButton:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -14)
	-- what it does, naming the open section (HookScript: the button's own hover look stays)
	defaultsButton:HookScript("OnEnter", function(self)
		local p = pageByKey[activePage]
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
		GameTooltip:SetText("Defaults", 1, 1, 1)
		GameTooltip:AddLine(("Puts every setting in this section (%s) back to its default."):format(
			tostring(p and p.title or "this section")), 1, 0.82, 0, true)
		GameTooltip:AddLine("Other sections, the tracker's position and your guide progress are not changed.", 0.75, 0.75, 0.75, true)
		GameTooltip:Show()
	end)
	defaultsButton:HookScript("OnLeave", function(self)
		if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
	end)

	-- scroll area: Forever's UIPanelScrollFrameTemplate (its scroll bar sits just right of the frame)
	local nativeScroll
	scroll, nativeScroll = create("ScrollFrame", "ForeverTrackerPlusConfigScroll", panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -60)
	scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -18, 6)
	content = CreateFrame("Frame", nil, scroll)
	content:SetSize(10, 10)
	scroll:SetScrollChild(content)
	if nativeScroll then
		scrollbar = scroll.ScrollBar or _G.ForeverTrackerPlusConfigScrollScrollBar
		scroll.scrollBarHideable = true -- the template then hides its bar itself when the range is zero
		-- and whenever the template shows it again, the bar goes if there is still nothing to scroll
		if scrollbar and scrollbar.HookScript then
			scrollbar:HookScript("OnShow", function(self)
				if (scroll:GetVerticalScrollRange() or 0) <= 0.5 then self:Hide() end
			end)
		end
		root.scrollSkin.native(scrollbar) -- Forever look (ScrollSkin.lua)
	end
	if not scrollbar then
		scrollbar = CreateFrame("Slider", nil, panel)
		scrollbar.qtsOwn = true
		scrollbar:SetOrientation("VERTICAL")
		scrollbar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8, -8) -- room for the arrows
		scrollbar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 8, 8)
		scrollbar:SetWidth(8)
		local sthumb = scrollbar:CreateTexture(nil, "OVERLAY")
		sthumb:SetSize(8, 40)
		scrollbar:SetThumbTexture(sthumb)
		-- Forever look (ScrollSkin.lua); the arrows move one wheel notch
		root.scrollSkin.bar(scrollbar, sthumb, function(dir)
			local low, high = scrollbar:GetMinMaxValues()
			scrollbar:SetValue(math.min(math.max(scrollbar:GetValue() + dir * 60, low), high))
		end)
		scrollbar:SetMinMaxValues(0, 0)
		scrollbar:SetValueStep(1)
		scrollbar:SetValue(0)
		scrollbar:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v) end)
	end

	-- Smooth wheel scrolling: each notch moves a target and the view eases towards it over a few frames. Notches in
	-- quick succession add up; dragging the scrollbar or switching pages cancels the glide.
	local WHEEL_STEP, EASE = 60, 14
	local glide = CreateFrame("Frame", nil, f)
	glide:Hide()
	local function setScroll(v)
		if scrollbar and scrollbar.qtsOwn then scrollbar:SetValue(v) else scroll:SetVerticalScroll(v) end
	end
	glide:SetScript("OnUpdate", function(self, elapsed)
		local target = self.target
		local current = scroll:GetVerticalScroll() or 0
		if not target then self:Hide() return end
		local diff = target - current
		if math.abs(diff) < 0.5 then
			setScroll(target)
			self.target = nil
			self:Hide()
			return
		end
		setScroll(current + diff * math.min(1, elapsed * EASE))
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(_, delta)
		local max = scroll:GetVerticalScrollRange() or 0
		local from = glide.target or scroll:GetVerticalScroll() or 0
		glide.target = math.min(math.max(from - delta * WHEEL_STEP * math.max(1, ts()), 0), max)
		glide:Show()
	end)
	if scrollbar and scrollbar.HookScript then
		scrollbar:HookScript("OnMouseDown", function() glide.target = nil; glide:Hide() end)
	end
	f.qtsStopGlide = function() glide.target = nil; glide:Hide() end

	-- 3.1.2: no bottom bar (no hint line, no Close button: the title bar's X closes); the version is in the title bar
	-- resize grip
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -4, 4)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	-- The window is resized by following the cursor while the button is held (as the tracker's drag bar moves it):
	-- the game's StartSizing made it snap and jump about in Forever (the window is anchored at its centre, and its
	-- re-layout and minimum size fought the built-in sizing). Its top-left corner stays put; it ends on button up.
	local sizing
	local function cursor()
		local scale = f:GetEffectiveScale()
		local x, y = GetCursorPosition()
		return x / scale, y / scale
	end
	local function stopSizing()
		if not sizing then return end
		sizing = nil
		grip:SetScript("OnUpdate", nil)
		grip:SetButtonState("NORMAL")
		db.configSize = { math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
	end
	grip:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		local left, top = f:GetLeft(), f:GetTop()
		if not (left and top) then return end
		-- pin the top-left corner (in the window's own units) so only the right and bottom edges move
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * f:GetEffectiveScale() / UIParent:GetEffectiveScale(),
			top * f:GetEffectiveScale() / UIParent:GetEffectiveScale())
		local cx, cy = cursor()
		sizing = { x = cx, y = cy, w = f:GetWidth(), h = f:GetHeight() }
		self:SetButtonState("PUSHED", true)
		self:SetScript("OnUpdate", function()
			if not IsMouseButtonDown("LeftButton") then stopSizing() return end
			local x, y = cursor()
			local w = math.min(math.max(sizing.w + (x - sizing.x), f.qtsMinW or MIN_W), MAX_W)
			local h = math.min(math.max(sizing.h - (y - sizing.y), f.qtsMinH or MIN_H), MAX_H)
			if math.abs(w - f:GetWidth()) >= 1 or math.abs(h - f:GetHeight()) >= 1 then
				f:SetSize(math.floor(w + 0.5), math.floor(h + 0.5))
			end
		end)
	end)
	grip:SetScript("OnMouseUp", stopSizing)
	grip:SetScript("OnHide", stopSizing)
	-- HookScript, not SetScript: SetScript would drop the title and category list size hooks set up above
	f:HookScript("OnSizeChanged", scheduleLayout)

	wipe(items)
	for _, item in ipairs(declared) do
		if item.kind == "heading" then buildHeading(item, content)
		elseif item.kind == "check" then buildCheck(item, content)
		elseif item.kind == "color" then buildColor(item, content)
		elseif item.kind == "note" then buildNote(item, content)
		elseif item.kind == "custom" then buildCustom(item, content)
		elseif item.kind == "status" then buildStatus(item, content)
		elseif item.kind == "orphans" then buildOrphans(item, content)
		elseif item.kind == "buttons" then buildButtons(item, content)
		elseif item.kind == "input" then buildInput(item, content)
		elseif item.kind == "choice" then buildChoice(item, content)
		else buildSlider(item, content) end
		items[#items + 1] = item
	end
	applyFonts()
	-- the guide status box follows the guide while its page is open (a drawn page is asked again by the layout)
	local sinceStatus = 0
	f:HookScript("OnUpdate", function(_, elapsed)
		sinceStatus = sinceStatus + elapsed
		if sinceStatus < 1 then return end
		sinceStatus = 0
		if pageDrawn[activePage] and query() == "" then scheduleLayout() return end
		for _, item in ipairs(items) do
			if (item.kind == "status" or item.kind == "orphans" or (item.kind == "custom" and item.live)) and item.page == activePage then
				item.refresh(); scheduleLayout()
			end
		end
	end)
	f:Hide() -- new frames start shown; toggleConfig decides when to show
end


-- the last page opened in each section (a section opens on it again)
local lastInSection = {}
-- a page key, a section key ("helpers"), or an older group key ("quests", "guide", "window", "minimap")
local OLD_KEYS = { quests = "questlist", guide = "guidetracker", window = "text", minimap = "main" }
local function resolvePage(key)
	if pageByKey[key] then return key end
	if sectionByKey[key] then
		if lastInSection[key] and pageByKey[lastInSection[key]] then return lastInSection[key] end
		for _, p in ipairs(pages) do if p.section == key then return p.key end end
	end
	if OLD_KEYS[key] and pageByKey[OLD_KEYS[key]] then return OLD_KEYS[key] end
	for _, p in ipairs(pages) do if p.group == key then return p.key end end
	return pages[1] and pages[1].key or "questlist"
end

-- 3.2.6 (user: "Move the gear finder into /qt"): a page that needs more room (p.grows: the Gear Finder) makes the
-- window bigger while it shows (within the screen); the size from before comes back when another page opens
local grownFrom
function api.configGrow(dw, dh)
	if not frame then return end
	dw, dh = math.max(math.ceil(tonumber(dw) or 0), 0), math.max(math.ceil(tonumber(dh) or 0), 0)
	if dw == 0 and dh == 0 then return end
	local sw, sh = tonumber(UIParent:GetWidth()) or 0, tonumber(UIParent:GetHeight()) or 0
	if sw < 200 then sw = 1920 end
	if sh < 200 then sh = 1080 end
	local w, h = frame:GetWidth() or DEFAULT_W, frame:GetHeight() or DEFAULT_H
	local nw, nh = math.floor(math.min(w + dw, math.max(w, sw - 20))), math.floor(math.min(h + dh, math.max(h, sh - 20)))
	if nw <= w + 0.5 and nh <= h + 0.5 then return end
	grownFrom = grownFrom or { w, h }
	frame:SetSize(nw, nh)
end
-- the page the open window shows, or nil when it is closed
function api.configShownPage()
	if frame and frame:IsShown() and not frame.qtsClosing then return activePage end
	return nil
end

selectPage = function(key)
	key = resolvePage(key)
	if grownFrom and not (pageByKey[key] and pageByKey[key].grows) then
		if frame then frame:SetSize(grownFrom[1], grownFrom[2]) end
		grownFrom = nil
	end
	activePage = key
	if ns.db then
		ns.db.configPage = key
		ns.db.configTab = groupOf(key) -- "quests", "guide" or "window" (Shift-right-click on the tracker reads it)
	end
	local section = pageByKey[key] and pageByKey[key].section
	if section then lastInSection[section] = key end
	for sectionKey, b in pairs(nav) do b.setSelected(sectionKey == section) end
	if section and sidebarFrame and sidebarFrame.show then sidebarFrame.show(section) end
	if searchBox and searchBox:GetText() ~= "" then searchBox:SetText("") end
	if frame and frame.qtsStopGlide then frame.qtsStopGlide() end
	if scroll then scroll:SetVerticalScroll(0) end
	if openPopup then openPopup:Hide(); openPopup = nil end
	if frame and frame:IsShown() then
		api.refreshConfig()
		layout()
		scheduleLayout()
	end
end

function api.refreshConfig()
	if not frame then return end
	loading = true
	for _, item in ipairs(items) do
		item.refresh()
		if item.kind ~= "heading" then
			local on = true
			if item.enabled then on = item.enabled() and true or false end
			item.setEnabled(on)
		end
	end
	loading = false
	if frame:IsShown() then
		if pageDrawn[activePage] then scheduleLayout() end
		if settingChanged then settingChanged() end -- (the groups' words and the preview)
	end
	if sidebarFrame and sidebarFrame.refreshDim then sidebarFrame.refreshDim() end
end

function api.toggleConfig()
	if not frame then build(); selectPage(ns.db.configPage or ns.db.configTab or "main") end
	if frame:IsShown() and not frame.qtsClosing then
		if api.animWindowClose then api.animWindowClose(frame, function() frame:Hide() end) else frame:Hide() end
	else
		frame:Show()
		if api.animWindowOpen then api.animWindowOpen(frame) end
		api.refreshConfig()
		layout()
		scheduleLayout() -- the scroll area has its real size one frame after showing
	end
end

-- opens a page with one group of it open, and brings that group into view (a click on a part of the preview, or on the
-- page's name in the search)
function api.openSettingGroup(pageKey, label)
	if not pageByKey[pageKey] then return end
	if label then
		setOpenGroup(pageKey, label)
		setFolded(pageKey, label, false)
	end
	selectPage(pageKey)
	local at = label and groupTops[label]
	if at and scroll then
		local most = math.max((content:GetHeight() or 0) - (scroll:GetHeight() or 0), 0)
		if at + 60 > (scroll:GetHeight() or 0) then scroll:SetVerticalScroll(math.min(at, most)) end
	end
end
function api.openSetting(item)
	local group
	for _, other in ipairs(items) do
		if other == item then break end
		if other.page == item.page and other.kind == "heading" and not other.pageHead then group = other.label end
	end
	local p = pageByKey[item.page]
	api.openSettingGroup(item.page, group or (p and (p.cardTitle or p.title)))
end

-- /qt guide: open the window on a group ("quests", "guide", "window") or a page
function api.openConfigTab(key)
	if not frame then build() end
	selectPage(key)
	if not frame:IsShown() then api.toggleConfig() end
end


-- 3.1.2: a page in Esc > Options > AddOns (Forever's Settings, Blizzard_Settings_Shared), as other addons have: the
-- logo, the name, the version, how to open the window and an "Open Options" button that opens /qt. Registered once.
local function registerOptionsPanel()
	if not (type(Settings) == "table" and type(Settings.RegisterCanvasLayoutCategory) == "function"
		and type(Settings.RegisterAddOnCategory) == "function") then return end
	local p = CreateFrame("Frame")
	p:Hide()
	local center = CreateFrame("Frame", nil, p)
	center:SetSize(10, 1)
	center:SetPoint("CENTER", p, "CENTER", 0, 60)
	local name = p:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	local font = GameFontNormalHuge and GameFontNormalHuge:GetFont() or STANDARD_TEXT_FONT
	if font then name:SetFont(font, 44, "") end
	name:SetTextColor(1, 0.82, 0)
	name:SetShadowColor(0, 0, 0, 1)
	name:SetShadowOffset(2, -2)
	name:SetText("ForeverTrackerPlus")
	local icon = p:CreateTexture(nil, "ARTWORK")
	icon:SetSize(60, 60)
	icon:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\MapPin")
	-- the logo and the name side by side, centred together
	local function place()
		local w = (name:GetStringWidth() or 360) + 16 + 60
		icon:ClearAllPoints()
		icon:SetPoint("LEFT", center, "CENTER", -w / 2, 0)
		name:ClearAllPoints()
		name:SetPoint("LEFT", icon, "RIGHT", 16, 0)
	end
	place()
	p:SetScript("OnShow", place)
	local version = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	local v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
	version:SetText("Version: " .. tostring(v or "?"))
	version:SetPoint("TOP", center, "CENTER", 0, -50)
	local how = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	local hf, hs, hfl = how:GetFont()
	if hf and hs then how:SetFont(hf, hs * 1.3, hfl) end
	how:SetText("Access options with /ftp")
	how:SetPoint("TOP", version, "BOTTOM", 0, -14)
	local open = makeButton(p, "Open Options", 300, function()
		if SettingsPanel and SettingsPanel:IsShown() then
			if HideUIPanel then HideUIPanel(SettingsPanel) else SettingsPanel:Hide() end
		end
		if not (frame and frame:IsShown()) then api.toggleConfig() end
	end)
	open:SetHeight(36)
	open:SetPoint("TOP", how, "BOTTOM", 0, -28)
	local fs = open.GetFontString and open:GetFontString()
	if fs then
		local bf, bs, bfl = fs:GetFont()
		if bf and bs then fs:SetFont(bf, bs * 1.4, bfl) end
	end
	local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, p, "ForeverTrackerPlus")
	if ok and category then
		pcall(Settings.RegisterAddOnCategory, category)
		api.optionsCategory = category
	end
end
ns.onLogin[#ns.onLogin + 1] = function()
	local ok, err = pcall(registerOptionsPanel)
	if not ok then geterrorhandler()(err) end
end
