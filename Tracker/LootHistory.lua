-- ForeverTrackerPlus 3.2.6: the loot history (user: "Gear finder + history", from the list of what the journal addons
-- have; ideas only, nothing of theirs is copied). Inside a dungeon or raid, every green or better item a boss drops is
-- written down: from a boss's loot window (LOOT_OPENED, GetLootSlotLink, GetLootSourceInfo: the NPC ID of the corpse)
-- and from loot rolls (START_LOOT_ROLL, GetLootRollItemLink: the boss killed last, else "Trash"). A blue or better item
-- off any other mob is kept as "Trash". "You got it" comes from your own loot chat line (DungeonPlus.lua calls
-- api.lootHistoryMine).
-- db.lootHistory = { { id, at (time()), key (loot data key), dn (dungeon), boss, npc, char, mine }, ... } newest last,
-- 500 at most (account-wide, so every character's runs count). Shown in the run log's "Loot history" view and on
-- each run (RunLog.lua, the run card in DungeonRuns.lua), and as "Seen drop" on the Gear Finder's item tooltips.
-- CONSTRAINT: the loot APIs are old globals (not in the Forever ledger): each is checked and called in a pcall; a
-- secret value is never used.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local MAX = 500
-- 3.2.6 (user: "Remove Scourgestones from Loot History."): Minion's, Invader's and Corruptor's Scourgestone
local SKIP = { [12840] = true, [12841] = true, [12843] = true }
api.lootHistorySkip = SKIP -- (tests)
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function g(name) local fn = rawget(_G, name); return type(fn) == "function" and fn or nil end
local function list()
	if not ns.db then return {} end
	ns.db.lootHistory = type(ns.db.lootHistory) == "table" and ns.db.lootHistory or {}
	return ns.db.lootHistory
end
-- 3.2.10 (user: full names in the run log and the loot history): Forever's characters have a surname. UnitFullName gives
-- it where other clients give the realm, so old entries say "On-Fleek", "On-" or "On": all become the full name
local function me()
	local key = api.playerKey and api.playerKey()
	if key then return key end
	local ok, name, realm = pcall(UnitFullName, "player")
	if not ok or isSecret(name) or type(name) ~= "string" then return "?" end
	return name .. "-" .. (type(realm) == "string" and realm ~= "" and not isSecret(realm) and realm or (GetRealmName and GetRealmName() or ""))
end
local function idOf(link) return type(link) == "string" and not isSecret(link) and tonumber(link:match("item:(%d+)")) or nil end
local function quality(link)
	local fn = (C_Item and C_Item.GetItemInfo) or g("GetItemInfo")
	if not fn then return nil end
	local ok, _, _, q = pcall(fn, link)
	return ok and tonumber(q) or nil
end
local function npcOf(guid)
	if type(guid) ~= "string" or isSecret(guid) then return nil end
	local kind, _, _, _, _, npc = strsplit("-", guid)
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(npc)
end

local recent = {} -- [id .. ":" .. boss] = GetTime(): the same drop seen twice (loot window and roll) counts once
local seenSource = {} -- [corpse guid .. ":" .. id] = true
local function add(id, boss, npc)
	if SKIP[id] then return end
	local kind = api.dungeonInstance and api.dungeonInstance()
	if not kind then return end
	local key, e = (api.lootHere or function() end)()
	local now = GetTime and GetTime() or 0
	local rk = id .. ":" .. tostring(boss)
	if recent[rk] and now - recent[rk] < 300 then return end
	recent[rk] = now
	local l = list()
	l[#l + 1] = { id = id, at = time and time() or 0, key = key, dn = e and e.name or select(2, api.dungeonInstance()),
		boss = boss, npc = npc, char = me() }
	while #l > MAX do table.remove(l, 1) end
	if api.lootWindowRefresh then pcall(api.lootWindowRefresh) end
	if api.runLogRefresh then pcall(api.runLogRefresh) end
end
api.lootHistoryAdd = add -- (tests)

-- the boss killed last in this run (within 2 minutes), for a loot roll
local function lastBoss()
	local run = api.dungeonRunInfo and api.dungeonRunInfo()
	local k = run and run.kills and run.kills[#run.kills]
	if k and GetTime and run.start and (GetTime() - run.start) - (tonumber(k[2]) or 0) < 120 then return k[1] end
	return nil
end

local function onLootOpened()
	local num, slotLink, source = g("GetNumLootItems"), g("GetLootSlotLink"), g("GetLootSourceInfo")
	if not (num and slotLink) then return end
	local okN, n = pcall(num)
	n = okN and tonumber(n) or 0
	for i = 1, n do
		local ok, link = pcall(slotLink, i)
		local id = ok and idOf(link)
		local q = id and quality(link)
		if id and q and q >= 2 then
			local guid = source and select(2, pcall(source, i))
			local npc = npcOf(guid)
			local sk = tostring(guid) .. ":" .. id
			if not seenSource[sk] then
				seenSource[sk] = true
				local b = npc and api.lootBossByNpc and api.lootBossByNpc(npc)
				if b then add(id, b.name, npc)
				elseif q >= 3 then add(id, "Trash", nil) end
			end
		end
	end
end

local function onLootRoll(rollID)
	local fn = g("GetLootRollItemLink")
	if not fn or isSecret(rollID) then return end
	local ok, link = pcall(fn, rollID)
	local id = ok and idOf(link)
	local q = id and quality(link)
	if not (id and q and q >= 2) then return end
	local boss = lastBoss()
	if boss then add(id, boss, nil) elseif q >= 3 then add(id, "Trash", nil) end
end

-- your own loot chat line (DungeonPlus.lua): the newest entry of that item in the last 10 minutes is yours
function api.lootHistoryMine(id)
	if type(id) ~= "number" then return end
	local l = list()
	local now = time and time() or 0
	for i = #l, 1, -1 do
		local x = l[i]
		if now - (x.at or 0) > 600 then break end
		if x.id == id and not x.mine then x.mine = true; return end
	end
end

-- the history: newest first; key: only that dungeon (loot data key or name)
function api.lootHistory(key)
	local out = {}
	local l = list()
	for i = #l, 1, -1 do
		local x = l[i]
		if (not key or x.key == key or x.dn == key) and not SKIP[x.id] then out[#out + 1] = x end
	end
	return out
end
-- 3.2.6 (user: "Tooltip after killing should show what dropped, who rolled what, and won won it."): a boss's drops
-- in this run (since: the run's start, time()), oldest first
function api.lootHistoryBossDrops(boss, since)
	local out = {}
	if type(boss) ~= "string" then return out end
	local mine = me()
	for _, x in ipairs(list()) do
		if x.boss == boss and (x.at or 0) >= (since or 0) and x.char == mine and not SKIP[x.id] then out[#out + 1] = x end
	end
	return out
end
-- the dungeons in the history: { { key, name, count, last } } newest first
function api.lootHistoryDungeons()
	local by, out = {}, {}
	for _, x in ipairs(list()) do
		if not SKIP[x.id] then
			local k = x.key or x.dn or "?"
			local t = by[k]
			if not t then t = { key = k, name = x.dn or k, count = 0, last = 0 }; by[k] = t; out[#out + 1] = t end
			t.count = t.count + 1
			if (x.at or 0) > t.last then t.last = x.at or 0 end
		end
	end
	table.sort(out, function(a, b) return a.last > b.last end)
	return out
end
-- how often an item was seen dropping, and when last
function api.lootHistoryCount(id)
	local n, last, mine = 0, nil, 0
	for _, x in ipairs(list()) do
		if x.id == id then
			n = n + 1
			if not last or (x.at or 0) > last then last = x.at end
			if x.mine then mine = mine + 1 end
		end
	end
	return n, last, mine
end
function api.lootHistoryClear() if ns.db then ns.db.lootHistory = {} end end

-- 3.2.6 (user: "Loot history tooltip should show party rolls, and who won the item."): the game's roll lines in the
-- loot chat (its own text, so any language): who chose Need, Greed or Disenchant or passed, the numbers rolled and
-- who won. They go on the newest entry of that item (15 minutes at most): x.rolls = { { p = name, k = "need" /
-- "greed" / "de" / "pass", r = number } }, x.won = name
local function pattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local order, i = {}, 0
	local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	p = p:gsub("%%(%d)%%%$([sd])", function(n, t)
		order[#order + 1] = { tonumber(n), t }
		return t == "d" and "(%d+)" or "(.-)"
	end)
	p = p:gsub("%%([sd])", function(t)
		i = i + 1
		order[#order + 1] = { i, t }
		return t == "d" and "(%d+)" or "(.-)"
	end)
	return "^" .. p .. "$", order
end
-- { kind, global string, who, item, roll }: the argument numbers of the player, the item and the roll
-- 3.3.3 (user: "Rotmender's Treads were won by Dashaad Shock, but doesn't show"): WoW Forever's loot lines start with a
-- link to the loot window ("|HlootHistory:%d|h[Loot]|h: %s won: %s"), whose number counted as the first argument. It is
-- taken off the game's text and off the chat line, so the arguments are the player, the item and the roll again.
local LOOT_LINK = "|HlootHistory:.-|h.-|h:?%s*"
function api.lootLineFormat(fmt)
	if type(fmt) ~= "string" then return nil end
	local s, e = fmt:find(LOOT_LINK)
	if not s then return fmt end
	local at = tonumber(fmt:sub(s, e):match("%%(%d)%$"))
	local rest = fmt:sub(1, s - 1) .. fmt:sub(e + 1)
	if at then
		rest = rest:gsub("%%(%d)%$", function(n)
			n = tonumber(n)
			return "%" .. (n > at and n - 1 or n) .. "$"
		end)
	end
	return rest
end
function api.lootLineText(msg) return (msg:gsub(LOOT_LINK, "")) end
local ROLL_LINES = {
	{ "need", "LOOT_ROLL_NEED", 1, 2 }, { "greed", "LOOT_ROLL_GREED", 1, 2 }, { "de", "LOOT_ROLL_DISENCHANT", 1, 2 },
	{ "pass", "LOOT_ROLL_PASSED", 1, 2 }, { "pass", "LOOT_ROLL_PASSED_AUTO", 1, 2 },
	{ "need", "LOOT_ROLL_NEED_SELF", nil, 1 }, { "greed", "LOOT_ROLL_GREED_SELF", nil, 1 },
	{ "de", "LOOT_ROLL_DISENCHANT_SELF", nil, 1 }, { "pass", "LOOT_ROLL_PASSED_SELF", nil, 1 },
	{ "need", "LOOT_ROLL_ROLLED_NEED", 3, 2, 1 }, { "greed", "LOOT_ROLL_ROLLED_GREED", 3, 2, 1 },
	{ "de", "LOOT_ROLL_ROLLED_DE", 3, 2, 1 },
	{ "won", "LOOT_ROLL_WON", 1, 2 }, { "won", "LOOT_ROLL_YOU_WON", nil, 1 },
	-- (the short form of the loot chat: the winner with the roll)
	{ "won", "LOOT_ROLL_WON_NO_SPAM_NEED", 1, 3, 2 }, { "won", "LOOT_ROLL_WON_NO_SPAM_GREED", 1, 3, 2 },
	{ "won", "LOOT_ROLL_WON_NO_SPAM_DE", 1, 3, 2 }, { "won", "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", nil, 2, 1 },
	{ "won", "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", nil, 2, 1 }, { "won", "LOOT_ROLL_YOU_WON_NO_SPAM_DE", nil, 2, 1 },
	-- who picked it up: the winner when no roll line told it
	{ "got", "LOOT_ITEM", 1, 2 },
}
local rollPats
local function rollPatterns()
	if rollPats then return rollPats end
	rollPats = {}
	for _, x in ipairs(ROLL_LINES) do
		local p, order = pattern(api.lootLineFormat(rawget(_G, x[2])))
		if p then rollPats[#rollPats + 1] = { kind = x[1], pat = p, order = order, who = x[3], item = x[4], roll = x[5] } end
	end
	-- the numbered lines first ("Need Roll - 87 for [x] by Bob" is not "Bob has selected Need"), then your own lines
	-- ("You won: [x]" is not "%s won: [x]" with "You")
	local function rank(x) return (x.roll and 2 or 0) + (x.who and 0 or 1) end
	table.sort(rollPats, function(a, b) return rank(a) > rank(b) end)
	return rollPats
end
local function shortName(n)
	if type(n) ~= "string" then return nil end
	if api.playerName then
		local full, first = api.playerName()
		if full and full ~= first then -- Forever: a name after a "-" is the surname, there are no realm names
			n = n:gsub("%-$", ""):gsub("%-", " ")
			return n == first and full or n
		end
	end
	return (n:match("^([^%-]+)")) or n
end
-- entries saved without the surname (the loot history and the dungeon runs), once at login
function api.lootHistoryNames()
	local full, first
	if api.playerName then full, first = api.playerName() end
	if not (ns.db and full) or full == first then return end
	local realm = GetRealmName and GetRealmName() or ""
	if type(realm) ~= "string" or isSecret(realm) then realm = "" end
	local old = { [first] = true, [first .. "-"] = true, [first .. "-" .. realm] = true,
		[first .. "-" .. full:sub(#first + 2)] = true }
	for _, x in ipairs(list()) do if old[x.char] then x.char = full .. "-" .. realm end end
	local run = realm ~= "" and (full .. "-" .. realm) or full -- (as DungeonRuns.lua writes it)
	for _, r in ipairs(type(ns.db.dungeonRuns) == "table" and ns.db.dungeonRuns or {}) do if old[r.char] then r.char = run end end
	local last = ns.db.runSummaryLast
	if type(last) == "table" and old[last.char] then last.char = run end
end
ns.onLogin[#ns.onLogin + 1] = api.lootHistoryNames
-- the newest entry of an item, 15 minutes old at most
local function newest(id)
	local l = list()
	local now = time and time() or 0
	for i = #l, 1, -1 do
		if now - (l[i].at or 0) > 900 then return nil end
		if l[i].id == id then return l[i] end
	end
	return nil
end
-- 3.3.3: the game's own loot window data (C_LootHistory): each roll and the winner of a drop, on every change. One drop is
-- one entry: a second drop of the same item does not change the first one's winner.
local fromGame, dropEntry = setmetatable({}, { __mode = "k" }), {} -- [entry] = drop key; [drop key] = entry
local STATE = { [0] = "need", [1] = "need", [2] = "greed", [3] = "greed", [5] = "pass" } -- (4: no choice yet)
function api.lootHistoryDrop(encounterID, listKey)
	local H = rawget(_G, "C_LootHistory")
	if type(H) ~= "table" or type(H.GetSortedInfoForDrop) ~= "function" then return false end
	if type(encounterID) ~= "number" or type(listKey) ~= "number" or isSecret(encounterID) or isSecret(listKey) then return false end
	local ok, drop = pcall(H.GetSortedInfoForDrop, encounterID, listKey)
	if not ok or type(drop) ~= "table" then return false end
	local id = idOf(drop.itemHyperlink)
	if not id then return false end
	local key = encounterID .. ":" .. listKey .. ":" .. id
	local x = dropEntry[key]
	if not x or (time and time() or 0) - (x.at or 0) > 900 then
		x = newest(id)
		if not x or (fromGame[x] and fromGame[x] ~= key) then return false end
	end
	local function nameOf(r)
		if type(r) ~= "table" or isSecret(r.playerName) then return nil end
		if not isSecret(r.isSelf) and r.isSelf then return shortName(me()) end
		return shortName(r.playerName)
	end
	local rolls = {}
	if type(drop.rollInfos) == "table" then
		for _, r in ipairs(drop.rollInfos) do
			local who = nameOf(r)
			local kind = who and not isSecret(r.state) and STATE[r.state]
			if kind then rolls[#rolls + 1] = { p = who, k = kind, r = not isSecret(r.roll) and tonumber(r.roll) or nil } end
		end
	end
	if #rolls > 0 then x.rolls = rolls; fromGame[x], dropEntry[key] = key, x end
	local won = nameOf(drop.winner)
	if won then
		x.won = won
		if not isSecret(drop.winner.isSelf) and drop.winner.isSelf then x.mine = true end
		fromGame[x], dropEntry[key] = key, x
	end
	return true
end
function api.lootHistoryRollLine(msg)
	if type(msg) ~= "string" or isSecret(msg) or not msg:find("item:", 1, true) then return false end
	msg = api.lootLineText(msg)
	for _, rp in ipairs(rollPatterns()) do
		local caps = { msg:match(rp.pat) }
		if #caps > 0 then
			local args = {}
			for k, o in ipairs(rp.order) do args[o[1]] = caps[k] end
			local id = idOf(args[rp.item])
			if not id then return false end
			local who = rp.who and shortName(args[rp.who]) or shortName(me())
			local x = newest(id)
			if not x then return false end
			if rp.kind == "got" then
				if not x.won and not x.mine then x.won = who end
				return true
			end
			if rp.kind == "won" then
				x.won = who
				if not rp.who then x.mine = true end
				return true
			end
			if fromGame[x] then return true end -- (the game's loot window told its rolls already)
			x.rolls = x.rolls or {}
			local r
			for _, y in ipairs(x.rolls) do if y.p == who then r = y end end
			if not r then r = { p = who }; x.rolls[#x.rolls + 1] = r end
			r.k = rp.kind
			if rp.roll then r.r = tonumber(args[rp.roll]) end
			return true
		end
	end
	return false
end


-- 3.2.6 (user: "I liked the loot history a lot. Can you incorporate it and improve our Dungeon runs"): the history
-- of one run (DungeonRuns.lua's record: char, at = start, dur), oldest first. The same character inside the run's
-- time (2 minutes after leaving too: a late roll) is that run: one character is in one run at a time.
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or "?" end
api.lootHistoryShort = short
function api.lootHistoryForRun(r)
	local out = {}
	if type(r) ~= "table" or not r.at then return out end
	local from, to = (tonumber(r.at) or 0) - 5, (tonumber(r.at) or 0) + (tonumber(r.dur) or 0) + 120
	local who = short(r.char)
	for _, x in ipairs(list()) do
		local at = x.at or 0
		if at >= from and at <= to and short(x.char) == who and not SKIP[x.id] then out[#out + 1] = x end
	end
	return out
end
-- an item's name (quality coloured), icon and link; asks the game to load an item it does not know yet
local QCOL = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }
function api.lootHistoryItem(id)
	local name, link, q, icon
	local fn = (C_Item and C_Item.GetItemInfo) or g("GetItemInfo")
	if fn then
		local ok, n, l, qq, _, _, _, _, _, _, ic = pcall(fn, id)
		if ok and not isSecret(n) then name, link, q, icon = n, l, tonumber(qq), ic end
	end
	if not name then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		local ic = (C_Item and C_Item.GetItemIconByID) or g("GetItemIcon")
		if ic then local ok, v = pcall(ic, id); if ok then icon = v end end
		return ("|cff9d9d9dItem %d|r"):format(id), "item:" .. id, nil, icon
	end
	return ("|cff%s%s|r"):format(QCOL[q or 1] or "ffffff", name), (type(link) == "string" and link or ("item:" .. id)), q, icon
end
-- the lines under an item tooltip: where it dropped, when, the party's rolls and who got it
local KIND = { need = "|cff5fd068Need|r", greed = "|cffe8c860Greed|r", de = "|cffb085ffDisenchant|r", pass = "|cff9d9d9dPass|r" }
function api.lootHistoryTooltip(tip, x)
	if type(x) ~= "table" or not tip then return end
	tip:AddLine(" ")
	tip:AddLine(("%s, %s"):format(tostring(x.boss or "?"), tostring(x.dn or "?")), 1, 0.82, 0)
	tip:AddLine(("%s, %s"):format(date and date("%d %b %H:%M", x.at or 0) or "?", short(x.char)), 0.85, 0.85, 0.85)
	local rolls = {}
	for _, r in ipairs(type(x.rolls) == "table" and x.rolls or {}) do rolls[#rolls + 1] = r end
	table.sort(rolls, function(a, b) return (a.r or -1) > (b.r or -1) end)
	for _, r in ipairs(rolls) do
		tip:AddDoubleLine(tostring(r.p) .. (x.won == r.p and "  |cff5fd068(won)|r" or ""),
			(KIND[r.k] or tostring(r.k)) .. (r.r and ("  %d"):format(r.r) or ""), 0.9, 0.9, 0.9, 0.9, 0.9, 0.9)
	end
	if x.mine then tip:AddLine("You got it", 0.37, 0.82, 0.41)
	elseif x.won then tip:AddLine(("Won by %s"):format(x.won), 0.91, 0.78, 0.38) end
end
-- who got it, short: "you" (green), the winner (gold) or ""
function api.lootHistoryWinner(x)
	if type(x) ~= "table" then return "" end
	if x.mine then return "|cff5fd068you|r" end
	if x.won then return ("|cffe8c860%s|r"):format(x.won) end
	return ""
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "START_LOOT_ROLL", "PLAYER_ENTERING_WORLD", "CHAT_MSG_LOOT", "LOOT_HISTORY_UPDATE_DROP" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(_, event, a1, a2)
	if event == "LOOT_OPENED" then pcall(onLootOpened)
	elseif event == "LOOT_HISTORY_UPDATE_DROP" then pcall(api.lootHistoryDrop, a1, a2)
	elseif event == "START_LOOT_ROLL" then pcall(onLootRoll, a1)
	elseif event == "CHAT_MSG_LOOT" then pcall(api.lootHistoryRollLine, a1)
	elseif event == "PLAYER_ENTERING_WORLD" then wipe(seenSource) end
end)
api.lootHistoryOnEvent = function(event, a1, a2) f:GetScript("OnEvent")(f, event, a1, a2) end -- (tests)
