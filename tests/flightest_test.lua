-- 3.2: flight times come from RestedXP's flight time list (RXP.FPDB), the bar closes on landing (Helpers.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

-- flight map: slot 1 = here (0,0), slot 2 = (0.3,0.4) [500 yd], slot 3 = (0.6,0.8) [another 500 yd]; route to 3 goes via 2
local P = { [1] = { 0, 0 }, [2] = { 0.3, 0.4 }, [3] = { 0.6, 0.8 } }
local HOPS = { [2] = { { 1, 2 } }, [3] = { { 1, 2 }, { 2, 3 } } }
local hooks, now, taxi, handlers = {}, 0, false, {}
local ns = { api = {}, onLogin = {}, db = {} }
local tip = { lines = {} }
function tip:IsShown() return true end
function tip:AddLine(t) self.lines[#self.lines + 1] = t end
function tip:Show() end
local env = setmetatable({
	CreateFrame = function()
		local function stub() return setmetatable({}, { __index = function() return function() return stub() end end }) end
		local f = {}
		function f:SetScript(k, fn) if k == "OnEvent" then handlers[#handlers + 1] = fn end end
		return setmetatable(f, { __index = function() return function() return stub() end end })
	end,
	C_Timer = { NewTicker = function() return {} end, After = function(_, f) f() end },
	UIParent = {}, StaticPopupDialogs = {}, GameTooltip = tip,
	GetTime = function() return now end,
	UnitOnTaxi = function() return taxi end,
	hooksecurefunc = function(name, fn) if type(name) == "string" then hooks[name] = fn end end,
	TakeTaxiNode = function() end, TaxiNodeOnButtonEnter = function() end,
	NumTaxiNodes = function() return 3 end,
	TaxiNodeName = function(i) return ({ "Here", "Middle", "Far" })[i] end,
	TaxiNodeGetType = function(i) return i == 1 and "CURRENT" or "REACHABLE" end,
	GetNumRoutes = function(i) return HOPS[i] and #HOPS[i] or 0 end,
	TaxiGetNodeSlot = function(i, h, src) local hop = HOPS[i][h]; return src and hop[1] or hop[2] end,
	TaxiNodePosition = function(s) return P[s][1], P[s][2] end,
	GetTaxiMapID = function() return 1414 end,
	CreateVector2D = function(x, y) return { x = x, y = y } end,
	TaxiGetDestX = function(i, h) return 0 end, TaxiGetDestY = function(i, h) return 0 end,
	RXP = { player = { faction = "Alliance" },
		-- node IDs: here 11, middle 12, far 13; Middle listed one way only (far > here is not listed, so legs)
		FPDB = { Alliance = { [12] = { [11] = 40 }, [13] = { [12] = 70 } } },
		flightInfo = { currentFP = 11, nodeHash = { [2] = 12, [3] = 13 } },
		GetFlightHash = function(i, level) if level then return HOPS[i][level][2] end return i end,
		settings = { profile = { showFlightTimers = false } } },
	C_Map = { GetWorldPosFromMapPos = function(_, v)
		return 1, { GetXY = function() return v.x * 1000, v.y * 1000 end } end },
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Helpers.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do pcall(fn) end

local api = ns.api
local rxp = env.RXP
check("listed the other way: RestedXP's time", api.rxpFlightTime(2) == 40)
check("not listed: the legs added up", api.rxpFlightTime(3) == 110)
check("no route: no time", api.rxpFlightTime(1) == nil)

tip.lines = {}
api.flightTipEnter({ GetID = function() return 3 end })
check("map tooltip: RestedXP's time", tip.lines[1] == "Flight time: 1:50" or (tip.lines[1] or ""):find("Flight time:", 1, true) == 1)
env.C_AddOns = { IsAddOnLoaded = function(n) return n == "RXPGuides" end }
tip.lines = {}
api.flightTipEnter({ GetID = function() return 3 end })
check("RXPGuides installed: no flight map line of ours", #tip.lines == 0)
env.C_AddOns = nil

-- a flight: the bar closes on landing even when UnitOnTaxi is still true at PLAYER_CONTROL_GAINED
local after = {}
env.C_Timer.After = function(_, f) after[#after + 1] = f end
hooks.TakeTaxiNode(2)
check("flight started: RestedXP's time kept", api.flightNow() and api.flightNow().total == 40)
taxi = true
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_LOST") end
for _, f in ipairs(after) do f() end
after = {}
now = 40
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_GAINED") end
check("still on the taxi at the event: a recheck is set", #after > 0)
taxi = false
for _, f in ipairs(after) do f() end
check("off the taxi: flight closed", api.flightNow() == nil)
local src = io.open(dir .. "/Tracker/Helpers.lua"):read("a")
check("bar closes in OnUpdate once off the taxi", src:find('UnitOnTaxi and not UnitOnTaxi("player") then api.flightLanded() return end', 1, true) ~= nil)
check("40 s on an 18 s route (too long): not learned", not (ns.db.flightLog and ns.db.flightLog["Here > Middle"]))
env.RXP = nil
check("no RestedXP: no time from its list", api.rxpFlightTime(2) == nil)

-- without RXPGuides: path data estimate, then the learned time
local e2, close2 = api.flightEstimate(2)
check("no path data: map estimate marked about", e2 and math.abs(e2 - 500 / 28) < 0.01 and close2 == false)
tip.lines = {}
api.flightTipEnter({ GetID = function() return 2 end })
check("no RXPGuides: our flight map line, about", (tip.lines[1] or ""):find("about", 1, true) ~= nil)
ns.api.flightNow()
after = {}
now = 100
hooks.TakeTaxiNode(2)
check("no RXPGuides: bar uses our estimate", api.flightNow() and math.abs(api.flightNow().total - 500 / 28) < 0.01)
taxi = true
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_LOST") end
for _, f in ipairs(after) do f() end
after = {}
now = 118
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_GAINED") end
now = 200; taxi = false
for _, f in ipairs(after) do f() end
local log = ns.db.flightLog and ns.db.flightLog["Here > Middle"]
check("landing time is the event's time, not the recheck's", log and math.abs(log.t - 18) < 0.01)
tip.lines = {}
api.flightTipEnter({ GetID = function() return 2 end })
check("learned route: no about", tip.lines[1] and not tip.lines[1]:find("about", 1, true))
-- a flight with ground time counted: not learned
after = {}
now = 300
hooks.TakeTaxiNode(2)
taxi = true
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_LOST") end
for _, f in ipairs(after) do f() end
after = {}
now = 300 + 828
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_GAINED") end
taxi = false
for _, f in ipairs(after) do f() end
check("an 828 s flight on an 18 s route is not learned", math.abs(ns.db.flightLog["Here > Middle"].t - 18) < 0.01)
check("bad old data cleared once", ns.db.flightFix32 == true)

-- druid flight from Moonglade (chat option of Bunthen Plainswind, no TakeTaxiNode)
ns.flightPathYards = ns.flightPathYards or {}
ns.flightPathYards[630022] = 3030
env.UnitGUID = function() return "Creature-0-1-2-3-4-11798-0000" end
env.UnitName = function() return "Bunthen Plainswind" end
after = {}
now = 1000; taxi = false
for _, h in ipairs(handlers) do pcall(h, nil, "GOSSIP_SHOW") end
now = 1005; taxi = true
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_LOST") end
for _, f in ipairs(after) do f() end
local df = api.flightNow()
check("druid flight: bar started to Thunder Bluff", df and df.started and df.to == "Thunder Bluff, Mulgore")
check("druid flight: time from the path data", df and math.abs(df.total - 3030 / 30.3) < 0.01 and df.close)
after = {}
now = 1105
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_GAINED") end
taxi = false
for _, f in ipairs(after) do f() end
check("druid flight: closed and learned", api.flightNow() == nil and ns.db.flightLog["Nighthaven, Moonglade > Thunder Bluff, Mulgore"] ~= nil)
-- another NPC's chat, then a taxi: no druid flight
env.UnitGUID = function() return "Creature-0-1-2-3-4-12345-0000" end
env.UnitName = function() return "Someone" end
for _, h in ipairs(handlers) do pcall(h, nil, "GOSSIP_SHOW") end
taxi = true
for _, h in ipairs(handlers) do pcall(h, nil, "PLAYER_CONTROL_LOST") end
check("other NPC: no flight bar", api.flightNow() == nil)
taxi = false

-- Mount Hyjal: paths to or from Tainted Foothills (node 3242) fly at 48 yd/s
ns.flightPathYards[32420559] = 1849
env.GetTaxiMapID = function() return 1 end
env.C_TaxiMap = { GetAllTaxiNodes = function() return { { slotIndex = 1, nodeID = 3242 }, { slotIndex = 2, nodeID = 559 } } end }
env.GetTime = function() return 5000 end -- a fresh node list
local hy, hyClose = api.flightEstimate(2)
check("Hyjal path: 1849 yd at 48 yd/s (38 s, RestedXP 38 s), + 2 s take-off", hy and math.abs(hy - 1849 / 48 - 2) < 0.01 and hyClose)
-- 3.2.6 (user's flight log): Undercity > Kargath is shorter in Forever; + 2 s take-off and 1 s a stop; a path flown
-- alone teaches its length, also for longer routes over it
ns.flightPathYards[110021], ns.flightPathYards[210070] = 14837, 2593
env.C_TaxiMap = { GetAllTaxiNodes = function() return { { slotIndex = 1, nodeID = 11 }, { slotIndex = 2, nodeID = 21 },
	{ slotIndex = 3, nodeID = 70 } } end }
env.GetTime = function() return 5100 end
local uk = api.flightEstimate(2)
check("Undercity > Kargath: Forever's shorter path, 336 s (was 490)", uk and math.abs(uk - 336) < 0.5)
local uf = api.flightEstimate(3)
check("over Kargath to Flame Crest: both paths, + 2 s, + 1 s for the stop", uf and math.abs(uf - ((10120 + 2593) / 30.3 + 3)) < 0.01)
api.flightLearnPath({ paths = { 210070 }, pathRaw = 2593, pathWait = 0 }, 2 + 0.8 * 2593 / 30.3)
check("a path flown alone: its fix learned", ns.db.flightPathFix[210070] and math.abs(ns.db.flightPathFix[210070].r - 0.8) < 0.001)
uf = api.flightEstimate(3)
check("the longer route over it uses the fix", math.abs(uf - ((10120 + 2593 * 0.8) / 30.3 + 3)) < 0.01)
api.flightLearnPath({ paths = { 210070 }, pathRaw = 2593, pathWait = 0 }, 2 + 0.2 * 2593 / 30.3)
check("a time far off (0.2 of the data): not learned", math.abs(ns.db.flightPathFix[210070].r - 0.8) < 0.001)
api.flightLearnPath({ paths = { 110021, 210070 }, pathRaw = nil }, 300)
check("a route of two paths teaches no path", ns.db.flightPathFix[110021] == nil)
-- 3.2.6 (user: "Add Frequent Flier support"): the Legacy perk makes flights 20% faster
check("no Legacy tree: no perk", api.flightFlier() == 1)
local rank = 1
env.C_Traits = { GetConfigIDByTreeID = function(tree) return tree == 1188 and 77 or nil end,
	GetNodeInfo = function(config, node) return config == 77 and node == 110300 and { activeRank = rank } or nil end }
check("Frequent Flier bought: 1.2", api.flightFlier() == 1.2)
ns.db.flightPathFix = nil
local plain = (10120 / 30.3) + 2
check("with the perk: the flying part 20% shorter", math.abs(api.flightEstimate(2) - (10120 / 30.3 / 1.2 + 2)) < 0.01)
api.flightLearnPath({ paths = { 210070 }, pathRaw = 2593, pathWait = 0, flier = 1.2 }, 2 + 2593 / 30.3 / 1.2)
check("a path flown with the perk: learned without it (no fix needed)", math.abs(ns.db.flightPathFix[210070].r - 1) < 0.001)
ns.db.flightLog = { ["Undercity > Kargath"] = { t = 336, n = 1 } }
check("a learned route time: shown 20% shorter with the perk", math.abs(api.flightTime("Undercity", "Kargath") - 280) < 0.01)
rank = 0
check("perk not bought (rank 0): no change", api.flightFlier() == 1 and api.flightTime("Undercity", "Kargath") == 336
	and math.abs(api.flightEstimate(2) - plain) < 0.01)
env.C_Traits = nil
ns.db.flightLog = nil
ns.db.flightPathFix = nil
env.C_TaxiMap = nil

-- flight log
local log = ns.db.flightHistory
check("flight log: landed flights saved, newest first", type(log) == "table" and #log >= 3 and log[1].to == "Thunder Bluff, Mulgore")
check("flight log: druid flight has our time and the real time", log[1].ours == math.floor(3030 / 30.3 + 0.5) and log[1].real == 100 and log[1].stops == 0)
local bad
for _, e in ipairs(log) do if e.real == 828 then bad = e end end
check("flight log: a time not learned is still logged", bad ~= nil and not bad.learned)
local lines = api.flightLogLines()
check("flight log text: one line per flight", #lines == 4 + #log and lines[5]:find("Thunder Bluff, Mulgore  stops 0  ours 100  rxp -  real 100  diff +0", 1, true) ~= nil)
for i = 1, 60 do api.logFlight({ from = "A", to = "B", guess = 10 }, 10, true) end
check("flight log: keeps the last 50", #ns.db.flightHistory == 50)
ns.db.flightHistoryOff = true
api.logFlight({ from = "C", to = "D" }, 10, true)
check("flight log off: nothing saved", ns.db.flightHistory[1].from == "A")
ns.db.flightHistoryOff = nil
api.logFlight({ from = "Undercity", to = "Flame Crest", paths = { 110021, 210070 }, guess = 390 }, 390, true)
check("flight log: the route's nodes", ns.db.flightHistory[1].path == "11>21>70"
	and api.flightLogLines()[5]:find("path 11>21>70", 1, true) ~= nil)

-- 3.2.4: the new flight bar's texts (route, time left, flown, lands at, how full)
check("short node name: the zone after the comma goes", api.flightShortNode("Orgrimmar, Durotar") == "Orgrimmar")
local saveDate = date
date = function(_, t) return ("T%d"):format(t) end
local r, big, l1, r1, part = api.flightBarTexts({ from = "Orgrimmar, Durotar", to = "Crossroads, The Barrens", total = 100, close = true }, 25, 1000)
check("bar texts: route, flown, lands at, known time, a quarter full", r:find("Orgrimmar", 1, true) and r:find("Crossroads", 1, true)
	and l1:find("flown", 1, true) and r1:find("lands at T1075", 1, true) and r1:find("known time", 1, true) and math.abs(part - 0.25) < 0.001)
local _, _, _, r2 = api.flightBarTexts({ from = "A", to = "B", total = 100 }, 10, 1000)
check("bar texts: estimate when not known", r2:find("estimate", 1, true) ~= nil)
local _, _, _, _, p3 = api.flightBarTexts({ from = "A", to = "B" }, 10, 1000)
check("bar texts: no time known, no fill", p3 == nil)
local _, _, _, _, p4 = api.flightBarTexts({ from = "A", to = "B", total = 10 }, 30, 1000)
check("bar texts: late, full and no more", p4 == 1)
-- 3.2.6 (user): back after a reload, the landing time may be off
local _, _, _, r5, _, w5 = api.flightBarTexts({ from = "A", to = "B", total = 100, close = true, resumed = true, unsure = true }, 10, 1000)
check("bar texts: reloaded, not sure how -> may be off, a warning", r5:find("may be off", 1, true) and not r5:find("known time", 1, true) and w5 == true)
local _, _, _, r8, _, w8 = api.flightBarTexts({ from = "A", to = "B", total = 100, close = true, resumed = true }, 10, 1000)
check("bar texts: reloaded, and the game said how -> no warning", r8:find("known time", 1, true) and w8 == false)
local _, _, _, r6, _, w6 = api.flightBarTexts({ from = "A", to = "B", resumed = true, unsure = true }, 10, 1000)
check("bar texts: reloaded, no time known -> may be off", r6:find("may be off", 1, true) and w6 == true)
local _, _, _, _, _, w7 = api.flightBarTexts({ from = "A", to = "B", total = 100, close = true }, 10, 1000)
check("bar texts: not reloaded -> no warning", w7 == false)
date = saveDate
local hsrc = io.open(dir .. "/Tracker/Helpers.lua"):read("a")
local fb = hsrc:match("local function buildFlightBar%(%)(.-)\nend\n") or hsrc:match("local function buildFlightBar%(%)(.-)\r\nend\r\n") or ""
check("flight bar: no soft shadow", fb ~= "" and not fb:lower():find("shadow", 1, true))
-- 3.2.4: the bar comes back after a reload on the taxi
ns.db.flightNow = { who = env.UnitGUID and env.UnitGUID("player") or (env.UnitName and env.UnitName("player")) or "?",
	flown = 30, from = "Here", to = "Far", total = 100, close = true }
local savedWho = ns.db.flightNow.who
taxi = true
env.time = os.time
api.flightRestore()
local back = api.flightNow()
check("reload on the taxi: the flight comes back, 30 s flown", back and back.to == "Far" and math.abs((env.GetTime() - back.started) - 30) < 2
	and back.total == 100 and back.resumed and ns.db.flightNow ~= nil)
-- time on the loading screen or logged out is not flown: 30 s stays 30 s however long ago it was saved
check("reload: only time in game counts", math.abs((env.GetTime() - back.started) - 30) < 0.01)
taxi = false; api.flightLanded(); taxi = true
-- 3.2.6 (user: "The flight pauses" on a logout; a reload keeps flying through the loading screen)
ns.db.flightNow = { who = savedWho, flown = 30, at = os.time() - 20, from = "Here", to = "Far", total = 100 }
api.flightRestore(true)
check("reload: the loading screen time counts (30 + 20 s), no warning", math.abs((env.GetTime() - api.flightNow().started) - 50) < 1.5
	and not api.flightNow().unsure)
taxi = false; api.flightLanded(); taxi = true
ns.db.flightNow = { who = savedWho, flown = 30, at = os.time() - 600, from = "Here", to = "Far", total = 100 }
api.flightRestore(false)
check("login: the flight paused, logged-out time does not count", math.abs((env.GetTime() - api.flightNow().started) - 30) < 0.01
	and not api.flightNow().unsure)
taxi = false; api.flightLanded(); taxi = true
ns.db.flightNow = { who = savedWho, flown = 30, at = os.time() - 20, from = "Here", to = "Far", total = 100 }
api.flightRestore(nil)
check("the game does not say: a short gap counts, with the warning", math.abs((env.GetTime() - api.flightNow().started) - 50) < 1.5
	and api.flightNow().unsure == true)
taxi = false; api.flightLanded()
check("landed: the kept flight is cleared", api.flightNow() == nil and ns.db.flightNow == nil)
ns.db.flightNow = { who = savedWho, flown = 30, from = "Here", to = "Far", total = 100 }
api.flightRestore()
check("reload on the ground: no flight, cleared", api.flightNow() == nil and ns.db.flightNow == nil)
ns.db.flightNow = { who = "someone else", flown = 30, from = "Here", to = "Far", total = 100 }
taxi = true; api.flightRestore()
check("another character's flight: not shown", api.flightNow() == nil)
ns.db.flightNow = { who = savedWho, flown = 30, at = os.time() - 90000, from = "Here", to = "Far", total = 100 }
api.flightRestore()
check("a flight saved over a day ago: not shown", api.flightNow() == nil)
taxi = false
check("flight bar: you can drag it, and its spot is kept", fb:find('RegisterForDrag("LeftButton")', 1, true)
	and fb:find("f:SetMovable(true)", 1, true) and fb:find("db.flightBarPos = {", 1, true) and fb:find("db.flightBarPos", 1, true))

check("flight bar: its texts are filled when it shows (no empty bar at take-off)",
	fb:find('f:SetScript("OnShow", function(self) self.wait = 0; paint(self) end)', 1, true) ~= nil)

print(pass and "ALL OK" or "SOME FAILED")
