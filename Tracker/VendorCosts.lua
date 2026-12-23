-- ForeverTrackerPlus 3.2.6: what vendors ask for their items (user: "Add item's honor, gold, or mark costs to PVP." and
-- "Add Vender buy prices and items required to Reputations."). No addon data has WoW Forever's honor costs or
-- quartermaster prices, so the game tells us: when you open a vendor (MERCHANT_SHOW / MERCHANT_UPDATE), each item's
-- price in money and its other costs (honor, marks, tokens, items) are written down. The honor gear's costs are also
-- known before that (PvpCosts.lua). The loot journal shows them
-- (LootWindow.lua) on its PvP and Reputation pages and in item tooltips.
-- db.vendorCosts[itemID] = { m = copper, q = stack size, c = { { n = count, id = item ID or nil, name, icon } },
--   v = vendor name, at = time() } (account-wide: any character's visit counts)
-- CONSTRAINT: the merchant APIs are old globals (and C_MerchantFrame): each is checked and called in a pcall; a secret
-- value is never used.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function g(name) local fn = rawget(_G, name); return type(fn) == "function" and fn or nil end
local function clean(v) if v == nil or isSecret(v) then return nil end return v end
local function idOf(link) return type(link) == "string" and not isSecret(link) and tonumber(link:match("item:(%d+)")) or nil end
local function costs()
	if not ns.db then return {} end
	ns.db.vendorCosts = type(ns.db.vendorCosts) == "table" and ns.db.vendorCosts or {}
	return ns.db.vendorCosts
end

-- one merchant slot: price (copper), stack size, has other costs
local function slotInfo(i)
	local CM = rawget(_G, "C_MerchantFrame")
	if type(CM) == "table" and type(CM.GetItemInfo) == "function" then
		local ok, t = pcall(CM.GetItemInfo, i)
		if ok and type(t) == "table" then
			return clean(t.price), clean(t.stackCount), clean(t.hasExtendedCost)
		end
	end
	local fn = g("GetMerchantItemInfo")
	if not fn then return nil end
	local ok, _, _, price, quantity, _, _, _, extended = pcall(fn, i)
	if not ok then return nil end
	return clean(price), clean(quantity), clean(extended)
end

local function scan()
	local num, linkFn = g("GetMerchantNumItems"), g("GetMerchantItemLink")
	if not (num and linkFn) then return 0 end
	local okN, n = pcall(num)
	n = okN and clean(n)
	if type(n) ~= "number" then return 0 end
	local vendor
	if UnitName then
		local ok, nm = pcall(UnitName, "npc")
		vendor = ok and type(clean(nm)) == "string" and nm or nil
	end
	local now = time and time() or 0
	local list, kept = costs(), 0
	local costN, costItem = g("GetMerchantItemCostInfo"), g("GetMerchantItemCostItem")
	for i = 1, n do
		local ok, link = pcall(linkFn, i)
		local id = ok and idOf(link)
		if id then
			local price, qty, extended = slotInfo(i)
			local e = { m = type(price) == "number" and price > 0 and price or nil,
				q = type(qty) == "number" and qty > 1 and qty or nil, v = vendor, at = now }
			if extended ~= false and costN and costItem then
				local okC, nc = pcall(costN, i)
				nc = okC and clean(nc)
				for j = 1, (type(nc) == "number" and nc or 0) do
					local okI, icon, value, clink, cname = pcall(costItem, i, j)
					value = okI and clean(value)
					if type(value) == "number" and value > 0 then
						e.c = e.c or {}
						e.c[#e.c + 1] = { n = value, id = idOf(clean(clink)), name = type(clean(cname)) == "string" and cname or nil,
							icon = clean(icon) }
					end
				end
			end
			if e.m or e.c then list[id] = e; kept = kept + 1 end
		end
	end
	return kept
end
api.vendorCostScan = scan -- (tests)

-- 3.2.6 (user: "honor costs and pvp mark costs for pvp items"): the honor gear's known costs (PvpCosts.lua), for an
-- item whose vendor you have not opened yet: honor and marks, the rank it needs, or the item and seal it is made from
local known = {}
local function knownCost(id)
	local p = ns.pvpCosts and ns.pvpCosts[id]
	if type(p) ~= "table" then return nil end
	if known[id] then return known[id] end
	local e = { c = {}, r = p.r, up = p.up, v = p.v or p.f and ns.pvpCostVendors and ns.pvpCostVendors[p.f] or nil, known = true,
		-- 3.2.6 (user: "Add costs for the battleground reputation rewards too"): gold and the standing needed; tw: the
		-- price of the other faction's twin item
		m = p.m, st = p.st, rep = p.rep, tw = p.tw }
	if p.up then
		e.c[#e.c + 1] = { n = 1, id = p.up }
		if p.s then e.c[#e.c + 1] = { n = 1, id = p.s } end
	else
		if p.h then e.c[#e.c + 1] = { n = p.h, name = "Honor", icon = p.f == "H" and "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\BannerRed" or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\BannerBlue" } end
		if p.k and p.n then e.c[#e.c + 1] = { n = p.n, id = p.k } end
	end
	known[id] = e
	return e
end
api.vendorKnownCost = knownCost -- (tests)
-- the cost of an item, or nil: what the vendor asked when you opened it, else the honor gear's known cost
function api.vendorCost(id)
	local e = type(id) == "number" and costs()[id]
	if type(e) == "table" then
		local k = knownCost(id)
		if k and k.r and not e.r then e.r = k.r end
		if k and k.st and not e.st then e.st, e.rep = k.st, k.rep end
		return e
	end
	return type(id) == "number" and knownCost(id) or nil
end
local function coins(c)
	return api.lootShortCoins and api.lootShortCoins(c) or ("%dc"):format(c)
end
local function costIcon(x)
	if x.icon then return x.icon end
	if x.id and C_Item and C_Item.GetItemIconByID then
		local ok, ic = pcall(C_Item.GetItemIconByID, x.id)
		if ok then return clean(ic) end
	end
	return nil
end
local STANDING = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
local function standing(st)
	local g = rawget(_G, "FACTION_STANDING_LABEL" .. tostring(st))
	return type(g) == "string" and not isSecret(g) and g or STANDING[st] or ("standing %s"):format(tostring(st))
end
api.vendorStanding = standing -- (tests)
-- short: "2g 50s  1500 [honor icon]  3 [mark icon]"
function api.vendorCostShort(id)
	local e = api.vendorCost(id)
	if not e then return nil end
	local parts = {}
	if e.m then parts[#parts + 1] = coins(e.m) end
	for _, x in ipairs(e.c or {}) do
		local ic = costIcon(x)
		parts[#parts + 1] = ic and ("%d |T%s:14|t"):format(x.n, tostring(ic)) or ("%d %s"):format(x.n, x.name or "?")
	end
	if e.r then parts[#parts + 1] = ("rank %d"):format(e.r) end
	if e.st then parts[#parts + 1] = standing(e.st) end
	return table.concat(parts, "  ")
end
-- long, for the tooltip: { "Price: 2g 50s", "1500 Honor Points", "3 Warsong Gulch Mark of Honor", "Sold by: X" }
function api.vendorCostLines(id)
	local e = api.vendorCost(id)
	if not e then return nil end
	local out = {}
	if e.up then out[#out + 1] = "Upgrade: trade in these at the vendor"
	else out[#out + 1] = "Price" .. (e.q and (" (for %d)"):format(e.q) or "") .. ": " .. (e.m and coins(e.m) or "no money") end
	for _, x in ipairs(e.c or {}) do
		local name = x.name
		if not name and x.id and api.lootItemInfo then
			local info = api.lootItemInfo(x.id)
			name = info and info.name
		end
		local ic = costIcon(x)
		out[#out + 1] = ("%s%d %s"):format(ic and ("|T%s:14|t "):format(tostring(ic)) or "", x.n, name or ("item " .. tostring(x.id)))
	end
	if e.r then out[#out + 1] = ("Needs PvP rank %d"):format(e.r) end
	if e.st and e.rep then out[#out + 1] = ("Needs %s with %s"):format(standing(e.st), e.rep) end
	if e.tw then out[#out + 1] = "|cff9d9d9dPrice of its twin for the other faction: open the vendor to check it|r" end
	if e.v then out[#out + 1] = "Sold by: " .. e.v end
	return out
end
-- a number to sort by: money, else the first other cost
function api.vendorCostValue(id)
	local e = api.vendorCost(id)
	if not e then return nil end
	if e.m then return e.m end
	return e.c and e.c[1] and e.c[1].n or nil
end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "MERCHANT_SHOW", "MERCHANT_UPDATE" }) do pcall(f.RegisterEvent, f, ev) end
f:SetScript("OnEvent", function()
	local ok, n = pcall(scan)
	if ok and n > 0 and api.lootWindowRefresh then pcall(api.lootWindowRefresh) end
end)
