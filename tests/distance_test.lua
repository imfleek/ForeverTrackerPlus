-- Distance and direction after quest titles: "120 yds" and a gold arrow turned towards the quest (ZoneSort.lua
-- api.playerWorldPos / api.questDirection; Extras.lua attachDistance / refreshDistances).
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local function near(a, b) return a and b and math.abs(a - b) < 1e-6 end

-- ZoneSort: where the player and the quest are (world yards; x runs north, y west)
local maps = { [1] = { name = "Kalimdor" }, [71] = { name = "Tanaris", parentMapID = 1 } }
_G.C_Map = {
	GetBestMapForUnit = function() return 71 end,
	GetMapInfo = function(id) return maps[id] end,
	GetMapChildrenInfo = function() return {} end,
	-- map 71: x 0..1 -> world north 1000..0, y 0..1 -> world west 1000..0
	GetWorldPosFromMapPos = function(_, v) return 1, { x = 1000 - v.y * 1000, y = 1000 - v.x * 1000 } end,
	GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end, -- world (500, 500)
}
_G.CreateVector2D = function(x, y) return { x = x, y = y } end
_G.IsInInstance = function() return false end
_G.GetTime = function() return 0 end
_G.CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
_G.hooksecurefunc = function() end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
local waypoint
_G.C_QuestLog = { GetNextWaypoint = function() if waypoint then return 71, waypoint[1], waypoint[2] end end }
local api = {}
local ns = { api = api, onLogin = {}, db = { zoneSort = true, enabled = true } }
assert(loadfile(dir .. "/Tracker/ZoneSort.lua"))("x", { tracker = ns })

local me = api.playerWorldPos()
check("the player's world position", me and me.continent == 1 and near(me.x, 500) and near(me.y, 500))
waypoint = { 0.5, 0.38 } -- 120 yards north
local yards, angle = api.questDirection(5, me)
check("120 yards to the quest's waypoint", near(yards, 120))
check("north: angle 0", near(angle, 0))
waypoint = { 0.38, 0.5 } -- 120 yards west
yards, angle = api.questDirection(5, me)
check("west: a quarter turn left (as GetPlayerFacing counts)", near(angle, math.pi / 2))
-- Questie's nearest spawn comes first
api.questiePoints = function() return { { 440, 50, 30 }, { 440, 50, 90 } } end
api.questieUiMap = function() return 71 end
yards = api.questDirection(5, me)
check("Questie's nearest spawn, not the waypoint", near(yards, 200))
api.questiePoints = nil
waypoint = nil
-- R106-40: the last place is kept 60 s, so this is read after that
_G.GetTime = function() return 61 end
check("nowhere known (for over 60 s): nothing", api.questDirection(5, me) == nil)
_G.GetTime = function() return 0 end
-- R106-15: a quest in this zone without Questie: its marker on the player's map (the game's next waypoint is only for
-- quests in another zone), so the arrow has a direction
_G.C_QuestLog.GetQuestsOnMap = function(map) return map == 71 and { { questID = 5, x = 0.62, y = 0.5 } } or {} end
local here = api.playerWorldPos()
yards, angle = api.questDirection(5, here)
check("the quest's map marker: 120 yards east, an arrow (a quarter turn right)", near(yards, 120) and near(angle, -math.pi / 2))
_G.C_QuestLog.GetQuestsOnMap = nil
_G.C_QuestLog.GetNextWaypointForMap = function(id, map) if id == 5 and map == 71 then return 0.5, 0.62 end end
yards, angle = api.questDirection(5, api.playerWorldPos())
check("else the game's waypoint on this map (120 yards south)", near(yards, 120) and near(math.abs(angle), math.pi))
_G.C_QuestLog.GetNextWaypointForMap = nil
-- 3.3.4 (user: no arrows on the list): a quest Questie does not know, in another zone: the marker on that zone's map
do
	local reads, continent2 = 0, 1
	_G.GetTime = function() return 200 end
	local oldPos = _G.C_Map.GetWorldPosFromMapPos
	_G.C_Map.GetWorldPosFromMapPos = function(map, v) local c, p = oldPos(map, v); if map == 83 then return continent2, { x = p.x + 1000, y = p.y } end return c, p end
	_G.C_Map.GetMapChildrenInfo = function() return { { name = "Winterspring", mapID = 83 } } end
	api.questieZone = function(id) return id == 9 and "Winterspring" or "Nowhere" end
	_G.C_QuestLog.GetQuestsOnMap = function(map) if map == 83 then reads = reads + 1; return { { questID = 9, x = 0.5, y = 0.5 } } end return {} end
	local y, a = api.questDirection(9, api.playerWorldPos())
	check("another zone's quest: its marker there, 1000 yards north", near(y, 1000) and near(a, 0))
	api.questDirection(9, api.playerWorldPos())
	check("that zone's map read once in 10 s", reads == 1)
	check("a zone the game has no map of: nothing, no error", api.questDirection(10, api.playerWorldPos()) == nil)
	check("the report says it", api.questPlaceReport(9, me):find("zone Winterspring", 1, true) and api.questPlaceReport(9, me):find("marker yes", 1, true))
	continent2 = 0
	_G.GetTime = function() return 300 end
	check("on another continent: nothing", api.questDirection(9, api.playerWorldPos()) == nil)
	_G.C_Map.GetWorldPosFromMapPos, api.questieZone, _G.C_QuestLog.GetQuestsOnMap = oldPos, nil, nil
	_G.GetTime = function() return 0 end
