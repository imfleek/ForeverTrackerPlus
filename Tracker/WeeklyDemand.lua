-- ForeverTrackerPlus 3.3.11 (user: "All plus weeklies"): the weekly level 60 quests "In Demand" of Pix Xizzix in Booty
-- Bay. Each asks for one item from each of three dungeon bosses. In a dungeon with one of them: a line on the dungeon
-- card, a scroll on the boss's portrait, and a line in the boss's tooltip. /ftp weekly says it in chat.
-- Which quest is this week's: the one in your log, else the one Pix was seen to offer (his window, read when it opens),
-- kept for all your characters until the weekly reset (db.weeklyDemand = { id, ends, done = { [character] = ends } }).
-- Handed in is written down on QUEST_TURNED_IN: the game's own "completed" flag may stay set for a repeatable quest.
-- Switch: Dungeons > "Weekly quest bosses" (db.weeklyBosses, on by default).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local LEVEL, WEEK = 60, 7 * 24 * 60 * 60
local GIVER = "Pix Xizzix, Booty Bay (28, 76)"
local QUESTS = {
	{ id = 96088, name = "Titan Relics", items = {
		{ 272026, "Ysera's Tear", "Shade of Eranikus", "Sunken Temple" },
		{ 272027, "Mark of Xavius", "Varrox Bleakhoof", "Blackmaw Hold" },
		{ 272028, "Freya's Sigil", "Nanaya", "Shaper's Terrace" } } },
	{ id = 96075, name = "Blackrock Legal Records", items = {
		{ 272017, "Nefarion's Remit", "General Drakkisath", "Upper Blackrock Spire" },
		{ 272018, "Overseer's License", "Overlord Wyrmthalak", "Lower Blackrock Spire" },
		{ 272019, "Bronzebeard Wedding Contract", "Emperor Dagran Thaurissan", "Blackrock Depths" } } },
	{ id = 96076, name = "Ancient Elven Curiosities", items = {
		{ 272020, "Felvine Seed", "Alzzin the Wildshaper", "Dire Maul East" },
		{ 272021, "Ancient Memento", "Prince Tortheldrin", "Dire Maul West" },
		{ 272022, "Earthstone Diamond Pinky Ring", "King Gordok", "Dire Maul North" } } },
	{ id = 96087, name = "Plague Records", items = {
		{ 272023, "Headmaster's Records", "Darkmaster Gandling", "Scholomance" },
		{ 272024, "Grain Shipment Records", "Baron Rivendare", "Stratholme" },
		{ 272025, "Dathrohan's Correspondence", "Balnazzar", "Stratholme" } } },
}
local BY_ID = {}
for _, q in ipairs(QUESTS) do BY_ID[q.id] = q end
api.weeklyDemandQuests = QUESTS -- (tests)

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if not ok or isSecret(v) then return nil end
	return v
end
local function now() return ask(rawget(_G, "GetServerTime")) or time() end
local function me() return tostring(ask(UnitName, "player")) .. "-" .. tostring(ask(rawget(_G, "GetRealmName"))) end
local function inLog(id)
	local i = ask(C_QuestLog and C_QuestLog.GetLogIndexForQuestID, id)
	return type(i) == "number" and i > 0
