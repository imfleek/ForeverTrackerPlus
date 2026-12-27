-- ForeverTrackerPlus 3.3.4: what to do next (user: "Do group 3 after that's done").
--   Next dungeon   a ranked list: better gear for you there, your group's quests, the experience an hour of your last
--                  run, your level; a locked one stands last. /ftp next
--   Bring list     the items the next 20 steps of your RestedXP guide collect or buy and you do not have. /ftp bring
--   Best reward    a star on a quest that gives the best item you can get now for a slot (db.bestRewardMark)
--   Next quest     after a hand-in: a strip "Next: <quest>", who gives it; a click sets the map marker (db.nextQuest)
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Icons\\"

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function ask(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if not ok or isSecret(a) then return nil end
	return a, b, c, d, e
end
local function myLevel() return tonumber(ask(UnitLevel, "player")) or 60 end
local function many(n, one, more) return ("%d %s"):format(n, n == 1 and one or more or one .. "s") end
local function inLog(id)
	local i = C_QuestLog and ask(C_QuestLog.GetLogIndexForQuestID, id)
	return type(i) == "number" and i > 0
end
local function isDone(id) return C_QuestLog and ask(C_QuestLog.IsQuestFlaggedCompleted, id) == true end

---------------------------------------------------------------------------------------------------------------------
-- Next dungeon
---------------------------------------------------------------------------------------------------------------------
-- the experience an hour of your last run of each dungeon: [our key] = rate
local function lastRates()
	local out = {}
	local runs = ns.db and type(ns.db.dungeonRuns) == "table" and ns.db.dungeonRuns or {}
	for _, r in ipairs(runs) do -- (oldest first: the last one stays)
		local xp, sec = (tonumber(r.xp) or 0) + (tonumber(r.questXP) or 0), tonumber(r.dur) or 0
		if xp > 0 and sec >= 300 then
			local key = api.runPlace and api.runPlace(r)
			if key then out[key] = xp / sec * 3600 end
		end
	end
	return out
end
-- your quests for a dungeon (yours and your group's), and the ones you could still take: n, open
local function questsFor(key, inst)
	local seen, mine, open = {}, 0, 0
	for _, q in ipairs(api.dungeonPartyQuests and api.dungeonPartyQuests(inst.name) or {}) do seen[q.id] = true; mine = mine + 1 end
	for _, chain in ipairs(api.dungeonOurQuestChains and api.dungeonOurQuestChains(key) or {}) do
		local id = chain[#chain]
		if not seen[id] then
			if inLog(id) then mine = mine + 1 elseif not isDone(id) then open = open + 1 end
		end
	end
	return mine, open
end
-- { { key, name, lvl, gear, items, quests, open, rate, lock, score } }, the best first
function api.nextDungeons()
	local insts = ns.lootData and ns.lootData.instances
	if type(insts) ~= "table" then return {} end
	local level, out, gear = myLevel(), {}, {}
	local sheet = ask(api.lootGearSheet)
	for _, p in ipairs(type(sheet) == "table" and sheet.dungeons or {}) do if p.key then gear[p.key] = p end end
	local rates, best = level < 60 and lastRates() or {}, 0
	for _, r in pairs(rates) do best = math.max(best, r) end
	local fac = ask(UnitFactionGroup, "player")
	local side = fac == "Alliance" and "a" or fac == "Horde" and "h" or nil
	for key, inst in pairs(insts) do
		local lvl = inst.lvl
		local dungeon = type(inst.content) == "string" and inst.content:find("Dungeons", 1, true)
		local capital = api.levelCapital and api.levelCapital[key]
		if dungeon and lvl and level >= lvl[1] and level >= (lvl[2] or 0) - 2 and level <= (lvl[3] or 60) + 2
			and not (capital and side and capital ~= side) then
			local e = { key = key, name = inst.name, lvl = lvl, gear = gear[key] and gear[key].count or 0, items = gear[key] and gear[key].list or {} }
			e.quests, e.open = questsFor(key, inst)
			e.rate = rates[key]
			local lock = api.savedLockout and api.savedLockout(inst.name)
			if lock then e.lock = "Locked, " .. (api.instanceTimeShort and api.instanceTimeShort(lock.reset) or "saved") end
			local hard = not e.lock and api.hardcoreLock and api.hardcoreLock(inst.name, inst.inst)
			if hard then e.lock = "Locked, " .. api.hardcoreLockText(hard) end
			e.score = math.min(e.gear, 5) * 10 + math.min(e.quests, 5) * 9 + math.min(e.open, 4) * 2
				+ (e.rate and best > 0 and e.rate / best * 12 or 0) + ((level >= (lvl[2] or 0) and level <= (lvl[3] or 60)) and 8 or 0)
			out[#out + 1] = e
		end
	end
	table.sort(out, function(a, b)
		if (a.lock ~= nil) ~= (b.lock ~= nil) then return b.lock ~= nil end
		if a.score ~= b.score then return a.score > b.score end
		return a.name < b.name
	end)
	return out
end
local function itemName(id)
	local name = api.lootItemInfo and api.lootItemInfo(id)
	if type(name) == "string" then return name end
	name = ask(C_Item and C_Item.GetItemInfo or rawget(_G, "GetItemInfo"), id)
	return type(name) == "string" and name or "Item " .. id
end
local function dungeonRows()
	local rows = {}
	for i, e in ipairs(api.nextDungeons()) do
		local why = {}
		if e.gear > 0 then why[#why + 1] = many(e.gear, "upgrade") end
		if e.quests > 0 then why[#why + 1] = many(e.quests, "quest") .. " in the log" end
		if e.open > 0 then why[#why + 1] = many(e.open, "quest") .. " to take" end
		local tip = { e.name }
		for n, x in ipairs(e.items) do
			if n == 1 then tip[2] = "Better gear for you:" end
			if n <= 8 then tip[#tip + 1] = ("  %s: %s%s"):format(tostring(x[1]), itemName(x[3]), x[7] and ", " .. tostring(x[7]) or "") end
		end
		if e.rate then tip[#tip + 1] = ("Your last run: %s XP an hour"):format(api.levelingBig(math.floor(e.rate + 0.5))) end
		tip[#tip + 1] = "Click: its page in the Gear Finder"
		rows[i] = { place = e.key, title = i .. ".  " .. e.name, sub = #why > 0 and table.concat(why, ", ") or "nothing special for you",
			right = e.lock or (i == 1 and "Go here next") or "", rightColor = e.lock and { 1, 0.54, 0.46 } or { 0.45, 0.95, 0.45 },
			rightSub = ("level %d-%d"):format(e.lvl[2] or e.lvl[1], e.lvl[3] or 60),
			color = i == 1 and not e.lock and api.trail.C.next or nil,
			click = function() if api.openLootWindow then api.openLootWindow(e.key) end end, tip = tip }
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- Bring list
---------------------------------------------------------------------------------------------------------------------
local STEPS = 20
local TAGS = { collect = true, buy = true }
-- { { id, need, have, bank, step, buy } } in the order the guide needs them; nil: no guide
function api.bringList()
	local RXP = root.objectives and root.objectives.rxp
	local guide = RXP and RXP.currentGuide
	local at = guide and not guide.empty and tonumber((ask(RXP.GetGuideProgress)))
	if not at or type(guide.steps) ~= "table" then return nil end
	local out, by = {}, {}
	local count = C_Item and C_Item.GetItemCount or rawget(_G, "GetItemCount")
	local instant = C_Item and C_Item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
	for n = at, math.min(at + STEPS, #guide.steps) do
		local step = guide.steps[n]
		for _, e in ipairs(type(step) == "table" and not step.completed and type(step.elements) == "table" and step.elements or {}) do
			local id = type(e) == "table" and TAGS[e.tag] and tonumber(e.id)
			-- (a count that hangs on other things, as your skill, is not one we can tell)
			if id and not (e.completed or e.skip or e.subtract or e.profession or e.ignoreIfNone or (e.questId and isDone(e.questId))) then
				local x = by[id]
				if not x then
					local ok, _, _, _, _, _, class = pcall(instant or function() end, id)
					-- (a quest item is found in the quest itself: nothing to bring)
					x = { id = id, need = 0, step = n, quest = ok and class == 12 }
					by[id] = x
					if not x.quest then out[#out + 1] = x end
				end
				x.need = math.max(x.need, tonumber(e.qty) or 1)
				x.buy = x.buy or e.tag == "buy"
			end
		end
	end
	for i = #out, 1, -1 do
		local x = out[i]
		x.have = tonumber(ask(count, x.id)) or 0
		x.bank = math.max((tonumber(ask(count, x.id, true)) or 0) - x.have, 0)
		if x.have >= x.need then table.remove(out, i) end
	end
	return out
end
local function bringRows()
	local rows = {}
	for i, x in ipairs(api.bringList() or {}) do
		local missing = x.need - x.have
		local price = api.auctionPrice and api.auctionPrice(x.id)
		local icon = ask(C_Item and C_Item.GetItemIconByID or rawget(_G, "GetItemIcon"), x.id)
		rows[i] = { icon = icon or TEX .. "Bag", title = ("%d x %s"):format(missing, itemName(x.id)),
			sub = ("step %d%s"):format(x.step, x.bank > 0 and (", %d in your bank"):format(x.bank) or x.buy and ", a vendor sells it" or ""),
			right = ("%d / %d"):format(x.have, x.need),
			rightSub = type(price) == "number" and api.runGold and "auction " .. api.runGold(price * missing) or nil,
			tip = { itemName(x.id), ("Your guide needs %d at step %d. You have %d in your bags."):format(x.need, x.step, x.have) } }
	end
	return rows
end

local window
local function win()
	window = window or api.listWindow({ name = "ForeverTrackerPlusWhatNext", title = "What next", icon = "Icons\\Map",
		events = { "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "GET_ITEM_INFO_RECEIVED", "UPDATE_INSTANCE_INFO" }, tabs = {
			{ key = "dungeon", label = "Next dungeon", rows = dungeonRows, empty = "No dungeon fits your level.",
				foot = "Upgrades, quests, your past experience an hour and lockouts." },
			{ key = "bring", label = "Bring list", rows = bringRows,
				empty = "Nothing to bring: you have what the next 20 steps of your guide need. (No RestedXP guide loaded: no list.)",
				foot = "What the next 20 steps of your guide need.",
				button = { "Search auction house", function() if api.bringBuy then api.bringBuy() end end } },
			{ key = "luck", label = "Luck", rows = function() return api.luckRows and api.luckRows() or {} end,
				empty = "Nothing yet. Star items in the Gear Finder: your kills of their bosses count here.",
				foot = "How many players would have it after your kills." } } })
	return window
end
function api.openWhatNext(tab) win().open(tab) end
function api.toggleWhatNext(tab) win().toggle(tab) end

---------------------------------------------------------------------------------------------------------------------
-- The best reward's star
---------------------------------------------------------------------------------------------------------------------
local SLOTS = { { 1, "head" }, { 2, "neck" }, { 3, "shoulder" }, { 15, "back" }, { 5, "chest" }, { 9, "wrist" }, { 10, "hands" }, { 6, "waist" },
	{ 7, "legs" }, { 8, "feet" }, { 11, "finger" }, { 13, "trinket" }, { 16, "main hand" }, { 17, "off hand" }, { 18, "ranged" } }
local bestOf, building = {}, 0
-- [quest] = { id = item, slot = words }: one slot a frame, never in a fight
local function rebuild()
	building = building + 1
	local mine = building
	local function finish(new)
		local changed = false
		for q, x in pairs(new) do if not bestOf[q] or bestOf[q].id ~= x.id then changed = true end end
		for q in pairs(bestOf) do if not new[q] then changed = true end end
		bestOf = new
		if changed and api.applyLayout then api.applyLayout() end
	end
	if not (ns.db and ns.db.bestRewardMark ~= false and api.levelPicksOn and api.levelPicksOn()) then finish({}) return end
	local new, i = {}, 0
	local function step()
		if mine ~= building then return end
		if InCombatLockdown and InCombatLockdown() then C_Timer.After(2, step) return end
		i = i + 1
		local s = SLOTS[i]
		if not s then finish(new) return end
		local list = ask(api.levelGearFor, s[1])
		local x = type(list) == "table" and list[1]
		if x and x.kind == "q" and not x.soon and x.score > (tonumber((ask(api.levelWornScore, s[1]))) or 0) * 1.02 + 0.01
			and not (api.lootOwned and api.lootOwned(x.id)) then
			new[x.key] = new[x.key] or { id = x.id, slot = s[2] }
		end
		C_Timer.After(0, step)
	end
	step()
end
api.bestRewardRebuild = rebuild -- (tests)
function api.bestReward(quest)
	if ns.db and ns.db.bestRewardMark == false then return nil end
	return bestOf[quest]
end
-- the star for a quest's title (Extras.lua api.rewardSuffix)
function api.bestRewardStar(quest)
	return api.bestReward(quest) and ("  |cffffd84a|T%sStar:0|t|r"):format(TEX) or ""
end

---------------------------------------------------------------------------------------------------------------------
-- The next quest
---------------------------------------------------------------------------------------------------------------------
local SHOW = 90 -- seconds the strip stays
local nextUp, nextAt
-- the quest a hand-in opened that you can take now: id, name, giver, zone, map, x, y; nil, true: Questie is still read
function api.nextQuestAfter(id)
	if not (api.questieUnlocks and api.questieLoaded and api.questieLoaded()) then return nil end
	local list = ask(api.questieUnlocks, id)
	if type(list) ~= "table" then return nil, true end
	local level = myLevel()
	for _, u in ipairs(list) do
		local q = u.quest
		local need = tonumber(ask(api.questieGet, "Quest", q, "requiredLevel")) or 0
		if not u.alsoNeeds and need <= level and not inLog(q) and not isDone(q) then
			local e = { id = q, name = api.prereqQuestName and api.prereqQuestName(q) or "Quest " .. q }
			local ok, map, x, y, zone, giver = pcall(api.guideGiverSpot or function() end, q)
			if ok then e.map, e.x, e.y, e.zone, e.giver = map, x, y, zone, giver end
			return e
		end
	end
	return nil
end
function api.nextQuestEntry()
	if not nextUp or GetTime() - nextAt > SHOW or inLog(nextUp.id) or isDone(nextUp.id) then return nil end
	local e = nextUp
	local from = e.giver and ("from %s%s"):format(e.giver, e.zone and ", " .. e.zone or "") or e.zone and "in " .. e.zone or "it follows the quest you handed in"
	local go = e.map and api.guideWaypoint and function() api.guideWaypoint(e.map, e.x, e.y, e.giver or e.name) end or nil
	return { ("|cffffd84aNext:|r %s, %s"):format(e.name, from), go, num = "!", title = "Next: " .. e.name, hint = from,
		tip = { e.name, from, go and "Click: a marker on the map" or nil } }
end
local function handedIn(id)
	if not (ns.db and ns.db.nextQuest ~= false) or type(id) ~= "number" or isSecret(id) then return end
	local tries = 0
	local function look()
		tries = tries + 1
		local e, reading = api.nextQuestAfter(id)
		if reading and tries < 5 then C_Timer.After(3, look) return end
		if not e then return end
		nextUp, nextAt = e, GetTime()
		if api.applyLayout then
			api.applyLayout()
			C_Timer.After(SHOW + 1, function() if nextUp == e then nextUp = nil; api.applyLayout() end end)
		end
	end
	-- (a quest that is taken for you at once is no news)
	C_Timer.After(1.5, look)
end
api.nextQuestHandedIn = handedIn -- (tests)

---------------------------------------------------------------------------------------------------------------------
ns.onLogin[#ns.onLogin + 1] = function()
	if api.addSlash then
		api.addSlash("next", "the best next dungeon for you, a ranked list", function() win().toggle("dungeon") end)
		api.addSlash("bring", "the items the next 20 steps of your guide need", function() win().toggle("bring") end)
	end
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED" }) do pcall(f.RegisterEvent, f, e) end
	local queued = false
	local function soon(sec)
		if queued then return end
		queued = true
		C_Timer.After(sec, function() queued = false; rebuild() end)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/WhatNext", function(_, event, id)
		if event == "QUEST_ACCEPTED" then
			if nextUp and inLog(nextUp.id) then nextUp = nil; if api.applyLayout then api.applyLayout() end end
			return
		end
		if event == "QUEST_TURNED_IN" then handedIn(id) end
		soon(3)
	end))
	soon(8)
end
