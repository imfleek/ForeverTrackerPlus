-- ForeverTrackerPlus: a database search bar on the world map (3.2.1, user: "Add a database searchbar on the worldmap
-- ... Searching in it will open the database"; then "The search bar should show results as I type. Also move the
-- searchbar to the top left corner above World").
-- Our own EditBox (SearchBoxTemplate) on a holder one strata over the map, above the map's "World" bar (NavBar).
-- As you type (3 letters, or an ID) a list drops down with the best matches of every kind (units, objects, items,
-- quests: api.dbSearch, the /ftp db window's search). Click one: it goes on the map (api.dbShowOnMap). The last row,
-- or Enter: the database window with the text (api.openDatabase). Nothing of Blizzard's is moved or written.
-- Switch: db.mapSearch (Basics > Main), on by default.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
-- (Bootstrap.lua's root.centreIcon; tests load this file without it)
local centreIcon = root.centreIcon or function(t, p) t:SetTexture(p) end
local iconShift = root.iconShift or function() return 0, 0 end
if not ns or ns.disabled then return end
local api = ns.api
local db

local WIDTH, ROW_H, MAX_ROWS = 190, 22, 8
local LIST_W, PAD = 300, 4
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
-- (user: "Beautify the database searchbar dropdown within our Forever artstyle"): the settings window's colours
-- (api.themeKit, Config.lua); these only when it is missing
local FALLBACK = { window = { 0.086, 0.071, 0.055 }, edge = { 0.29, 0.243, 0.184 }, on = { 0.788, 0.635, 0.29 },
	subLabel = { 0.6, 0.573, 0.522 }, rowLabel = { 0.95, 0.92, 0.85 } }
local function colours() return api.themeKit and api.themeKit.C or FALLBACK end
-- each kind's mark, as its pins on the map: units red, objects blue dots, quests a "!"
local DOT = { units = { 0.95, 0.35, 0.25 }, objects = { 0.35, 0.7, 1 } }
local KINDS = { { "units", "Unit" }, { "objects", "Object" }, { "items", "Item" }, { "quests", "Quest" } }
local holder, box, list

local function on() return db and db.mapSearch ~= false end

-- one strata over the map's, so no art of the map (or of an addon's title bar) can cover the bar
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local function strataAbove(s)
	for i, n in ipairs(STRATA) do if n == s then return STRATA[math.min(i + 1, #STRATA - 1)] end end
	return "DIALOG"
end
api.mapSearchStrata = strataAbove -- (tests)

-- where it sits: above the map's "World" bar (its left end), else the map's top left
local function anchorOf(map)
	local nav = map.NavBar
	if nav and nav.IsShown and nav:IsShown() then return nav end
	return nil
end
api.mapSearchAnchor = anchorOf -- (tests)

-- the map's round portrait at its top left: the bar starts right of it (user: "It's also not alligned correctly")
local function portraitOf(map)
	local b = type(map.BorderFrame) == "table" and map.BorderFrame or nil
	for _, f in ipairs({ b and b.PortraitContainer or false, b and b.portrait or false, b and b.Portrait or false,
		map.PortraitContainer or false, map.portrait or false }) do
		if type(f) == "table" and type(f.GetRight) == "function" and (type(f.IsShown) ~= "function" or f:IsShown()) then
			return f
		end
	end
	return nil
end
local function leftOffset(map, a)
	local pf = portraitOf(map)
	local pr = pf and tonumber((select(2, pcall(pf.GetRight, pf))))
	local al = type(a.GetLeft) == "function" and tonumber((select(2, pcall(a.GetLeft, a))))
	if pr and al and pr + 4 > al + 6 then return math.floor(pr + 4 - al + 0.5) end
	return 6
end
api.mapSearchLeftOffset = leftOffset -- (tests)

-- the bar's frame level: over the map's border and over OpenMap's art. 3.2.2 (user: "I don't see the database
-- searchbar on worldmap window again"): the bar is now made at login, while the map is closed; OpenMap raises its
-- art later (as Database.lua's pins found: OpenMap's ArtTopLevel). So the level is worked out again when it is placed.
local function levelFor(map)
	local border = map.BorderFrame
	local level = math.max((map:GetFrameLevel() or 0) + 12, (border and border.GetFrameLevel and border:GetFrameLevel() or 0) + 6)
	local om = api.journalOpenMap and api.journalOpenMap()
	local top = om and type(om.ArtTopLevel) == "function" and tonumber((select(2, pcall(om.ArtTopLevel)))) or 0
	return math.max(level, top + 4)
end
api.mapSearchLevel = levelFor -- (tests)

local placedOn, placedStrata, placedX, placedLevel
local function place(map)
	local strata = map.GetFrameStrata and strataAbove(map:GetFrameStrata()) or nil
	if strata and strata ~= placedStrata then
		placedStrata = strata
		holder:SetFrameStrata(strata)
		box:SetFrameStrata(strata)
		list:SetFrameStrata(strata)
		placedLevel = nil -- a new strata can reset the levels: set them again
	end
	local level = levelFor(map)
	if level ~= placedLevel then
		placedLevel = level
		holder:SetFrameLevel(level)
		box:SetFrameLevel(level + 1)
		list:SetFrameLevel(level + 3)
	end
	local a = anchorOf(map) or map
	local x = a == map and 70 or leftOffset(map, a)
	if a == placedOn and x == placedX then return end
	placedOn, placedX = a, x
	box:ClearAllPoints()
	if a == map then box:SetPoint("TOPLEFT", map, "TOPLEFT", x, -2)
	else box:SetPoint("BOTTOMLEFT", a, "TOPLEFT", x, 2) end
end

local function trim(text) return type(text) == "string" and text:match("^%s*(.-)%s*$") or "" end

local function openAll(text)
	text = trim(text)
	if text == "" then return false end
	if api.openDatabase then api.openDatabase(text) end
	return true
end
api.mapSearchGo = openAll -- (tests)

-- the matches for the list: the best of each kind in turn (1st unit, 1st object, 1st item, 1st quest, 2nd unit...)
-- -> { { key, id } }, and a note when there are none yet ("wait": the names are read; "short": type more)
local function matches(text)
	text = trim(text)
	if text == "" or not api.dbSearch then return {}, "empty" end
	local per, note = {}, nil
	for i, k in ipairs(KINDS) do
		local r = api.dbSearch(k[1], text)
		per[i] = r and r.ids or {}
		if r and (r.mode == "wait" or r.mode == "short") then note = r.mode end
	end
	local out = {}
	for n = 1, MAX_ROWS do
		for i, k in ipairs(KINDS) do
			local id = per[i][n]
			if id and #out < MAX_ROWS then out[#out + 1] = { k[1], id, k[2] } end
		end
		if #out >= MAX_ROWS then break end
	end
	return out, note
end
api.mapSearchMatches = matches -- (tests)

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
api.mapSearchMark = markOf -- (tests)

local rows = {}
local function row(i)
	if rows[i] then return rows[i] end
	local C = colours()
	local r = CreateFrame("Button", nil, list)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", -PAD, -PAD - (i - 1) * ROW_H)
	-- hover: a warm gold wash and a gold bar at the left, as the settings window's rows
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.16)
	r.bar = r:CreateTexture(nil, "HIGHLIGHT")
	r.bar:SetPoint("TOPLEFT")
	r.bar:SetPoint("BOTTOMLEFT")
	r.bar:SetWidth(2)
	r.bar:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.9)
	-- the line above the last row ("All results")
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
	r.kind:SetPoint("RIGHT", -8, 0)
	r.kind:SetJustifyH("RIGHT")
	r.kind:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	if r.name.SetWordWrap then r.name:SetWordWrap(false) end
	r:SetScript("OnClick", function(self)
		local text = box:GetText()
		box:ClearFocus()
		list:Hide()
		if self.all then openAll(text)
		elseif self.key and api.dbShowOnMap then api.dbShowOnMap(self.key, self.id) end
	end)
	rows[i] = r
	return r
end

local function showList()
	if not list then return end
	local C = colours()
	local text = box:GetText() or ""
	local found, note = matches(text)
	if trim(text) == "" then list:Hide() return end
	local n = 0
	-- kind: "Unit" etc.; key, id: a match; all: the last row; a note has none of them (centred, grey)
	local function add(kindText, nameText, key, id, all)
		n = n + 1
		local r = row(n)
		r.kind:SetText(kindText or "")
		r.name:SetText(nameText or "")
		r.key, r.id, r.all = key or false, id or false, all or false
		r.icon:Hide(); r.round:Hide()
		r.name:ClearAllPoints()
		local nameColour, left, justify = C.subLabel, 10, "CENTER"
		if key then
			local tex, look, tint = markOf(key, id)
			local m = look == "round" and r.round or r.icon
			m:SetTexture(tex)
			if m ~= r.round and m.SetTexCoord then
				if look == "square" then m:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				else local dx, dy = iconShift(tex); m:SetTexCoord(dx, 1 + dx, dy, 1 + dy) end -- 3.2.2: the "!" centred
			end
			if tint then m:SetVertexColor(tint[1], tint[2], tint[3], 1) else m:SetVertexColor(1, 1, 1, 1) end
			if m ~= r.round then m:SetSize(look == "dot" and 9 or 16, look == "dot" and 9 or 16) end
			m:Show()
			nameColour, left, justify = C.rowLabel, 28, "LEFT"
		elseif all then
			nameColour, justify = C.on, "LEFT"
		end
		r.name:SetPoint("LEFT", left, 0)
		r.name:SetPoint("RIGHT", r.kind, "LEFT", -6, 0)
		r.name:SetJustifyH(justify)
		r.name:SetTextColor(nameColour[1], nameColour[2], nameColour[3])
		if all and n > 1 then r.line:Show() else r.line:Hide() end
		r:Show()
	end
	if note == "wait" then
		local building, progress = false, 0
		if api.dbIndexProgress then building, progress = api.dbIndexProgress() end
		add("", building and ("Reading Questie's names... %d%%"):format(math.floor((progress or 0) * 100))
			or "Needs Questie")
	elseif note == "short" and #found == 0 then
		add("", "Type 3 letters or more")
	else
		for _, m in ipairs(found) do
			add(m[3], api.dbRowText and api.dbRowText(m[1], m[2]) or tostring(m[2]), m[1], m[2])
		end
		if #found == 0 then add("", "Nothing found") end
		add("Enter", "All results in the database", nil, nil, true)
	end
	for i = n + 1, #rows do rows[i]:Hide() end
	list:SetHeight(PAD * 2 + n * ROW_H)
	list:Show()
end
api.mapSearchShowList = showList -- (tests)
api.mapSearchRows = function() return rows end -- (tests)

local function build(map)
	if holder then return end
	-- 3.2.2 (MapSafe.lua, ForeverCore's rules): made when the map loads (closed), with no parent, then moved under it
	holder = api.mapFrameUnder and api.mapFrameUnder("Frame", map) or CreateFrame("Frame", nil, map)
	holder:SetAllPoints(map)
	holder:EnableMouse(false)
	local level = levelFor(map)
	placedLevel = level
	holder:SetFrameLevel(level)
	box = CreateFrame("EditBox", nil, holder, "SearchBoxTemplate")
	box:SetSize(WIDTH, 20)
	box:SetAutoFocus(false)
	box:SetFrameLevel(level + 1)
	if box.Instructions then box.Instructions:SetText("Search database") end
	-- the list of matches, under the box: a panel in the settings window's look (dark brown, a thin bronze edge, a
	-- soft shadow), its left edge on the search box's art
	local C = colours()
	list = CreateFrame("Frame", nil, holder)
	list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -5, -3)
	list:SetWidth(LIST_W)
	list:SetFrameLevel(level + 3)
	list:EnableMouse(true)
	local shadow = list:CreateTexture(nil, "BACKGROUND", nil, -8)
	shadow:SetPoint("TOPLEFT", -3, 3)
	shadow:SetPoint("BOTTOMRIGHT", 4, -5)
	shadow:SetColorTexture(0, 0, 0, 0.35)
	local bg = list:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(C.window[1], C.window[2], C.window[3], 0.97)
	if api.themeKit and api.themeKit.border then
		api.themeKit.border(list, C.edge, 1, "BORDER")
	else
		local edge = list:CreateTexture(nil, "BORDER")
		edge:SetPoint("TOPLEFT", -1, 1)
		edge:SetPoint("BOTTOMRIGHT", 1, -1)
		edge:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 1)
	end
	list:Hide()
	local pending = false
	box:HookScript("OnTextChanged", function()
		-- (lag check) only start the names; no callback here, so each key searches once (after 0.15 s), not twice,
		-- and keys typed while the names are read do not pile up (the focus hook's callback shows the list then)
		if api.dbBuildIndex then api.dbBuildIndex() end
		if pending then return end
		pending = true
		C_Timer.After(0.15, function() pending = false; showList() end)
	end)
	box:HookScript("OnEditFocusGained", function()
		if api.dbBuildIndex then api.dbBuildIndex(function() if box:HasFocus() then showList() end end) end
		showList()
	end)
	box:HookScript("OnEditFocusLost", function()
		C_Timer.After(0.2, function() if not box:HasFocus() then list:Hide() end end)
	end)
	box:HookScript("OnEscapePressed", function() list:Hide() end)
	box:SetScript("OnEnterPressed", function(self)
		local text = self:GetText()
		self:ClearFocus()
		list:Hide()
		openAll(text)
	end)
	box:HookScript("OnEnter", function(self)
		if self:HasFocus() then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText("Search the database", 1, 0.82, 0)
		GameTooltip:AddLine("Type a unit, object, item or quest. Click a match to show it on the map; Enter opens the database.", 1, 1, 1, true)
		GameTooltip:AddLine("Needs Questie. Also /db <text>.", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	box:HookScript("OnLeave", function() GameTooltip:Hide() end)
	-- the map closes: no script on its close path (it would taint the gamepad's bindings); the panel manager tells us
	local function onClose() if box then box:ClearFocus() end; if list then list:Hide() end end
	if not (api.mapOnClose and api.mapOnClose(onClose)) and map.HookScript then map:HookScript("OnHide", onClose) end
	-- the map's size and full screen change while it is open: check a few times a second, and at once when it opens
	local wait, lastT = 0, nil
	local function tick(what)
		local now = GetTime and GetTime() or 0
		if what == "show" then placedOn = false; wait = 0 end
		wait = wait - (now - (lastT or now))
		lastT = now
		if wait > 0 then return end
		wait = 0.2
		place(map)
	end
	if api.mapWatch then
		api.mapWatch(holder, map, tick)
	else
		holder:SetScript("OnUpdate", function() tick("frame") end)
	end
	placedOn = false
	place(map)
end

local function refresh()
	local map = _G.WorldMapFrame
	if not map then return end
	if not on() then
		if holder then holder:Hide() end
		return
	end
	if not holder then
		if InCombatLockdown and InCombatLockdown() then return end -- made out of combat (as OpenMap's)
		build(map)
	end
	holder:Show()
	placedOn = false
	place(map)
end
api.applyMapSearch = refresh
api.mapSearchBox = function() return box end -- (tests)
api.mapSearchList = function() return list end -- (tests)

-- (user: "open map doesn't have that bar"): the world map can load after we log in (Blizzard_WorldMap): hook it
-- when it is there
local hooked = false
local function hookMap()
	local map = _G.WorldMapFrame
	if hooked or not map or not map.HookScript then return false end
	hooked = true
	-- (3.2.2, MapSafe.lua) no OnShow hook: the bar is made now (the holder's OnUpdate places it when the map opens)
	refresh()
	return true
end
api.mapSearchHook = hookMap -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:RegisterEvent("ADDON_LOADED")
	f:SetScript("OnEvent", ftpTimed("Tracker/MapSearch", function(_, event)
		if event == "ADDON_LOADED" then hookMap() return end
		if not holder then refresh() end
	end))
	hookMap()
end
