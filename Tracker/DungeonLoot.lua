-- ForeverTrackerPlus: "Loot you want" on the dungeon card (3.2, user: "use SpecBisTooltip & DungeonJournal").
-- 3.2.6 (user: "No DJ, own loot window"): the items of this dungeon's bosses come from our own loot data (LootData.lua,
-- LootCore.lua api.lootHere). An item is wanted when it is one of your favourites (the star in the loot window,
-- api.lootFav), or when SpecBisTooltip marks it best in slot (or pre-best in slot) for your spec.
-- SpecBisTooltip keeps its lists to itself, so its own words are read: our hidden tooltip shows the item, SpecBisTooltip
-- adds its lines to it (it adds them to every item tooltip), and the first of its lines about your spec is read (its
-- lines end with its icon; your spec's line has no ":"; green: best in slot, yellow: pre-best in slot, red: not).
-- Nothing of SpecBisTooltip is copied. Read again when your talents change. Only what the game has loaded is read;
-- the rest is asked for and read when it comes.
-- Option: Dungeons > "Loot you want" (db.dungeonLoot, on by default).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local GREEN, YELLOW = "|cff90ee90", "|cffffff4b" -- SpecBisTooltip's own colours for best in slot and pre-best
local verdicts = {} -- itemID -> "bis", "pre", false (read), nil (not yet)
local scanTip, sbtIcon
local sparkled = {} -- "dungeon:run start" -> true (the line sparkled for that run)
function api.dungeonLootSparkled(key) if key then sparkled[key] = true end end

local function g(name) local v = rawget(_G, name); return v end
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function sbtLoaded()
	return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("SpecBisTooltip") or false
end
local function iconOfSbt()
	if sbtIcon ~= nil then return sbtIcon end
	sbtIcon = false
	local meta = C_AddOns and C_AddOns.GetAddOnMetadata
	local ok, v = pcall(meta or function() end, "SpecBisTooltip", "IconTexture")
	if ok and v and v ~= "" then sbtIcon = "|T" .. tostring(v) .. ":" end
	return sbtIcon
end

-- SpecBisTooltip's own lines on an item's tooltip: { { l = left, r = right } }, false (no SpecBisTooltip, or not gear),
-- or nil (the item is not loaded yet)
local function sbtLines(id)
	if not sbtLoaded() then return false end
	local icon = iconOfSbt()
	if not icon then return false end
	if C_Item and C_Item.GetItemInfoInstant then
		local ok, _, _, _, equip = pcall(C_Item.GetItemInfoInstant, id)
		if ok and (equip == nil or equip == "") then return false end
	end
	if GetItemInfo and not GetItemInfo(id) then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return nil
	end
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "ForeverTrackerPlusLootScan", UIParent, "GameTooltipTemplate")
	end
	scanTip:SetOwner(UIParent, "ANCHOR_NONE")
	scanTip:ClearLines()
	local ok = pcall(scanTip.SetItemByID, scanTip, id)
	if not ok then scanTip:Hide() return false end
	local out = {}
	for i = 1, scanTip:NumLines() do
		local l, r = _G["ForeverTrackerPlusLootScanTextLeft" .. i], _G["ForeverTrackerPlusLootScanTextRight" .. i]
		local lt, rt = l and l:GetText(), r and r:GetText()
		if type(rt) == "string" and type(lt) == "string" and not isSecret(lt) and rt:find(icon, 1, true) then
			out[#out + 1] = { l = lt, r = rt }
		end
	end
	scanTip:Hide()
	return out
end
local function leadIcon(lt) return lt:match("^(|T[^|]+|t)") end
-- the item a line names: its link, or (user: "Why is Blackhand's Breadth not showing in our list") its bare number,
-- which SpecBisTooltip writes for an item the game has not loaded yet ("<icon> (Feral DPS): 13965"); asked to load
local function itemOfLine(lt)
	local id = tonumber(lt:match("|Hitem:(%d+)"))
	if id then return id end
	id = tonumber(lt:match(":%s*(%d+)%s*$"))
	if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	return id
end
-- your spec's lines: they start with your spec's icon, the one of the first line (your spec's best item for the slot);
-- the other specs' lines have their own icons
local function mySpecIcon(lines)
	for _, x in ipairs(lines) do if itemOfLine(x.l) then return leadIcon(x.l) end end
	return nil
end
-- what SpecBisTooltip says about the item for your spec: "bis", "pre", false, or nil (not loaded yet).
-- 3.2.6 (user: "All specbistooltip integration should be dynamic"): its lines now start with the spec's icon (the old
-- reader wanted no ":" on the line, so it never found one); a line with an item link is your spec's best item, not a
-- word on this item.
local function readSbt(id)
	-- 3.2.6 (user: the data compare, "6"): without SpecBisTooltip, our pre-raid list's best-in-slot pick for your spec
	if not sbtLoaded() then return api.ourBisPick and api.ourBisPick(id) and "bis" or false end
	local lines = sbtLines(id)
	if not lines then return lines end
	local mine = mySpecIcon(lines)
	for _, x in ipairs(lines) do
		if not itemOfLine(x.l) and (not mine or leadIcon(x.l) == mine) then
			local rest = x.l:gsub("^|T[^|]+|t%s*", "")
			if rest:sub(1, #GREEN) == GREEN then return "bis" end
			if rest:sub(1, #YELLOW) == YELLOW then return "pre" end
			if mine then return false end
		end
	end
	return false
end
api.dungeonLootReadSbt = readSbt -- (tests)

-- 3.2.6 (user: "It should read SpecBisTooltip at level 60"): your spec's best items for an item's slot, as SpecBisTooltip
-- shows them on that item's tooltip: { itemIDs }, false (no SpecBisTooltip), or nil (not loaded yet)
local slotBis = {} -- probe itemID -> list
function api.sbtBisFor(probe)
	if type(probe) ~= "number" then return false end
	api.sbtFresh()
	if slotBis[probe] then return slotBis[probe] end
	local lines = sbtLines(probe)
	if not lines then return lines end
	local mine = mySpecIcon(lines)
	local out, seen = {}, {}
	for _, x in ipairs(lines) do
		local item = itemOfLine(x.l)
		if item and leadIcon(x.l) == mine and not seen[item] then seen[item] = true; out[#out + 1] = item end
	end
	slotBis[probe] = out
	return out
end
function api.sbtLoaded() return sbtLoaded() and iconOfSbt() and true or false end

-- 3.2.6 (user: "All specbistooltip integration should be dynamic and update to their updates/bis changes"): what we
-- read is forgotten when SpecBisTooltip's settings change (your spec pick, your own best items, pre-BiS on or off:
-- its saved tables SBTTAB and SBTTABPC), when its version or your talents change, and every 2 minutes. Checked at most
-- every 2 seconds; the loot journal and the dungeon card are drawn again when it changes.
local sigAt, sig, clearedAt = -10, nil, 0
local function signature()
	local parts = {}
	for _, name in ipairs({ "SBTTAB", "SBTTABPC" }) do
		local t = rawget(_G, name)
		if type(t) == "table" then
			for k, v in pairs(t) do if type(v) ~= "table" and type(v) ~= "function" then parts[#parts + 1] = name .. tostring(k) .. "=" .. tostring(v) end end
		end
	end
	table.sort(parts)
	local meta = C_AddOns and C_AddOns.GetAddOnMetadata
	local okV, ver = pcall(meta or function() end, "SpecBisTooltip", "Version")
	return tostring(okV and ver) .. "|" .. table.concat(parts, ";")
end
local function forget()
	wipe(verdicts); wipe(slotBis)
	clearedAt = GetTime and GetTime() or 0
end
function api.sbtFresh()
	local now = GetTime and GetTime() or 0
	if now - sigAt < 2 then return end
	sigAt = now
	if not sbtLoaded() then return end
	local s = signature()
	if sig == nil then sig = s; clearedAt = now return end
	if s ~= sig or now - clearedAt > 120 then
		local changed = s ~= sig
		sig = s
		forget()
		if changed then
			if api.lootWindowRefresh then pcall(api.lootWindowRefresh) end
			if api.gearSourcesForget then pcall(api.gearSourcesForget) end
			if api.dungeonInstance and api.dungeonInstance() and api.applyLayout and not (InCombatLockdown and InCombatLockdown()) then
				pcall(api.applyLayout)
			end
		end
	end
end
api.sbtForget = forget -- (tests)

-- 3.2.6: SpecBisTooltip's word on an item, kept: "bis", "pre", or nil (not best, or not read yet: asked again later)
function api.lootVerdict(id)
	if type(id) ~= "number" then return nil end
	api.sbtFresh()
	if verdicts[id] == nil then
		local v = readSbt(id)
		if v ~= nil then verdicts[id] = v end
	end
	return verdicts[id] or nil
end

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
	api.sbtFresh()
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
					local t = tier == "bis" and "best in slot" or "alternative"
					why = why and (why .. ", " .. t) or t
				end
				-- ("The gear finder and dungeon card should only show items that your character can equip")
				if why and api.lootUsable and not api.lootUsable(id) then why = nil end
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

-- talents changed: SpecBisTooltip's answers change; an item came in: read it now
local events = CreateFrame("Frame")
for _, e in ipairs({ "CHARACTER_POINTS_CHANGED", "PLAYER_TALENT_UPDATE", "GET_ITEM_INFO_RECEIVED" }) do
	pcall(events.RegisterEvent, events, e)
end
local pending
events:SetScript("OnEvent", ftpTimed("Tracker/DungeonLoot", function(_, event)
	if event ~= "GET_ITEM_INFO_RECEIVED" then forget() end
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
