-- ForeverTrackerPlus 3.3.4: gold and luck (user: "then group 4").
--   Luck meter       an item's tooltip, and the Luck list of the What next window (/ftp luck): how often you killed the
--                    boss that drops it (Journal.lua's kill counts, this character) and how many players would have it
--                    by now: 1 - (1 - chance) ^ kills. db.luckTooltip
--   Show on the map  the Gold Journal's farm page: the mob's spawns and a route through them (Database.lua, FarmRoute.lua)
--   Buy materials    a craft in the Gold Journal, or the bring list: its missing materials are searched in Auctionator
--                    (its public API; the auction house must be open)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function say(text) if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r: " .. text) end end

---------------------------------------------------------------------------------------------------------------------
-- Luck
---------------------------------------------------------------------------------------------------------------------
-- the share of players (0-1) who would have an item after n kills at a chance in percent
function api.luckShare(pct, n) return 1 - (1 - math.min(math.max(pct, 0), 100) / 100) ^ n end
-- the boss of an item you killed the most: { boss, inst, key, kills, chance, share }, or nil
function api.luckOf(id)
	local best
	for _, s in ipairs(api.lootSources and api.lootSources(id) or {}) do
		local pct = s.npc and api.lootDropChance and api.lootDropChance(s.npc, id)
		local n = s.npc and api.killCount and api.killCount(s.npc) or 0
		if type(pct) == "number" and pct > 0 and n > 0 and (not best or n * pct > best.kills * best.chance) then
			best = { boss = s.boss, inst = s.inst, key = s.key, kills = n, chance = pct, share = api.luckShare(pct, n) }
		end
	end
	return best
end
local function pctText(p) return ("%s%%"):format(p >= 10 and math.floor(p + 0.5) or p) end
local function shareText(s)
	local p = math.floor(s * 100 + 0.5)
	return p >= 100 and "almost every player" or ("%d%% of players"):format(math.max(p, 1))
end
function api.luckTipLines(tip, id)
	if not (ns.db and ns.db.luckTooltip ~= false) or (api.lootOwned and api.lootOwned(id)) then return end
	local l = api.luckOf(id)
	if not l then return end
	tip:AddLine(("|cfff0c060Your luck:|r %s, %d kill%s at %s. %s would have it by now."):format(tostring(l.boss), l.kills,
		l.kills == 1 and "" or "s", pctText(l.chance), (shareText(l.share):gsub("^%l", string.upper))), 0.85, 0.85, 0.85, true)
end
-- the Luck list: your favourites and the items the Gear Finder suggests, the worst luck first
function api.luckRows()
	local ids, list, rows = {}, {}, {}
	local favs = ns.db and type(ns.db.lootFavourites) == "table" and ns.db.lootFavourites or {}
	for id, on in pairs(favs) do if on and type(id) == "number" then ids[id] = "your favourite" end end
	local ok, sheet = pcall(api.lootGearSheet or function() end)
	for _, d in ipairs(ok and type(sheet) == "table" and sheet.dungeons or {}) do
		for _, x in ipairs(d.list or {}) do if type(x[3]) == "number" then ids[x[3]] = ids[x[3]] or "from the Gear Finder" end end
	end
	for id, why in pairs(ids) do
		local l = not (api.lootOwned and api.lootOwned(id)) and api.luckOf(id)
		if l then l.id, l.why = id, why; list[#list + 1] = l end
	end
	table.sort(list, function(a, b) if a.share ~= b.share then return a.share > b.share end return a.id < b.id end)
	for i, l in ipairs(list) do
		local name, _, q, icon
		if api.lootHistoryItem then name, _, q, icon = api.lootHistoryItem(l.id) end
		local c = q and type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
		rows[i] = { icon = icon, title = name or "Item " .. l.id, sub = ("%s (%s), %s"):format(tostring(l.boss), tostring(l.inst), l.why),
			color = c and { c.r, c.g, c.b } or nil, right = ("%d%%"):format(math.floor(l.share * 100 + 0.5)),
			rightColor = l.share >= 0.75 and { 1, 0.54, 0.46 } or l.share < 0.5 and { 0.45, 0.95, 0.45 } or nil,
			rightSub = ("%d kill%s at %s"):format(l.kills, l.kills == 1 and "" or "s", pctText(l.chance)),
			tip = { name or "Item " .. l.id, (shareText(l.share):gsub("^%l", string.upper)) .. " would have it after your kills.",
				l.share >= 0.75 and "You have bad luck so far." or l.share < 0.5 and "Your kills are few: no bad luck yet." or "About normal.",
				"The next kill has the same chance as every kill." },
			click = l.key and api.openLootWindow and function() api.openLootWindow(l.key) end or nil }
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- The Gold Journal's farm on the map
---------------------------------------------------------------------------------------------------------------------
-- x: a farm (GoldFarm.lua). The mob's spawns with a route through them; false: no spawns known (the marker is set then)
function api.goldFarmOnMap(x)
	if type(x) ~= "table" then return false end
	if x.npc and api.dbPointsFor and api.dbShowOnMap then
		local ok, points = pcall(api.dbPointsFor, "units", x.npc)
		if ok and type(points) == "table" and #points > 0 then
			if api.setFarmRoute and api.farmRouteOn and not api.farmRouteOn() then
				api.setFarmRoute(true)
				say("the farming route is on. Switch it off with \"Route\" on the map.")
			end
			api.dbShowOnMap("units", x.npc)
			return true
		end
	end
	if x.map and x.x and x.y and api.guideWaypoint then api.guideWaypoint(x.map, x.x, x.y, x.mob or tostring(x.source)) else say("no map spot known for this farm.") end
	return false
end

---------------------------------------------------------------------------------------------------------------------
-- Materials at the auction house
---------------------------------------------------------------------------------------------------------------------
local function shownFrame(name) local f = rawget(_G, name); return type(f) == "table" and f.IsShown and f:IsShown() and true or false end
local function bagCount(id)
	local fn = C_Item and C_Item.GetItemCount or rawget(_G, "GetItemCount")
	if type(fn) ~= "function" then return 0 end
	local ok, n = pcall(fn, id)
	return ok and not isSecret(n) and tonumber(n) or 0
end
-- list: { { id, count } }: searches each in Auctionator's shopping tab. true, or false and why
function api.auctionSearch(list)
	local a = rawget(_G, "Auctionator")
	local v1 = type(a) == "table" and type(a.API) == "table" and type(a.API.v1) == "table" and a.API.v1
	if not (v1 and type(v1.MultiSearchExact) == "function") then return false, "this needs the addon Auctionator." end
	if not (shownFrame("AuctionHouseFrame") or shownFrame("AuctionFrame")) then return false, "open the auction house first, then click again." end
	local names, late = {}, 0
	for _, x in ipairs(list) do
		local fn = C_Item and C_Item.GetItemInfo or rawget(_G, "GetItemInfo")
		local ok, name = pcall(fn or function() end, x[1])
		if ok and type(name) == "string" and not isSecret(name) and not name:find("[;^\"]") then names[#names + 1] = name else late = late + 1 end
	end
	if #names == 0 then return false, late > 0 and "the item names are still loading. Click again in a moment." or "nothing to buy." end
	local ok = pcall(v1.MultiSearchExact, "ForeverTrackerPlus", names)
	if not ok then return false, "Auctionator could not start the search." end
	return true, nil, late
end
local function search(list)
	local ok, why, late = api.auctionSearch(list)
	if not ok then say(why) elseif late > 0 then say(("%d item names were still loading and are not in the search."):format(late)) end
	return ok
end
-- a craft's materials you miss for one craft (not what a vendor sells). r.reagents: { id, count, id, count, ... }
function api.goldBuyMaterials(r)
	local list = {}
	for i = 1, #(type(r) == "table" and r.reagents or {}) - 1, 2 do
		local id, n = r.reagents[i], r.reagents[i + 1]
		if not (ns.goldVendorReagents and ns.goldVendorReagents[id]) and bagCount(id) < n then list[#list + 1] = { id, n } end
	end
	if #list == 0 then say("you have the materials for one craft (a vendor sells the rest).") return false end
	return search(list)
end
function api.bringBuy()
	local list = {}
	for _, x in ipairs(api.bringList and api.bringList() or {}) do list[#list + 1] = { x.id, x.need - x.have } end
	return search(list)
end

ns.onLogin[#ns.onLogin + 1] = function()
	if api.addSlash then api.addSlash("luck", "how lucky you are with the items you want", function() if api.toggleWhatNext then api.toggleWhatNext("luck") end end) end
end
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "items", declare = function(k)
	local db = ns.db
	k.check("Your luck on item tooltips", function() return db.luckTooltip ~= false end,
		function(v) db.luckTooltip = v and true or false end)
	k.help("on an item a boss drops: your kills of that boss, the chance, and how many players would have it by now")
end }