end
local function has(item) return (ask((C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount"), item) or 0) > 0 end
-- what is kept of this week, or nil once the week is over
local function kept()
	local k = ns.db and ns.db.weeklyDemand
	return type(k) == "table" and type(k.ends) == "number" and now() < k.ends and k or nil
end
local function weekEnds()
	local left = ask(C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset)
	if type(left) ~= "number" or left <= 0 or left > WEEK then return nil end
	return now() + left
end

-- this week's quest: quest, "log" | "offered" | "done"; nil while it is not known, or below level 60
function api.weeklyDemandNow()
	if (ask(UnitLevel, "player") or 0) < LEVEL then return nil end
	for _, q in ipairs(QUESTS) do if inLog(q.id) then return q, "log" end end
	local k = kept()
	local q = k and BY_ID[k.id]
	if not q then return nil end
	return q, type(k.done) == "table" and k.done[me()] and "done" or "offered"
end

-- the item this boss drops for this week's quest: { id, item, boss, dungeon }, the quest, whether you have it
function api.weeklyDemandBoss(b)
	if not ns.db or ns.db.weeklyBosses == false or type(b) ~= "table" then return nil end
	local q, state = api.weeklyDemandNow()
	if not q or state == "done" then return nil end
	for _, it in ipairs(q.items) do if it[3] == b.name then return it, q, has(it[1]) end end
	return nil
end
-- the line for the boss's tooltip and card
function api.weeklyDemandLine(b)
	local it, _, have = api.weeklyDemandBoss(b)
	if not it then return nil end
	return have and ("Weekly quest: you have the %s"):format(it[2]) or ("Weekly quest: drops the %s"):format(it[2]), have
end

local function counts(q)
	local n = 0
	for _, it in ipairs(q.items) do if has(it[1]) then n = n + 1 end end
	return n
end
-- the dungeon card's line, in a dungeon with one of the three bosses
function api.weeklyDemandEntry()
	local _, inst = (api.lootHere or function() end)()
	if type(inst) ~= "table" then return nil end
	local here
	for _, b in ipairs(inst.bosses or {}) do if api.weeklyDemandBoss(b) then here = true end end
	if not here then return nil end
	local q, state = api.weeklyDemandNow()
	return { weekly = true, text = ("Weekly: |cffffd100%s|r |cffaaaaaa%d/%d|r"):format(q.name, counts(q), #q.items), tip = function()
		local tip = { { "In Demand - " .. q.name, 1, 0.82, 0 } }
		for _, it in ipairs(q.items) do
			local have = has(it[1])
			tip[#tip + 1] = { ("%s  |cffaaaaaa%s, %s|r%s"):format(it[2], it[3], it[4], have and "  |cff5fd068you have it|r" or ""), 1, 1, 1 }
		end
		tip[#tip + 1] = state == "log" and { "Hand it in before the weekly reset: " .. GIVER, 0.6, 0.6, 0.6, true }
			or { "Not in your quest log. Take it from " .. GIVER, 1, 0.6, 0.2, true }
		return tip
	end }
end

-- his windows: a quest's own page (not one another player shares), the gossip list, the quest list
local LOOK = {
	QUEST_DETAIL = function()
		if ask(UnitIsPlayer, "questnpc") then return {} end
		return { ask(rawget(_G, "GetQuestID")) }
	end,
	GOSSIP_SHOW = function()
		local out = {}
		for _, info in ipairs(ask(C_GossipInfo and C_GossipInfo.GetAvailableQuests) or {}) do
			if type(info) == "table" and not isSecret(info.questID) then out[#out + 1] = info.questID end
		end
		return out
	end,
	QUEST_GREETING = function()
		local out, info = {}, rawget(_G, "GetAvailableQuestInfo")
		for i = 1, ask(rawget(_G, "GetNumAvailableQuests")) or 0 do
			local ok, _, _, _, _, id = pcall(info, i)
			if ok and not isSecret(id) then out[#out + 1] = id end
		end
		return out
	end,
}
local function keep(id)
	local ends = weekEnds()
	if not ends then return end
	local k = kept()
	if k and k.id == id then return k end
	ns.db.weeklyDemand = { id = id, ends = ends, done = {} }
	return ns.db.weeklyDemand
end
local function refresh()
	if not (api.dungeonInstance and api.dungeonInstance()) then return end
	if api.applyLayout then api.applyLayout() end
	if api.dungeonBossesRepaint then api.dungeonBossesRepaint() end
end

local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r " .. text) end
if api.addSlash then
	api.addSlash("weekly", "this week's \"In Demand\" quest at level 60: its bosses and what you have", function()
		if (ask(UnitLevel, "player") or 0) < LEVEL then return say("The weekly quest In Demand starts at level 60.") end
		local q, state = api.weeklyDemandNow()
		if not q then return say("This week's quest is not known yet. Talk to " .. GIVER .. ".") end
		say(("In Demand - %s%s"):format(q.name, state == "done" and ": done this week." or state == "offered" and ": take it from " .. GIVER or ""))
		if state == "done" then return end
		for _, it in ipairs(q.items) do
			DEFAULT_CHAT_FRAME:AddMessage(("  %s: %s, %s%s"):format(it[2], it[3], it[4], has(it[1]) and "  |cff5fd068you have it|r" or ""))
		end
	end)
end

ns.onLogin[#ns.onLogin + 1] = function()
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_DETAIL", "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "BAG_UPDATE_DELAYED" }) do
		pcall(f.RegisterEvent, f, e)
	end
	local last
	f:SetScript("OnEvent", ftpTimed("Tracker/WeeklyDemand", function(_, event, id)
		if not ns.db then return end
		if event == "BAG_UPDATE_DELAYED" then
			-- only in a dungeon, and only when one of this week's items came or went
			if not (api.dungeonInstance and api.dungeonInstance()) then return end
			local q = api.weeklyDemandNow()
			local n = q and counts(q)
			if n ~= last then last = n; refresh() end
			return
		end
		if LOOK[event] then
			local found, n = nil, 0
			for _, x in ipairs(LOOK[event]()) do if BY_ID[x] then found = x; n = n + 1 end end
			if n == 1 then keep(found) end -- (more than one offered tells nothing)
			return
		end
		if isSecret(id) or not BY_ID[id] then return end
		if event == "QUEST_TURNED_IN" then
			local k = keep(id)
			if k then k.done = type(k.done) == "table" and k.done or {}; k.done[me()] = true end
		end
		refresh()
	end))
end
