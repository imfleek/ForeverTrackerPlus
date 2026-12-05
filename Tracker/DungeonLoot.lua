-- ForeverTrackerPlus: "Loot you want" on the dungeon card (3.2, user: "use SpecBisTooltip & DungeonJournal").
-- 3.2.6 (user: "No DJ, own loot window"): the items of this dungeon's bosses come from our own loot data (LootData.lua,
-- LootCore.lua api.lootHere). An item is wanted when it is one of your favourites (the star in the loot window,
-- api.lootFav), or when it is your spec's best in slot pick in our own lists (3.2.8: stored, nothing read live).
-- Option: Dungeons > "Loot you want" (db.dungeonLoot, on by default).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local sparkled = {} -- "dungeon:run start" -> true (the line sparkled for that run)
function api.dungeonLootSparkled(key) if key then sparkled[key] = true end end

local function g(name) local v = rawget(_G, name); return v end
-- 3.2.8 (user: "Instead of reading specbistooltip's data live, can we store that data locally?"): its lists are stored
-- in BisData.lua (tests/make_bisdata.lua), so nothing is read live: an item is wanted when it is your spec's best in
-- slot pick in our own lists (LootCore.lua api.ourBisPick; level 60: the level-60 list).
function api.lootVerdict(id)
	if type(id) ~= "number" then return nil end
	return api.ourBisPick and api.ourBisPick(id) and "bis" or nil
end
function api.sbtLoaded() return false end -- (nothing read live; kept for the cache keys of the loot journal)

local function itemInfo(id)
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if not fn then return nil end
	local ok, name, link, quality = pcall(fn, id)
	if not ok or type(name) ~= "string" then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return nil
	end
	return name, link, quality
end
local function itemName(id) return (itemInfo(id)) or "(loading)" end
api.dungeonLootItemName = itemName -- (tests)

-- the wanted items of this dungeon: { { id, name, boss, why } }
local function wanted()
	local _, d = (api.lootHere or function() end)()
	local out, waiting = {}, false
	if type(d) ~= "table" or type(d.bosses) ~= "table" then return out, false end
	for _, boss in ipairs(d.bosses) do
		for _, id in ipairs(boss.items or {}) do
			if type(id) == "number" then
				-- 3.2.6 (user: "The dungeon card Loot you want should only show BIS for your character's chosen
				-- specialization, bis alternatives for that spec, or favorited items."): your favourites, and your spec's
				-- lists (the spec picked in the Gear Finder, else your talents; LootCore.lua api.ourListTier)
				local why = api.lootFav and api.lootFav(id) and "favourite" or nil
				local tier = api.ourListTier and api.ourListTier(id)
				if tier then
					local t = api.ourBisRank and api.ourBisRank(id) or (tier == "bis" and "best in slot" or "alternative")
					why = why and (why .. ", " .. t) or t
				end
				-- ("The gear finder and dungeon card should only show items that your character can equip")
				if why and api.lootUsable and not api.lootUsable(id) then why = nil end
				-- 3.2.8 (user: "Don't show items that aren't available to the users faction.")
				if why and api.lootItemForMe and not api.lootItemForMe(id) then why = nil end
				-- 3.2.6 (user: "For loot you want, show the item name instead of item id."): the name, else "(loading)"
				-- while the game gets the item (the line is drawn again when it comes)
				-- 3.2.6 (user: "Don't show items you own in the Loot you want"): one in your bags, bank or worn is left out
				if why and api.lootOwned and api.lootOwned(id) then why = nil end
				if why then out[#out + 1] = { id = id, name = itemName(id), boss = tostring(boss.name or "?"), why = why } end
			end
		end
	end
	return out, waiting
end
api.dungeonWantedLoot = wanted

-- the dungeon DungeonJournal knows this instance as (its run, else the instance's name)
local function dungeonName(name)
	local fdj = g("ForeverDungeonJournal_NS")
	-- 3.2.6: its run is RunLog.Current() (checked in DungeonJournal 3.0.0; RunLogGetCurrentRun never existed)
	local log = fdj and type(fdj.RunLog) == "table" and fdj.RunLog
	local run = log and type(log.Current) == "function" and select(2, pcall(log.Current)) or nil
	if type(run) == "table" and type(run.dungeon) == "string" then return run.dungeon end
	local t = g("ForeverDungeonJournalRunTracker")
	if type(t) == "table" and type(t.run) == "table" and type(t.run.dungeon) == "string" then return t.run.dungeon end
	return name
end
api.dungeonJournalName = dungeonName -- (DungeonWarnings.lua)

local function colourOf(id)
	local _, link, quality = itemInfo(id)
	return link, quality
end

-- the card's line (DungeonPlus.lua entries)
function api.dungeonLootEntry(name)
	local db = ns.db
	if not db or db.dungeonLoot == false or not ns.lootData then return nil end
	local list = wanted()
	if #list == 0 then return nil end
	local first = colourOf(list[1].id) or list[1].name
	-- 3.2 (user): the line sparkles once each time you go in (Animations.lua animLootSparkle, DungeonPlus.lua)
	local run = api.dungeonRunForTests and api.dungeonRunForTests()
	local key = tostring(name) .. ":" .. tostring(run and run.start or 0)
	local more = #list > 1 and ("  +%d"):format(#list - 1) or ""
	return { sparkle = not sparkled[key] and key or nil, text = ("Loot you want: %s|cffaaaaaa%s|r"):format(first, more), tip = function()
		local tip = { { "Loot you want here", 1, 0.82, 0 } }
		for _, it in ipairs(list) do
			tip[#tip + 1] = { ("%s  |cffaaaaaa%s, %s|r"):format(colourOf(it.id) or it.name, it.boss, it.why), 1, 1, 1 }
		end
		local _, spec = (api.ourBisSpec or function() end)()
		tip[#tip + 1] = { ("From your favourites (the star in the Gear Finder) and our best in slot and alternative lists for %s (pick the spec in the Gear Finder)."):format(spec or "your spec"), 0.6, 0.6, 0.6 }
		tip[#tip + 1] = { "Click: open the Gear Finder.", 0.56, 0.75, 0.94 }
		return tip
	end, onClick = function() if api.openLootWindow then api.openLootWindow() end end }
end

-- talents changed: your spec's picks change; an item came in: its name is known now
local events = CreateFrame("Frame")
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "GET_ITEM_INFO_RECEIVED" }) do
	pcall(events.RegisterEvent, events, e)
end
local pending
events:SetScript("OnEvent", ftpTimed("Tracker/DungeonLoot", function(_, event)
	-- 3.2.2 (user's /ftp perf: the tracker laid out about once a second in the open world): item info comes all the
	-- time (bags, tooltips, auction addons); the loot line is only on the dungeon card, so only there
	if not (api.dungeonInstance and api.dungeonInstance()) then return end
	if pending or not (C_Timer and C_Timer.After) then return end
	pending = true
	C_Timer.After(1, function()
		pending = nil
		if api.applyLayout and not (InCombatLockdown and InCombatLockdown()) then api.applyLayout() end
	end)
end))
