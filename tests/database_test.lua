-- 3.2.1 (user: "Build it on Questie now"): the /ftp db window: the name index, search, favourites, map points,
-- quest sides, and that the window opens and fills without errors (a permissive frame mock).
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

-- a frame / texture mock: any method works; a few remember what they were given
local function mock()
	local o = { shown = true, text = "" }
	return setmetatable(o, { __index = function(t, k)
		if k == "Show" then return function(s) s.shown = true end end
		if k == "Hide" then return function(s) s.shown = false end end
		if k == "IsShown" then return function(s) return s.shown end end
		if k == "SetShown" then return function(s, v) s.shown = v and true or false end end
		if k == "SetText" then return function(s, v) s.text = v end end
		if k == "GetText" then return function(s) return s.text end end
		if k == "GetFont" then return function() return "font", 12, "" end end
		if k == "GetWidth" or k == "GetHeight" then return function() return 500 end end
		if k == "GetFrameLevel" then return function() return 1 end end
		if k == "GetMapID" then return function() return 1429 end end
		if k == "HasFocus" then return function() return false end end
		if k:match("^Create") then return function() return mock() end end
		return function() end
	end })
end

local DB = {
	Npc = {
		[1] = { name = "Defias Bandit", minLevel = 10, maxLevel = 11, spawns = { [12] = { { 50, 50 }, { 51, 52 } } } },
		[2] = { name = "Defias Dockmaster", minLevel = 20, spawns = { [12] = { { 30, 40 } } } },
		[3] = { name = "Marshal Dughan", subName = "Marshal", friendlyToFaction = "A", spawns = { [12] = { { 42, 65 } } },
			questStarts = { 100 } },
		[4] = { name = "Vendor Joe", spawns = { [12] = { { 10, 10 } } } },
	},
	Object = { [10] = { name = "Defias Strongbox", spawns = { [12] = { { 70, 70 } } } },
		[11] = { name = "Copper Vein", spawns = { [12] = { { 20, 20 } } } },
		[12] = { name = "Peacebloom", spawns = { [12] = { { 21, 21 } } } },
		[13] = { name = "Bread French 01", spawns = { [12] = { { 22, 22 } } } },
		[176213] = { name = "Blood of Heroes", spawns = { [12] = { { 23, 23 } } } } },
	Item = {
		[200] = { name = "Defias Gunpowder", npcDrops = { 1 }, objectDrops = { 10 }, vendors = { 4 } },
		[201] = { name = "Red Defias Mask", npcDrops = { 1, 2 } },
		[202] = { name = "Copper Ore", objectDrops = { 11 } },
		[203] = { name = "Peacebloom", objectDrops = { 12 } },
		[12938] = { name = "Blood of Heroes" },
	},
	Quest = {
		[100] = { name = "The Defias Brotherhood", questLevel = 14, requiredLevel = 9, requiredRaces = 77,
			startedBy = { { 3 } }, finishedBy = { { 3 } }, objectives = { { { 1, "Bandits" } } }, objectivesText = { "Kill bandits." } },
		[101] = { name = "Both sides", questLevel = 5, startedBy = { {} }, finishedBy = { {} } },
		[102] = { name = "Horde work", requiredRaces = 178, startedBy = { {} }, finishedBy = { {} } },
	},
}
local lib = {}
for kind, rows in pairs(DB) do
	local ids = {}
	for id in pairs(rows) do ids[#ids + 1] = id end
	table.sort(ids)
	lib[kind] = { GetAllIds = function() return ids end, Get = function(id, field) return rows[id] and rows[id][field] end }
end

local afters = {}
local slash = {}
local ns = { api = {}, onLogin = {}, db = {} }
local wm = mock(); wm.shown = false
wm.ScrollContainer = { Child = mock() }
local env = setmetatable({
	CreateFrame = function() return mock() end,
	UIParent = mock(),
	WorldMapFrame = wm,
	LibQuestieDB = lib,
	GameTooltip = mock(),
	C_Timer = { After = function(_, fn) afters[#afters + 1] = fn end },
	C_QuestLog = { IsQuestFlaggedCompleted = function(id) return id == 101 end },
	UISpecialFrames = {}, tinsert = table.insert,
	DEFAULT_CHAT_FRAME = { AddMessage = function() end },
	ToggleWorldMap = function() wm.shown = true end,
	SlashCmdList = {},
	C_Item = { GetItemIconByID = function(id) return "icon" .. id end },
}, { __index = _G })
env._G = env
ns.api.questieOn = function() return true end
ns.api.questieGet = function(kind, id, field) return lib[kind] and lib[kind].Get(id, field) end
ns.api.questieZoneName = function(area) return area == 12 and "Elwynn Forest" or nil end
ns.api.questieUiMap = function(area) return area == 12 and 1429 or nil end
ns.api.journalProject = function(src, x, y, shown) if src == shown then return x, y end end
ns.api.addSlash = function(name, _, fn) slash[name] = fn end
ns.api.themeKit = { C = setmetatable({}, { __index = function() return { 0.5, 0.5, 0.5 } end }),
	solid = function() return mock() end, gradient = function() end, border = function() end,
	makeButton = function() return mock() end }
assert(loadfile(dir .. "/Tracker/Database.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api

check("/ftp db is a command", slash.db ~= nil)
check("/db is a command", env.SLASH_FTPDATABASE1 == "/db" and env.SlashCmdList.FTPDATABASE ~= nil)
env.SLASH_FTPDATABASE1 = nil; env.SlashCmdList.FTPDATABASE = nil
env.SLASH_PFDB1 = "/db"
check("another addon has /db: we leave it", api.dbAddCommand() == false and env.SLASH_FTPDATABASE1 == nil)
env.SLASH_PFDB1 = nil
check("the index is built (all at once for the test)", api.dbBuildIndex(nil, true) == true)
local r = api.dbSearch("units", "defias")
check("units: 'defias' finds two", #r.ids == 2 and r.mode == "name")
check("units: A to Z", r.ids[1] == 1 and r.ids[2] == 2)
check("items: 'defias' finds two", #api.dbSearch("items", "DEFIAS").ids == 2)
check("objects: one", #api.dbSearch("objects", "defias").ids == 1)
check("quests: one", #api.dbSearch("quests", "defias").ids == 1)
check("two letters: wait for a third", api.dbSearch("units", "de").mode == "short")
check("an ID", api.dbSearch("quests", "10").ids[1] == 100 and #api.dbSearch("quests", "10").ids == 3)
check("#exact ID", #api.dbSearch("quests", "#101").ids == 1)
check("#exact name", #api.dbSearch("units", "#defias bandit").ids == 1)
check("empty: favourites (none yet)", api.dbSearch("units", "").mode == "fav" and #api.dbSearch("units", "").ids == 0)
api.dbToggleFavourite("units", 3, "Marshal Dughan")
check("a favourite shows on the empty search", api.dbSearch("units", "").ids[1] == 3)
api.dbToggleFavourite("units", 3)
check("and goes again", #api.dbSearch("units", "").ids == 0)

check("quest side: Alliance", api.dbQuestSide(100) == "Alliance")
check("quest side: Horde", api.dbQuestSide(102) == "Horde")
check("quest side: both", api.dbQuestSide(101) == nil)

local pts = api.dbPointsFor("units", 1)
check("unit: its spawns on the map (0-1)", #pts == 2 and pts[1][1] == 1429 and pts[1][2] == 0.5)
pts = api.dbPointsFor("items", 200)
local kinds = {}
for _, p in ipairs(pts) do kinds[p[4]] = true end
check("item: dropped, found in and sold by", kinds.unit and kinds.object and kinds.vendor)
pts = api.dbPointsFor("quests", 100)
kinds = {}
for _, p in ipairs(pts) do kinds[p[4]] = (kinds[p[4]] or 0) + 1 end
check("quest: start, end and objectives", kinds.start == 1 and kinds.finish == 1 and kinds.objective == 2)
check("quest: the map opens where it starts", api.dbBestMap(pts) == 1429)
check("show on map: opens the map, pins", api.dbShowOnMap("units", 2) == true and wm.shown and #api.dbPinsShown().points == 1)
api.dbCleanMap()
check("Clean Map: none", #api.dbPinsShown().points == 0)
-- 3.2.1: many things on the map at once; shift-click a pin takes its thing off
check("track a unit", api.dbShowOnMap("units", 1) and #api.dbTracked() == 1 and #api.dbPinsShown().points == 2)
check("and a second thing too", api.dbShowOnMap("units", 2) and #api.dbTracked() == 2 and #api.dbPinsShown().points == 3)
check("the same again: not twice", api.dbShowOnMap("units", 2) and #api.dbTracked() == 2)
check("the row knows it is on the map", api.dbIsTracked("units", 1) and not api.dbIsTracked("units", 3))
local entry = api.dbPinsShown().points[1][7]
api.dbUntrackEntry(entry)
check("shift-click a pin: only its thing goes", #api.dbTracked() == 1 and #api.dbPinsShown().points == 1
	and not api.dbIsTracked("units", 1))
api.dbCleanMap()
-- 3.2.2 (stutter report: 319 ms in combat): in combat the map is not opened, the pins are still added
wm.shown = false
env.InCombatLockdown = function() return true end
check("in combat: pins added, the map stays closed", api.dbShowOnMap("units", 1) and not wm.shown
	and #api.dbPinsShown().points >= 1)
env.InCombatLockdown = nil
api.dbCleanMap()
check("Clean Map: all go", #api.dbTracked() == 0)
api.dbTrackPoints("items:npc", 201, "Red Defias Mask", api.dbPointsFor("units", 1))
check("an item source icon is a thing of its own", #api.dbTracked() == 1)
api.dbCleanMap()

-- 3.2.10: a killed unit's pin: grey, its time under it; ctrl-click
do
	local made, old = {}, api.mapFrameUnder
	local dead, toggled = {}, nil
	api.nodeDead = function(d) return dead[d] end
	api.nodeTimeText = function() return "~4:59" end
	api.farmRouteToggleNode = function(d) toggled = d; return true end
	api.farmRouteSkips = function(d) return d == toggled end
	local cf = env.CreateFrame
	api.mapFrameUnder = function() local f = mock(); f.time, f.data = false, false
		rawset(f, "SetAlpha", function(s, v) s.alpha = v end); made[#made + 1] = f; return f end
	api.dbShowOnMap("units", 1); api.dbShowOnMap("units", 2); api.dbShowOnMap("units", 3); api.dbShowOnMap("units", 4)
	api.dbTrackPoints("x", 1, "x", api.dbPointsFor("units", 1)); api.dbTrackPoints("x", 2, "x", api.dbPointsFor("units", 2))
	local function pinOf(d) for _, f in ipairs(made) do if type(f.data) == "table" and f.data == d then return f end end end
	local p = made[#made]
	local d = p and p.data
	check("a pin made for this test", type(d) == "table" and not p.time)
	dead[d] = 1
	api.dbRebuildPins()
	p = pinOf(d)
	check("killed: the time shows on its pin", p and d.dead == 1 and p.time and p.time.shown and p.time.text == "~4:59")
	dead = {}
	api.dbRebuildPins()
	check("back: no time", d.dead == false and not pinOf(d).time.shown)
	env.IsControlKeyDown = function() return true end
	p = pinOf(d)
	p.count = 1
	p.ftpClick(p, "LeftButton")
	api.dbRebuildPins()
	check("ctrl-click: told to the route, the pin half clear", toggled == d and pinOf(d).alpha == 0.4)
	env.IsControlKeyDown = nil
	api.nodeDead, api.farmRouteToggleNode, api.farmRouteSkips, api.mapFrameUnder = nil, nil, nil, old
	api.dbCleanMap()
end

-- herbs, ores, treasures: a round icon of what they give
check("kinds", api.dbObjectKind("Copper Vein") == "ore" and api.dbObjectKind("Peacebloom") == "herb"
	and api.dbObjectKind("Battered Chest") == "treasure" and api.dbObjectKind("Defias Strongbox") == "treasure"
	and api.dbObjectKind("Bread French 01") == nil)
check("fishing pools", api.dbObjectKind("Oily Blackmouth School") == "fish" and api.dbObjectKind("Floating Wreckage") == "fish")
check("mailbox, forge, anvil", api.dbObjectKind("Mailbox") == "mail" and api.dbObjectKind("Forge") == "forge"
	and api.dbObjectKind("Dwarven Anvil") == "forge")
check("books and tomes", api.dbObjectKind("Old Book") == "book" and api.dbObjectKind("Tome of the Ancients") == "book")
check("barrels and crates", api.dbObjectKind("Barrel of Milk") == "crate" and api.dbObjectKind("Food Crate") == "crate")
check("only whole words", api.dbObjectKind("Ironforge Gryphon") == nil and api.dbObjectKind("Bookshelf") == nil
	and api.dbObjectKind("Schoolhouse Door") == nil)
check("their icons", api.dbObjectIcon("Mailbox"):find("Icons\\Letter", 1, true) ~= nil
	and api.dbObjectIcon("Floating Wreckage"):find("Fish", 1, true) ~= nil)
check("ore: the ore's icon", api.dbObjectIcon("Copper Vein") == "icon202")
check("herb: the herb's icon", api.dbObjectIcon("Peacebloom") == "icon203")
check("no item of that name: a plain chest icon", api.dbObjectIcon("Battered Chest"):find("Icons\\Chest", 1, true) ~= nil)
check("an object named as an item: that item's icon", api.dbObjectIcon("Blood of Heroes") == "icon12938"
	and api.dbPointsFor("objects", 176213)[1][8] == "icon12938")
check("other objects: none", api.dbObjectIcon("Bread French 01") == nil)
check("pins carry the icon", api.dbPointsFor("objects", 11)[1][8] == "icon202" and api.dbPointsFor("objects", 13)[1][8] == nil)

-- the zoom: the pins do not grow with the canvas, only a little
env.C_Map = { GetMapInfo = function(id) return { mapType = ({ [947] = 1, [1414] = 2 })[id] or 3 } end }
check("a zone: full size", api.dbMapFactor(1429) == 1)
check("a continent: smaller", api.dbMapFactor(1414) == 0.7)
check("the world: smaller still", api.dbMapFactor(947) == 0.55)
env.C_Map = nil
check("no zoom info: the old size", api.dbScreenSize(14, 9) == 9)
local sc = wm.ScrollContainer
sc.GetCanvasScale = function() return 0.5 end
sc.GetCanvasZoomPercent = function() return 0 end
check("zoomed out: 10 pixels on screen whatever the canvas scale", api.dbScreenSize(10, 9) * 0.5 == 10)
sc.GetCanvasScale = function() return 4 end
sc.GetCanvasZoomPercent = function() return 1 end
check("fully zoomed in: 8 pixels (0.8x, a little smaller), not 4x", math.abs(api.dbScreenSize(10, 9) * 4 - 8) < 1e-9)
rawset(wm, "GetGlobalPinScale", function() return 2 end)
check("the map's global pin scale counts", math.abs(api.dbScreenSize(10, 9) * 4 - 16) < 1e-9)
rawset(wm, "GetGlobalPinScale", nil)
sc.GetCanvasScale = nil
sc.GetCanvasZoomPercent = function() return 0 end
rawset(wm, "GetEffectiveScale", function() return 1 end)
rawset(sc.Child, "GetEffectiveScale", function() return 3 end)
check("no canvas scale: the effective scales", api.dbScreenSize(10, 9) * 3 == 10)
rawset(wm, "GetEffectiveScale", nil); rawset(sc.Child, "GetEffectiveScale", nil)
sc.GetCanvasScale, sc.GetCanvasZoomPercent = nil, nil

-- clutter: pins of one thing that touch become one pin in their middle
local cl = api.dbClusterPoints({
	{ d = 1, x = 0, y = 0, group = "a" }, { d = 2, x = 4, y = 0, group = "a" }, { d = 3, x = 8, y = 0, group = "a" },
	{ d = 4, x = 100, y = 0, group = "a" }, { d = 5, x = 2, y = 0, group = "b" } }, 10)
check("near pins of one thing: one pin", #cl == 3 and cl[1].n == 3 and math.abs(cl[1].x - 4) < 1e-9)
check("far ones and other things stay apart", cl[2].n == 1 and cl[3].group == "b")
-- zone maps: no merging; pins that touch get smaller, lone pins stay full size
local sh = api.dbShrinkPoints({ { x = 0, y = 0, s = 10 }, { x = 7, y = 0, s = 10 }, { x = 100, y = 0, s = 10 },
	{ x = 300, y = 0, s = 10 }, { x = 301, y = 0, s = 10 } })
check("zone map: touching pins smaller", math.abs(sh[1] - 0.7) < 1e-9 and math.abs(sh[2] - 0.7) < 1e-9)
check("zone map: a lone pin full size", sh[3] == 1)
check("zone map: never below 0.55x", sh[4] == 0.55 and sh[5] == 0.55)
-- the zoom: only sizes change (with the touching-pins sizes worked out again), nothing is drawn again
local okR, errR = pcall(api.dbResizePins)
check("zoom: the pins resize without a redraw", okR or print(errR))
check("item sources", #api.dbItemSources(201).npc == 2 and #api.dbItemSources(201).vendor == 0)
check("main zone", api.dbMainZone("Npc", 1) == "Elwynn Forest")

-- the window: opens, fills and searches without errors
local ok, err = pcall(api.toggleDatabase)
check("the window opens", ok or print(err))
ok, err = pcall(api.dbRefresh)
check("and paints", ok or print(err))

-- "/db Blood of": opens with the text typed in the search box
ok, err = pcall(slash.db, "  Blood of ")
local win = api.dbWindow()
check("/ftp db Blood of: open, with the text typed", ok and win and win:IsShown() and win.box:GetText() == "Blood of" or print(err))
api.openDatabase("Defias")
check("again with other text: still open, the new text", win:IsShown() and win.box:GetText() == "Defias")
api.openDatabase("")
check("no text: the toggle (closes)", not win:IsShown())
local core = io.open(dir .. "/Tracker/Core.lua"):read("a")
check("/ftp passes the rest of the line", core:find('match("^%s*(%S*)%s*(.-)%s*$")', 1, true) ~= nil)
local src = io.open(dir .. "/Tracker/Database.lua"):read("a")
check("/db passes its text", src:find("SlashCmdList.FTPDATABASE = function(msg) api.openDatabase(msg) end", 1, true) ~= nil)

-- 3.3.4 (the picture "Database and map tab"): one colour for each kind, the second line, all kinds in one list, the bar
DB.Npc[2].rank = 4
check("level text", api.dbLevelText(1) == "Level 10-11" and api.dbLevelText(2) == "Rare, level 20" and api.dbLevelText(3) == nil)
check("second lines", api.dbSubText("units", 1) == "Level 10-11, Elwynn Forest" and api.dbSubText("units", 3) == "Elwynn Forest"
	and api.dbSubText("objects", 10) == "Elwynn Forest" and api.dbSubText("quests", 100) == "Starts: Marshal Dughan"
	and api.dbSubText("quests", 101) == "" and api.dbSubText("items", 200) == "")
env.C_Item.GetItemInfoInstant = function(id) return id, "Armor", "Leather", id == 200 and "INVTYPE_CHEST" or "" end
env.INVTYPE_CHEST = "Chest"
check("an item: slot and type; no slot: the type", api.dbSubText("items", 200) == "Chest, Leather" and api.dbSubText("items", 201) == "Leather")
local T = api.dbTint
check("ring colours", select(3, api.dbLook("units", 1)) == T.units and select(3, api.dbLook("units", 2)) == T.rare
	and select(3, api.dbLook("objects", 11)) == T.objects and select(3, api.dbLook("quests", 100)) == T.quests)
local v = api.dbPointsFor("items", 200)
local ring = {}
for _, d in ipairs(v) do ring[d[4]] = api.dbPinColour(d) end
check("the pins have the same colours, vendors green", ring.unit == T.units and ring.object == T.objects and ring.vendor == T.vendor
	and api.dbPinColour(api.dbPointsFor("units", 2)[1]) == T.rare)
local lines = api.dbItemLines(200)
check("where an item comes from", lines[1][2] == "Looted from" and lines[1][3] == "Defias Bandit" and lines[2][2] == "In"
	and lines[2][3] == "Elwynn Forest" and lines[3][2] == "Found in" and lines[4][2] == "Sold by")
check("more than one source", api.dbItemLines(201)[1][3] == "Defias Bandit and 1 more")
check("no source known: it says so", api.dbItemLines(203) and api.dbItemLines(12938)[1][2] == "Where to get it is not known")

api.openDatabase("defias"); win.search()
check("the window opens on All: a heading, then its rows", win.tab == "all" and win.rows[1].head == "units" and win.rows[2].key == "units"
	and win.rows[2].id == 1 and win.rows[4].head == "objects" and win.rows[4].all.text == "Show all 1")
win.tab = "items"; win.paint()
check("one kind: no headings", win.rows[1].key == "items" and not win.rows[1].head and not win.rows[3].shown)
win.box:SetText("dughan"); win.search()
check("nothing in this tab: all kinds", win.tab == "all" and win.rows[2].id == 3)
api.dbToggleFavourite("units", 3); api.dbToggleFavourite("quests", 100)
win.box:SetText(""); win.search()
check("no text: the favourites of all kinds", win.rows[2].id == 3 and win.rows[3].head == "quests" and win.rows[4].id == 100)
api.dbToggleFavourite("units", 3); api.dbToggleFavourite("quests", 100)
win:Hide()

-- the bar with what is on the map (MapTab.lua)
do
	local function frame()
		local f = mock()
		for k, val in pairs({ entry = false, names = false, ftpHover = false, ftpOnClick = false }) do rawset(f, k, val) end
		rawset(f, "GetStringWidth", function(s) return #s.text * 6 end)
		rawset(f, "CreateFontString", function() return frame() end)
		return f
	end
	api.mapFrameUnder = frame
	env.CreateFrame = frame
	assert(loadfile(dir .. "/Tracker/MapTab.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
	wm.ScrollContainer = { Child = mock(), GetWidth = function() return 720 end }
	api.dbCleanMap()
	check("nothing on the map: no bar", api.dbBar() == nil)
	api.dbShowOnMap("units", 1); api.dbShowOnMap("quests", 100)
	local bar, chips = api.dbBar()
	check("two things: the newest first, with their spots", bar.shown and chips[1].name.text == "The Defias Brotherhood"
		and chips[1].sub.text == "Quest start" and chips[2].name.text == "Defias Bandit" and chips[2].sub.text == "2 spots" and not bar.more.shown)
	check("a rare says so", api.dbSpotsText({ key = "units", points = api.dbPointsFor("units", 2) }) == "Rare, 1 spot")
	check("one source of an item", api.dbSpotsText({ key = "items:npc", points = { {}, {} } }) == "Looted from, 2 spots")
	local e = chips[1].entry
	chips[1].x.ftpClick(chips[1].x, "RightButton")
	check("only a left click", #api.dbTracked() == 2)
	chips[1].x.ftpClick(chips[1].x, "LeftButton")
	check("the x takes it off, the other stays", #api.dbTracked() == 1 and not chips[2].shown and chips[1].entry ~= e
		and chips[1].name.text == "Defias Bandit")
	api.dbShowOnMap("units", 2); api.dbShowOnMap("units", 3); api.dbShowOnMap("units", 4); api.dbShowOnMap("quests", 100)
	local n = 0
	for _, c in ipairs(chips) do if c.shown then n = n + 1 end end
	check("no room for all: the rest is counted and named", bar.more.shown and bar.more.text.text == ("+%d more"):format(5 - n)
		and bar.more.names:find("Defias Bandit", 1, true) ~= nil and n >= 2)
	bar.clean.ftpClick(bar.clean, "LeftButton")
	check("Clean Map: the bar goes", #api.dbTracked() == 0 and not bar.shown)
end

api.questieOn = function() return false end
api.dbForget()
check("no Questie: no index", api.dbBuildIndex(nil, true) == false and api.dbSearch("units", "defias").mode == "wait")

print(pass and "ALL OK" or "SOME FAILED")
