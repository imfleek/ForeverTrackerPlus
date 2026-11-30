-- ForeverTrackerPlus: a "Database" tab on the right of the world map's quest log (3.2.2, user: the map search bar was
-- hidden again on a dungeon map; "1, add that animation too").
-- The tab sits in the quest log's side tab column, so no map art can cover it. A click shows our panel in the quest
-- log's place: a search box and the matches of every kind (api.dbSearch, the /ftp db search). 3.2.3: it replaces the
-- search bar on the map (MapSearch.lua, removed: user "Get rid of the database searchbar now that we have tab").
-- Click a match: it goes on the map (api.dbShowOnMap). The last row: the database window with the text.
-- With ForeverCore loaded, the tab joins its shared column (ForeverCore.QuestLogTabs.Register), so it stacks with the
-- other Forever addons' tabs. Without it, our own tab does the same, the way of ForeverCore's UI/QuestLogTabs.lua
-- (GPL-3.0-or-later, cjber; adapted): a LargeSideTabButtonTemplate Button under the stock tabs; selecting it hides the
-- quest log's content frames, and going back shows them again as displayMode says. No OnShow or OnHide script under
-- the world map (it taints the gamepad's bindings): the panel manager's callbacks tell us when the map closes.
-- Switch: db.mapTab (Basics > Main), on by default. Animation: api.animMapTab (GENERAL > Animations > "maptab").
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local db

local KEY = "ForeverTrackerPlusDatabase"
local ROW_H, MAX_ROWS = 22, 18
local FALLBACK = { on = { 0.788, 0.635, 0.29 }, subLabel = { 0.6, 0.573, 0.522 }, rowLabel = { 0.95, 0.92, 0.85 },
	edge = { 0.29, 0.243, 0.184 } }
local function colours() return api.themeKit and api.themeKit.C or FALLBACK end

local tab, panel, box, note
local rows = {}
local viaCore = false -- the tab is ForeverCore's (its column), else ours
local selected = false -- (our own tab only)
local made = false

local function on() return db and db.mapTab ~= false end
local function trim(t) return type(t) == "string" and t:match("^%s*(.-)%s*$") or "" end

-- ForeverCore's shared quest log tabs, when it is loaded
local function coreTabs()
	local fc = rawget(_G, "ForeverCore")
	local t = type(fc) == "table" and fc.QuestLogTabs
	return type(t) == "table" and type(t.Register) == "function" and t or nil
end
api.mapTabCore = coreTabs -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- the search (3.2.3, user: "Get rid of the database searchbar now that we have tab": moved here from MapSearch.lua)
---------------------------------------------------------------------------------------------------------------------
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local iconShift = root.iconShift or function() return 0, 0 end -- (Bootstrap.lua; 3.2.2: the "!" centred)
-- each kind's mark, as its pins on the map: units red, objects blue dots, quests a "!"
local DOT = { units = { 0.95, 0.35, 0.25 }, objects = { 0.35, 0.7, 1 } }
local KINDS = { { "units", "Unit" }, { "objects", "Object" }, { "items", "Item" }, { "quests", "Quest" } }

-- the matches: the best of each kind in turn (1st unit, 1st object, 1st item, 1st quest, 2nd unit...)
-- -> { { key, id, kind label } }, and a note when there are none yet ("wait": the names are read; "short": type more)
local function matches(text, max)
	max = max or MAX_ROWS
	text = trim(text)
	if text == "" or not api.dbSearch then return {}, "empty" end
	local per, note = {}, nil
	for i, k in ipairs(KINDS) do
		local r = api.dbSearch(k[1], text)
		per[i] = r and r.ids or {}
		if r and (r.mode == "wait" or r.mode == "short") then note = r.mode end
	end
	local out = {}
	for n = 1, max do
		for i, k in ipairs(KINDS) do
			local id = per[i][n]
			if id and #out < max then out[#out + 1] = { k[1], id, k[2] } end
		end
		if #out >= max then break end
	end
	return out, note
end
api.mapTabMatches = matches -- (tests)

-- a row's mark: the item's own icon, an object's round icon (herbs, ores...), else the kind's dot or "!"
local function markOf(key, id)
	if key == "items" then
		local f = C_Item and C_Item.GetItemIconByID or rawget(_G, "GetItemIcon")
		local ok, icon = false, nil
		if f then ok, icon = pcall(f, id) end
		return ok and icon or "Interface\\Icons\\INV_Misc_QuestionMark", "square"
	elseif key == "quests" then
		return "Interface\\GossipFrame\\AvailableQuestIcon", "plain"
	elseif key == "objects" and api.dbObjectIcon and api.questieGet and api.dbKindQ then
		local ok, name = pcall(api.questieGet, api.dbKindQ("objects"), id, "name")
		local icon = ok and type(name) == "string" and api.dbObjectIcon(name)
		if icon then return icon, "round" end
	end
	return TEX .. "CircleHD", "dot", DOT[key] or DOT.objects
end
api.mapTabMark = markOf -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- the panel
---------------------------------------------------------------------------------------------------------------------
local function row(i)
	if rows[i] then return rows[i] end
	local C = colours()
	local r = CreateFrame("Button", nil, panel)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -8 - (i - 1) * ROW_H)
	r:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.16)
	r.line = r:CreateTexture(nil, "ARTWORK")
	r.line:SetPoint("TOPLEFT", 4, 0)
	r.line:SetPoint("TOPRIGHT", -4, 0)
	r.line:SetHeight(1)
	r.line:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.9)
	r.line:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetPoint("CENTER", r, "LEFT", 14, 0)
	r.round = r:CreateTexture(nil, "ARTWORK")
	r.round:SetPoint("CENTER", r, "LEFT", 14, 0)
	r.round:SetSize(16, 16)
	if r.round.SetMask then pcall(r.round.SetMask, r.round, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
	r.kind = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.kind:SetPoint("RIGHT", -6, 0)
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	if r.name.SetWordWrap then r.name:SetWordWrap(false) end
	r:SetScript("OnClick", function(self)
		local text = box:GetText()
		box:ClearFocus()
		if self.all then
			if trim(text) ~= "" and api.openDatabase then api.openDatabase(trim(text)) end
		elseif self.key and api.dbShowOnMap then
			api.dbShowOnMap(self.key, self.id)
		end
	end)
	rows[i] = r
	return r
end

local function paint()
	if not panel then return end
	local C = colours()
	local text = box:GetText() or ""
	local n = 0
	local function add(kindText, nameText, key, id, all)
		n = n + 1
		local r = row(n)
		r.kind:SetText(kindText or "")
		r.kind:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
		r.name:SetText(nameText or "")
		r.key, r.id, r.all = key or false, id or false, all or false
		r.icon:Hide(); r.round:Hide()
		r.name:ClearAllPoints()
		local colour, left = C.subLabel, 10
		if key then
			local tex, look, tint = markOf(key, id)
			local m = look == "round" and r.round or r.icon
			m:SetTexture(tex)
			if m ~= r.round and m.SetTexCoord then
				if look == "square" then m:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				else local dx, dy = iconShift(tex); m:SetTexCoord(dx, 1 + dx, dy, 1 + dy) end -- the "!" centred
			end
			if tint then m:SetVertexColor(tint[1], tint[2], tint[3], 1) else m:SetVertexColor(1, 1, 1, 1) end
			if m ~= r.round then m:SetSize(look == "dot" and 9 or 16, look == "dot" and 9 or 16) end
			m:Show()
			colour, left = C.rowLabel, 28
		elseif all then
			colour = C.on
		end
		r.name:SetPoint("LEFT", left, 0)
		r.name:SetPoint("RIGHT", r.kind, "LEFT", -6, 0)
		r.name:SetJustifyH("LEFT")
		r.name:SetTextColor(colour[1], colour[2], colour[3])
		if all and n > 1 then r.line:Show() else r.line:Hide() end
		r:Show()
	end
	if trim(text) == "" then
		note:SetText("Type a unit, object, item or quest (3 letters or more, or an ID). Click a match to show it on the map.")
		note:Show()
	else
		note:Hide()
		local found, why = matches(text, MAX_ROWS)
		if why == "wait" then
			local building, progress = false, 0
			if api.dbIndexProgress then building, progress = api.dbIndexProgress() end
			add("", building and ("Reading Questie's names... %d%%"):format(math.floor((progress or 0) * 100)) or "Needs Questie")
		elseif why == "short" and #found == 0 then
			add("", "Type 3 letters or more")
		else
			for _, m in ipairs(found) do
				add(m[3], api.dbRowText and api.dbRowText(m[1], m[2]) or tostring(m[2]), m[1], m[2])
			end
			if #found == 0 then add("", "Nothing found") end
			add("Enter", "All results in the database", nil, nil, true)
		end
	end
	for i = n + 1, #rows do rows[i]:Hide() end
end
api.mapTabPaint = paint -- (tests)
api.mapTabRows = function() return rows end -- (tests)

local function buildPanel(map)
	local C = colours()
	panel = api.mapFrameUnder and api.mapFrameUnder("Frame", map) or CreateFrame("Frame", nil, map)
	local area = map.ContentsAnchor or map.QuestsFrame or map
	panel:SetAllPoints(area)
	panel:Hide()
	local bg = panel:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.086, 0.071, 0.055, 0.92)
	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 12, -10)
	title:SetText("Database")
	title:SetTextColor(C.on[1], C.on[2], C.on[3])
	box = CreateFrame("EditBox", nil, panel, "SearchBoxTemplate")
	box:SetHeight(20)
	box:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 6, -8)
	box:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	box:SetAutoFocus(false)
	if box.Instructions then box.Instructions:SetText("Search database") end
	note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	note:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -12)
	note:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	note:SetJustifyH("LEFT")
	local pending = false
	box:HookScript("OnTextChanged", function()
		if api.dbBuildIndex then api.dbBuildIndex() end
		if pending then return end
		pending = true
		C_Timer.After(0.15, function() pending = false; paint() end)
	end)
	box:HookScript("OnEditFocusGained", function()
		if api.dbBuildIndex then api.dbBuildIndex(function() if panel:IsShown() then paint() end end) end
	end)
	box:SetScript("OnEnterPressed", function(self)
		local text = trim(self:GetText())
		self:ClearFocus()
		if text ~= "" and api.openDatabase then api.openDatabase(text) end
	end)
	paint()
