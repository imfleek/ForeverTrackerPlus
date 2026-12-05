-- 3.2.6 (user: "honor costs and pvp mark costs for pvp items"): the honor gear's known costs (PvpCosts.lua) in the
-- vendor costs (VendorCosts.lua) before you open the vendor; what the vendor asked wins once you have.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
api.lootItemInfo = function(id) return { name = "Item" .. id } end
local env = setmetatable({
	CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end,
	C_Item = { GetItemIconByID = function(id) return "icon" .. id end },
}, { __index = _G })
env._G = env
for _, f in ipairs({ "PvpCosts.lua", "VendorCosts.lua" }) do
	assert(loadfile(dir .. "/Tracker/" .. f, "t", env))("ForeverTrackerPlus", { tracker = ns })
end
local P = ns.pvpCosts
local n, rare, epic, weapon = 0, nil, nil, nil
for id, p in pairs(P) do
	n = n + 1
	if p.h and p.k and not p.r and not rare then rare = id end
	if p.up and not epic then epic = id end
	if p.r == 14 and not weapon then weapon = id end
end
check("over 500 honor items known", n > 500)
check("a set piece: honor and marks", rare ~= nil)
check("an upgraded piece: made from a set piece and a seal", epic and P[P[epic].up] and P[epic].s and P[P[epic].s] and P[P[epic].s].h)
check("a rank 14 weapon", weapon ~= nil)
local lines = table.concat(api.vendorCostLines(rare), " / ")
check("tooltip lines: honor, marks and the vendor", lines:find(P[rare].h .. " Honor", 1, true)
	and lines:find(P[rare].n .. " Item" .. P[rare].k, 1, true) and lines:find("Sold by: ", 1, true))
local wl = table.concat(api.vendorCostLines(weapon), " / ")
check("a weapon: the rank it needs", wl:find("Needs PvP rank 14", 1, true) ~= nil)
check("the short line: honor, marks, rank", api.vendorCostShort(weapon):find("rank 14", 1, true) ~= nil
	and api.vendorCostShort(weapon):find(tostring(P[weapon].h), 1, true) ~= nil)
local el = table.concat(api.vendorCostLines(epic), " / ")
check("an upgrade: the piece and the seal", el:find("Upgrade", 1, true) and el:find("Item" .. P[epic].up, 1, true)
	and el:find("Item" .. P[epic].s, 1, true))
check("the faction's vendor", ns.pvpCostVendors.A and ns.pvpCostVendors.H and api.vendorCost(rare).v ~= nil)
ns.db.vendorCosts = { [weapon] = { c = { { n = 999, name = "Honor" } }, v = "Real Vendor" } }
check("the vendor's own price wins, the rank stays", api.vendorCost(weapon).v == "Real Vendor" and api.vendorCost(weapon).r == 14)
check("an item with no cost: nil", api.vendorCost(1) == nil and api.vendorCostLines(1) == nil)
-- 3.2.6 (user: "Add costs for the battleground reputation rewards too"): gold and the standing
api.lootShortCoins = function(c) return ("%dg"):format(math.floor(c / 10000)) end
local wsgA, wsgH, shared = P[19517], P[19513], P[21566]
check("a Warsong Gulch ring: gold, Honored, Silverwing Sentinels", wsgA and wsgA.m == 20000 and wsgA.st == 6
	and wsgA.rep == "Silverwing Sentinels" and wsgA.v == "Illiyana Moonblaze" and not wsgA.tw)
check("its Horde twin: the same price, the Horde faction, marked as a twin", wsgH and wsgH.m == 20000 and wsgH.st == 6
	and wsgH.rep == "Warsong Outriders" and wsgH.tw == 1)
check("an item both factions sell: both names", shared and shared.rep == "Silverwing Sentinels / Warsong Outriders")
local nRep, ab = 0, false
for _, p in pairs(P) do if p.rep then nRep = nRep + 1 end; if p.rep == "The League of Arathor" then ab = true end end
check("over 300 reputation rewards priced, Arathi Basin too", nRep > 300 and ab)
local rl = table.concat(api.vendorCostLines(19517), " / ")
check("tooltip: price, standing and faction, vendor", rl:find("Price: 2g", 1, true) and rl:find("Needs Honored with Silverwing Sentinels", 1, true)
	and rl:find("Sold by: Illiyana Moonblaze", 1, true) and not rl:find("twin", 1, true))
check("a twin says so", table.concat(api.vendorCostLines(19513), " / "):find("twin", 1, true) ~= nil)
check("short line: gold and standing", api.vendorCostShort(19517) == "2g  Honored")
check("no Alterac Valley prices made up", P[19084] == nil)
print(pass and "PASS" or "FAILED")
