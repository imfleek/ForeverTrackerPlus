-- 3.2.1 (user: a database search bar on the world map; then "show results as I type", "move the searchbar to the
-- top left corner above World"): where it sits, the list of matches, a click maps one, Enter opens the database.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function mock(kind)
	local o = { shown = true, text = "", scripts = {}, hooks = {}, kids = {}, points = {}, kind = kind or "Frame" }
	return setmetatable(o, { __index = function(t, k)
		if k == "Show" then return function(s) s.shown = true end end
		if k == "Hide" then return function(s) s.shown = false end end
		if k == "IsShown" or k == "IsVisible" then return function(s) return s.shown end end
		if k == "SetText" then return function(s, v) s.text = v end end
		if k == "GetText" then return function(s) return s.text end end
		if k == "SetScript" then return function(s, n, fn) s.scripts[n] = fn end end
		if k == "HookScript" then return function(s, n, fn) s.hooks[n] = fn end end
		if k == "HasFocus" then return function(s) return s.focus end end
		if k == "ClearFocus" then return function(s) s.focus = false end end
		if k == "GetFrameLevel" then return function() return 5 end end
		if k == "SetPoint" then return function(s, p, rel) s.points[#s.points + 1] = { p, rel } end end
		if k == "ClearAllPoints" then return function(s) s.points = {} end end
		if k:match("^Create") then return function() return mock() end end
		return function() end
	end })
end

local map = mock()
map.BorderFrame = mock()
map.NavBar = mock()
local made = {}
local opened, mapped
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	WorldMapFrame = map,
	CreateFrame = function(kind, _, parent)
		local f = mock(kind)
		if kind == "EditBox" then f.Instructions = mock() end
		made[#made + 1] = f
		return f
	end,
	InCombatLockdown = function() return false end,
	GameTooltip = mock(),
	C_Timer = { After = function(_, fn) fn() end },
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/MapSearch.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api
api.openDatabase = function(text) opened = text end
api.dbShowOnMap = function(key, id) mapped = { key, id } end
api.dbBuildIndex = function(fn) if fn then fn() end return true end
local DATA = { units = { 1, 2 }, objects = { 10 }, items = { 200, 201, 202 }, quests = {} }
api.dbSearch = function(key, text)
	if #text < 3 then return { ids = {}, mode = "short" } end
	return { ids = DATA[key], mode = "name" }
end
api.dbRowText = function(key, id) return key .. "#" .. id end

local box = api.mapSearchBox()
check("the bar is made when the map loads (closed; no OnShow hook)", box ~= nil and box.kind == "EditBox")
check("above the World bar, at its left", box.points[1][1] == "BOTTOMLEFT" and box.points[1][2] == map.NavBar)
check("a strata over the map's", api.mapSearchStrata("HIGH") == "DIALOG")

-- the matches: the best of each kind in turn
local found = api.mapSearchMatches("defias")
check("matches: one of each kind in turn", found[1][1] == "units" and found[2][1] == "objects" and found[3][1] == "items"
	and found[4][1] == "units" and found[5][1] == "items")
check("at most 8", #found <= 8)

-- typing shows the list
box.focus = true
box.text = "defias"
box.hooks.OnTextChanged()
local list = api.mapSearchList()
local rows = api.mapSearchRows()
check("as you type: the list shows", list.shown and rows[1].shown and rows[1].name.text == "units#1")
check("the last row: all results", rows[#found + 1].all == true and rows[#found + 1].shown)
rows[3].scripts.OnClick(rows[3])
check("click a match: it goes on the map", mapped and mapped[1] == "items" and mapped[2] == 200 and not list.shown)
box.text = "defias"
box.hooks.OnTextChanged()
rows[#found + 1].scripts.OnClick(rows[#found + 1])
check("click the last row: the database opens", opened == "defias")
opened = nil
box.text = "de"
box.hooks.OnTextChanged()
check("two letters: type more", list.shown and rows[1].name.text == "Type 3 letters or more" and not rows[2].shown)
box.text = ""
box.hooks.OnTextChanged()
check("empty: no list", not list.shown)

box.text = "Blood of"
box.scripts.OnEnterPressed(box)
check("Enter: the database opens with the text", opened == "Blood of")

-- (user: "Beautify the database searchbar dropdown ... not alligned correctly")
local nav = { GetLeft = function() return 50 end }
check("right of the map's portrait", api.mapSearchLeftOffset({ BorderFrame = { PortraitContainer = { GetRight = function() return 100 end } } }, nav) == 54)
check("no portrait: the old place", api.mapSearchLeftOffset({}, nav) == 6)
local _, look, tint = api.mapSearchMark("units", 1)
check("a unit row: a red dot, as its pins", look == "dot" and tint[1] > tint[3])
_, look = api.mapSearchMark("quests", 5)
check("a quest row: the ! icon", look == "plain")
box.focus = true; box.text = "defias"; box.hooks.OnTextChanged()
check("the last row: the line above it shows", rows[#found + 1].line.shown == true and not rows[1].line.shown)

map.NavBar.shown = false
api.applyMapSearch()
check("no World bar: the map's top left", box.points[1][1] == "TOPLEFT" and box.points[1][2] == map)

ns.db.mapSearch = false
api.applyMapSearch()
local holder
for _, f in ipairs(made) do if f.kind == "Frame" and f.scripts.OnUpdate then holder = f end end
check("switched off: hidden", holder and holder.shown == false)

-- the world map loads after we log in: hooked when it is there
local ns2 = { api = {}, onLogin = {}, db = {} }
local env2 = setmetatable({ CreateFrame = env.CreateFrame, InCombatLockdown = env.InCombatLockdown, GameTooltip = mock(),
	C_Timer = env.C_Timer }, { __index = _G })
env2._G = env2
assert(loadfile(dir .. "/Tracker/MapSearch.lua", "t", env2))("ForeverTrackerPlus", { tracker = ns2 })
for _, fn in ipairs(ns2.onLogin) do fn() end
check("no map yet: not hooked", ns2.api.mapSearchHook() == false)
local map2 = mock(); map2.BorderFrame = mock(); map2.NavBar = mock()
env2.WorldMapFrame = map2
check("the map loads: hooked, no OnShow hook", ns2.api.mapSearchHook() == true and map2.hooks.OnShow == nil)
check("and the bar is made", ns2.api.mapSearchBox() ~= nil)

local toc = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc after Database.lua", toc:find("Tracker/Database.lua\r?\nTracker/MapSearch.lua") ~= nil)
check("its switch", io.open(dir .. "/Tracker/Config.lua"):read("a"):find('"Database search on the world map"', 1, true) ~= nil)

-- 3.2.2 (user: "I don't see the database searchbar on worldmap window again"): over OpenMap's art, worked out
-- again when placed (OpenMap raises its art after the bar is made)
check("level: over the map's border", api.mapSearchLevel(map) == 17)
api.journalOpenMap = function() return { ArtTopLevel = function() return 40 end } end
check("level: over OpenMap's art", api.mapSearchLevel(map) == 44)
api.journalOpenMap = nil
print(pass and "ALL OK" or "SOME FAILED")
