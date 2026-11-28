-- ForeverTrackerPlus: a database search bar on the world map (3.2.1, user: "Add a database searchbar on the worldmap
-- ... Searching in it will open the database"; then "The search bar should show results as I type. Also move the
-- searchbar to the top left corner above World").
-- Our own EditBox (SearchBoxTemplate) on a holder one strata over the map, above the map's "World" bar (NavBar).
-- As you type (3 letters, or an ID) a list drops down with the best matches of every kind (units, objects, items,
-- quests: api.dbSearch, the /ftp db window's search). Click one: it goes on the map (api.dbShowOnMap). The last row,
-- or Enter: the database window with the text (api.openDatabase). Nothing of Blizzard's is moved or written.
-- Switch: db.mapSearch (Basics > Main), on by default.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local db

local WIDTH, ROW_H, MAX_ROWS = 190, 18, 8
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

local placedOn, placedStrata
local function place(map)
	local strata = map.GetFrameStrata and strataAbove(map:GetFrameStrata()) or nil
	if strata and strata ~= placedStrata then
		placedStrata = strata
		holder:SetFrameStrata(strata)
	end
	local a = anchorOf(map) or map
	if a == placedOn then return end
	placedOn = a
	box:ClearAllPoints()
	if a == map then box:SetPoint("TOPLEFT", map, "TOPLEFT", 70, -2)
	else box:SetPoint("BOTTOMLEFT", a, "TOPLEFT", 6, 2) end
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

local rows = {}
local function row(i)
	if rows[i] then return rows[i] end
	local r = CreateFrame("Button", nil, list)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", -6, -6 - (i - 1) * ROW_H)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 0.82, 0.2, 0.15)
	r.kind = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.kind:SetPoint("LEFT", 4, 0)
	r.kind:SetWidth(42)
	r.kind:SetJustifyH("LEFT")
	r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", r.kind, "RIGHT", 4, 0)
	r.name:SetPoint("RIGHT", -4, 0)
	r.name:SetJustifyH("LEFT")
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
	local text = box:GetText() or ""
	local found, note = matches(text)
	if trim(text) == "" then list:Hide() return end
	local n = 0
	local function add(kindText, nameText, key, id, all)
		n = n + 1
		local r = row(n)
		r.kind:SetText(kindText or "")
		r.name:SetText(nameText or "")
		r.key, r.id, r.all = key or false, id or false, all or false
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
		add("", "|cff66ccffAll results in the database (Enter)|r", nil, nil, true)
	end
	for i = n + 1, #rows do rows[i]:Hide() end
	list:SetHeight(12 + n * ROW_H)
	list:Show()
end
api.mapSearchShowList = showList -- (tests)
api.mapSearchRows = function() return rows end -- (tests)

local function build(map)
	if holder then return end
	holder = CreateFrame("Frame", nil, map)
	holder:SetAllPoints(map)
	holder:EnableMouse(false)
	local border = map.BorderFrame
	local level = math.max(map:GetFrameLevel() + 12, (border and border.GetFrameLevel and border:GetFrameLevel() or 0) + 6)
	holder:SetFrameLevel(level)
	box = CreateFrame("EditBox", nil, holder, "SearchBoxTemplate")
	box:SetSize(WIDTH, 20)
	box:SetAutoFocus(false)
	box:SetFrameLevel(level + 1)
	if box.Instructions then box.Instructions:SetText("Search database") end
	-- the list of matches, under the box
	list = CreateFrame("Frame", nil, holder)
	list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
	list:SetWidth(WIDTH + 140)
	list:SetFrameLevel(level + 3)
	list:EnableMouse(true)
	local bg = list:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.04, 0.03, 0.94)
	local edge = list:CreateTexture(nil, "BORDER")
	edge:SetPoint("TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", 1, -1)
	edge:SetColorTexture(0.6, 0.5, 0.3, 0.8)
	list:Hide()
	local pending = false
	box:HookScript("OnTextChanged", function()
		if api.dbBuildIndex then api.dbBuildIndex(function() if box:HasFocus() then showList() end end) end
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
	map:HookScript("OnHide", function() if box then box:ClearFocus() end; if list then list:Hide() end end)
	-- the map's size and full screen change while it is open: check a few times a second
	local wait = 0
	holder:SetScript("OnUpdate", function(_, elapsed)
		wait = wait - elapsed
		if wait > 0 then return end
		wait = 0.2
		place(map)
	end)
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
	map:HookScript("OnShow", refresh)
	if map:IsShown() then refresh() end
	return true
end
api.mapSearchHook = hookMap -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:RegisterEvent("ADDON_LOADED")
	f:SetScript("OnEvent", function(_, event)
		if event == "ADDON_LOADED" then hookMap() return end
		local map = _G.WorldMapFrame
		if map and map:IsShown() then refresh() end
	end)
	hookMap()
end
