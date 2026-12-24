-- 3.3.4: the luck meter, the farm on the map, buying materials (Tracker/GoldLuck.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local said, owned, kills = {}, {}, { [90] = 6, [91] = 1 }
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
api.lootSources = function(id) return ({ [1] = { { boss = "Edwin", inst = "The Deadmines", key = "Deadmines", npc = 90 }, { boss = "Other", inst = "X", npc = 91 } },
	[2] = { { boss = "New", inst = "X", npc = 92 } }, [3] = { { boss = "Other", inst = "X", npc = 91 } } })[id] end
api.lootDropChance = function(npc) return ({ [90] = 15, [91] = 2.5, [92] = 50 })[npc] end
api.killCount = function(n) return kills[n] or 0 end
api.lootOwned = function(id) return owned[id] end
api.lootGearSheet = function() return { dungeons = { { list = { { "Head", "level", 1 }, { "Neck", "level", 2 } } } } } end
local names, counts = { [10] = "Linen Cloth", [11] = "Coarse Thread", [12] = "Red Dye", [13] = nil }, { [10] = 3 }
local env = setmetatable({ DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end },
	C_Item = { GetItemInfo = function(id) return names[id] end, GetItemCount = function(id) return counts[id] or 0 end } }, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/GoldLuck.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local l = api.luckOf(1)
check("luck: 6 kills at 15%: 62%", l and l.boss == "Edwin" and math.floor(l.share * 100 + 0.5) == 62)
check("luck: 100% drop", api.luckShare(100, 1) == 1 and api.luckShare(50, 0) == 0)
local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end }
api.luckTipLines(tip, 1); check("luck: the tooltip", #lines == 1 and lines[1]:find("Edwin, 6 kills at 15%. 62% of players would have it by now.", 1, true))
api.luckTipLines(tip, 2); check("luck: a boss you never killed: nothing", #lines == 1)
owned[1] = true; api.luckTipLines(tip, 1); check("luck: you have it: nothing", #lines == 1); owned[1] = nil
ns.db.luckTooltip = false; api.luckTipLines(tip, 1); check("luck: switched off", #lines == 1)
ns.db.lootFavourites = { [3] = true }
local rows = api.luckRows()
check("luck list: favourites and suggestions, the worst luck first", #rows == 2 and rows[1].right == "62%" and rows[2].right == "3%" and rows[2].sub:find("your favourite", 1, true))

local shown, route, pin = nil, false, nil
api.dbPointsFor = function(_, npc) return npc == 5 and { {} } or {} end
api.dbShowOnMap = function(k, id) shown = k .. id end
api.farmRouteOn = function() return route end
api.setFarmRoute = function(v) route = v end
api.guideWaypoint = function(m) pin = m end
check("farm on the map: the spawns and the route", api.goldFarmOnMap({ npc = 5 }) and shown == "units5" and route == true)
check("farm on the map: no spawns: the marker", api.goldFarmOnMap({ npc = 6, map = 1429, x = 0.1, y = 0.2, source = "Boar" }) == false and pin == 1429)
check("farm on the map: nothing known: no error", api.goldFarmOnMap({}) == false and api.goldFarmOnMap(true) == false)

local searched
ns.goldVendorReagents = { [11] = true }
local craft = { reagents = { 10, 5, 11, 1, 12, 1 } }
check("materials: no Auctionator: said", not api.goldBuyMaterials(craft) and said[#said]:find("needs the addon", 1, true))
env.Auctionator = { API = { v1 = { MultiSearchExact = function(who, list) searched = who .. ":" .. table.concat(list, ",") end } } }
check("materials: the auction house is closed: said", not api.goldBuyMaterials(craft) and said[#said]:find("open the auction house", 1, true) and not searched)
env.AuctionHouseFrame = { IsShown = function() return true end }
check("materials: what you miss, not what a vendor sells", api.goldBuyMaterials(craft) and searched == "ForeverTrackerPlus:Linen Cloth,Red Dye")
counts[10], counts[12] = 5, 1; searched = nil
check("materials: you have all: no search", not api.goldBuyMaterials(craft) and searched == nil)
api.bringList = function() return { { id = 12, need = 4, have = 1 }, { id = 13, need = 1, have = 0 } } end
check("bring list: searched; a name still loading is said", api.bringBuy() and searched == "ForeverTrackerPlus:Red Dye" and said[#said]:find("1 item names", 1, true))
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