end
_G.IsInInstance = function() return true, "party" end
_G.GetInstanceInfo = function() return "Zul'Farrak" end
check("inside an instance: no position", api.playerWorldPos() == nil)
_G.IsInInstance = function() return false end
_G.C_Map.GetPlayerMapPosition = function() return nil end
check("no map position: no guess", api.playerWorldPos() == nil)

-- Extras: the ring with the yards in it (3.3.4: "Distance sits in the arrow"), all rings in one column
local src = io.open(dir .. "/Tracker/Extras.lua"):read("a")
local body = src:match("(local DIR_ARROW = .-\napi%.refreshQuestDistances = refreshDistances\n)")
check("distance code found in Extras.lua", body ~= nil)
local function region()
	local r = { shown = false, points = {} }
	for _, k in ipairs({ "SetJustifyH", "SetShadowOffset", "SetShadowColor", "SetTextColor", "SetVertexColor" }) do
		r[k] = function() end
	end
	function r:SetFont(_, size) self.size = size end
	function r:SetSize(w, h) self.w, self.h = w, h end
	function r:SetAlpha(a) self.alpha = a end
	function r:SetTexture(t) self.texture = t end
	function r:GetTexture() return self.texture end
	-- (as the game: text before a font is an error, which stopped the whole quest list)
	function r:SetText(t) if not self.size and t ~= nil and t ~= "" then error("FontString:SetText(): Font not set") end self.text = t end
	function r:IsVisible() return true end
	function r:IsShown() return self.shown end
	function r:ClearAllPoints() self.points = {} end
	function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
	function r:SetRotation(a) self.usedSetRotation = true end
	function r:SetTexCoord(...) self.coords = { ... } end
	function r:SetShown(v) self.shown = v and true or false end
	function r:Show() self.shown = true end
	function r:Hide() self.shown = false end
	return r
end
local parent = { CreateFontString = function() return region() end, CreateTexture = function() return region() end }
local facing, clock = 0, 0
local db = { questDistance = true }
local where = {}
local place = { continent = 1, x = 0, y = 0 }
local env = setmetatable({ db = db, api = { playerWorldPos = function() return place end,
	questDirection = function(id) local w = where[id]; if w then return w[1], w[2] end end },
	ADDON = "ForeverTrackerPlus", isSecret = function() return false end, TAG_ID = { raid = 62, dungeon = 81 },
	GetTime = function() return clock end, GetPlayerFacing = function() return facing end },
	{ __index = _G })
local chunk = load(body .. "\nreturn attachDistance, refreshDistances, distanceText, distanceReserve, ringText", "x", "t", env)
local attach, refresh, text, reserve, short = chunk()
local X = env.api
check("yards as \"120 yds\"", text(120.4) == "120 yds" and text(1530) == "1.5k yds")
check("in the ring: short", short(340.2) == "340" and short(1530) == "1.5k" and short(12300) == "12k")
check("room kept: from the column's middle to both sides", reserve("font", 12, "") == X.distanceColumnMiddle(12) + X.distanceRingReach(12) + 2)

