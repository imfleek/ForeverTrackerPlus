-- 3.2.10: respawn timers on the unit pins (NodeTimers.lua): which pin, the time, learning it from the GUID, rares,
-- layers, the switch.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local clock = 1700000000
local units = {} -- [unit] = { guid, dead }
local me = { continent = 0, x = 0, y = 0, map = 1436 }
local points = {}
local rebuilt, rank = 0, nil
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
api.playerWorldPos = function() return me end
api.dbPinsShown = function() return { points = points } end
api.minimapWorld = function(_, x, y) return 0, x * 1000, y * 1000 end
api.dbRebuildPins = function() rebuilt = rebuilt + 1 end
api.questieGet = function() return rank end
api.journalNpcId = function(g) return tonumber(g:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")) end
local glowed = 0
local function count(is) for _, d in ipairs(points) do if is(d) then glowed = glowed + 1 end end end
api.dbPinsBack, api.minimapPinsBack = count, count
local env = setmetatable({
	CreateFrame = function()
		return { RegisterEvent = function() end, shown = true, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end,
			IsShown = function(s) return s.shown end, SetScript = function() end }
	end,
	GetServerTime = function() return clock end,
	UnitExists = function(u) return units[u] ~= nil end, UnitGUID = function(u) return units[u] and units[u][1] end,
	UnitIsDead = function(u) return units[u] and units[u][2] or false end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/NodeTimers.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })

local n = 0
local function guid(layer, npc, born)
	n = n + 1
	-- (as the game: every creature has its own made-up server, zone and spawn numbers)
	return ("Creature-0-%d-0-%d-%d-%04X%06X"):format(1000 + n * 37, 5000 + n * 91, npc, n * 7, (n * 7654321) % 16777216)
end
local function P(x, y, npc, style) return { 1436, x, y, style or "unit", "Dust Devil", nil, nil, nil, npc = npc or 832 } end
local a, b, vendor, wolf = P(0.01, 0), P(0.05, 0), P(0, 0, 832, "vendor"), P(0, 0, 99)
points = { vendor, wolf, b, a }

api.nodeKill(guid(7, 832, clock - 900), 832)
check("a kill: the nearest pin of that unit is grey", api.nodeDead(a) and not api.nodeDead(b) and not api.nodeDead(wolf)
	and not api.nodeDead(vendor) and rebuilt == 1)
check("not known yet: a guess of 5 minutes", api.nodeTimeText(a) == "~5:00")
clock = clock + 61
check("it counts down", api.nodeTimeText(a) == "~3:59" and api.nodeTip(a):find("Killed 1:01 ago", 1, true))
check("the tooltip: the time first, then the kill", api.nodeBackText(a) == "~3:59 until it is back (a guess)" and api.nodeTip(a, true) == "Killed 1:01 ago")
api.nodeKill(guid(7, 832, clock - 900), 832)
check("a second kill there: the next pin", api.nodeDead(b) ~= nil)
me.x = 500
api.nodeKill(guid(7, 99, clock - 900), 99)
check("a kill far from its pins: no pin", api.nodeDead(wolf) == nil)
me.x = 0
clock = clock + 240
api.nodeTick()
check("the time is over: that pin is back, the other not yet", not api.nodeDead(a) and api.nodeDead(b) and rebuilt == 3)
check("that pin glows, on both maps", glowed == 2)
clock = clock + 100
api.nodeTick()
check("and the other", not api.nodeDead(b) and next(ns.db.nodeKills) == nil)

-- two units, two pins (user: the second kill reset the first timer)
units = { nameplate1 = { guid(7, 832, 0) }, nameplate2 = { guid(7, 832, 0) }, nameplate3 = { guid(7, 5, 0) } }
api.nodeKill(guid(7, 832, 0), 832)
clock = clock + 30
api.nodeTick(); api.nodeTick()
check("living units of that kind around: still grey", api.nodeTimeText(a) == "~4:30")
api.nodeKill(guid(7, 832, 0), 832)
check("a second kill: its own pin, the first timer runs on", api.nodeTimeText(a) == "~4:30" and api.nodeTimeText(b) == "~5:00")
units = {}
ns.db.nodeKills = {}

-- a rare
rank = 4
me.x = 0
api.nodeKill(guid(7, 99, clock), 99)
clock = clock + 3661
check("a rare: counts up", api.nodeTimeText(wolf) == "+1:01:01" and api.nodeTip(wolf):find("not known", 1, true))
check("a rare: no guess of its time", api.nodeBackText(wolf) == nil)
local before = glowed
units.target = { guid(7, 99, 0) }
api.nodeTick()
check("a living rare near its pin: back, it glows", not api.nodeDead(wolf) and glowed == before + 2)
units = {}
ns.db.nodeKills = {}
-- a rare with a known time: 20 to 40 minutes
ns.rareBack = { [99] = { 1200, 2400 } }
api.nodeKill(guid(7, 99, clock), 99)
clock = clock + 60
check("a rare with a known time: down to the least", api.nodeTimeText(wolf) == "~19:00" and api.nodeBackText(wolf) == "~19:00 until it can be back"
	and api.nodeTip(wolf, true) == "Killed 1:00 ago. It comes back after 20 to 40 minutes")
clock = clock + 1200
check("then: soon", api.nodeDead(wolf) and api.nodeTimeText(wolf) == "soon" and api.nodeBackText(wolf) == "It can be back any time now")
units.target = { guid(7, 99, 0) }
api.nodeTick()
check("seen alive: back at once", not api.nodeDead(wolf))
units = {}
api.nodeKill(guid(7, 99, clock), 99)
clock = clock + 2401
api.nodeTick()
check("after the most: back", not api.nodeDead(wolf))
ns.rareBack = nil
rank = nil
ns.db.nodeKills = {}

-- layers
api.nodeKill(guid(7, 832, 0), 832); api.nodeKill(guid(7, 832, 0), 832)
ns.db.nodeKills["832:1429:1:1"] = clock
before = glowed
api.nodeLayerChanged()
check("layer change: this map's timers go, another map's stay, no glow", not api.nodeDead(a) and not api.nodeDead(b)
	and ns.db.nodeKills["832:1429:1:1"] ~= nil and glowed == before)
check("layer change: the game's event", io.open(dir .. "/Tracker/NodeTimers.lua"):read("a"):find('"SHARD_TRANSFER"', 1, true) ~= nil)
api.nodeKill(guid(7, 832, 0), 832)

api.setNodeTimers(false)
check("switched off: no grey pins", not api.nodeDead(a) and api.nodeTimeText(a) == "" and ns.db.respawnTimers == false)
api.nodeKill(guid(7, 99, clock), 99)
check("switched off: kills are not kept", not next({ ns.db.nodeKills[("99:1436:0:0")] }))
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
