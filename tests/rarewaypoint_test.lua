-- 3.2.2 (user: "Add a waypoint on rare mobs ... silver, with a star icon", then "Can it be a fake waypoint? ... both a
-- quest / regular waypoint and a rare waypoint active at same time", picked A): Rares.lua's silver star arrow (far)
-- and the silver star marker on the rare's nameplate (close); the game's waypoint is never touched.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local handlers
local named = {}
local function frame(name)
	local f = { points = {}, scripts = {}, shown = true }
	local m = {
		SetScript = function(self, k, fn) self.scripts[k] = fn; if not name and k == "OnEvent" then handlers = fn end end,
		CreateFontString = function() return frame("fs") end,
		CreateTexture = function() return frame("tex") end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
		IsShown = function(self) return self.shown end,
		SetParent = function(self, p) self.parent = p end, GetParent = function(self) return self.parent end,
		SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
		ClearAllPoints = function(self) self.points = {} end,
		GetPoint = function() return "TOP", nil, "TOP", 10.2, -99.7 end,
		GetFont = function() return "font", 12, "" end, GetFrameLevel = function() return 3 end,
		GetStringWidth = function() return 80 end, GetStringHeight = function() return 12 end,
	}
	if name then named[name] = f end
	return setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
end
local now = 10
local vignettes, plates, units = {}, {}, {}
local touched = false
local turned
local ns = { api = {}, onLogin = {}, db = {} }
-- (idea 1) known spawn spots, as RareSpots.lua makes them
ns.rareSpots = { [1429] = { { 777, "Test Rare", 12, true, { 50005000, 20002000 } } } }
ns.api.zoneLabelFor = function() return nil end
local me = { x = 0, y = 0 }
ns.api.playerWorldPos = function() return { continent = 0, x = me.x, y = me.y } end
ns.api.turnTexture = function(_, a) turned = a end
local markers = 0
ns.api.newRareMarker = function() markers = markers + 1; return frame("rareMarker") end
local env = setmetatable({
	CreateFrame = function(_, name) return frame(name) end, UIParent = frame("UIParent"), GetTime = function() return now end,
	GetPlayerFacing = function() return 0 end,
	C_Map = {
		GetBestMapForUnit = function() return 1429 end, GetMapInfo = function() return { name = "Elwynn Forest" } end,
		GetWorldPosFromMapPos = function(_, v) return 0, { x = v.x * 1000, y = v.y * 1000 } end,
		SetUserWaypoint = function() touched = true end,
		GetPlayerMapPosition = function() return { x = me.x / 1000, y = me.y / 1000 } end,
	},
	C_SuperTrack = setmetatable({}, { __index = function() return function() touched = true end end }),
	UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end },
	CreateVector2D = function(x, y) return { x = x, y = y } end,
	C_VignetteInfo = {
		GetVignettes = function() local l = {} for g in pairs(vignettes) do l[#l + 1] = g end return l end,
		GetVignetteInfo = function(g) return vignettes[g] end,
		GetVignettePosition = function(g) return vignettes[g] and vignettes[g].pos end,
	},
	C_NamePlate = {
		GetNamePlateForUnit = function(u) return plates[u] end,
		GetNamePlates = function() local l = {} for u, p in pairs(plates) do p.namePlateUnitToken = u; l[#l + 1] = p end return l end,
	},
	GetRealZoneText = function() return "Elwynn Forest" end,
	UnitExists = function(u) return units[u] ~= nil end, UnitIsPlayer = function() return false end,
	UnitIsDead = function(u) return units[u] and units[u].dead end,
	UnitClassification = function(u) return units[u] and units[u].class end,
	UnitGUID = function(u) return units[u] and units[u].guid end,
	UnitName = function(u) return units[u] and units[u].name end,
	strsplit = function(sep, s) local out = {} for p in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = p end return table.unpack(out) end,
	wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
	C_Timer = { NewTicker = function() return { Cancel = function() end } end },
	GameTooltip = setmetatable({}, { __index = function() return function() end end }),
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Rares.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
ns.onLogin[1]()
local function fire(e, a) handlers(nil, e, a) end

-- far: the arrow
vignettes.v1 = { atlasName = "VignetteKill", objectGUID = "Creature-0-1-0-5-61-1", name = "Thuros Lightfingers",
	pos = { x = 0, y = 0.3 } }
fire("VIGNETTES_UPDATED")
local arrow = api.rareArrow()
check("a rare on the map: the silver star arrow shows", arrow and arrow.shown and arrow.name.text == "Thuros Lightfingers")
arrow.scripts.OnUpdate(arrow, 1)
check("it shows the yards", arrow.dist.text == "300 yds")
check("it points west (to your left): a quarter turn", turned and math.abs(turned - math.pi / 2) < 0.001)
check("the game's waypoint and super-track are never touched", touched == false)

-- (user: "point to the rare's unit location") it walks: the arrow follows with no event from the game
vignettes.v1.pos = { x = 0.1, y = 0 }
arrow.scripts.OnUpdate(arrow, 1)
check("the rare walks: the arrow follows it", arrow.dist.text == "100 yds" and math.abs(turned) < 0.001)
vignettes.v1.pos = { x = 0, y = 0.3 }

-- close: its nameplate shows, the marker sits on it, the arrow hides
units.nameplate1 = { class = "rare", guid = "Creature-0-1-0-5-61-1", name = "Thuros Lightfingers" }
plates.nameplate1 = frame("plate1")
fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
local mk = named.rareMarker
check("its nameplate: the silver marker on it", api.rarePlateUnit() == "nameplate1" and mk.shown and mk.points[1][2] == plates.nameplate1)
check("and the arrow hides", not arrow.shown)
plates.nameplate1 = nil
fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
check("the nameplate goes: the marker goes, the arrow comes back", api.rarePlateUnit() == nil and arrow.shown)
plates.nameplate1 = nil

-- a nameplate there before the rare was spotted
units.nameplate2 = { class = "elite", guid = "Creature-0-1-0-5-70-1", name = "Not Rare" }
plates.nameplate2 = frame("plate2")
fire("VIGNETTES_UPDATED")
check("a plain elite's nameplate: no marker", api.rarePlateUnit() == nil)
units.nameplate3 = { class = "rare", guid = "Creature-0-1-0-5-61-1", name = "Thuros Lightfingers" }
plates.nameplate3 = frame("plate3")
fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
check("its nameplate comes again: the marker again", api.rarePlateUnit() == "nameplate3")
check("one marker frame, reused", markers == 1)

-- it dies
fire("UNIT_DIED", "Creature-0-1-0-5-61-1")
vignettes.v1 = nil
fire("VIGNETTES_UPDATED")
check("dead: marker and arrow go", api.rarePlateUnit() == nil and not arrow.shown)
plates.nameplate3 = nil

-- a rare spotted while its nameplate is already there: found by one look at the nameplates
units.nameplate5 = { class = "rare", guid = "Creature-0-1-0-5-65-1", name = "Old Vicejaw" }
plates.nameplate5 = frame("plate5")
vignettes.v5 = { atlasName = "VignetteKill", objectGUID = "Creature-0-1-0-5-65-1", name = "Old Vicejaw", pos = { x = 0.1, y = 0.1 } }
fire("VIGNETTES_UPDATED")
check("a new rare's nameplate already there: found", api.rarePlateUnit() == "nameplate5")
plates.nameplate5 = nil
fire("NAME_PLATE_UNIT_REMOVED", "nameplate5")
fire("UNIT_DIED", "Creature-0-1-0-5-65-1")
vignettes.v5 = nil

-- (speed) nameplates of plain mobs do nothing more than a look
units.nameplate6 = { class = "normal", guid = "Creature-0-1-0-5-66-1", name = "Kobold" }
plates.nameplate6 = frame("plate6")
local scans = 0
local gnp = env.C_NamePlate.GetNamePlates
env.C_NamePlate.GetNamePlates = function() scans = scans + 1 return gnp() end
for _ = 1, 20 do fire("NAME_PLATE_UNIT_ADDED", "nameplate6") end
check("(speed) plain nameplates: no look at all the nameplates", scans == 0)
plates.nameplate6 = nil

-- right-click hides the arrow for that rare
vignettes.v2 = { atlasName = "VignetteKill", objectGUID = "Creature-0-1-0-5-62-1", name = "Mother Fang", pos = { x = 0.2, y = 0 } }
fire("VIGNETTES_UPDATED")
check("a new rare: the arrow", arrow.shown and arrow.name.text == "Mother Fang")
arrow.scripts.OnClick(arrow, "RightButton")
fire("VIGNETTES_UPDATED")
check("right-click: hidden for that rare", not arrow.shown)

-- shift-drag saves its place
arrow.scripts.OnDragStop(arrow)
check("moved: its place is saved", ns.db.rareArrowPos and ns.db.rareArrowPos[1] == "TOP" and ns.db.rareArrowPos[2] == 10)

-- (user: "not the spawn location") a rare with no vignette: where you last saw it, never a spawn spot
local function entry777() for _, e in ipairs(api.raresSpotted()) do if e.r.npcId == 777 then return e.r end end end
vignettes.v2 = nil
fire("VIGNETTES_UPDATED")
me.x, me.y = 210, 210
units.target = { class = "rareelite", guid = "Creature-0-1-0-5-777-1", name = "Test Rare" }
fire("PLAYER_TARGET_CHANGED")
local tr = entry777()
check("seen with no vignette: the place is yours, not a spawn spot", tr and not tr.live and math.abs(tr.x - 0.21) < 1e-9)
check("beside it: no arrow to your own feet", not arrow.shown)
me.x = 260
api.refreshRares()
check("still your target: its place moves with you", math.abs(entry777().x - 0.26) < 1e-9 and not arrow.shown)
units.target = nil
me.x = 360
api.refreshRares()
arrow.scripts.OnUpdate(arrow, 1)
check("out of sight: the arrow to where you last saw it", arrow.shown and arrow.dist.text == "100 yds" and arrow.name.text:find("(last seen)", 1, true) ~= nil)
vignettes.v7 = { atlasName = "VignetteKill", objectGUID = "Creature-0-1-0-5-777-1", name = "Test Rare", pos = { x = 0.56, y = 0.21 } }
fire("VIGNETTES_UPDATED")
arrow.scripts.OnUpdate(arrow, 1)
check("its vignette comes: its true place", arrow.dist.text == "200 yds" and arrow.name.text == "Test Rare")
vignettes.v7 = nil
fire("VIGNETTES_UPDATED")
check("the vignette goes: the arrow goes", not arrow.shown)
units.target = { class = "rareelite", guid = "Creature-0-1-0-5-777-1", name = "Test Rare" }
fire("PLAYER_TARGET_CHANGED")
api.refreshRares()
check("seen again: listed with a new place", entry777() and not entry777().gone and math.abs(entry777().x - 0.36) < 1e-9)
units.target.dead = true
api.refreshRares()
check("dead target: off the list", entry777() == nil)
units.target = nil
me.x, me.y = 0, 0
check("known rares of the zone", #api.rareKnownHere(1429) == 1 and api.rareKnownHere(1411) == nil)
check("the data file credits HandyNotes_RaresTreasuresForever", io.open(dir .. "/Tracker/RareSpots.lua"):read("a"):find("HandyNotes_RaresTreasuresForever", 1, true) ~= nil)

do
	local src, bad = io.open(dir .. "/Tracker/RareSpots.lua"):read("a"), nil
	for _, id in ipairs({ 14464, 14461, 14454, 14457 }) do bad = bad or src:find("{ " .. id .. ",", 1, true) end
	check("bosses not in the game yet are not listed", not bad)
end
do -- RareMore.lua: more spots go into the rows there are, new rares get a row, known respawn times
	local data = { tracker = {} }
	assert(loadfile(dir .. "/Tracker/RareSpots.lua"))("ForeverTrackerPlus", data)
	local before = 0
	for _, r in ipairs(data.tracker.rareSpots[1411]) do before = before + #r[5] end
	assert(loadfile(dir .. "/Tracker/RareMore.lua"))("ForeverTrackerPlus", data)
	local after, raluk, bad = 0, nil, nil
	for _, r in ipairs(data.tracker.rareSpots[1411]) do after = after + #r[5]; if r[1] == 208124 then raluk = r end end
	check("more rare spots: in the rows there are", after > before and raluk and raluk[2] == "Raluk" and #raluk[5] == 1)
	for _, list in pairs(data.tracker.rareSpots) do
		for _, r in ipairs(list) do
			if r[1] == 14464 or r[1] == 14461 or r[1] == 14454 or r[1] == 14457 then bad = r[2] end
			for _, spot in ipairs(r[5]) do if math.type and math.type(spot) == "float" or spot % 10000 > 9999 or spot < 0 or spot >= 100000000 then bad = r[2] end end
		end
	end
	check("every spot is on the map, no rare that is not in the game", bad == nil)
	local n = 0
	for _, t in pairs(data.tracker.rareBack) do n = n + 1; if not (t[1] >= 60 and t[2] > t[1] and t[2] <= 4 * 3600) then bad = "time" end end
	check("respawn times of rares: least below most", n >= 30 and bad == nil)
end

-- the switch
vignettes.v3 = { atlasName = "VignetteKill", objectGUID = "Creature-0-1-0-5-63-1", name = "Gruff", pos = { x = 0.4, y = 0 } }
fire("VIGNETTES_UPDATED")
check("another rare: the arrow", arrow.shown and arrow.name.text == "Gruff")
api.setRareWaypoint(false)
check("switch off: hidden", not arrow.shown)
api.setRareWaypoint(true)
check("switch on: back", arrow.shown)
check("still never touched the game's waypoint", touched == false)

local marker = io.open(dir .. "/Tracker/WorldMarker.lua"):read("a")
check("marker: the silver star look", marker:find('TEX .. "SilverStar"', 1, true) ~= nil and marker:find("m.star:SetShown(rare)", 1, true) ~= nil)
check("marker: a frame for the rare's nameplate", marker:find("function api.newRareMarker()", 1, true) ~= nil)
check("its switch", io.open(dir .. "/Tracker/Config.lua"):read("a"):find('"Waypoint to rares"', 1, true) ~= nil)
print(pass and "ALL OK" or "SOME FAILED")