local function title(id, size)
	local fs = region()
	function fs:GetParent() return parent end
	function fs:GetFont() return "font", size or 12, "" end
	fs.qtsReserve = reserve("font", size or 12, "")
	return fs
end
local fs = title()
where[77] = { 120, math.pi / 2 }
attach(fs, 77)
local w = fs.qtsDistance
check("the gold ring arrow", w.arrow.texture:find("Textures\\arrow_gold", 1, true) ~= nil)
check("the yards in the ring's middle", w.text.points[1][1] == "CENTER" and w.text.points[1][2] == w.arrow and w.text.points[1][5] == 0)
-- the column: the middle of every ring is columnMiddle left of the list's right edge, whatever the title's width
check("the ring in its column", w.arrow.points[1][1] == "CENTER" and w.arrow.points[1][3] == "TOPRIGHT"
	and w.arrow.points[1][4] == 4 + fs.qtsReserve - X.distanceColumnMiddle(12))
refresh(true)
check("shows 120", w.text.shown and w.text.text == "120")
check("a row says no \"yds\" (the card does)", not w.unit.shown)
check("facing north, quest west: the arrow turned a quarter left", w.arrow.shown and near(w.arrow.qtsAngle, math.pi / 2))
facing = math.pi / 2
refresh(false)
check("turned to face it: the arrow points ahead", near(w.arrow.qtsAngle, 0))
facing = nil
refresh(false)
check("no facing (restricted): the arrow points the map's way (north up)", w.text.shown and w.arrow.shown and near(w.arrow.qtsAngle, math.pi / 2))
facing = 0
where[77] = { 300, nil }
refresh(true)
check("only the game's distance: a plain ring, no arrow", w.text.text == "300" and w.plain.shown and not w.arrow.shown)
where[77] = nil
refresh(true)
check("unknown: nothing", not w.text.shown and not w.arrow.shown and not w.plain.shown and not w.disc.shown)
db.questDistance = false
attach(fs, 77)
check("switched off: hidden", not w.text.shown and not w.arrow.shown)

-- the card: a big ring where the card puts it, with "yds" under the number
db.questDistance = true
where[80] = { 120, 0 }
local big = title()
big.qtsRing = { 50, -40 }
attach(big, 80)
refresh(true)
local bw = big.qtsDistance
check("the card's ring: bigger, at the card's place, \"yds\" under the number", bw.arrow.w > w.arrow.w
	and bw.arrow.points[1][4] == 50 and bw.arrow.points[1][5] == -40 and bw.unit.shown and bw.unit.text == "yds"
	and bw.unit.points[1][5] < bw.text.points[1][5])

for _, name in ipairs({ "arrow_gold", "TrailRing", "CircleHD" }) do
	local f = io.open(dir .. "/Textures/" .. name .. ".tga", "rb")
	check("Textures/" .. name .. ".tga exists", f ~= nil)
	if f then f:close() end
end

-- R106-17: the arrow file cannot be loaded (added since the game started): the game's minimap arrow instead
local parent3 = { CreateFontString = function() return region() end, CreateTexture = function()
	local t = region()
	function t:SetTexture(path) self.texture = path; return not path:find("arrow_gold", 1, true) end
	return t
end }
local fs3 = title()
function fs3:GetParent() return parent3 end
attach(fs3, 99)
check("arrow_gold.tga not found: the game's minimap arrow", fs3.qtsDistance.arrow.texture == [[Interface\Minimap\MinimapArrow]]
	and fs3.qtsDistance.arrowFallback)

-- R106-18: the arrow is turned by its texture coordinates, never SetRotation (it left the arrow blank in Forever)
check("never SetRotation", not w.arrow.usedSetRotation)
local turn = load(body .. "\nreturn turnTexture", "x", "t", env)()
local t = region()
turn(t, 0)
local c0 = t.coords
check("not turned: the whole image, upright", near(c0[1], 0) and near(c0[2], 0) and near(c0[3], 0) and near(c0[4], 1)
	and near(c0[5], 1) and near(c0[6], 0) and near(c0[7], 1) and near(c0[8], 1))