end

---------------------------------------------------------------------------------------------------------------------
-- the tab
---------------------------------------------------------------------------------------------------------------------
-- (user, image: Forever's own side tabs are full square icons in a bronze frame) a square spyglass icon (the stock
-- quest atlases are set so the template's SetChecked has atlases to use)
-- (user: the tab still had no icon) INV_Misc_Spyglass_03 may not be in Forever's files; the book is (the settings
-- window's Profiles icon, What's new's Database heading)
local ICON = "Interface\\Icons\\INV_Misc_Book_11"
local function dressTab(t)
	if t.ftpIcon then return end
	t.tooltipText = "Database"
	t.activeAtlas, t.inactiveAtlas = "questlog-tab-icon-quest", "questlog-tab-icon-quest-inactive"
	local w = t.GetWidth and tonumber(t:GetWidth()) or 0
	local size = w > 20 and math.min(32, math.floor(w - 12)) or 28
	api.mapTabIconSize = size -- (tests)
	-- (user, image: the tab showed the quest "!" and no spyglass) our own texture sat under the tab's art, and each
	-- SetChecked put the template's atlas back. So the template's own icon shows the spyglass, set again after every
	-- SetChecked (its layer is the right one; its alpha stays the template's, so an unselected tab dims as the others)
	if type(t.Icon) == "table" and t.Icon.SetTexture then
		local function apply(self)
			local ic = type(self) == "table" and self.Icon
			if type(ic) ~= "table" then return end
			ic:SetTexture(ICON)
			if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
			ic:SetSize(size, size)
		end
		if t.SetChecked then hooksecurefunc(t, "SetChecked", apply) end
		apply(t)
		t.ftpIcon = t.Icon
		return
	end
	-- no template icon (a plain button): our own, on top, with its own size (user: no icon until the first select)
	local icon = t:CreateTexture(nil, "OVERLAY", nil, 7)
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetSize(size, size)
	icon:SetPoint("CENTER", t, "CENTER", -1, 0)
	t.ftpIcon = icon
end
api.mapTabIcon = ICON -- (tests)

-- the panel is seen (true) or not: the box lets go of the keyboard when it is not, and the tab glows when it is
local function shown(visible)
	if visible then
		if api.animMapTab then api.animMapTab(tab) end
		if box then paint() end
	elseif box then
		box:ClearFocus()
	end
end
api.mapTabShown = shown -- (tests)

-- our own tab (no ForeverCore): select, and back to the quest log
local function stockTabs(map)
	local out = {}
	for _, k in ipairs({ "QuestsTab", "MapLegendTab" }) do
		local t = map[k]
		if type(t) == "table" then out[#out + 1] = t end
	end
	return out
end
local function showQuests()
	local map = _G.QuestMapFrame
	if not (map and selected) then return end
	selected = false
	panel:Hide()
	pcall(tab.SetChecked, tab, false)
	for _, f in ipairs(type(map.ContentFrames) == "table" and map.ContentFrames or {}) do
		f:SetShown(f.displayMode == map.displayMode)
	end
	for _, t in ipairs(stockTabs(map)) do
		if t.displayMode ~= nil and t.SetChecked then pcall(t.SetChecked, t, t.displayMode == map.displayMode) end
	end
	shown(false)
end
api.mapTabShowQuests = showQuests -- (tests)
local function openTab()
	local map = _G.QuestMapFrame
	if not map then return end
	selected = true
	for _, f in ipairs(type(map.ContentFrames) == "table" and map.ContentFrames or {}) do f:Hide() end
	for _, t in ipairs(stockTabs(map)) do if t.SetChecked then pcall(t.SetChecked, t, false) end end
	pcall(tab.SetChecked, tab, true)
	panel:Show()
	shown(true)
end
api.mapTabSelect = openTab -- (tests)

local function placeOwnTab(map)
	local stock = map.MapLegendTab and map.MapLegendTab.IsShown and map.MapLegendTab:IsShown() and map.MapLegendTab
		or map.QuestsTab
	tab:ClearAllPoints()
	if stock then tab:SetPoint("TOP", stock, "BOTTOM", 0, -3)
	else tab:SetPoint("TOPLEFT", map, "TOPRIGHT", 0, -40) end
end

local function make()
	if made then return true end
	local map = _G.QuestMapFrame
	if not map or (InCombatLockdown and InCombatLockdown()) then return false end
	made = true
	buildPanel(map)
	local core = coreTabs()
	if core then
		local ok, t = pcall(core.Register, KEY, { name = "ForeverTrackerPlusMapTab", tooltip = "Database", panel = panel,
			order = 50, shown = shown })
		if ok and t then tab, viaCore = t, true end
	end
	if not tab then
		-- a Button, so the gamepad's SmartNavigation never reads its mouse scripts (ForeverCore's note)
		local ok, t = pcall(CreateFrame, "Button", "ForeverTrackerPlusMapTab", map, "LargeSideTabButtonTemplate")
		if not ok or not t then t = CreateFrame("Button", "ForeverTrackerPlusMapTab", map); t:SetSize(43, 55) end
		tab = t
		dressTab(tab)
		placeOwnTab(map)
		pcall(tab.SetChecked, tab, false)
		local function click() if selected then showQuests() else openTab() end end
		if not (tab.SetCustomOnMouseUpHandler and pcall(tab.SetCustomOnMouseUpHandler, tab, function(_, button, upInside)
			if upInside ~= false and button == "LeftButton" then click() end
		end)) then
			tab:SetScript("OnClick", click)
		end
		-- the game switches the quest log (a stock tab, a quest's details): back to it
		local reg = rawget(_G, "EventRegistry")
		if type(reg) == "table" and reg.RegisterCallback then
			pcall(reg.RegisterCallback, reg, "QuestLog.SetDisplayMode", function() showQuests() end, api)
		end
		if rawget(_G, "QuestMapFrame_ShowQuestDetails") then hooksecurefunc("QuestMapFrame_ShowQuestDetails", showQuests) end
		-- a click on the stock tab of the mode already shown sends no SetDisplayMode
		for _, t2 in ipairs(stockTabs(map)) do if t2.HookScript then t2:HookScript("OnMouseUp", showQuests) end end
		if api.mapOnClose then api.mapOnClose(function() if box then box:ClearFocus() end end) end
	end
	dressTab(tab)
	if not tab:GetScript("OnEnter") and tab.SetScript then
		tab:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText("Database", 1, 0.82, 0)
			GameTooltip:Show()
		end)
		tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	-- 3.2.3 (user: "Add the same animation when selecting the quests tab"): the Quests tab glows too when clicked:
	-- ForeverCore's own Quests tab (it makes one when Forever hides the stock one), else the stock one
	local function glowOnClick(qt)
		if type(qt) ~= "table" or not qt.HookScript or qt.ftpGlowHooked then return end
		qt.ftpGlowHooked = true
		qt:HookScript("OnMouseUp", function(self, button)
			if button ~= "LeftButton" then return end
			if self.IsMouseOver and not self:IsMouseOver() then return end -- let go somewhere else: no click
			if api.animMapTab then api.animMapTab(self) end
		end)
	end
	glowOnClick(rawget(_G, "ForeverQuestLogQuestsTab"))
	glowOnClick(map.QuestsTab)
	return true
end

local function refresh()
	if not made and not on() then return end
	if not make() then return end
	local want = on()
	if viaCore then
		local core = coreTabs()
		if core and core.SetTabShown then pcall(core.SetTabShown, KEY, want) end
		if not want and core and core.Selected and core.Selected() == KEY and core.ShowQuests then pcall(core.ShowQuests) end
	else
		if not want then showQuests() end
		tab:SetShown(want)
		if want then placeOwnTab(_G.QuestMapFrame) end
	end
end
api.applyMapTab = refresh
api.mapTab = function() return tab end -- (tests)
api.mapTabPanel = function() return panel end -- (tests)
api.mapTabBox = function() return box end -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:RegisterEvent("ADDON_LOADED")
	f:SetScript("OnEvent", ftpTimed("Tracker/MapTab", function()
		if not made then refresh() end
	end))
	-- after the other addons' login (ForeverCore's column is made when its first tab registers)
	if C_Timer and C_Timer.After then C_Timer.After(0, refresh) else refresh() end
end
