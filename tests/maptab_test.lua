-- 3.2.2 (user: the map search bar was hidden on a dungeon map; "1, add that animation too"): the Database tab on the
-- world map's quest log (Tracker/MapTab.lua). Our own tab, and the ForeverCore column when it is loaded.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function mock(kind)
	local o = { shown = true, text = "", scripts = {}, hooks = {}, points = {}, kind = kind or "Frame", alpha = 1 }
	return setmetatable(o, { __index = function(t, k)
		if k == "Show" then return function(s) s.shown = true end end
		if k == "Hide" then return function(s) s.shown = false end end
		if k == "SetShown" then return function(s, v) s.shown = v and true or false end end
		if k == "IsShown" then return function(s) return s.shown end end
		if k == "SetText" then return function(s, v) s.text = v end end
		if k == "GetText" then return function(s) return s.text end end
		if k == "SetTexture" then return function(s, v) s.tex = v end end
		if k == "SetAlpha" then return function(s, v) s.alpha = v end end
		if k == "SetChecked" then return function(s, v) s.checked = v end end
		if k == "SetScript" then return function(s, n, fn) s.scripts[n] = fn end end
		if k == "GetScript" then return function(s, n) return s.scripts[n] end end
		if k == "HookScript" then return function(s, n, fn)
			local old = s.hooks[n]
			s.hooks[n] = old and function(...) old(...); fn(...) end or fn
		end end
		if k == "SetCustomOnMouseUpHandler" then return function(s, fn) s.mouseUp = fn end end
		if k == "ClearFocus" then return function(s) s.focus = false end end
		if k == "GetWidth" or k == "GetHeight" then return function() return 40 end end
		if k == "SetPoint" then return function(s, p, rel) s.points[#s.points + 1] = { p, rel } end end
		if k == "ClearAllPoints" then return function(s) s.points = {} end end
		if k:match("^Create") then return function() return mock() end end
		if type(k) == "string" and k:match("^%u") then return function() end end
	end })
end

local cursorY, combat = 100, false
local function run(withCore, stockHidden)
	local qmf = mock()
	qmf.QuestsTab, qmf.MapLegendTab = mock(), mock()
	qmf.QuestsTab.displayMode, qmf.MapLegendTab.displayMode = "Quests", "MapLegend"
	qmf.MapLegendTab.shown = false
	if stockHidden then qmf.QuestsTab.shown = false end
	qmf.displayMode = "Quests"
	local quests, legend = mock(), mock()
	quests.displayMode, legend.displayMode = "Quests", "MapLegend"
	legend.shown = false
	qmf.ContentFrames = { quests, legend }
	local callbacks = {}
	local registered
	local core = withCore and { QuestLogTabs = {
		Register = function(key, spec) registered = { key = key, spec = spec, tab = mock("Button") }; return registered.tab end,
		SetTabShown = function(key, v) registered.hidden = not v end,
		Selected = function() return nil end,
	} } or nil
	local glows = 0
	local ns = { api = {}, onLogin = {}, db = {} }
	local env = setmetatable({
		QuestMapFrame = qmf, ForeverCore = core,
		QuestMapFrameOverrides = stockHidden and { questTabHidden = true, GetQuestsTabAnchorOffset = function() return 0, -60 end } or nil,
		CreateFrame = function(kind, name, parent, template)
			local f = mock(kind)
			if kind == "EditBox" then f.Instructions = mock() end
			if template == "LargeSideTabButtonTemplate" then f.Icon = mock(); f.template = template end
			return f
		end,
		EventRegistry = { RegisterCallback = function(_, ev, fn) callbacks[ev] = fn end },
		hooksecurefunc = function(t, k, fn)
			if type(t) ~= "table" then return end
			local old = t[k]
			rawset(t, k, function(...) local r = old(...); fn(...); return r end)
		end,
		InCombatLockdown = function() return combat end,
		GetCursorPosition = function() return 0, cursorY end,
		IsMouseButtonDown = function() return true end,
		GameTooltip = mock(),
		C_Timer = { After = function(_, fn) fn() end },
	}, { __index = _G })
	env._G = env
	assert(loadfile(dir .. "/Tracker/MapTab.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
	local api = ns.api
	api.animMapTab = function() glows = glows + 1 end
	-- (3.2.3: the search moved here from MapSearch.lua) one unit and one item match 3 letters or more
	local DATA = { units = { 1 }, objects = {}, items = { 200 }, quests = {} }
	api.dbSearch = function(key, text)
		if #text < 3 then return { ids = {}, mode = "short" } end
		return { ids = DATA[key], mode = "name" }
	end
	api.dbRowText = function(key, id) return key .. "#" .. id end
	api.dbItemLines = function() return { { "pic", "Looted from", "Boss" } } end
	local shownOn, opened
	api.dbShowOnMap = function(key, id) shownOn = { key, id } end
	api.openDatabase = function(t) opened = t end
	for _, fn in ipairs(ns.onLogin) do fn() end
	return { api = api, qmf = qmf, quests = quests, legend = legend, callbacks = callbacks, ns = ns,
		registered = function() return registered end, glows = function() return glows end,
		shownOn = function() return shownOn end, opened = function() return opened end }
end

-- without ForeverCore: our own tab
do
	local t = run(false)
	local api, tab, panel = t.api, t.api.mapTab(), t.api.mapTabPanel()
	check("own tab: made from the side tab template, under the Quests tab", tab and tab.template == "LargeSideTabButtonTemplate"
		and tab.points[1] and tab.points[1][2] == t.qmf.QuestsTab)
	check("own tab: the template's own icon shows our icon", tab.ftpIcon == tab.Icon and tab.Icon.tex == api.mapTabIcon)
	-- (user, image: the quest "!" showed) the template's SetChecked puts its atlas back: the spyglass goes on again
	tab.Icon.tex = "questlog-tab-icon-quest"; tab:SetChecked(false)
	check("own tab: after SetChecked the spyglass is back", tab.Icon.tex == api.mapTabIcon)
	check("own tab: the panel starts hidden", panel.shown == false)
	tab.mouseUp(tab, "LeftButton", true)
	check("click: our panel shows, the quest log's frames hide, the tab is checked",
		panel.shown and not t.quests.shown and tab.checked == true and t.qmf.QuestsTab.checked == false)
	check("click: the tab glows once", t.glows() == 1)
	local box = api.mapTabBox()
	panel.GetWidth = function() return 400 end
	box.text = "wolf"; api.mapTabPaint()
	local rows, all, heads, details = api.mapTabRows()
	check("matches in groups, and the last row (all results)", rows[1].shown and rows[1].key == "units" and rows[2].key == "items"
		and not rows[3] and all.all and all.shown and heads[1].name.text == "Units" and heads[2].name.text == "Items" and not heads[3])
	check("the number found, and a count on each tab", box.ftpFound.text == "2 found"
		and api.mapTabKinds()[1].text.text == "All" and api.mapTabKinds()[2].text.text:find("Units.* 1") ~= nil)
	check("all shown: no \"Show all\"", heads[1].all.text == "")
	rows[2].scripts.OnClick(rows[2])
	check("a match: shown on the map", t.shownOn() and t.shownOn()[1] == "items" and t.shownOn()[2] == 200)
	check("the item opens: where it comes from", details[1].shown and details[1].label.text == "Looted from" and details[1].name.text == "Boss")
	rows[1].scripts.OnClick(rows[1])
	check("another row: the item closes", not details[1].shown and rows[1].shown and rows[2].shown)
	all.scripts.OnClick(all)
	check("the last row: the database window with the text", t.opened() == "wolf")
	t.callbacks["QuestLog.SetDisplayMode"]()
	check("the game switches the quest log: back to it", not panel.shown and t.quests.shown and not t.legend.shown
		and tab.checked == false and t.qmf.QuestsTab.checked == true)
	tab.mouseUp(tab, "LeftButton", true)
	t.qmf.QuestsTab.hooks.OnMouseUp()
	check("a click on the Quests tab: back to the quest log", not panel.shown and t.quests.shown)
	box.text = "wo"; api.mapTabPaint()
	check("two letters: type more", rows[1].shown and rows[1].name.text == "Type 3 letters or more" and not rows[2].shown
		and not heads[1].shown and not all.shown and box.ftpFound.text == "")
	box.text = ""; api.mapTabPaint()
	check("nothing typed: no rows, no button", not rows[1].shown and not all.shown)
	local _, look, tint = api.mapTabMark("units", 1)
	check("a unit row: an orange dot, as its pins", look == "dot" and tint[1] > tint[3])
	check("a quest row: the ! icon", select(2, api.mapTabMark("quests", 5)) == "plain")
	local many = {}
	for i = 1, 30 do many[i] = i end
	api.dbSearch = function() return { ids = many, mode = "name" } end
	local found = api.mapTabMatches("defias")
	check("matches: one of each kind in turn, at most 18", found[1][1] == "units" and found[2][1] == "objects"
		and found[3][1] == "items" and found[4][1] == "quests" and #found == 18)
	-- 3.3.4: groups, "Show all", the tabs, the scroll
	box.text = "defias"; api.mapTabPaint()
	local kinds = {}
	for i, h in ipairs(heads) do kinds[i] = h.name.text end
	check("groups: units, items, quests, objects", table.concat(kinds, ",") == "Units,Items,Quests,Objects" and heads[1].all.text == "Show all 30")
	local function shownRows() local n = 0 for _, r in ipairs(rows) do if r.shown then n = n + 1 end end return n end
	check("only as many rows as fit (400 high: 4 headings, 8 rows)", shownRows() == 8)
	heads[2].scripts.OnClick(heads[2])
	check("Show all: only that kind, no headings", rows[1].key == "items" and rows[1].id == 1 and not heads[1].shown and shownRows() == 10)
	panel.scripts.OnMouseWheel(panel, -1)
	check("the wheel scrolls it", rows[1].id == 3)
	for _ = 1, 30 do panel.scripts.OnMouseWheel(panel, -1) end
	check("to its end, not over it", rows[1].id == 21 and rows[10].id == 30)
	api.mapTabKinds()[1].scripts.OnClick()
	check("All: the groups again", heads[1].shown and rows[1].key == "units")
	-- 3.2.3 (user: "Add the same animation when selecting the quests tab")
	local qt = t.qmf.QuestsTab
	qt.IsMouseOver = function() return true end
	local before = t.glows()
	qt.hooks.OnMouseUp(qt, "LeftButton")
	check("a left click on the Quests tab: it glows", t.glows() == before + 1)
	qt.IsMouseOver = function() return false end
	qt.hooks.OnMouseUp(qt, "LeftButton")
	check("let go somewhere else: no glow", t.glows() == before + 1)
	t.ns.db.mapTab = false; api.applyMapTab()
	check("switched off: the tab hides", tab.shown == false)
	t.ns.db.mapTab = nil; api.applyMapTab()
	check("switched on: the tab is back", tab.shown == true)
	check("the stock Quests tab shows: no Quests tab of ours", api.mapTabQuestsTab() == nil)
end

-- 3.2.5 (a player's screenshot): no ForeverCore and Forever hides the stock Quests tab: our own Quests tab
do
	local t = run(false, true)
	local api, tab, panel, qt = t.api, t.api.mapTab(), t.api.mapTabPanel(), t.api.mapTabQuestsTab()
	check("our Quests tab: made, at the client's offset, the quest atlases, checked", qt and qt.template == "LargeSideTabButtonTemplate"
		and qt.points[1] and qt.points[1][2] == t.qmf and qt.activeAtlas == "questlog-tab-icon-quest" and qt.checked == true)
	check("the Database tab sits under our Quests tab", tab.points[1] and tab.points[1][2] == qt)
	api.mapTabSelect()
	check("Database picked: our Quests tab unchecked, the panel shows", qt.checked == false and panel.shown == true)
	qt.mouseUp(qt, "LeftButton", true)
	check("a click on our Quests tab: back to the quest list", qt.checked == true and panel.shown == false and t.quests.shown == true)
	qt.IsMouseOver = function() return true end
	local before = t.glows()
	qt.hooks.OnMouseUp(qt, "LeftButton")
	check("our Quests tab glows when clicked", t.glows() == before + 1)
	t.ns.db.mapTab = false; api.applyMapTab()
	check("switched off: both tabs hide", tab.shown == false and qt.shown == false)
	t.ns.db.mapTab = nil; api.applyMapTab()
	-- 3.2.5 (user: "Make the tabs draggable without ForeverCore")
	t.qmf.GetHeight = function() return 500 end
	local checkedBefore = qt.checked
	tab.hooks.OnMouseDown(tab, "LeftButton")
	cursorY = 100; tab.scripts.OnDragStart(tab)
	cursorY = 50; tab.scripts.OnUpdate(tab)
	tab.scripts.OnDragStop(tab)
	check("drag down 50: the tabs move 50 down, the place is kept", api.mapTabOffset() == -50 and t.ns.db.mapTabOffsetY == -50
		and qt.points[1] and qt.points[1][2] == t.qmf)
	tab.mouseUp(tab, "LeftButton", true)
	check("letting go after a drag: no click", qt.checked == checkedBefore and panel.shown == false)
	qt.hooks.OnMouseDown(qt, "LeftButton")
	cursorY = 0; qt.scripts.OnDragStart(qt)
	cursorY = 400; qt.scripts.OnUpdate(qt)
	qt.scripts.OnDragStop(qt)
	check("the Quests tab drags too, and the tabs stay inside the map (top: the map's top)", api.mapTabOffset() == 60)
	qt.mouseUp(qt, "RightButton", true)
	check("right-click: the tabs go back", api.mapTabOffset() == 0 and t.ns.db.mapTabOffsetY == nil)
	combat = true
	tab.hooks.OnMouseDown(tab, "LeftButton")
	cursorY = 100; tab.scripts.OnDragStart(tab)
	check("in combat: no drag", tab.scripts.OnUpdate == nil and api.mapTabOffset() == 0)
	combat = false
	t.ns.db.mapTabOffsetY = -30
	local t2 = run(false, true)
	t2.qmf.GetHeight = function() return 500 end
	t2.ns.db.mapTabOffsetY = -30; t2.api.applyMapTab()
	check("after a reload: the kept place", t2.api.mapTabOffset() == -30)
end

-- with ForeverCore: its shared column
do
	local t = run(true)
	local r = t.registered()
	check("ForeverCore: the tab joins its column (key, panel, shown)", r and r.key == "ForeverTrackerPlusDatabase"
		and r.spec.panel == t.api.mapTabPanel() and type(r.spec.shown) == "function" and t.api.mapTab() == r.tab)
	check("ForeverCore: our square icon on its tab", r.tab.ftpIcon ~= nil)
	-- (user: no icon until the tab was selected once) our icon has its own size, not the template icon's (0 before an atlas)
	check("the icon has its own size before any select", (t.api.mapTabIconSize or 0) >= 20)
	r.spec.shown(true)
	check("ForeverCore: seen -> the tab glows", t.glows() == 1)
	t.ns.db.mapTab = false; t.api.applyMapTab()
	check("ForeverCore: switched off -> taken out of the column", r.hidden == true)
end
-- 3.2.3 (user: "Get rid of the database searchbar now that we have tab")
local toc = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc after Database.lua; the map search bar gone", toc:find("Tracker/Database.lua\r?\nTracker/MapTab.lua") ~= nil
	and not toc:find("MapSearch", 1, true) and io.open(dir .. "/Tracker/MapSearch.lua") == nil)
local config = io.open(dir .. "/Tracker/Config.lua"):read("a")
check("its switch; the bar's switch gone", config:find('"Database tab on the quest log"', 1, true) ~= nil
	and not config:find('"Database search on the world map"', 1, true))
print(pass and "ALL OK" or "SOME FAILED")