turn(t, math.pi / 2)
local c = t.coords
-- a quarter turn left: the quad's top-left shows the image's top-right, its bottom-left the image's top-left
check("a quarter turn left: the tip points left", near(c[1], 1) and near(c[2], 0) and near(c[3], 0) and near(c[4], 0)
	and near(c[5], 1) and near(c[6], 1) and near(c[7], 0) and near(c[8], 1))

-- R106-20: "Arrow size" and "Arrow opacity" sliders
where[77] = { 120, 0 }
local fs4 = title()
attach(fs4, 77)
local full = fs4.qtsDistance.arrow.w
check("100 %: fully opaque", fs4.qtsDistance.arrow.alpha == 1)
db.distArrowScale, db.distArrowAlpha = 1.5, 0.4
fs4.qtsReserve = reserve("font", 12, "")
attach(fs4, 77)
check("150 %, 40 % opacity: the ring half as large again and see-through", math.abs(fs4.qtsDistance.arrow.w - full * 1.5) <= 1
	and math.abs(fs4.qtsDistance.arrow.alpha - 0.4) < 1e-9)
check("150 %: the room grows with it, so it never lies over the title", reserve("font", 12, "") >= fs4.qtsDistance.arrow.w * 0.9)
db.distArrowScale, db.distArrowAlpha = 5, 0
attach(fs4, 77)
check("kept within 50-200 % and 10-100 %", math.abs(fs4.qtsDistance.arrow.w - full * 2) <= 1 and math.abs(fs4.qtsDistance.arrow.alpha - 0.1) < 1e-9)
db.distArrowScale, db.distArrowAlpha = nil, nil
local cfg = io.open(dir .. "/Tracker/Config.lua"):read("a")
check("/qt sliders: Arrow size 50-200 %, Arrow opacity 10-100 %", cfg:find('percent("Arrow size", 50, 200', 1, true) ~= nil
	and cfg:find('percent("Arrow opacity", 10, 100', 1, true) ~= nil)

-- R106-63: "Show distance" and "Show arrow"
local fs7 = title()
where[79] = { 120, 0 }
db.distanceText = false
attach(fs7, 79)
refresh(true)
check("distance hidden: no yards, the arrow stays", not fs7.qtsDistance.text.shown and fs7.qtsDistance.arrow.shown)
db.distanceText, db.distanceArrow = true, false
attach(fs7, 79)
refresh(true)
check("arrow hidden: the yards in a plain ring", fs7.qtsDistance.text.shown and fs7.qtsDistance.plain.shown and not fs7.qtsDistance.arrow.shown)
db.distanceText, db.distanceArrow = nil, nil
check("the two options in Quest titles", cfg:find('check("Show distance"', 1, true) ~= nil
	and cfg:find('check("Show arrow"', 1, true) ~= nil)

-- 3.3.4: the nearest quest: the card moves only when another quest is clearly nearer
X.trail = {}
_G.C_QuestLog.GetNumQuestLogEntries = function() return 2 end
_G.C_QuestLog.GetInfo = function(i) return { questID = i } end
local want = { [1] = true, [2] = true }
local function lead(a, b) clock = clock + 2; where[1], where[2] = { a, 0 }, { b, 0 }; return X.nearestQuest(want) end
check("the nearest quest", lead(100, 200) == 1)
check("a little nearer: the card stays", lead(100, 90) == 1)
check("30 % nearer but only a few yards: it stays", lead(30, 5) == 1)
check("clearly nearer: it moves", lead(200, 100) == 2)
check("and does not jump back", lead(95, 100) == 2)
want = { [1] = true }
check("its zone folded: the other quest", X.nearestQuest(want) == 1)
want = { [1] = true, [2] = true }
place = nil
check("no position for a moment: it stays", X.nearestQuest(want) == 1)
clock = clock + 10
check("longer (a dungeon): no card", X.nearestQuest(want) == nil)
db.nearCard = false
check("the switch", not X.nearCardOn())
print(pass and "PASS" or "FAILED")
