-- 3.2.2 (user picked idea 8): tracked Legacy steps with their place (Own/Legacy.lua, Tracker/LegacySpots.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local map = 1411
local wp
local ns = { api = {}, onLogin = {}, db = { legacyTracked = { ["Tester-Realm"] = { 728 } } } }
ns.api.guideWaypoint = function(m, x, y, label) wp = { m, x, y, label } end
local crit = { { "Valley of Trials", 822 }, { "Sen'jin Village", 823 }, { "Somewhere else", 1 } }
local env = setmetatable({
	CreateFrame = function()
		return setmetatable({}, { __index = function() return function() end end })
	end,
	UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end,
	GetAchievementInfo = function(id) return id, "Explore Durotar", 0, false, 0, 0, 0, "Explore Durotar", 0, 1 end,
	GetAchievementNumCriteria = function() return #crit end,
	GetAchievementCriteriaInfo = function(_, k) local c = crit[k]; return c[1], 0, false, 0, 0, nil, 0, 0, "", c[2] end,
	C_Map = { GetBestMapForUnit = function() return map end },
	IsShiftKeyDown = function() return false end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/LegacySpots.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
assert(loadfile(dir .. "/Tracker/Own/Legacy.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api

local s = api.legacySpotOf(728, 822)
check("a step's place from LegacyForever's data", s and s.map == 1411 and math.abs(s.x - 0.444) < 1e-9 and math.abs(s.y - 0.670) < 1e-9)
check("a step with no place: none", api.legacySpotOf(728, 1) == nil)
local a = api.ownLegacy()[1]
check("in Durotar: its steps say (here), with their place", a.lines[1].text:find("(here)", 1, true) and a.lines[1].spot
	and not a.lines[3].spot)
crit = { { "Somewhere else", 1 }, { "Valley of Trials", 822 } }
map = 1412
a = api.ownLegacy()[1]
check("in another zone: no (here), the order kept", a.lines[1].text == "Somewhere else" and not a.lines[2].text:find("here", 1, true))
map = 1411
a = api.ownLegacy()[1]
check("back in Durotar: its step comes first", a.lines[1].text:find("Valley of Trials", 1, true) ~= nil)
local b = api.ownLegacyClicker({}, {}, a, a.lines[1].spot)
api.ownLegacyClick(b, "LeftButton")
check("a click on the step: a waypoint to it", wp and wp[1] == 1411 and math.abs(wp[2] - 0.444) < 1e-9)
check("credits LegacyForever (GPL-3.0-or-later)", io.open(dir .. "/Tracker/LegacySpots.lua"):read("a"):find("cjber", 1, true) ~= nil)
print(pass and "ALL OK" or "SOME FAILED")
