-- ForeverTrackerPlus 3.2.10 (user: "When out in the world, add a lootbag icon to the right of the LayerAnarchy button
-- on our tracker. Clicking this button will open a Gold per Hour card in the tracker, similar to our Dungeon Card.
-- Right-clicking this button will open a gold journal, that shows profitability for different farms, and profession
-- crafts."):
--   the bag     on the Quests header, right after "Quests", before the layer button (LayerButton.lua puts it right of the bag);
--               only out in the world (not in a dungeon, raid or battleground). db.goldButton (on).
--   the card    "Gold per Hour" in the tracker's top slot (Own/Frame.lua), in the Dungeon Card's look (Dungeon.lua
--               api.cardHeader / api.cardSlices): gold an hour, the time, coin and item value looted, the best items.
--               db.goldCards[character] (shown), db.goldCollapsed, db.goldSessions[character] { start, paused, idle, seen, money, items, kills }.
--   in a dungeon the same rows sit at the bottom of the Dungeon Card, when you are alone and said yes to its question
--               ("Track gold per hour in this dungeon?"). db.dungeonGoldAsk (on), db.goldDungeons[character] { key, on, started, at }.
--   the journal "Gold Journal" window: Farm (mobs from GoldData.lua plus your own loot, herbs, ore, skinning, ranked
--               by gold an hour) and Craft (the recipes you know, by profit after the 5% auction cut).
-- Prices: api.auctionPrice (TSM or Auctionator, DungeonPlus.lua), vendor prices from the item and our vendor visits.
-- Your own loot (any character) adds to the mob counts: db.goldOwn[npcID] = { k = kills, n = name, i = { [id] = n } }.
-- CONSTRAINT: loot, chat and skill APIs are called in a pcall; a secret value is never used.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local db

-- 3.2.10 (user: "Remove the black background from behind the lootbag icon. Draw our own icon in our style"): our own
-- see-through bag (tests/make_lootbag.py), as Book.tga
local BAG_ICON = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\LootBag"
local AH_CUT = 0.95
local KILLS_HOUR, NODES_HOUR = 70, 25
-- 3.2.10 (user: "You can't kill a rare 70 times in an hour." / "You can only kill dungeon bosses at most 5 times an
-- hour"): a rare respawns slowly (about 2 an hour, if you camp it); a dungeon boss is capped by the game's 5 instances an
-- hour; a raid boss once a lockout (1 here: its row stays a "worth per kill" pick)
local RARE_KILLS_HOUR, BOSS_KILLS_HOUR, RAID_BOSS_KILLS_HOUR = 2, 5, 1
-- 3.2.10 (user: "the Advanced Target Dummy is a device you can put down on ground, and then loot. So it is a possible
-- farm"): an Engineering target dummy's NPC -> the item that places it. Its loot is worth what it drops less what one
-- dummy costs you (the cheaper of its auction price and your recipe's materials); placing, killing and looting one
-- takes about 2 minutes: 30 an hour
local DUMMIES = { [2673] = 4366, [2674] = 4392, [12426] = 16023 }
local DUMMY_HOUR = 30
local CAUTION = 2 -- drops / (kills + this): one lucky drop does not top the list
local SKIN_YIELD, HIDE_YIELD, NODE_YIELD, STONE_YIELD = 1.6, 0.06, 1.8, 0.6
-- 3.2.10 (user: "You really would only find 4 black lotus an hour, and that's if you're really lucky"): herbs and ore you find
-- only a few of: item -> how many an hour (a usual hour, not a lucky one): Black Lotus 2; silver, gold and truesilver
-- ore 10 (user: "Yes, change them")
local RARE_NODE_HOUR = { [13468] = 2, [2775] = 10, [2776] = 10, [7911] = 10 }
local PRICE_OLD = 2 * 86400 -- (3.2.10, idea 5) prices older than this are called old
local SKILL = { herb = 182, mine = 186, skin = 393, fish = 356 }
local CATCHES_HOUR = 200 -- fishing catches an hour in open water
local SKILL_IDS = { 171, 164, 185, 333, 202, 129, 356, 182, 165, 186, 393, 197 }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function plain(v) if v == nil or isSecret(v) then return nil end return v end
local function now() return time and time() or 0 end

---------------------------------------------------------------------------------------------------------------------
-- money and prices
---------------------------------------------------------------------------------------------------------------------
-- "31g 5s", "44s 37c", "-1s 54c": the two biggest coins, coloured as the game's
local function coins(c)
	c = math.floor((tonumber(c) or 0) + 0.5)
	local neg = c < 0
	if neg then c = -c end
	local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
	local t
	if g > 0 then t = g .. G .. (s > 0 and (" " .. s .. S) or "")
	elseif s > 0 then t = s .. S .. (cp > 0 and (" " .. cp .. C) or "")
	else t = cp .. C end
	return (neg and "-" or "") .. t
end
api.goldCoins = coins

local priceMemo, memoAt = {}, -1
local function memoFresh()
	local t = GetTime and GetTime() or 0
	if t - memoAt > 300 then priceMemo, memoAt = {}, t end
end
-- (user: "When I stay on the list, sometimes names are lost randomly and show as "item N"."): the game keeps only a
-- limited number of items loaded and the farm list asks for thousands, so it forgets old ones: what an item once told
-- is kept here (quality.info). quality.missed: a name was not there yet, the journal draws again a second later
-- 3.3.1 (user's StutterAlert report: hundreds of item events a frame while the farm list was made): an item the game has
-- not loaded is asked for once, 10 each 0.1 s (quality.pump), the last one wanted first (the rows you look at). One the
-- game does not have, or that did not come after 2 tries, is not asked again (quality.dead)
local quality = { known = {}, wait = {}, info = {}, queue = {}, sent = {}, tries = {}, dead = {} }
function quality.ask(id)
	if quality.dead[id] then return end
	local t = GetTime and GetTime() or 0
	local at = quality.sent[id]
	if (not at or t - at >= 30) and (quality.tries[id] or 0) >= 2 then quality.dead[id] = true; return end
	quality.missed = true
	if at and t - at < 30 then return end
	-- (the background build asks for each item once; a row you look at moves to the front)
	if quality.queued and quality.queued[id] and quality.co and coroutine.running() == quality.co then return end
	quality.queued = quality.queued or {}
	quality.queued[id] = true
	quality.queue[#quality.queue + 1] = id
end
function quality.pump()
	local ask, n = C_Item and C_Item.RequestLoadItemDataByID, 0
	local t = GetTime and GetTime() or 0
	while n < 10 and #quality.queue > 0 do
		local id = table.remove(quality.queue)
		if quality.queued[id] then -- (else a second entry of one already asked for)
			quality.queued[id] = nil
			quality.sent[id], quality.tries[id] = t, (quality.tries[id] or 0) + 1
			if ask then pcall(ask, id) end
			n = n + 1
		end
	end
end
-- a pause in the background build when this frame's time is used up (no clock: each 40 calls)
function quality.breathe()
	if not quality.co or coroutine.running() ~= quality.co then return end
	if debugprofilestop then
		if debugprofilestop() < (quality.till or 0) then return end
	else
		quality.calls = (quality.calls or 0) + 1
		if quality.calls % 40 ~= 0 then return end
	end
	coroutine.yield()
end
-- table.sort cannot pause: a merge sort that can
function quality.sort(list, less)
	local n, width, from, to = #list, 1, list, {}
	while width < n do
		for lo = 1, n, width * 2 do
			local mid, hi = math.min(lo + width, n + 1), math.min(lo + width * 2, n + 1)
			local a, b = lo, mid
			for k = lo, hi - 1 do
				if a < mid and (b >= hi or not less(from[b], from[a])) then to[k] = from[a]; a = a + 1
				else to[k] = from[b]; b = b + 1 end
				if k % 100 == 0 then quality.breathe() end
			end
		end
		from, to, width = to, from, width * 2
	end
	return from
end
local function itemInfo(id)
	if quality.info[id] then return quality.info[id] end
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if not fn then return nil end
	-- (GetItemInfo of an item not loaded also asks the game for it: look first)
	if C_Item and C_Item.IsItemDataCachedByID then
		local okC, cached = pcall(C_Item.IsItemDataCachedByID, id)
		if okC and cached == false then quality.ask(id); return nil end
	elseif quality.dead[id] then return nil end
	local ok, name, link, q, ilvl, _, _, _, _, _, icon, sell, classID = pcall(fn, id)
	if not ok or not plain(name) then
		quality.ask(id)
		return nil
	end
	local i = { name = name, link = link, quality = plain(q) or 1, icon = icon, sell = plain(sell) or 0,
		ilvl = plain(ilvl), classID = plain(classID) }
	quality.info[id] = i
	return i
end
-- the game's answer (ITEM_DATA_LOAD_RESULT): what it tells is kept at once (the game forgets it again)
function quality.came(id, success)
	if not quality.sent[id] then return end
	quality.sent[id] = nil
	if success == false then quality.dead[id] = true; return end
	-- its price is worked out again when it had none, or when it turns out to be gray junk (vendor price only)
	local i = itemInfo(id)
	if i and (priceMemo[id] == false or i.quality == 0) then priceMemo[id] = nil end
end
api.goldItemQueue = quality -- (tests)
local function itemIcon(id)
	local fn = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
	local ok, ic = pcall(fn or function() end, id)
	return ok and ic or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
end
local classMemo = {}
local function itemClass(id)
	if classMemo[id] ~= nil then return classMemo[id] or nil end
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn then return nil end
	local ok, _, _, _, _, _, classID = pcall(fn, id)
	classID = ok and plain(classID) or nil
	classMemo[id] = classID or false
	return classID
end
-- an item's quality (0: gray junk), or nil while the game has not loaded the item (asked for, noted in quality.wait)
function quality.of(id)
	-- (user: "Hide white junk items with silly auction prices too."): a drop with no use counts as gray junk
	if ns.goldJunk and ns.goldJunk[id] then return 0 end
	local q = quality.known[id]
	if q == nil then
		local t = GetTime and GetTime() or 0
		if quality.wait[id] and t - quality.wait[id] < 3 then return nil end -- (asked for just now)
		local info = itemInfo(id)
		q = info and info.quality
		quality.known[id] = q
		if q == nil and not quality.dead[id] then quality.wait[id] = t end
	end
	return q
end
api.goldForgetQuality = function() priceMemo = {}; quality.sold = {}; quality.known, quality.wait, quality.info, quality.queue, quality.queued, quality.sent, quality.tries, quality.dead = {}, {}, {}, {}, {}, {}, {}, {} end -- (tests)
-- an item's worth: its auction price; with no auction addon, its vendor price. Copper and "ah" / "vendor".
-- Gray junk is worth its vendor price only (nobody buys it: one silly auction made an Old Skull "50 silver")
local function worth(id)
	memoFresh()
	local m = priceMemo[id]
	if m == nil then
		quality.breathe()
		local ah = quality.of(id) ~= 0 and api.auctionPrice and api.auctionPrice(id)
		if ah then m = { ah, "ah" }
		else
			local info = itemInfo(id)
			m = info and info.sell > 0 and { info.sell, "vendor" } or false
		end
		priceMemo[id] = m
	end
	if not m then return nil end
	return m[1], m[2]
end
api.goldWorth = worth
-- what a reagent costs you: a vendor reagent at the vendor (our vendor visits, else 4x its sell price), else the
-- auction price
local function reagentCost(id)
	if ns.goldVendorReagents and ns.goldVendorReagents[id] then
		local vc = api.vendorCost and api.vendorCost(id)
		local m = vc and not vc.c and tonumber(vc.m)
		if m then return m / (tonumber(vc.q) or 1) end
		local info = itemInfo(id)
		if info and info.sell > 0 then return info.sell * 4 end
	end
	local ah = api.auctionPrice and api.auctionPrice(id)
	if ah then return ah end
	local vc = api.vendorCost and api.vendorCost(id)
	local m = vc and not vc.c and tonumber(vc.m)
	if m then return m / (tonumber(vc.q) or 1) end
	return nil
end
api.goldReagentCost = reagentCost

---------------------------------------------------------------------------------------------------------------------
-- out in the world
---------------------------------------------------------------------------------------------------------------------
local function inWorld()
	if not IsInInstance then return true end
	local ok, inside, kind = pcall(IsInInstance)
	if not ok then return true end
	return not (inside and kind and kind ~= "none")
end
api.goldInWorld = inWorld

---------------------------------------------------------------------------------------------------------------------
-- the session (the card)
---------------------------------------------------------------------------------------------------------------------
-- 3.3.3 (user: "The gold per hour tracker should be character specific."): each character has its own farm, its own
-- card (shown or not) and its own dungeon answer. api.goldMine(name): this character's entry of db[name]
function api.goldMine(name, value)
	if not db then return nil end
	local t = db[name]
	if type(t) ~= "table" then t = {}; db[name] = t end
	local key = api.goldCharKey()
	if value ~= nil then t[key] = value or nil end -- (false: taken out)
	return t[key]
end
local function session()
	local s = api.goldMine("goldSessions")
	return type(s) == "table" and s or nil
end
local function newSession()
	return api.goldMine("goldSessions", { start = now(), idle = 0, seen = now(), money = 0, items = {}, kills = 0 })
end
-- at login: the one farm all characters shared goes to the character that logs in first; and the time since this
-- character was last in the game (s.seen, each second) does not count as farming
function api.goldLoginFarm()
	if type(db.goldSession) == "table" then
		if not session() then
			api.goldMine("goldSessions", db.goldSession)
			if db.goldCard == true then api.goldMine("goldCards", true) end
		end
	end
	db.goldSession, db.goldCard, db.goldDungeon = nil, nil, nil
	local s = session()
	if s and not s.paused and tonumber(s.seen) then s.idle = (s.idle or 0) + math.max(now() - s.seen, 0) end
	if s then s.seen = now() end
end
local function elapsed(s)
	s = s or session()
	if not s then return 0 end
	local stop = s.paused or now()
	return math.max(stop - (s.start or stop) - (s.idle or 0), 0)
end
local function itemsValue(s)
	local total, priced = 0, false
	for id, n in pairs(s and s.items or {}) do
		local p = worth(tonumber(id))
		if p then total, priced = total + p * n, true end
	end
	return total, priced
end
local function perHour(s)
	s = s or session()
	if not s then return 0 end
	local total = (s.money or 0) + itemsValue(s)
	return total * 3600 / math.max(elapsed(s), 60)
end
api.goldSession = session
api.goldElapsed = elapsed
api.goldPerHour = perHour
-- 3.3.4: the clock ran on while the card was hidden, so days later the gold an hour was near 0. A hidden card pauses
-- the farm; showing it again goes on, unless you paused it yourself.
function api.goldCardClock(on)
	local s = session()
	if not s then return end
	if not on and not s.paused then s.paused, s.hidden = now(), true
	elseif on and s.paused and s.hidden then s.idle, s.paused, s.hidden = (s.idle or 0) + math.max(now() - s.paused, 0), nil, nil end
end
-- each second: the time you are away (AFK) is not farming time
function api.goldClockTick()
	local s = session()
	if not s then return end
	local ok, afk = pcall(UnitIsAFK or function() end, "player")
	if not s.paused and ok and not isSecret(afk) and afk and tonumber(s.seen) then
		s.idle = (s.idle or 0) + math.max(now() - s.seen, 0)
	end
	s.seen = now()
	pcall(api.goldSample)
end
function api.goldPause()
	local s = session()
	if not s then return end
	s.hidden = nil
	if s.paused then s.idle, s.paused = (s.idle or 0) + (now() - s.paused), nil
	else s.paused = now() end
	if api.applyLayout then api.applyLayout() end
end
function api.goldReset()
	if api.goldLogSession then api.goldLogSession(session()) end
	newSession()
	if api.applyLayout then api.applyLayout() end
end

-- the loot and money chat lines (the game's own texts made into patterns, so other languages work too)
local function pattern(fmt, fallback)
	fmt = type(fmt) == "string" and fmt or fallback
	fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
	fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
	return "^" .. fmt .. "$"
end
local P
local function patterns()
	if P then return P end
	local function amount(g, fb) return (type(g) == "string" and g or fb):gsub("%%d", "(%%d+)") end
	P = {
		many = pattern(rawget(_G, "LOOT_ITEM_SELF_MULTIPLE"), "You receive loot: %sx%d."),
		one = pattern(rawget(_G, "LOOT_ITEM_SELF"), "You receive loot: %s."),
		gold = amount(rawget(_G, "GOLD_AMOUNT"), "%d Gold"),
		silver = amount(rawget(_G, "SILVER_AMOUNT"), "%d Silver"),
		copper = amount(rawget(_G, "COPPER_AMOUNT"), "%d Copper"),
	}
	return P
end
local function parseMoney(msg)
	if type(msg) ~= "string" or isSecret(msg) then return nil end
	local p = patterns()
	local g, s, c = tonumber(msg:match(p.gold)), tonumber(msg:match(p.silver)), tonumber(msg:match(p.copper))
	if not (g or s or c) then return nil end
	return (g or 0) * 10000 + (s or 0) * 100 + (c or 0)
end
local function parseLoot(msg)
	if type(msg) ~= "string" or isSecret(msg) then return nil end
	local p = patterns()
	local link, n = msg:match(p.many)
	if not link then link = msg:match(p.one); n = 1 end
	local id = link and tonumber(link:match("item:(%d+)"))
	if not id then return nil end
	return id, tonumber(n) or 1
end
api.goldParseMoney, api.goldParseLoot = parseMoney, parseLoot
local function counting()
	local s = session()
	return s and not s.paused and s or nil
end
function api.goldOnMoney(msg)
	local s, c = counting(), parseMoney(msg)
	if s and c then s.money = (s.money or 0) + c end
end
function api.goldOnLoot(msg)
	local s = counting()
	local id, n = parseLoot(msg)
	if s and id then s.items[id] = (s.items[id] or 0) + n end
end

-- 3.2.10 (user: "If I disenchant an acquired item, remove the item from the loot list."): when Disenchant starts, the
-- bag counts of the looted items are noted; once it worked, an item with fewer in your bags leaves the list (its dust
-- and shards come in as new loot)
do -- (a block: the file is near Lua's 200 locals)
local DISENCHANT = 13262
local deBefore, deDone -- [itemID] = count in bags when the cast began; the time the cast worked
local function bagCount(id)
	local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
	local ok, n = pcall(fn or function() end, id)
	return ok and type(n) == "number" and not isSecret(n) and n or nil
end
function api.goldOnSpell(event, unit, spellID)
	if unit ~= "player" or plain(spellID) ~= DISENCHANT then return end
	local s = session()
	if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SENT" then
		if not s then return end
		deBefore, deDone = {}, nil
		for id in pairs(s.items or {}) do deBefore[id] = bagCount(id) end
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		if deBefore then deDone = GetTime and GetTime() or 0 end
		api.goldDisenchantCheck()
	else -- failed or stopped
		if not deDone then deBefore = nil end
	end
end
function api.goldDisenchantCheck()
	if not (deBefore and deDone) then return false end
	local s = session()
	if not s then deBefore, deDone = nil, nil return false end
	for id, before in pairs(deBefore) do
		local now2 = bagCount(id)
		if before and now2 and now2 < before and s.items[id] then
			local left = s.items[id] - 1
			s.items[id] = left > 0 and left or nil
			deBefore, deDone = nil, nil
			if api.applyLayout then api.applyLayout() end
			return true
		end
	end
	-- the bags may not have changed yet: given up after 5 seconds
	if (GetTime and GetTime() or 0) - deDone > 5 then deBefore, deDone = nil, nil end
	return false
end

-- your own loot adds to the mob counts: each corpse once (a second loot is skinning or the like: left out)
local seenCorpse = {}
local function npcOf(guid)
	if type(guid) ~= "string" or isSecret(guid) then return nil end
	if not strsplit then return nil end
	-- (never "strsplit and strsplit(...)": "and" keeps the first value only, so the ID was always nil and no kill counted)
	local kind, _, _, _, _, id = strsplit("-", guid)
	if kind ~= "Creature" then return nil end
	return tonumber(id)
end
-- a kill of this farm: a mob you fought that died (Journal.lua countKill) or a corpse you loot, each corpse once
local killed, killedN = {}, 0
function api.goldOnKill(guid)
	if type(guid) ~= "string" or isSecret(guid) or killed[guid] then return end
	if killedN > 3000 then killed, killedN = {}, 0 end
	killed[guid], killedN = true, killedN + 1
	local s = counting()
	if s then s.kills = (s.kills or 0) + 1 end
end
function api.goldOnLootOpened()
	if not (GetNumLootItems and GetLootSourceInfo) then return end
	local okN, count = pcall(GetNumLootItems)
	if not okN or type(count) ~= "number" or isSecret(count) then return end
	db.goldOwn = type(db.goldOwn) == "table" and db.goldOwn or {}
	local fresh = {}
	for slot = 1, count do
		-- (one slot can hold the loot of more than one corpse: guid, count, guid, count, ...)
		local from = { pcall(GetLootSourceInfo, slot) }
		for at = 2, from[1] and #from or 0, 2 do
		local guid, qty = from[at], from[at + 1]
		local npc = npcOf(guid)
		if npc and (fresh[guid] or not seenCorpse[guid]) then
			if not fresh[guid] then
				fresh[guid] = true
				local own = db.goldOwn[npc] or { k = 0, i = {} }
				db.goldOwn[npc] = own
				own.k = own.k + 1
				if api.goldStaleFarm then api.goldStaleFarm() end -- (made again in the background, not on the next hover)
				local tg = UnitGUID and plain(UnitGUID("target"))
				if tg == guid and UnitName then own.n = plain(UnitName("target")) or own.n end
				api.goldOnKill(guid)
			end
			local link = GetLootSlotLink and select(2, pcall(GetLootSlotLink, slot))
			local id = type(link) == "string" and not isSecret(link) and tonumber(link:match("item:(%d+)"))
			if id then
				local own = db.goldOwn[npc]
				own.i[id] = (own.i[id] or 0) + (tonumber(plain(qty)) or 1)
			end
		end
		end
	end
	for guid in pairs(fresh) do seenCorpse[guid] = true end
end
end

---------------------------------------------------------------------------------------------------------------------
-- the player: level, skills
---------------------------------------------------------------------------------------------------------------------
local function playerLevel() return UnitLevel and plain(UnitLevel("player")) or 60 end
local function skills()
	local out = {}
	if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
		for _, id in ipairs(SKILL_IDS) do
			local ok, info = pcall(C_SkillInfo.GetSkillLineInfoByID, id)
			local rank = ok and type(info) == "table" and plain(info.rank)
			if type(rank) == "number" and rank > 0 then
				out[id] = { rank = rank, max = plain(info.maxRank) or rank, name = plain(info.name) or "?" }
			end
		end
	end
	if not next(out) and GetProfessions and GetProfessionInfo then
		local okP, a, b, c, d, e = pcall(GetProfessions)
		for _, idx in ipairs(okP and { a, b, c, d, e } or {}) do
			local ok, name, _, rank, maxRank, _, _, line = pcall(GetProfessionInfo, idx)
			if ok and plain(line) and plain(rank) then out[line] = { rank = rank, max = maxRank or rank, name = name } end
		end
	end
	return out
end
api.goldSkills = skills
-- the highest mob level that is grey (no experience) at your level, by the classic rule
local function grayLevel(lv)
	if lv <= 5 then return 0 end
	if lv <= 39 then return lv - math.floor(lv / 10) - 5 end
	if lv <= 59 then return lv - math.floor(lv / 5) - 1 end
	return lv - 9
end
api.goldGrayLevel = grayLevel
-- mobs below you die faster
local function pace(lv, mob)
	return math.min(2.5, math.max(0.5, 1 + 0.06 * (lv - (mob or lv))))
end
local function maxSkinLevel(rank)
	if rank >= 100 then return math.floor(rank / 5) end
	return 10 + math.floor(rank / 10)
end

---------------------------------------------------------------------------------------------------------------------
-- Farm rows
---------------------------------------------------------------------------------------------------------------------
-- an item worth farming: a trade good not made by players; with "Rare drops" also gear, recipes and gems
local RARE_CLASS = { [2] = true, [4] = true, [9] = true }
-- 3.2.10 (user: "Why aren't things like Winterfall Firewater, Winterfall E'ko, Golden Pearls etc not showing as potential
-- gold farms?"): only trade goods counted. Consumables (Firewater), quest items that trade (E'ko) and other items
-- (Big-mouth Clam, which holds the pearls) count too when the auction house has a price for them and they are not gray
local SELL_CLASS = { [0] = true, [12] = true, [15] = true }
-- 3.2.10 (user: "Add a new tab "World Epic Drops" to show/hide items such as "Plans: Lionheart Helm", "Destiny" etc."):
-- epics that any mob of the right level can drop, at about 1 in 2000 kills or less. Their own tick, apart from "Rare
-- drops". A recipe here counts only when the game says it is epic
quality.world = {}
for id in ([[647 809 810 811 812 833 867 868 869 870 871 873 940 942 943 944 1168 1169 1204 1263 1315 1443 1447 1728 1979
	1980 1981 1982 2099 2100 2163 2164 2243 2244 2245 2246 2291 2801 2824 2825 2915 3075 3475 14549 14551 14552 14553 14554
	14555 14557 14558 17007 20698 287070 12716 12717 12720 12728 14509 14510 14511 16253 22388 22389 22390]]):gmatch("%d+") do
	quality.world[tonumber(id)] = true
end
-- rare: true / false, or the list's ticks (opts: rare, worldEpics)
quality.sold, quality.soldAt, quality.SLOW, quality.DEAR = {}, 0, 0.5, 200000
-- 3.3.3 (user: "If an item barely sells on the auction house, for example has less than 0.5 daily sale rate; probably
-- not worth to farm."): fewer than 0.5 sold a day (TSM) is no farm. Not known (no TSM, no sales data): it stays.
-- (user: "Yes, keep 20g+"): an item worth 20 gold or more stays, as one sale is a lot of gold
function quality.slow(id)
	local t = GetTime and GetTime() or 0
	if t - quality.soldAt > 300 then quality.sold, quality.soldAt = {}, t end
	local s = quality.sold[id]
	if s == nil then
		s = api.auctionSoldPerDay and api.auctionSoldPerDay(id) or false
		quality.sold[id] = s
	end
	if not (s and s < quality.SLOW) then return false end
	local p = worth(id)
	return not (p and p >= quality.DEAR)
end
local function farmable(id, rare)
	if quality.slow(id) then return false end
	local epics = rare
	if type(rare) == "table" then rare, epics = rare.rare, rare.worldEpics end
	if quality.world[id] then
		local q = quality.of(id)
		if q == nil then return false end -- (not loaded yet: the list is made again when it is)
		if q >= 4 then return epics end
	end
	if ns.goldCrafted and ns.goldCrafted[id] then return false end
	if ns.goldGems and ns.goldGems[id] then return rare end
	if ns.goldOpen and ns.goldOpen[id] then return true end
	local cls = itemClass(id)
	-- (user: "junk useless items should not be shown as potential farms."): no gray item of any kind
	if (cls == 7 or RARE_CLASS[cls or -1]) and quality.of(id) == 0 then return false end
	if (cls == 2 or cls == 4) and quality.of(id) == 1 then return false end -- (white weapons and armor: vendor gear)
	if cls == 7 then return true end
	if cls and RARE_CLASS[cls] then return rare end
	if cls and SELL_CLASS[cls] then
		local ah, src = worth(id) -- (kept: the auction addon is asked once, not twice)
		if src ~= "ah" or ah <= 0 then return false end
		return (quality.of(id) or 0) > 0 -- (not loaded yet: left out; the list is made again when it is)
	end
	return false
end
api.goldFarmable = farmable
-- a chance as text: 38%, 4.1%, 0.51%, <0.01%
function api.goldPct(c)
	c = (c or 0) * 100
	if c >= 10 then return ("%d%%"):format(math.floor(c + 0.5)) end
	if c >= 1 then return ("%.1f%%"):format(c) end
	if c >= 0.01 then return ("%.2f%%"):format(c) end
	return "<0.01%"
end
local function confidenceColor(kills)
	if kills >= 50 then return "|cff40ff40" elseif kills >= 15 then return "|cff9be35a" elseif kills >= 5 then return "|cffffd100" end
	return "|cffff8040"
end
local function levelColor(lmin, lmax, lv)
	if not lmax then return "|cff999999" end
	local gray = grayLevel(lv)
	if lv >= 60 then return "|cffffffff" end
	if lmin and lmin > gray then return "|cff40ff40" end
	if lmax > gray then return "|cffffd100" end
	return "|cff999999"
end
local function mapName(map)
	if not (map and C_Map and C_Map.GetMapInfo) then return "" end
	local ok, info = pcall(C_Map.GetMapInfo, map)
	return ok and type(info) == "table" and plain(info.name) or ""
end

-- 3.2.10 (user: "Some source lines are empty in the Gold Journal"; "Zone list should also show Instances, Dungeons &
-- Raid location"; "Best source should read as "Rare: Lord Maldazzar", "World: Devilsaur""): what kind of mob it is and
-- where. 949 mobs in GoldData.lua have no name, and most dungeon mobs have no map. The name: the data's, else the
-- game's (a unit link's tooltip, as the gold addon does), else Questie's, else the name you saw when you looted it.
-- The kind and place: Questie's zone for the mob (a dungeon or raid area, by its name), else the data's map.
-- kind: "World", "Rare", "Dungeon", "Raid", "Battleground" or "Instance" (inside, but which one is not known).
local RAID_AREAS = { [16597] = true, [16871] = true, [2717] = true, [2677] = true, [2159] = true, [1977] = true, [3429] = true, [3428] = true, [3456] = true }
local BG_MAPS = { [1459] = "Alterac Valley", [1460] = "Warsong Gulch", [1461] = "Arathi Basin" }
local INSIDE = { Dungeon = true, Raid = true, Battleground = true, Instance = true }
local KIND_COLOR = { World = "|cff9d9d9d", Object = "|cff7fd4c8", Fishing = "|cff6fd0ff", Rare = "|cffc8b4ff", Dungeon = "|cff6fb7ff", Raid = "|cffff9d4d",
	Battleground = "|cffff6060", Instance = "|cff6fb7ff" }
local rareSet
local function isRare(npc)
	if not rareSet then
		rareSet = {}
		for _, list in pairs(ns.rareSpots or {}) do
			for _, r in ipairs(list) do if type(r) == "table" and r[1] then rareSet[r[1]] = true end end
		end
	end
	return rareSet[npc] == true
end
-- (user: "why don't some mobs have a level shown?"): new WoW Forever mobs have no level in the data and Questie does
-- not know them; the game's tooltip for the mob ("Level 55 Elite") gives it: its "Level %s" text as a pattern
local levelPatterns
local function levelOf(text)
	if type(text) ~= "string" or isSecret(text) then return nil end
	if not levelPatterns then
		levelPatterns = {}
		for _, g in ipairs({ "TOOLTIP_UNIT_LEVEL", "UNIT_LEVEL_TEMPLATE" }) do
			local f = rawget(_G, g)
			if type(f) == "string" then
				f = f:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%[sd]", "(%%d+)")
				levelPatterns[#levelPatterns + 1] = f
			end
		end
		levelPatterns[#levelPatterns + 1] = "Level (%d+)"
	end
	for _, pat in ipairs(levelPatterns) do
		local n = tonumber(text:match(pat))
		if n and n > 0 and n < 100 then return n end
	end
	return nil
end
api.goldLevelOf = levelOf -- (tests)
-- the game's name and level for an NPC (a unit link's tooltip)
local function unitInfo(npc)
	local T = C_TooltipInfo
	if not (T and T.GetHyperlink) then return nil end
	local ok, data = pcall(T.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npc))
	local lines = ok and type(data) == "table" and type(data.lines) == "table" and data.lines or nil
	if not lines then return nil end
	local name = lines[1] and plain(lines[1].leftText)
	local level
	for i = 2, math.min(#lines, 4) do
		level = lines[i] and levelOf(plain(lines[i].leftText))
		if level then break end
	end
	return type(name) == "string" and name ~= "" and name or nil, level
end
-- 3.2.10 (user's tooltip "Where: Kalimdor"): some mobs' data has only the continent's map (or the world's): that is
-- no zone, so it is not shown as one; Questie's zone for the mob is used instead, else no zone
local roughMemo = {}
local function mapIsRough(map)
	if not map then return false end
	local m = roughMemo[map]
	if m ~= nil then return m end
	m = false
	if C_Map and C_Map.GetMapInfo then
		local ok, info = pcall(C_Map.GetMapInfo, map)
		local t = ok and type(info) == "table" and plain(info.mapType)
		local enum = Enum and Enum.UIMapType
		m = type(t) == "number" and enum and enum.Continent and t <= enum.Continent or false
	end
	roughMemo[map] = m
	return m
end
api.goldMapIsRough = mapIsRough
local function mapIsInstance(map)
	if not (map and C_Map and C_Map.GetMapInfo) then return false end
	local ok, info = pcall(C_Map.GetMapInfo, map)
	local t = ok and type(info) == "table" and plain(info.mapType)
	local enum = Enum and Enum.UIMapType
	return type(t) == "number" and enum and enum.Dungeon and t >= enum.Dungeon or false
end
local mobMeta, nameTries = {}, {}
-- 3.2.10 (user: "Nanaya is in Shaper's Terrace. Azurepetal Trapper's are in Shaper's Terrace" / "You can only kill
-- dungeon bosses at most 5 times an hour" / "Items like Defias Enforcer's Chest is missing, basically new BoEs from new
-- dungeons"): the loot journal's data (LootData.lua, LootForever.lua) knows each dungeon's and raid's bosses (NPC IDs),
-- their drops with chances, and each place's trash loot. Index: boss[npc] = { name, raid, boss }, only[item] = the one
-- place that drops it.
local lootIdx
-- (3.3.2: the loot data's short names; the raids' own names, as in ns.goldInstances: one name per place)
local RAID_NAMES = { ["Mount Hyjal"] = "Hyjal Summit", ["Barrow Deeps"] = "The Barrow Deeps" }
local function lootIndex()
	if lootIdx then return lootIdx end
	local lootIdxNew = { boss = {}, only = {}, places = {} }
	local D = ns.lootData
	local seenIn = {}
	for key, e in pairs(D and D.instances or {}) do
		local raid = tostring(e.content or ""):find("Raid") ~= nil
		local place = { key = key, name = RAID_NAMES[e.name] or e.name or key, raid = raid }
		lootIdxNew.places[key] = place
		quality.breathe()
		for _, b in ipairs(e.bosses or {}) do
			if type(b.npc) == "number" and not lootIdxNew.boss[b.npc] then
				lootIdxNew.boss[b.npc] = { place = place, name = b.name, boss = b }
			end
			for _, it in ipairs(b.items or {}) do
				if type(it) == "number" then
					seenIn[it] = seenIn[it] or {}
					seenIn[it][key] = true
				end
			end
		end
	end
	-- WoW Forever's own NPCs get IDs in batches, one place at a time: a new mob of unknown zone whose nearby IDs (within
	-- 60) all belong to one dungeon is in it (Azurepetal Trapper 261770 beside Nanaya 261809, Shaper's Terrace).
	-- Anchors: the bosses above and the data's mobs with a dungeon area.
	local anchors = {}
	for npc, b in pairs(lootIdxNew.boss) do if npc >= 200000 then anchors[#anchors + 1] = { npc, b.place } end end
	local byArea = {}
	for npc, row in pairs(ns.goldMobs or {}) do
		local a = row[9]
		if npc >= 200000 and a and a > 0 and ns.goldInstances and ns.goldInstances[a] then
			byArea[a] = byArea[a] or { key = "area" .. a, name = ns.goldInstances[a], raid = RAID_AREAS[a] or false }
			anchors[#anchors + 1] = { npc, byArea[a] }
		end
	end
	table.sort(anchors, function(a, b) return a[1] < b[1] end)
	lootIdxNew.anchors = anchors
	for it, keys in pairs(seenIn) do
		local only, n = nil, 0
		for k in pairs(keys) do only = k; n = n + 1 end
		-- (wings that share loot, like Dire Maul or Scarlet Monastery, count as one when their names start alike)
		if n == 1 then lootIdxNew.only[it] = lootIdxNew.places[only] end
	end
	lootIdx = lootIdxNew -- (only when ready: the background build can pause above)
	return lootIdx
end
api.goldLootIndex = lootIndex
api.goldForgetLoot = function() lootIdx = nil end
local function placeKey(name) return (tostring(name or ""):lower():gsub("^the ", ""):gsub("[^%a]", "")) end
-- the place a mob of unknown zone belongs to: its boss entry, else the one place its drops come from
local function placeOf(npc, row)
	local li = lootIndex()
	local b = li.boss[npc]
	if b then return b.place, true end
	if row then
		for id in tostring(row[8] or ""):gmatch("(%d+):%d+:%d+") do
			local p = li.only[tonumber(id)]
			if p then return p, false end
		end
	end
	if npc >= 200000 then
		local found
		for _, a in ipairs(li.anchors) do
			if a[1] > npc + 60 then break end
			if a[1] >= npc - 60 then
				-- ("Shaper's Terrace" in the journal is "The Shaper's Terrace" in the zone data: the same place)
				if found and placeKey(found.name) ~= placeKey(a[2].name) then return nil end
				found = a[2]
			end
		end
		if found then return found, false end
	end
	return nil
end
local function metaOf(npc, row, own)
	local qOn = api.questieOn and api.questieOn() or false
	local m = mobMeta[npc]
	if m and (m.withQ or not qOn) then
		if not m.name then -- the game's name can come later (the tooltip is filled once the mob's data is in)
			local tries = nameTries[npc] or 0
			if tries < 3 then
				nameTries[npc] = tries + 1
				local n, l = unitInfo(npc)
				m.name = n
				if l and not m.lmin then m.lmin, m.lmax = l, l end
			end
		end
		return m
	end
	m = { withQ = qOn }
	local dataName = row and row[1] ~= "" and row[1] or nil
	local map = row and row[4] ~= 0 and row[4] or nil
	local lmin = row and row[2] ~= 0 and row[2] or nil
	local rough = mapIsRough(map)
	local need = not dataName or not map or not lmin or rough
	local q = need and qOn and api.questieNpc and api.questieNpc(npc) or nil
	local area = need and qOn and api.questieGet and tonumber((api.questieGet("Npc", npc, "zoneID"))) or nil
	-- (user's tooltip "Where: Kalimdor") Questie's area can be a whole continent too: no zone then
	if area and api.questieIsRoughArea and api.questieIsRoughArea(area) then area = nil end
	local tName, tLevel
	if not dataName or not lmin then tName, tLevel = unitInfo(npc) end
	m.name = dataName or tName or (q and q.name) or (own and own.n) or nil
	if not lmin and q and q.minLevel and q.minLevel > 0 then m.lmin, m.lmax = q.minLevel, q.maxLevel or q.minLevel end
	if not lmin and not m.lmin and tLevel then m.lmin, m.lmax = tLevel, tLevel end
	-- (user: "Check other items for missing zones too"): the data now names the dungeon or raid of a mob inside one
	local inst = row and row[9]
	local place, isBoss = placeOf(npc, row)
	m.boss = isBoss or nil
	if place and (isBoss or not map or rough) and not (inst and inst > 0) then
		m.kind = place.raid and "Raid" or "Dungeon"
		m.zone = place.name
	elseif inst and inst > 0 then
		m.kind = RAID_AREAS[inst] and "Raid" or "Dungeon"
		m.zone = ns.goldInstances and ns.goldInstances[inst]
			or (qOn and api.questieZoneName and api.questieZoneName(inst)) or nil
	elseif map and BG_MAPS[map] then
		m.kind = "Battleground"; m.zone = mapName(map); if m.zone == "" then m.zone = BG_MAPS[map] end
	elseif area and area > 0 and api.questieIsInstanceArea and api.questieIsInstanceArea(area) then
		m.kind = RAID_AREAS[area] and "Raid" or "Dungeon"
		m.zone = api.questieZoneName and api.questieZoneName(area) or nil
	elseif map and mapIsInstance(map) then
		m.kind = "Dungeon"; m.zone = mapName(map)
	elseif (not map or rough) and area and area > 0 then
		m.kind = "World"; m.zone = api.questieZoneName and api.questieZoneName(area) or nil
	elseif rough then
		m.kind = "World"
		-- (user: "Find the zones for the last 4 mobs"): a point on a continent map lies in one zone: ask the map
		local x, y = row and row[5] or 0, row and row[6] or 0
		if x > 0 and y > 0 and C_Map and C_Map.GetMapInfoAtPosition then
			local ok, info = pcall(C_Map.GetMapInfoAtPosition, map, x / 1000, y / 1000)
			if ok and info and info.name and info.name ~= "" and info.mapID ~= map then m.zone = info.name end
		end
	elseif not map then
		m.kind = "Instance"
	else
		m.kind = "World"
	end
	if m.kind == "World" and (isRare(npc) or (q and (q.rank == 2 or q.rank == 4))) then m.kind = "Rare" end
	mobMeta[npc] = m
	return m
end
api.goldMobMeta = metaOf
api.goldForgetMobs = function() mobMeta, nameTries, rareSet, roughMemo = {}, {}, nil, {}; if api.goldForgetTwins then api.goldForgetTwins() end; if api.goldForgetFarm then api.goldForgetFarm() end end -- (tests; a Questie reload)
-- "Rare: Lord Maldazzar", the kind in its colour
local function sourceText(kind, name)
	if not kind then return tostring(name or "") end
	return (KIND_COLOR[kind] or "|cff9d9d9d") .. kind .. ":|r " .. tostring(name or "")
end
api.goldSourceText = sourceText
-- 3.2.10 (user, of "Guardian Stone": best source "World: Stone Guardian" 58% in Kalimdor, and under its + "World: Stone
-- Guardian" 38% in Un'Goro Crater: "Shouldn't these two match, since it's only one source"): some WoW Forever NPC IDs
-- have a nameless data row with only a continent's map (272317, 263 kills) beside the classic mob of the same name
-- (6560, Un'Goro Crater, 2853 kills). Such a twin is folded into the one mob of its name with a real zone: their kills
-- and drops add up, and it is not listed on its own. Two or more named mobs with a real zone: nothing is folded.
local twinMemo, twinAt
-- (user: "Check other items for the same duplicate source issue"): also named mobs: the same name on the same zone
-- map with overlapping levels (an unknown level overlaps) are one source (Legashi Satyr 272307 and 280427 in Azshara,
-- the Blackmaw and Shadowvale pairs); they fold into the one with the most kills. Then a twin with only a continent
-- (or no name in the data, named by the game) folds into the one mob of its name left with a real zone.
local function levelsMeet(a, b)
	if not (a.lmin and b.lmin) then return true end
	return not (a.lmax < b.lmin or b.lmax < a.lmin)
end
local function twins()
	local t = GetTime and GetTime() or 0
	if twinMemo and (not twinAt or t - twinAt < 600) then return twinMemo end
	local groups, complete = {}, true
	for npc, row in pairs(ns.goldMobs or {}) do
		quality.breathe()
		local name = row[1] ~= "" and row[1] or nil
		local map = row[4] ~= 0 and row[4] or nil
		local meta
		if not name or (map and mapIsRough(map)) then meta = metaOf(npc, row); name = name or meta.name end
		if not name then complete = false
		elseif not (map and mapIsInstance(map)) and map ~= nil then
			local lmin = row[2] ~= 0 and row[2] or (meta and meta.lmin) or nil
			local lmax = row[3] ~= 0 and row[3] or (meta and meta.lmax) or lmin
			local e = { npc = npc, map = map, rough = mapIsRough(map), kills = row[7] or 0, lmin = lmin, lmax = lmax }
			groups[name] = groups[name] or {}
			table.insert(groups[name], e)
		end
	end
	local into, folded = {}, {}
	local function fold(e, head)
		into[head.npc] = into[head.npc] or {}
		table.insert(into[head.npc], e.npc)
		folded[e.npc] = head.npc
		head.kills = head.kills + e.kills
		if e.lmin then
			head.lmin = head.lmin and math.min(head.lmin, e.lmin) or e.lmin
			head.lmax = head.lmax and math.max(head.lmax, e.lmax or e.lmin) or e.lmax
		end
	end
	for _, list in pairs(groups) do
		table.sort(list, function(a, b) if a.kills ~= b.kills then return a.kills > b.kills end return a.npc < b.npc end)
		local heads = {}
		for _, e in ipairs(list) do
			if not e.rough then
				local head
				for _, h in ipairs(heads) do if h.map == e.map and levelsMeet(h, e) then head = h break end end
				if head then fold(e, head) else heads[#heads + 1] = e end
			end
		end
		if #heads == 1 then
			for _, e in ipairs(list) do if e.rough then fold(e, heads[1]) end end
		end
	end
	local out = { into = into, folded = folded }
	-- (a name the game has not sent yet: asked again, 10 minutes later)
	twinMemo, twinAt = out, not complete and t or nil
	return out
end
api.goldTwins = twins
api.goldForgetTwins = function() twinMemo = nil end
local function addDrops(items, dropText)
	for id, d, q in tostring(dropText):gmatch("(%d+):(%d+):(%d+)") do
		id = tonumber(id)
		local x = items[id] or { d = 0, q = 0 }
		x.d, x.q = x.d + tonumber(d), x.q + tonumber(q)
		items[id] = x
	end
end
-- drop counts checked in the game that replace the shared data (here, not in GoldData.lua: that file is made again):
-- [npcID] = { [itemID] = { drops, kills } }. Your own loot still adds to them.
ns.goldFixes = {
	[832] = { [2091] = { 6, 52 } }, -- Dust Devil, Magic Dust (user, 2026-12-12: "I killed 52, I have 6"; the data said 28%)
}
-- mobs in the data that are not in the game yet: no farm, until you loot one yourself
ns.goldNotYet = {
	[14455] = true, -- Whirling Invader (user, 2026-12-12: "Whirling Invaders aren't in-game yet.")
}
local function mobEntry(npc, row, own, extra)
	local items = {}
	local kills = (row and row[7] or 0) + (own and own.k or 0)
	if row then addDrops(items, row[8]) end
	for _, t in ipairs(extra or {}) do
		local trow = ns.goldMobs and ns.goldMobs[t]
		if trow then kills = kills + (trow[7] or 0); addDrops(items, trow[8]) end
		local town = db and type(db.goldOwn) == "table" and db.goldOwn[t]
		if town then
			kills = kills + (town.k or 0)
			for id, n in pairs(town.i or {}) do
				local x = items[id] or { d = 0, q = 0 }
				x.d, x.q = x.d + n, x.q + n
				items[id] = x
			end
		end
	end
	for id, n in pairs(own and own.i or {}) do
		local x = items[id] or { d = 0, q = 0 }
		x.d, x.q = x.d + n, x.q + n
		items[id] = x
	end
	for id, f in pairs(ns.goldFixes[npc] or {}) do -- (k: this item's own number of kills)
		local n = own and own.i and own.i[id] or 0
		items[id] = { d = f[1] + n, q = f[1] + n, k = f[2] + (own and own.k or 0) }
	end
	local meta = metaOf(npc, row, own)
	local map = row and row[4] ~= 0 and row[4] or nil
	return {
		npc = npc, name = meta.name or (own and own.n) or ("Mob #" .. npc),
		lmin = (row and row[2] ~= 0 and row[2]) or meta.lmin, lmax = (row and row[3] ~= 0 and row[3]) or meta.lmax,
		map = map, x = row and row[5] ~= 0 and row[5] / 1000 or nil, y = row and row[6] ~= 0 and row[6] / 1000 or nil,
		kills = kills, items = items, where = meta.kind, zone = meta.zone, boss = meta.boss,
	}
end

-- the Farm list. opts: allLevels, otherProfs, givesXP, knownRates, rare, byMob. Rows:
-- { kind = "mob" | "herb" | "ore" | "skin", id, name, source, lmin, lmax, chance (0-1 or text), kills, each, hour,
--   map, x, y, npc, others = { rows } (other sources of the item), drops = { rows } (a mob's items) }
-- 3.2.10 (user: "Add pearl drop rates from clams." / "What about farming container items? Like the underwater clams
-- in STV that give a Blue Pearl"): ns.goldOpen[container] = { times opened, needs Lockpicking, "item:count:stack*100" }
-- and ns.goldNodes (lootable world objects) in GoldData.lua. A container is worth what it holds when you can open it
-- (a lockbox only for a rogue), else its auction price; what it holds is listed as its own farm (Golden Pearl from a
-- murloc, inside a Big-mouth Clam).
local openMemo = {}
local function parseDrops(text, outof)
	local list = {}
	for id, c, st in tostring(text or ""):gmatch("(%d+):(%d+):(%d+)") do
		list[#list + 1] = { id = tonumber(id), rate = tonumber(c) / math.max(outof or 1, 1), stack = tonumber(st) / 100 }
	end
	table.sort(list, function(a, b) return a.rate > b.rate end)
	return list
end
local function openList(cid)
	local o = ns.goldOpen and ns.goldOpen[cid]
	if not o then return nil end
	local l = openMemo[cid]
	if not l then l = parseDrops(o[3], o[1]); openMemo[cid] = l end
	return l
end
api.goldOpenList = openList
local function canOpen(cid)
	local o = ns.goldOpen and ns.goldOpen[cid]
	if not o then return false end
	if not o[2] then return true end
	local ok, _, file = pcall(UnitClass or function() end, "player")
	return ok and plain(file) == "ROGUE"
end
api.goldCanOpen = canOpen
-- what one opened container is worth on average
local function openValue(cid)
	local l = openList(cid)
	if not l then return nil end
	local v = 0
	for _, x in ipairs(l) do
		local p = worth(x.id)
		if p then v = v + x.rate * x.stack * p end
	end
	return v
end
api.goldOpenValue = openValue

-- what one target dummy costs you: the cheaper of its auction price and the materials of your own recipe for it
function api.goldDummyCost(item)
	local ah = api.auctionPrice and api.auctionPrice(item)
	local best = ah and ah > 0 and ah or nil
	local mine = db and type(db.goldRecipes) == "table" and db.goldRecipes[api.goldCharKey and api.goldCharKey() or ""] or nil
	for _, prof in pairs(mine or {}) do
		for _, rec in pairs(prof.list or {}) do
			if rec.o == item then
				local mats, ok = 0, true
				for i = 1, #(rec.r or {}) - 1, 2 do
					local c = reagentCost(rec.r[i])
					if c then mats = mats + c * rec.r[i + 1] else ok = false end
				end
				if ok then
					mats = mats / math.max(rec.q or 1, 1)
					if not best or mats < best then best = mats end
				end
			end
		end
	end
	return best
end

-- 3.2.10 (user: "When I hover my mouse over the Gold Journal on the GPH card, my game lagspikes hard. Also lagspikes
-- when clicking it to open."): the list ranks ~3,900 mobs and asks the auction addon for every drop's price. It is now
-- kept (farmCache) and made again in the background a little each frame (warm), so a hover or a click only reads it.
local warmCo
local function buildFarmRows(opts)
	opts = opts or {}
	quality.wait = {}
	local lv = playerLevel()
	local gray = grayLevel(lv)
	local sk = skills()
	local byItem, mobRows = {}, {}
	local function add(row)
		if not row.hour or row.hour <= 0 then return end
		local best = byItem[row.id]
		if not best then byItem[row.id] = row; row.others = {}
		elseif row.hour > best.hour then
			row.others = best.others; best.others = nil
			table.insert(row.others, 1, best)
			byItem[row.id] = row
		else best.others[#best.others + 1] = row end
	end
	-- mobs
	local own = db and type(db.goldOwn) == "table" and db.goldOwn or {}
	local seen = {}
	local tw = twins()
	local bossSeen, dropped = {}, {}
	local function doMob(npc, row)
		-- (speed) the level filters before the drop list is read
		if row and not opts.allLevels and (row[2] or 0) > lv + 2 then return end
		if row and opts.givesXP and lv < 60 and (row[3] or 0) > 0 and row[3] <= gray then return end
		if tw.folded[npc] or (ns.goldNotYet[npc] and not own[npc]) then return end
		local m = mobEntry(npc, row, own[npc], tw.into[npc])
		if m.kills < 1 then return end
		if not opts.allLevels and m.lmin and m.lmin > lv + 2 then return end
		if opts.givesXP and lv < 60 and m.lmax and m.lmax <= gray then return end
		if opts.knownRates and m.kills < 50 then return end
		if opts.hideDungeons and INSIDE[m.where] then return end
		local kph = KILLS_HOUR * pace(lv, m.lmax)
		local dummyItem, dummyCost, dummyFactor = DUMMIES[npc], nil, 1
		if dummyItem then
			dummyCost = api.goldDummyCost(dummyItem)
			if not dummyCost then return end -- (no price for the dummy: its profit is not known)
			kph = DUMMY_HOUR
			local total = 0
			for id, x in pairs(m.items) do
				local p = farmable(id, opts) and worth(id)
				if p and p > 0 then total = total + x.q / ((x.k or m.kills) + CAUTION) * p end
			end
			if total <= dummyCost then return end -- (a dummy that loses money is no farm)
			dummyFactor = (total - dummyCost) / total
		end
		if m.boss then kph = math.min(kph, m.where == "Raid" and RAID_BOSS_KILLS_HOUR or BOSS_KILLS_HOUR)
		elseif m.where == "Rare" then kph = math.min(kph, RARE_KILLS_HOUR) end
		bossSeen[npc] = true
		local mobEach, top, drops = 0, nil, {}
		for id, x in pairs(m.items) do
			if farmable(id, opts) then
				local p = worth(id)
				local open = canOpen(id)
				if open then
					local ov = openValue(id)
					if ov and ov > (p or 0) then p = ov end
				end
				if p and p > 0 then
					local kills = x.k or m.kills
					local units = x.q / (kills + CAUTION)
					local r = { kind = "mob", id = id, source = m.name, lmin = m.lmin, lmax = m.lmax,
						chance = x.d / kills, kills = kills, each = p, hour = units * kph * p * dummyFactor, perKill = units * p,
						map = m.map, x = m.x, y = m.y, npc = npc, where = m.where, zone = m.zone, kph = kph,
						dummy = dummyItem, dummyCost = dummyCost }
					dropped[id] = true
					add(r)
					drops[#drops + 1] = r
					mobEach = mobEach + units * p
					if not top or r.hour > top.hour then top = r end
					-- what the container holds, each as its own farm (not added to the mob's total: the container is)
					if open then
						for _, c in ipairs(openList(id)) do
							local pc = c.id ~= id and farmable(c.id, opts) and worth(c.id)
							if pc and pc > 0 then
								local cu = units * c.rate * c.stack
								add({ kind = "mob", id = c.id, source = m.name, via = id, viaRate = c.rate,
									lmin = m.lmin, lmax = m.lmax, chance = x.d / kills * c.rate, kills = kills, each = pc,
									hour = cu * kph * pc, perKill = cu * pc, map = m.map, x = m.x, y = m.y, npc = npc,
									where = m.where, zone = m.zone })
							end
						end
					end
				end
			end
		end
		if top then
			table.sort(drops, function(a, b) return a.hour > b.hour end)
			local net = mobEach - (dummyCost or 0)
			mobRows[#mobRows + 1] = { kind = "mob", id = top.id, mob = m.name, source = top.id, lmin = m.lmin,
				lmax = m.lmax, chance = nil, kills = m.kills, each = net, hour = net * kph, map = m.map, x = m.x,
				y = m.y, npc = npc, drops = drops, where = m.where, zone = m.zone, dummy = dummyItem, dummyCost = dummyCost,
				loot = mobEach }
		end
	end
	for npc, row in pairs(ns.goldMobs or {}) do
		-- (speed) the background build pauses here and at each new price (quality.breathe)
		quality.breathe()
		seen[npc] = true; doMob(npc, row)
	end
	local more = {} -- (a copy: your loot can add a mob while the build pauses)
	for npc in pairs(own) do if not seen[npc] then more[#more + 1] = npc end end
	for _, npc in ipairs(more) do doMob(npc, nil) end
	-- (user: "Items like Defias Enforcer's Chest is missing, basically new BoEs from new dungeons"): the loot journal's
	-- bosses that the players' loot data lacks, with the journal's drop chances; and each place's trash loot that no
	-- mob in the data dropped: its chance a kill is not known, so it shows with "?" an hour, below the rest
	if not opts.hideDungeons then
		local li = lootIndex()
		local D = ns.lootData
		for npc, b in pairs(li.boss) do
			local chances = D and D.drop and D.drop[npc]
			local lvl = b.boss.lvl or (D.instances[b.place.key] and D.instances[b.place.key].lvl and D.instances[b.place.key].lvl[3])
			if chances and not bossSeen[npc] and (opts.allLevels or not lvl or lvl <= lv + 2) then
				local kph = b.place.raid and RAID_BOSS_KILLS_HOUR or BOSS_KILLS_HOUR
				for id, pct in pairs(chances) do
					local p = farmable(id, opts) and worth(id)
					if p and p > 0 and type(pct) == "number" and pct > 0 then
						add({ kind = "mob", id = id, source = b.name, lmin = lvl, lmax = lvl, chance = pct / 100, kills = 50,
							each = p, hour = pct / 100 * kph * p, perKill = pct / 100 * p, npc = npc, kph = kph, journal = true,
							where = b.place.raid and "Raid" or "Dungeon", zone = b.place.name })
						dropped[id] = true
					end
				end
			end
		end
		for key, e in pairs(D and D.instances or {}) do
			local place = li.places[key]
			local lvl = e.lvl and e.lvl[3]
			if place and (opts.allLevels or not lvl or (e.lvl[1] or lvl) <= lv + 2) then
				for _, b in ipairs(e.bosses or {}) do
					if b.name == "Trash" then
						for _, id in ipairs(b.items or {}) do
							if type(id) == "number" and not dropped[id] and not byItem[id] then
								local p = farmable(id, opts) and worth(id)
								if p and p > 0 then
									byItem[id] = { kind = "mob", id = id, source = "Trash", chance = "?", each = p, hour = 0, unknown = true,
										where = place.raid and "Raid" or "Dungeon", zone = place.name, lmin = e.lvl and e.lvl[2], lmax = lvl, others = {} }
								end
							end
						end
					end
				end
			end
		end
	end
	-- lootable world objects (the Giant Clams under the water in Stranglethorn Vale)
	for _, o in ipairs(ns.goldNodes or {}) do
		for _, c in ipairs(parseDrops(o.drops, o.opens)) do
			local p = farmable(c.id, opts) and worth(c.id)
			if p and p > 0 then
				add({ kind = "node", id = c.id, source = o.n, chance = c.rate, kills = o.opens, each = p,
					hour = NODES_HOUR * c.rate * c.stack * p, map = o.map, x = o.x / 1000, y = o.y / 1000,
					where = "Object", zone = mapName(o.map), spawns = o.spawns })
			end
		end
	end
	-- fishing in open water (needs Fishing at the lowest skill seen there, or "Other profs"); a fished container (the
	-- Big-mouth Clam) lists what it holds too
	local fishRank = sk[SKILL.fish] and sk[SKILL.fish].rank or (opts.otherProfs and 300 or nil)
	if fishRank then
		for _, f in ipairs(ns.goldFish or {}) do
			if (f.skill or 1) <= fishRank then
				local fx, fy = tostring(f.at or ""):match("(%d+):(%d+)")
				local zone = mapName(f.map)
				for id, d, q in tostring(f.drops):gmatch("(%d+):(%d+):(%d+)") do
					id, d, q = tonumber(id), tonumber(d), tonumber(q)
					if farmable(id, opts) then
						local p = worth(id)
						local open = canOpen(id)
						if open then local ov = openValue(id); if ov and ov > (p or 0) then p = ov end end
						if p and p > 0 then
							local units = q / (f.n + CAUTION)
							local base = { kind = "fish", source = "Fishing", skill = f.skill, kills = f.n, map = f.map,
								x = fx and tonumber(fx) / 1000, y = fy and tonumber(fy) / 1000, where = "Fishing", zone = zone }
							local r = { id = id, chance = d / f.n, each = p, hour = units * CATCHES_HOUR * p }
							for k, v in pairs(base) do r[k] = v end
							add(r)
							if open then
								for _, c in ipairs(openList(id)) do
									local pc = c.id ~= id and farmable(c.id, opts) and worth(c.id)
									if pc and pc > 0 then
										local cu = units * c.rate * c.stack
										local v = { id = c.id, via = id, viaRate = c.rate, chance = d / f.n * c.rate, each = pc,
											hour = cu * CATCHES_HOUR * pc }
										for k, w in pairs(base) do v[k] = w end
										add(v)
									end
								end
							end
						end
					end
				end
			end
		end
	end
	-- gathering
	local function rank(id) return sk[id] and sk[id].rank or (opts.otherProfs and 300 or nil) end
	local herb = rank(SKILL.herb)
	if herb then
		for _, h in ipairs(ns.goldHerbs or {}) do
			local p = h.skill <= herb and worth(h.id)
			if p then
				add({ kind = "herb", id = h.id, source = "herb nodes", zones = h.zones, skill = h.skill, chance = "herb",
					each = p, count = RARE_NODE_HOUR[h.id] or NODES_HOUR * NODE_YIELD, perHour = RARE_NODE_HOUR[h.id], hour = (RARE_NODE_HOUR[h.id] or NODES_HOUR * NODE_YIELD) * p })
			end
		end
	end
	local mine = rank(SKILL.mine)
	if mine then
		for _, o in ipairs(ns.goldOres or {}) do
			local p = o.skill <= mine and worth(o.id)
			if p then
				local stone = o.stone and worth(o.stone) or 0
				add({ kind = "ore", id = o.id, source = "mining nodes", zones = o.zones, skill = o.skill, chance = "ore",
					each = p, count = RARE_NODE_HOUR[o.id] or NODES_HOUR * NODE_YIELD, perHour = RARE_NODE_HOUR[o.id],
					-- (the page's parts: the ore, and the stone that comes with it)
					parts = not RARE_NODE_HOUR[o.id] and stone > 0 and {
						{ id = o.id, each = p, count = NODES_HOUR * NODE_YIELD, hour = NODES_HOUR * NODE_YIELD * p },
						{ id = o.stone, each = stone, count = NODES_HOUR * STONE_YIELD, hour = NODES_HOUR * STONE_YIELD * stone } } or nil,
					hour = RARE_NODE_HOUR[o.id] and RARE_NODE_HOUR[o.id] * p or NODES_HOUR * (NODE_YIELD * p + STONE_YIELD * stone) })
			end
		end
	end
	local skin = rank(SKILL.skin)
	if skin then
		local top = maxSkinLevel(skin)
		for _, b in ipairs(ns.goldSkins or {}) do
			if b.min <= top and (opts.allLevels or b.min <= lv + 2) and not (opts.givesXP and lv < 60 and b.max <= gray) then
				local p = worth(b.leather)
				if p then
					local hide = b.hide and worth(b.hide) or 0
					local kph = KILLS_HOUR * pace(lv, math.min(b.max, top))
					add({ kind = "skin", id = b.leather, source = "skin beasts", lmin = b.min, lmax = math.min(b.max, top),
						chance = "skin", each = p, kph = kph, count = kph * SKIN_YIELD,
						parts = hide > 0 and { { id = b.leather, each = p, count = kph * SKIN_YIELD, hour = kph * SKIN_YIELD * p },
							{ id = b.hide, each = hide, count = kph * HIDE_YIELD, hour = kph * HIDE_YIELD * hide } } or nil,
						hour = kph * (SKIN_YIELD * p + HIDE_YIELD * hide) })
				end
			end
		end
	end
	local out = {}
	if opts.byMob then
		for _, r in ipairs(mobRows) do out[#out + 1] = r end
		for _, r in pairs(byItem) do if r.kind ~= "mob" then out[#out + 1] = r end end
	else
		for _, r in pairs(byItem) do out[#out + 1] = r end
	end
	return quality.sort(out, function(a, b) if a.hour ~= b.hour then return a.hour > b.hour end return (a.id or 0) < (b.id or 0) end)
end
local FARM_KEYS = { "allLevels", "otherProfs", "givesXP", "knownRates", "rare", "byMob", "hideDungeons", "worldEpics" }
local function farmKey(opts)
	local k = tostring(playerLevel())
	for _, f in ipairs(FARM_KEYS) do k = k .. (opts[f] and "1" or "0") end
	return k
end
local farmCache = {} -- [key] = { at = GetTime(), rows = {...} }
-- (seconds) served while younger than 10 min; made again after 9 min, or 5 min when your own loot changed it
-- (3.3.1: was 2 min, and 5 s after each corpse)
local FARM_KEEP, FARM_STALE, FARM_LOOTED = 600, 540, 300
local function copyRows(rows) local c = {} for i = 1, #rows do c[i] = rows[i] end return c end
-- 3.3.4 (memory: about 11 MB a list, and none was ever let go): lists of another level go; a list too old to show loses
-- its rows; the ones made ahead for a tick go when the journal closes
local W = { queue = {} } -- the background: W.first (the opts a window waits for), W.key (the list being made)
function W.prune(t)
	local lv = tostring(playerLevel())
	local open = api.goldJournalShown and api.goldJournalShown()
	for key, c in pairs(farmCache) do
		if c.level ~= lv or (c.opts and c.opts.once and not open) then farmCache[key] = nil
		elseif c.rows and t - c.at >= FARM_KEEP then c.rows, c.again = nil, nil end
	end
end
api.goldFarmCache = function() return farmCache end -- (tests)
function api.goldFarmRows(opts)
	opts = opts or {}
	local key, t = farmKey(opts), GetTime and GetTime() or 0
	local c = farmCache[key]
	if c and t - c.at < FARM_KEEP then return copyRows(c.rows) end
	local rows = buildFarmRows(opts)
	W.prune(t)
	farmCache[key] = { at = t, rows = rows, opts = opts, level = tostring(playerLevel()), again = next(quality.wait) and 3 or nil }
	return copyRows(rows)
end
-- (speed, user: "Still lagspikes when changing tick boxes, and opening.") the journal and the card never make a list
-- while you wait: this gives the kept list, or nil and the list is made next in the background (faster)
function api.goldFarmRowsReady(opts)
	opts = opts or {}
	local c, t = farmCache[farmKey(opts)], GetTime and GetTime() or 0
	if c and t - c.at < FARM_KEEP then return copyRows(c.rows), c.rows end -- (2nd: the kept list, to see it is the same)
	W.first = opts
	return nil
end
api.goldForgetFarm = function() farmCache = {} end
api.goldStaleFarm = function() for _, c in pairs(farmCache) do c.looted = true end end
-- the lists in use (the card's best farm here, the journal's Farm tab): made again in the background when old
function W.copy(o, extra)
	local c = {} for _, f in ipairs(FARM_KEYS) do c[f] = o[f] end
	for k, v in pairs(extra or {}) do c[k] = v end
	return c
end
-- 3.3.1 (user's StutterAlert report): only while the journal or the Gold per Hour card shows. Else nothing is made until
-- you hover or open them (W.first)
local function warmWanted()
	if not (api.goldJournalShown and api.goldJournalShown() or api.goldCardShown and api.goldCardShown()) then return {} end
	local o = db and type(db.goldOpts) == "table" and db.goldOpts or {}
	local base = W.copy(o, { byMob = false })
	local list = { base, W.copy(o) }
	-- while the journal shows: each list one tick away too (made once, not again), so a tick shows at once
	if api.goldJournalShown and api.goldJournalShown() then
		for _, f in ipairs(FARM_KEYS) do
			-- (not the Rare tick: that list is several times as big; it is made when you tick it)
			if f ~= "byMob" and not (f == "rare" and not o.rare) then list[#list + 1] = W.copy(o, { [f] = not o[f], once = true }) end
		end
		list[#list + 1] = W.copy(o, { byMob = not o.byMob, once = true })
	end
	return list
end
function W.start(o, key)
	W.key = key
	-- the prices of items not loaded then: asked again (only those, not every price)
	if farmCache[key] and farmCache[key].again then for id in pairs(quality.wait) do priceMemo[id] = nil end end
	warmCo = coroutine.create(function()
		local rows = buildFarmRows(o)
		-- items the game had not loaded: the list is made again 10 seconds later, at most 3 times
		local old = farmCache[key]
		local left = old and (old.again or 1) - 1 or 3
		local fixed = old and old.again
		farmCache[key] = { at = GetTime and GetTime() or 0, rows = rows, opts = o, level = tostring(playerLevel()),
			again = next(quality.wait) and left > 0 and left or nil }
		if fixed and api.goldOnFarmBuilt then api.goldOnFarmBuilt(true) end
	end)
	quality.co = warmCo
end
local function warmStep()
	if InCombatLockdown and InCombatLockdown() then return end
	local t = GetTime and GetTime() or 0
	-- a list a window waits for comes first: a list half made for later is dropped
	local wantKey = W.first and farmKey(W.first)
	if wantKey then
		local c = farmCache[wantKey]
		if c and t - c.at < FARM_KEEP then W.first, wantKey = nil, nil
		elseif W.key ~= wantKey then W.start(W.first, wantKey) end
	end
	if not warmCo then
		W.prune(t)
		for _, o in ipairs(W.queue[1] and W.queue or warmWanted()) do
			local key = farmKey(o)
			local c = farmCache[key]
			if not c or (not o.once and t - c.at > (c.looted and FARM_LOOTED or FARM_STALE))
				or (c.again and t - c.at > 10 and #quality.queue == 0) then W.start(o, key) break end
		end
		W.queue = {}
		if not warmCo then return end
	end
	-- about 2 ms of work a frame (6 ms while a window waits)
	local clock = debugprofilestop
	local start = clock and clock() or 0
	local budget = wantKey and 6 or 2
	quality.till = start + budget
	repeat
		local ok, err = coroutine.resume(warmCo)
		if not ok or coroutine.status(warmCo) == "dead" then
			local done = W.key
			warmCo, W.key, quality.co = nil, nil, nil
			if not ok and geterrorhandler then geterrorhandler()(err) end
			if ok and done == wantKey then
				W.first = nil
				if api.goldOnFarmBuilt then api.goldOnFarmBuilt() end
			end
			return
		end
	until not clock or clock() - start > budget
end
api.goldWarmStep = warmStep
api.goldWarmBusy = function() return warmCo ~= nil or W.first ~= nil end

---------------------------------------------------------------------------------------------------------------------
-- Craft rows: the recipes you know, read while your profession window is open
---------------------------------------------------------------------------------------------------------------------
-- (user: "there's a first & last name here. Not just "On""): the key has the surname (Core.lua api.playerKey); what
-- was saved under the first name only moves over
local function charKey()
	if api.playerKey then
		if db then api.playerKey(db.goldRecipes); api.playerKey(db.goldGoals); api.playerKey(db.goldGoalBase)
			api.playerKey(db.goldSessions); api.playerKey(db.goldCards); api.playerKey(db.goldDungeons) end
		local key = api.playerKey()
		if key then return key end
	end
	local n = UnitName and plain(UnitName("player")) or "?"
	local r = GetRealmName and plain(GetRealmName()) or "?"
	return n .. "-" .. r
end
-- the log's farms saved under the first name only get the full name (once, at login)
function api.goldLogNames()
	if not (db and type(db.goldLog) == "table" and api.playerName) then return end
	local full, first = api.playerName()
	if not full or full == first then return end
	local old = first .. "-" .. (GetRealmName and plain(GetRealmName()) or "")
	for _, e in ipairs(db.goldLog) do if e.char == old then e.char = charKey() end end
end
api.goldCharKey = charKey
-- (user: "Things are showing twice in the Craft section"): right after you switch profession windows the game can name
-- the new profession while it still gives the old one's recipes: they were saved under both. Each recipe's own
-- profession (the game's, else our crafted gear list); nil: not known
W.profs = { [2] = 164, [3] = 165, [8] = 197, [9] = 202, [10] = 333, [14] = 755 }
W.base = { [129] = true, [164] = true, [165] = true, [171] = true, [182] = true, [185] = true, [186] = true, [197] = true,
	[202] = true, [333] = true, [356] = true, [393] = true, [755] = true, [773] = true }
W.recipeProf = {}
function api.goldRecipeProf(rid, out)
	local known = W.recipeProf[rid]
	if known then return known end
	local T = C_TradeSkillUI
	if T and T.GetTradeSkillLineForRecipe then
		local ok, line, _, parent = pcall(T.GetTradeSkillLineForRecipe, rid)
		if ok then
			parent, line = plain(parent), plain(line)
			known = W.base[parent or 0] and parent or W.base[line or 0] and line or nil
		end
	end
	local c = not known and out and ns.craftReagents and ns.craftReagents[out]
	known = known or c and W.profs[c[1]] or nil
	W.recipeProf[rid] = known
	return known
end
-- takes out saved recipes that belong to another profession, or that two professions have
function api.goldCleanRecipes(mine)
	local has = {}
	for prof, p in pairs(mine or {}) do
		for rid, rec in pairs(p.list or {}) do
			local own = api.goldRecipeProf(rid, rec.o)
			if own and own ~= prof then p.list[rid] = nil
			elseif has[rid] then p.list[rid] = nil
			else has[rid] = true end
		end
	end
end
-- soft (a list update: one comes with each craft): not read again when the profession, its recipes and its skill are the
-- same as the last two times
local captured = {}
function api.goldCaptureRecipes(soft)
	local T = C_TradeSkillUI
	if not (db and T and T.GetAllRecipeIDs and T.GetRecipeInfo and T.GetRecipeSchematic) then return 0 end
	for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
		if T[f] then local ok, v = pcall(T[f]); if ok and v == true then return 0 end end
	end
	if T.IsTradeSkillReady then local ok, v = pcall(T.IsTradeSkillReady); if ok and v == false then return 0 end end
	local okB, base = pcall(T.GetBaseProfessionInfo or function() end)
	local prof = okB and type(base) == "table" and plain(base.professionID)
	if not prof or prof == 0 then return 0 end
	local okR, ids = pcall(T.GetAllRecipeIDs)
	if not okR or type(ids) ~= "table" or #ids == 0 then return 0 end
	local now3 = prof .. ":" .. #ids .. ":" .. tostring(plain(base.skillLevel)) .. ":" .. tostring(plain(base.maxSkillLevel))
	if soft and captured.key == now3 and captured.n >= 2 then return 0 end
	local list, count = {}, 0
	for _, rid in ipairs(ids) do
		local okI, info = pcall(T.GetRecipeInfo, rid)
		if okI and type(info) == "table" and info.learned and not info.isDummyRecipe and not info.isGatheringRecipe
			and not info.isSalvageRecipe and not info.isRecraft then
			local okS, sch = pcall(T.GetRecipeSchematic, rid, false)
			if okS and type(sch) == "table" then
				local out = plain(sch.outputItemID)
				if not out and T.GetRecipeOutputItemData then
					local okO, d = pcall(T.GetRecipeOutputItemData, rid)
					out = okO and type(d) == "table" and plain(d.itemID) or nil
				end
				local r = {}
				for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
					local first = slot.reagents and slot.reagents[1]
					local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
					if first and first.itemID and (slot.quantityRequired or 0) > 0 and (basic == nil or slot.reagentType == basic) then
						r[#r + 1] = first.itemID; r[#r + 1] = slot.quantityRequired
					end
				end
				local own = out and api.goldRecipeProf(rid, out)
				if out and (not own or own == prof) then
					list[rid] = { n = plain(info.name), o = out, q = ((sch.quantityMin or 1) + (sch.quantityMax or sch.quantityMin or 1)) / 2,
						r = r, d = plain(info.relativeDifficulty) }
					count = count + 1
				end
			end
		end
	end
	if count > 0 then captured.key, captured.n = now3, captured.key == now3 and captured.n + 1 or 1 end
	if count == 0 then return 0 end -- (only another profession's recipes: the window is still changing)
	db.goldRecipes = type(db.goldRecipes) == "table" and db.goldRecipes or {}
	local mine = db.goldRecipes[charKey()] or {}
	db.goldRecipes[charKey()] = mine
	mine[prof] = { name = plain(base.professionName) or "?", rank = plain(base.skillLevel), max = plain(base.maxSkillLevel), list = list }
	return count
end
-- 3.2.10 (user: "in the crafting section, add a new column which shows disenchant value, and if it's profitable to
-- do so"): what a crafted green, blue or purple weapon or armor piece disenchants into, on average, at auction prices.
-- Counts and chances: what players got in WoW Forever, summed by item level (75% dust for green armor, 75% essence for
-- green weapons; a shard 5%, 10% at item level 21-25, 3% from 51). Blue: one shard (a Nexus Crystal 3 times in 1000
-- from 56); up to item level 20 as a green, with one more dust or essence (the new blues, 2100 tries). Purple: 2-4 shards, always 1 Nexus Crystal from item level 56 (user: "on Forever you only ever get 1
-- Nexus Crystal at most"; the new epics of item level 61-65 gave 1 in 37 of 37; 1-2 is old Classic data).
-- { up to item level, dust, least, most, essence (armor), essence (weapon), least, most, shard, smaller %, shard % }
local DE = {
	{ 15, 10940, 1, 2, 10938, 10938, 1, 2, 10978, 20, 0 }, { 20, 10940, 2, 3, 10939, 10939, 1, 2, 10978, 20, 5 },
	{ 25, 10940, 4, 6, 10998, 10939, 1, 2, 10978, 15, 10 }, { 30, 11083, 1, 2, 11082, 10939, 1, 2, 11084, 20, 5 },
	{ 35, 11083, 2, 5, 11134, 11134, 1, 2, 11138, 20, 5 }, { 40, 11137, 1, 2, 11135, 11135, 1, 2, 11139, 20, 5 },
	{ 45, 11137, 2, 5, 11174, 11174, 1, 2, 11177, 20, 5 }, { 50, 11176, 1, 2, 11175, 11175, 1, 2, 11178, 20, 5 },
	{ 55, 11176, 2, 5, 16202, 16202, 1, 2, 14343, 22, 3 }, { 60, 16204, 1, 2, 16203, 16203, 1, 2, 14344, 22, 3 },
	{ 999, 16204, 2, 5, 16203, 16203, 2, 3, 14344, 22, 3 },
	NEXUS = 20725,
	-- (user: an Arcane Salvager's Boosted Disenchanting gives "a CHANCE to get +1 material on a highroll", only on the
	-- highest count, not on shards or blues; "you get on average +10%-+20% more materials from greens"). The game does
	-- not tell the chance: 45% gives +15% on a 1-2 result, the middle of what players report
	SALVAGER = 279985, BOOST = 0.45,
	-- (user: "Count the Arcane Salvager's price in the profit too"): one serves a whole batch, so each item pays a share
	BATCH = 50, -- (user: "Use 25 items per Salvager instead of 100", then "increase the 25 share to 50")
}
function DE.name(x) local i = itemInfo(x); return i and i.name or ("item " .. x) end
function DE.item(id)
	local i = itemInfo(id)
	if not i then return nil end
	return i.quality, i.ilvl, i.classID
end
-- each result one disenchant can give: { { id, n, p (its chance, 0-1), v (copper, nil: no price), plus } }; salvager:
-- beside an Arcane Salvager. nil: it cannot be disenchanted
function DE.list(id, salvager)
	local quality, ilvl, cls = DE.item(id)
	if not (quality and ilvl and (cls == 2 or cls == 4) and quality >= 2 and quality <= 4) then return nil end
	local row
	for _, r in ipairs(DE) do if ilvl <= r[1] then row = r break end end
	local out = {}
	local function add(mat, n, p, plus)
		if p <= 0 then return end
		local price = api.auctionPrice and api.auctionPrice(mat) or nil
		out[#out + 1] = { id = mat, n = n, p = p, v = price and price * n, plus = plus }
	end
	local function spread(mat, least, most, p, boost)
		local each = p / (most - least + 1)
		for n = least, most do
			if n == most and boost and salvager then
				add(mat, n, each * (1 - DE.BOOST)); add(mat, n + 1, each * DE.BOOST, true)
			else add(mat, n, each) end
		end
	end
	if quality == 4 then
		if ilvl >= 56 then add(DE.NEXUS, 1, 1) else spread(row[9], 2, 4, 1) end
	elseif quality == 3 and ilvl > 20 then
		add(row[9], 1, ilvl >= 56 and 0.997 or 1)
		if ilvl >= 56 then add(DE.NEXUS, 1, 0.003) end
	else
		local more = quality == 3 and 1 or 0 -- (a low blue: as a green, one more of each)
		local few, shard = row[10] / 100, row[11] / 100
		local many = 1 - few - shard
		spread(row[2], row[3] + more, row[4] + more, cls == 2 and few or many, true)
		spread(cls == 2 and row[6] or row[5], row[7] + more, row[8] + more, cls == 2 and many or few, true)
		add(row[9], 1, shard)
	end
	return out
end
-- the average copper one disenchant gives, what it gives (text), and its results; nil: no price, or not possible
function DE.value(id, salvager)
	local list = DE.list(id, salvager)
	if not list then return nil end
	local v, priced, names, seen = 0, false, {}, {}
	for _, x in ipairs(list) do
		if x.v then v, priced = v + x.p * x.v, true end
		if not seen[x.id] then seen[x.id] = true; names[#names + 1] = DE.name(x.id) end
	end
	if not priced then return nil end
	local last = #names > 1 and table.remove(names)
	return v, table.concat(names, ", ") .. (last and (" or " .. last) or ""), list
end
api.goldDisenchantList, api.goldDisenchantValue = DE.list, DE.value
-- a gain against its cost: "+43%" in green or "-12%" in red
function DE.pct(gain, cost)
	if not cost or cost <= 0 then return nil end
	local p = gain / cost * 100
	return (p >= 0 and "|cff40ff40+" or "|cffff6060-") .. ("%d%%|r"):format(math.floor(math.abs(p) + 0.5))
end
-- the chance that one disenchant gives more than it cost
function DE.win(list, cost)
	local p = 0
	for _, x in ipairs(list) do if x.v and x.v > cost then p = p + x.p end end
	return p
end
-- the tooltip: every result with its chance and what it gains or loses, then the same beside an Arcane Salvager
function DE.tip(t, r)
	local cost = (r.mats or 0) / math.max(r.q or 1, 1) -- (one item)
	local function line(x)
		local right
		if x.v then
			local gain = x.v - cost
			right = (gain >= 0 and "|cff40ff40+" or "|cffff6060-") .. coins(math.abs(gain)) .. "|r  " .. (DE.pct(gain, cost) or "")
		else right = "|cffff6060no price|r" end
		t:AddDoubleLine(("|T%s:14|t %dx %s  |cffbbbbbb%s|r%s"):format(itemIcon(x.id), x.n, DE.itemText(x.id), api.goldPct(x.p),
			x.plus and " |cff66ccff+1|r" or ""), right, 1, 1, 1, 1, 1, 1)
	end
	local function sums(v, list)
		local gain = v - cost
		t:AddDoubleLine("On average", (gain >= 0 and "|cff40ff40+" or "|cffff6060-") .. coins(math.abs(gain)) .. "|r  " .. (DE.pct(gain, cost) or ""), 1, 0.82, 0, 1, 1, 1)
		t:AddDoubleLine("Chance to make money", api.goldPct(DE.win(list, cost)), 1, 0.82, 0, 1, 1, 1)
	end
	local v, _, list = DE.value(r.id)
	if not v then return end
	t:AddLine(" ")
	t:AddDoubleLine("Disenchant: result and its chance", "Profit or loss", 1, 0.82, 0, 1, 0.82, 0)
	for _, x in ipairs(list) do line(x) end
	sums(v, list)
	t:AddLine(" ")
	local v2, _, list2 = DE.value(r.id, true)
	local boosted = false
	for _, x in ipairs(list2 or {}) do boosted = boosted or x.plus end
	if not boosted then
		t:AddLine("Arcane Salvager: no change (it only helps green items).", 0.4, 0.8, 1, true)
		return
	end
	t:AddLine("With an Arcane Salvager (estimate)", 0.4, 0.8, 1)
	local price = api.goldDummyCost(DE.SALVAGER) -- (the cheaper of its auction price and your own recipe's mats)
	if price then
		cost = cost + price / DE.BATCH -- (line and sums read it)
		t:AddDoubleLine(("Its price, shared by %d items"):format(DE.BATCH), ("%s  (%s each)"):format(coins(price), coins(price / DE.BATCH)), 1, 1, 1, 1, 1, 1)
	else t:AddDoubleLine("Its price", "|cffff6060no price: not counted|r", 1, 1, 1, 1, 1, 1) end
	for _, x in ipairs(list2) do line(x) end
	sums(v2, list2)
	if price and v2 > v then
		t:AddDoubleLine("The Salvager pays for itself after", ("%d items like this"):format(math.ceil(price / (v2 - v))), 1, 0.82, 0, 1, 1, 1)
	end
	t:AddLine(("It can add +1 to the highest result: good results get better, so your chance to make money mostly stays the same. The game does not tell how often: this counts %d%%, from players' reports of 10-20%% more materials."):format(math.floor(DE.BOOST * 100 + 0.5)), 0.55, 0.55, 0.55, true)
end
local DIFF = { [0] = { "orange", "|cffff8040" }, [1] = { "yellow", "|cffffff00" }, [2] = { "green", "|cff40c040" }, [3] = { "gray", "|cff808080" } }
-- { id, name, profit, sells, mats, missing (a reagent with no price), diff, prof, reagents }
function DE.sure(r) return not r.profit and -1e13 or r.missing and r.profit - 1e12 or r.profit end
function api.goldCraftRows(opts)
	opts = opts or {}
	local out = {}
	local mine = db and type(db.goldRecipes) == "table" and db.goldRecipes[charKey()] or nil
	api.goldCleanRecipes(mine)
	for _, p in pairs(mine or {}) do
		for _, rec in pairs(p.list or {}) do
			local trivial = rec.d == 3
			if opts.gray or not trivial then
				local each = api.auctionPrice and api.auctionPrice(rec.o)
				local mats, missing = 0, false
				for i = 1, #rec.r - 1, 2 do
					local c = reagentCost(rec.r[i])
					if c then mats = mats + c * rec.r[i + 1] else missing = true end
				end
				local sells = each and each * AH_CUT * (rec.q or 1) or nil
				local de, deText = DE.value(rec.o)
				if de then de = de * (rec.q or 1) end
				out[#out + 1] = { id = rec.o, name = rec.n, sells = sells, mats = mats, missing = missing,
					profit = sells and (sells - mats) or nil, diff = rec.d, prof = p.name, reagents = rec.r, q = rec.q,
					de = de, deText = deText, deProfit = de and (de - mats) or nil,
					deBest = de and not missing and de - mats > 0 and (not sells or de > sells) or false }
			end
		end
	end
	-- (3.3.4: a craft with a material of no price looked like pure profit and came first: after the others now)
	table.sort(out, function(a, b)
		local pa, pb = DE.sure(a), DE.sure(b)
		if pa ~= pb then return pa > pb end
		return (a.id or 0) < (b.id or 0)
	end)
	return out
end
api.goldHasRecipes = function()
	local mine = db and type(db.goldRecipes) == "table" and db.goldRecipes[charKey()] or nil
	return mine ~= nil and next(mine) ~= nil
end

---------------------------------------------------------------------------------------------------------------------
-- tooltips
---------------------------------------------------------------------------------------------------------------------
local function tip(owner, fn)
	if not GameTooltip then return end
	owner.ftpTip = true
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	fn(GameTooltip)
	GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function sessionTip(t)
	local s = session()
	t:AddLine("Gold per Hour", 1, 0.82, 0)
	if not s then t:AddLine("No farm running. Click the bag to start one.", 0.8, 0.8, 0.8) return end
	local items, priced = itemsValue(s)
	t:AddDoubleLine("Coin looted", coins(s.money or 0), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Items looted", coins(items), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Corpses looted", tostring(s.kills or 0), 1, 1, 1, 1, 1, 1)
	local list = {}
	for id, n in pairs(s.items or {}) do list[#list + 1] = { id = id, n = n, v = (worth(id) or 0) * n } end
	table.sort(list, function(a, b) return a.v > b.v end)
	if #list > 0 then t:AddLine(" ") end
	for i = 1, math.min(#list, 15) do
		local x = list[i]
		local info = itemInfo(x.id)
		t:AddDoubleLine(("|T%s:14|t %s x%d"):format(itemIcon(x.id), info and info.link or ("item " .. x.id), x.n), coins(x.v), 1, 1, 1, 1, 1, 1)
	end
	if #list > 15 then t:AddLine(("(%d more)"):format(#list - 15), 0.6, 0.6, 0.6) end
	if not priced and #list > 0 then t:AddLine("No auction prices: install TSM or Auctionator.", 1, 0.5, 0.3) end
	local src = api.auctionSource and api.auctionSource()
	if src then
		local age = api.auctionAge and api.auctionAge()
		local old = age and age > PRICE_OLD
		t:AddLine("Item values: " .. src .. " auction prices" .. (age and (" (" .. api.auctionAgeText(age) .. " old)") or ""),
			old and 1 or 0.6, old and 0.5 or 0.6, old and 0.25 or 0.6)
	end
	local gs = api.goldGoalState and api.goldGoalState()
	if gs then
		t:AddLine(" ")
		t:AddDoubleLine("Goal (earned)", coins(gs.have) .. " / " .. coins(gs.goal), 1, 0.82, 0, 1, 1, 1)
	end
	local best, zone = api.goldBestHere and api.goldBestHere()
	if best then
		t:AddLine(" ")
		t:AddLine("Best farm in " .. tostring(zone) .. ":", 1, 0.82, 0)
		local bi = itemInfo(best.id)
		t:AddDoubleLine((bi and bi.name or ("item " .. best.id)) .. (best.kind == "mob" and (" from " .. tostring(best.source)) or ""), coins(best.hour) .. " /h", 1, 1, 1, 1, 1, 1)
	end
	t:AddLine("Right-click the card: more", 0.6, 0.85, 1)
end

---------------------------------------------------------------------------------------------------------------------
-- the card
---------------------------------------------------------------------------------------------------------------------
local card, header, body, slices
local content -- the rows of the card; on the Gold per Hour card, or on the Dungeon Card in a dungeon (content.ftpHost)
local PAD, ICON = 10, 20
local GOLD_C = { 0.957, 0.776, 0.329 } -- the card's gold
local function cardOn() return db ~= nil and api.goldMine("goldCards") == true end
local function setCollapsed() db.goldCollapsed = not db.goldCollapsed or nil; if api.applyLayout then api.applyLayout() end end
-- (the Boss trail look's round button: Dungeon.lua)
api.goldRoundButton = api.trailButton
local function iconButton(parent, tex, onClick, tipFn)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(ICON, ICON)
	if api.goldRoundButton then api.goldRoundButton(b, tex) end -- (Dungeon.lua: the Boss trail look's round button)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(self) tip(self, tipFn) end)
	b:SetScript("OnLeave", hideTip)
	return b
end
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
-- coins without colours
local function plainCoins(c) return (coins(c):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- rounded parts that add up to the rounded sum (else "4g 36s" and "30g 55s" made "34g 92s"). From 1 gold on they are
-- whole silver, as coins() shows them. -> the parts, the sum, the unit
function api.goldAddUp(list, unit, total)
	local sum = 0
	for _, v in ipairs(list) do sum = sum + v end
	unit = unit or sum >= 10000 and 100 or 1
	total = total or math.floor(sum / unit + 1e-6) * unit
	local out, run, last = {}, 0, 0
	for i, v in ipairs(list) do
		run = run + v
		local upTo = i == #list and total or math.min(math.floor(run / unit + 1e-6) * unit, total)
		out[i], last = upTo - last, upTo
	end
	return out, total, unit
end
-- a button with round ends: b:Look(ground, edge, text colour)
function api.goldPill(parent, height, text, onClick, tipFn)
	local b = CreateFrame("Button", nil, parent)
	local function shape(sub, inset)
		local t, r = {}, height / 2 - inset
		for i = 1, 3 do t[i] = b:CreateTexture(nil, "BACKGROUND", nil, sub) end
		for i = 1, 3, 2 do
			t[i]:SetTexture(TEX .. "CircleHD")
			t[i]:SetTexCoord(i == 1 and 0 or 0.5, i == 1 and 0.5 or 1, 0, 1)
			t[i]:SetSize(r, r * 2)
			t[i]:SetPoint(i == 1 and "LEFT" or "RIGHT", b, i == 1 and "LEFT" or "RIGHT", i == 1 and inset or -inset, 0)
		end
		t[2]:SetColorTexture(1, 1, 1, 1)
		t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT")
		t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
		return t
	end
	local edge, ground = shape(1, 0), shape(2, 1)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetSize((b.text:GetStringWidth() or 60) + height + 4, height)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", onClick)
	function b:Look(bg, line, color)
		for i = 1, 3 do
			ground[i]:SetVertexColor(bg[1], bg[2], bg[3], 1)
			edge[i]:SetVertexColor(line[1], line[2], line[3], 1)
		end
		if color then self.text:SetTextColor(color[1], color[2], color[3]) end
	end
	b:SetScript("OnEnter", function(self) self.text:SetAlpha(0.8); if tipFn then tip(self, tipFn) end end)
	b:SetScript("OnLeave", function(self) self.text:SetAlpha(1); hideTip() end)
	return b
end
local function createCard()
	card = CreateFrame("Frame", "ForeverTrackerPlusGoldCard", UIParent)
	if api.cardHeader then header = api.cardHeader(card, setCollapsed)
	else
		header = CreateFrame("Frame", nil, card)
		header.Text = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		header.Text:SetPoint("LEFT", header, "LEFT", 4, 1)
	end
	header:SetHeight(26)
	header.Text:SetText("Gold per Hour")
	body = CreateFrame("Frame", nil, card)
	slices = api.cardSlices and api.cardSlices(body) or function() end
end
local function clock(sec)
	sec = math.floor(sec)
	if sec >= 3600 then return ("%d:%02d:%02d"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60) end
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function topItems(s, n)
	local list = {}
	for id, c in pairs(s and s.items or {}) do list[#list + 1] = { id = id, n = c, v = (worth(id) or 0) * c } end
	table.sort(list, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.id < b.id end)
	local out = {}
	for i = 1, math.min(n, #list) do out[i] = list[i] end
	return out
end
api.goldTopItems = topItems

-- 3.2.10 (user picked idea 1, "Session log tab: a list of your past farms: where you farmed, how long, and the gold
-- per hour"): a farm is saved when you click Start again, if it ran 5 minutes or more and made something.
-- db.goldLog = { { t = start, secs, money, items (their value then), kills, zone (where most minutes went), char,
-- top (the best item's ID) }, ... }, newest first, 100 at most. The zone minutes: s.zones[name] (the OnUpdate below).
local LOG_MAX, LOG_MIN_SECS = 100, 300
local function mainZone(s)
	local zone, most = nil, -1
	for z, n in pairs(s and s.zones or {}) do if n > most then zone, most = z, n end end
	return zone
end
local function sessionEntry(s)
	local items = itemsValue(s)
	local top = topItems(s, 1)[1]
	return { t = s.start, secs = elapsed(s), money = s.money or 0, items = items, kills = s.kills or 0, zone = mainZone(s),
		char = charKey(), top = top and top.id or nil }
end
function api.goldLogSession(s)
	if not (db and s) or elapsed(s) < LOG_MIN_SECS then return false end
	local e = sessionEntry(s)
	if e.money + e.items <= 0 then return false end
	db.goldLog = type(db.goldLog) == "table" and db.goldLog or {}
	table.insert(db.goldLog, 1, e)
	while #db.goldLog > LOG_MAX do table.remove(db.goldLog) end
	return true
end
-- the log's rows: the farm running now first, then the saved ones
local function logRows()
	local out = {}
	local s = session()
	if s and elapsed(s) > 0 then local e = sessionEntry(s); e.now = true; out[#out + 1] = e end
	for _, e in ipairs(db and type(db.goldLog) == "table" and db.goldLog or {}) do out[#out + 1] = e end
	for _, e in ipairs(out) do
		e.log = true
		e.total = (e.money or 0) + (e.items or 0)
		e.hour = e.total * 3600 / math.max(e.secs or 0, 60)
	end
	return out
end
api.goldLogRows = logRows
-- 3.2.10 (user: "Add an X to delete logs from log tab in gold journal"): one saved farm goes (e: its row)
function api.goldLogDelete(e)
	for i, v in ipairs(db and type(db.goldLog) == "table" and db.goldLog or {}) do
		if v == e then table.remove(db.goldLog, i) return true end
	end
	return false
end

-- 3.2.10 (user picked idea 2, "Gold goal: for example, "Farm 100g for the mount". It shows a bar and the time you
-- still need."): db.goldGoals[character] = copper. The card shows your gold against it, a bar, and the time left at
-- your gold an hour; the coin button on the card sets it (right-click clears it).
local function goalOf() return db and type(db.goldGoals) == "table" and tonumber(db.goldGoals[charKey()]) or nil end
local function myMoney()
	local ok, m = pcall(GetMoney or function() return 0 end)
	return ok and type(m) == "number" and not isSecret(m) and m or 0
end
-- (user: "Don't include gold you already possess in the gold goal feature."): the goal is gold to earn from the
-- moment it is set. db.goldGoalBase[character] = your copper then; gold you spend later lowers it, never below 0.
-- A goal saved before this (no base) starts counting from the first time it is read.
local function goalBase()
	db.goldGoalBase = type(db.goldGoalBase) == "table" and db.goldGoalBase or {}
	local k = charKey()
	local b = tonumber(db.goldGoalBase[k])
	if not b then b = myMoney(); db.goldGoalBase[k] = b end
	return b
end
function api.goldSetGoal(copper)
	db.goldGoals = type(db.goldGoals) == "table" and db.goldGoals or {}
	db.goldGoalBase = type(db.goldGoalBase) == "table" and db.goldGoalBase or {}
	copper = tonumber(copper)
	local k = charKey()
	db.goldGoals[k] = copper and copper > 0 and math.floor(copper) or nil
	db.goldGoalBase[k] = db.goldGoals[k] and myMoney() or nil
	if api.applyLayout then api.applyLayout() end
end
api.goldGoal = goalOf
-- { goal, have (earned since the goal was set), part (0-1), left (seconds, nil: no rate yet), done }
function api.goldGoalState()
	local goal = goalOf()
	if not goal then return nil end
	local have = math.max(0, myMoney() - goalBase())
	local st = { goal = goal, have = have, part = math.min(1, have / goal), done = have >= goal }
	local rate = perHour()
	if not st.done and rate > 0 then st.left = (goal - have) / rate * 3600 end
	return st
end
local function askGoal()
	if not StaticPopupDialogs or not StaticPopup_Show then return end
	StaticPopupDialogs.FTP_GOLD_GOAL = StaticPopupDialogs.FTP_GOLD_GOAL or {
		text = "Gold to earn from now on, for this character (in gold). The gold you have now does not count. Leave it empty for no goal.",
		button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true, timeout = 0, whileDead = true,
		hideOnEscape = true, preferredIndex = 3,
		OnShow = function(self)
			local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
			local g = goalOf()
			if eb then eb:SetText(g and tostring(math.floor(g / 10000)) or ""); eb:HighlightText() end
		end,
		OnAccept = function(self)
			local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
			local n = eb and tonumber((tostring(eb:GetText() or ""):gsub("[^%d%.]", "")))
			api.goldSetGoal(n and n * 10000 or nil)
		end,
		EditBoxOnEnterPressed = function(self)
			local p = self:GetParent()
			StaticPopupDialogs.FTP_GOLD_GOAL.OnAccept(p)
			p:Hide()
		end,
		EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
	}
	StaticPopup_Show("FTP_GOLD_GOAL")
end
api.goldAskGoal = askGoal

-- 3.2.10 (user picked idea 3, "show best farm, not rare mob stuff"): the best farm in the zone you stand in, from the
-- Farm list with your Gold Journal ticks (by item); worked out at most once a minute.
local function hereZones()
	local out = {}
	if C_Map and C_Map.GetBestMapForUnit then
		local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
		local n = ok and plain(map) and mapName(map)
		if n and n ~= "" then out[#out + 1] = n end
	end
	local z = GetRealZoneText and plain(GetRealZoneText())
	if type(z) == "string" and z ~= "" and z ~= out[1] then out[#out + 1] = z end
	return out
end
local function rowZone(r)
	if r.zone then return r.zone end
	if r.map and not mapIsRough(r.map) then local z = mapName(r.map); if z ~= "" then return z end end
	return nil
end
-- 3.3.4: this character's best saved farm in a zone: gold an hour and its log entry; nil: none yet
do
	local memo = {}
	local function sameZone(a, b)
		if type(a) ~= "string" or type(b) ~= "string" or a == "" then return false end
		if a == b then return true end
		local k = placeKey(a) -- ("The Shaper's Terrace" and "Shaper's Terrace")
		return k ~= "" and k == placeKey(b)
	end
	function api.goldBestLogged(zone)
		local log = db and type(db.goldLog) == "table" and db.goldLog or nil
		if not log or not zone then return nil end
		local me = charKey()
		if memo.zone == zone and memo.first == log[1] and memo.n == #log and memo.me == me then return memo.best, memo.e end
		local best, found
		for _, e in ipairs(log) do
			if e.char == me and sameZone(e.zone, zone) then
				local h = ((e.money or 0) + (e.items or 0)) * 3600 / math.max(e.secs or 0, 60)
				if not best or h > best then best, found = h, e end
			end
		end
		memo = { zone = zone, first = log[1], n = #log, me = me, best = best, e = found }
		return best, found
	end
end

local nearMemo = { at = -1e9 }
function api.goldBestHere(force)
	local t = GetTime and GetTime() or 0
	local zones = hereZones()
	local zkey = table.concat(zones, "|")
	if not force and nearMemo.key == zkey and t - nearMemo.at < 60 then return nearMemo.row, nearMemo.zone end
	local o = db and type(db.goldOpts) == "table" and db.goldOpts or {}
	local rows = api.goldFarmRowsReady({ allLevels = o.allLevels, otherProfs = o.otherProfs, givesXP = o.givesXP,
		knownRates = o.knownRates, rare = o.rare, hideDungeons = o.hideDungeons, worldEpics = o.worldEpics })
	-- (speed) not made yet: the last answer until the background has it (goldOnFarmBuilt)
	if not rows then return nearMemo.row, nearMemo.zone or zones[1] end
	local found, fzone
	for _, r in ipairs(rows) do
		local rz = rowZone(r)
		for _, z in ipairs(zones) do
			if (rz and rz == z) or (not rz and type(r.zones) == "string" and r.zones:find(z, 1, true)) then found, fzone = r, z break end
		end
		if found then break end
	end
	nearMemo = { at = t, key = zkey, row = found, zone = fzone or zones[1] }
	return found, nearMemo.zone
end
-- 3.3.4 (the Boss trail look): the gold an hour over this farm, for the card's graph. s.graph = { rates..., step =
-- seconds between two, at = when the next is due (seconds farmed) }: one each 30 s from the first minute on; at 41 every
-- second one goes and the step doubles, so a long farm stays 40 numbers
function api.goldSample()
	local GRAPH_MAX = 40
	local s = session()
	if not s or s.paused then return false end
	local e = elapsed(s)
	local g = type(s.graph) == "table" and s.graph or nil
	if e < (g and g.at or 60) then return false end
	if not g then g = { step = 30 }; s.graph = g end
	g[#g + 1] = math.floor(perHour(s) + 0.5)
	if #g > GRAPH_MAX then
		local n = #g
		for i = 1, n do g[i] = g[i * 2 - 1] end
		g.step = g.step * 2
	end
	g.at = e + g.step
	return true
end
local layoutContent
do -- (the file is near Lua's 200 locals: the card's rows stay in blocks)
-- the buttons, the same in both looks: { picture, click, tooltip }
local BUTTONS = {
	pause = { "Pause", function() api.goldPause() end, function(t)
		local s = session()
		t:AddLine(s and s.paused and "Go on counting" or "Pause", 1, 0.82, 0)
		t:AddLine("The time and loot stop counting while paused.", 0.8, 0.8, 0.8)
	end },
	reset = { "Reset", function() api.goldReset() end, function(t)
		t:AddLine("Start again", 1, 0.82, 0)
		t:AddLine("Sets the time and loot back to zero. A farm of 5 minutes or more goes to the Log tab.", 0.8, 0.8, 0.8, true)
	end },
	goal = { "Goal", function(_, mouse)
		if mouse == "RightButton" then api.goldSetGoal(nil) else api.goldAskGoal() end
	end, function(t)
		t:AddLine("Gold goal", 1, 0.82, 0)
		local g = api.goldGoal()
		t:AddLine(g and ("Your goal: " .. coins(g)) or "No goal set.", 1, 1, 1)
		t:AddLine("Click: set a goal for this character", 0.6, 0.85, 1)
		if g then t:AddLine("Right-click: clear the goal", 0.6, 0.85, 1) end
	end },
	journal = { "Book", function() api.goldJournalToggle() end, function(t)
		t:AddLine("Gold Journal", 1, 0.82, 0)
		t:AddLine("The best farms and crafts for you.", 0.8, 0.8, 0.8)
	end },
}
local function classicLook() return not api.trail or (api.cardClassic ~= nil and api.cardClassic()) or false end
local fonts = {} -- the tracker's heading and line font, read at each layout
local function readFonts()
	local get = api.cardFontOf or function(_, size) return STANDARD_TEXT_FONT, size, "" end
	fonts.hFile, fonts.h, fonts.hFlags = get("ObjectiveTrackerHeaderFont", 14)
	fonts.lFile, fonts.l, fonts.lFlags = get("ObjectiveTrackerLineFont", 12)
	fonts.s = math.max(fonts.l - 1, 9)
end
local function headFont(fs, size) fs:SetFont(fonts.hFile, size or fonts.h, fonts.hFlags) end
local function lineFont(fs, size) fs:SetFont(fonts.lFile, size or fonts.l, fonts.lFlags) end
-- (Animations.lua) loot came in: the number glows; not on the first paint or after a reset
local function glow(fs, s, total)
	if fs.ftpTotal and fs.ftpSession == s and total > fs.ftpTotal and api.animGoldRate then api.animGoldRate(fs, total - fs.ftpTotal, coins) end
	fs.ftpTotal, fs.ftpSession = total, s
end
-- the goal just reached: the light runs along it once; not when it was reached before you set it, or at the first paint
local lastGoal, lastDone
local function reached(row, gs)
	if lastGoal == gs.goal and lastDone == false and gs.done and api.animGoalReached then api.animGoalReached(row) end
	lastGoal, lastDone = gs.goal, gs.done
end

---------------------------------------------------------------------------------------------------------------------
-- The original look (Dungeon.lua api.cardClassic): a small number, one line of facts, no graph
---------------------------------------------------------------------------------------------------------------------
local old -- its parts
local function createOld()
	old = CreateFrame("Frame", nil, content)
	old:SetAllPoints()
	old.rate = old:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	old.rate:SetTextColor(1, 1, 1)
	old.rate.ftpTotal, old.rate.ftpSession = false, false
	old.facts = old:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	old.facts:SetTextColor(0.8, 0.8, 0.8)
	old.buttons, old.rows = {}, {}
	for k, d in pairs(BUTTONS) do old.buttons[k] = iconButton(old, d[1], d[2], d[3]) end
	old.buttons.goal:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local g = CreateFrame("Frame", nil, old)
	old.goal = g
	g.text = g:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	g.back = g:CreateTexture(nil, "BACKGROUND")
	g.back:SetColorTexture(0, 0, 0, 0.45)
	g.back:SetPoint("BOTTOMLEFT")
	g.back:SetPoint("BOTTOMRIGHT")
	g.back:SetHeight(3)
	g.fill = g:CreateTexture(nil, "ARTWORK")
	g.fill:SetPoint("BOTTOMLEFT")
	g.fill:SetHeight(3)
	for i = 1, 3 do
		local r = CreateFrame("Frame", nil, old)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetPoint("LEFT")
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = r:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		r.value = r:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		r.value:SetJustifyH("RIGHT")
		r.value:SetTextColor(1, 1, 1)
		old.rows[i] = r
	end
	for _, fs in ipairs({ old.rate, old.facts, g.text, old.rows[1].name, old.rows[2].name, old.rows[3].name }) do
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		fs:SetShadowOffset(1, -1)
	end
end
local function paintOldGoal(gs)
	local g = old.goal
	local left = gs.done and "  ·  |cff40ff40reached|r" or gs.left and ("  ·  " .. clock(gs.left) .. " left") or "" -- (no gold an hour yet: no time)
	g.text:SetText(("Goal: earned %s / %s"):format(coins(gs.have), coins(gs.goal)) .. left)
	g.fill:SetWidth(math.max(1, (g:GetWidth() or 0) * gs.part))
	if gs.done then g.fill:SetColorTexture(0.25, 0.9, 0.25, 0.9) else g.fill:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 1) end
	reached(g, gs)
end
local function paintOld()
	local s = session() or newSession()
	local items = itemsValue(s)
	old.rate:SetText(coins(perHour(s)) .. " |cffcccccc/ hour|r" .. (s.paused and "  |cffff8040paused|r" or ""))
	glow(old.rate, s, (s.money or 0) + items)
	old.facts:SetText(("Time %s  ·  Coin %s  ·  Items %s  ·  %d kills"):format(clock(elapsed(s)), coins(s.money or 0), coins(items), s.kills or 0))
	if api.goldRoundButton then api.goldRoundButton(old.buttons.pause, s.paused and "Play" or "Pause") end
	local top = topItems(s, 3)
	for i, r in ipairs(old.rows) do
		local x = top[i]
		if x then
			local info = itemInfo(x.id)
			local tex = itemIcon(x.id)
			if api.softIcon then api.softIcon(r.icon, tex) else r.icon:SetTexture(tex) end
			local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info and info.quality or 1]
			r.name:SetText(((col and col.hex) or "|cffffffff") .. (info and info.name or ("item " .. x.id)) .. "|r  |cffb5b1a8x" .. x.n .. "|r")
			r.value:SetText(x.v > 0 and coins(x.v) or "|cff808080-|r")
		end
	end
	return #top
end
local function layoutOld(y)
	headFont(old.rate, fonts.h + 2)
	lineFont(old.facts, fonts.s)
	lineFont(old.goal.text, fonts.s)
	for _, r in ipairs(old.rows) do lineFont(r.name); lineFont(r.value) end
	if api.goldRoundButton then for _, b in pairs(old.buttons) do if b.ftpLook then api.goldRoundButton(b, b.ftpLook) end end end
	local n = paintOld()
	local prev
	for _, k in ipairs({ "journal", "goal", "reset", "pause" }) do
		local b = old.buttons[k]
		b:ClearAllPoints()
		if prev then b:SetPoint("RIGHT", prev, "LEFT", -3, 0) else b:SetPoint("TOPRIGHT", old, "TOPRIGHT", -PAD, -y) end
		prev = b
	end
	local function line(f, h)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", old, "TOPLEFT", PAD, -y)
		f:SetPoint("RIGHT", old, "RIGHT", -PAD, 0)
		if h then f:SetHeight(h) end
	end
	line(old.rate)
	old.rate:SetPoint("RIGHT", prev, "LEFT", -4, 0)
	y = y + fonts.h + 6
	line(old.facts)
	y = y + fonts.l + 4
	local gs = api.goldGoalState()
	old.goal:SetShown(gs ~= nil)
	if gs then
		line(old.goal, fonts.l + 8)
		old.goal.text:ClearAllPoints()
		old.goal.text:SetPoint("TOPLEFT")
		paintOldGoal(gs)
		y = y + fonts.l + 10
	end
	for i, r in ipairs(old.rows) do
		r:SetShown(i <= n)
		if i <= n then
			line(r, fonts.l + 4)
			r.icon:SetSize(fonts.l + 2, fonts.l + 2)
			r.value:ClearAllPoints()
			r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
			r.name:ClearAllPoints()
			r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
			r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
			y = y + fonts.l + 6
		end
	end
	return y
end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4, the Trail look: the big number against your best farm here, a graph you can read, coin and items, and the goal
-- as a trail with a stop at each quarter. States: "new" (nothing looted yet), "run", "paused", "done" (goal reached)
---------------------------------------------------------------------------------------------------------------------
local L -- its parts
local BAR = 4 -- the graph's area is drawn in strips this wide
local GRAPH_H = 64
local COIN_C, ITEM_C = { 0.80, 0.83, 0.855 }, { 0.788, 0.635, 0.29 }
local SOFT_C, DIM_C = { 0.79, 0.77, 0.71 }, { 0.71, 0.69, 0.66 } -- text; quiet text on the near black card
local function label(parent, color, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	fs:SetShadowOffset(1, -1)
	fs:SetTextColor(color[1], color[2], color[3])
	return fs
end
local function flat(parent, layer, c, a)
	local t = parent:CreateTexture(nil, layer)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end
local function disc(parent, layer, c, a, size)
	local t = parent:CreateTexture(nil, layer)
	t:SetTexture(TEX .. "CircleHD")
	t:SetVertexColor(c[1], c[2], c[3], a or 1)
	t:SetSize(size, size)
	return t
end
-- the first of the texts that fits; the last one is cut by the game if even that is too long
local function fitText(fs, width, ...)
	for i = 1, select("#", ...) do
		fs:SetText((select(i, ...)))
		-- (GetStringWidth of a text with a set width is never more than that width)
		if (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0) <= width then return end
	end
end
local function tipOn(f, fn)
	f:SetScript("OnEnter", function(self) tip(self, fn) end)
	f:SetScript("OnLeave", hideTip)
end

-- a line through points (x and y lists), with the pieces of f.lines
local function drawLine(f, xs, ys, thick)
	local n = #xs
	for i = 1, f.CreateLine and math.max(n - 1, #f.lines) or 0 do
		local l = f.lines[i]
		if i < n then
			if not l then
				l = f:CreateLine(nil, "ARTWORK")
				if not l then break end
				f.lines[i] = l
				l:SetThickness(thick)
				l:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 1)
			end
			l:SetStartPoint("BOTTOMLEFT", f, xs[i], ys[i])
			l:SetEndPoint("BOTTOMLEFT", f, xs[i + 1], ys[i + 1])
			l:Show()
		else
			l:Hide()
		end
	end
	f.dot:ClearAllPoints()
	f.dot:SetPoint("CENTER", f, "BOTTOMLEFT", xs[n], ys[n])
end
-- the gold marks: a round step so that at most 3 of them reach v
function api.goldNiceStep(v)
	local raw = math.max((tonumber(v) or 0) / 3, 1)
	local p = 10 ^ math.floor(math.log(raw) / math.log(10) + 1e-9)
	for _, m in ipairs({ 1, 2, 5 }) do if m * p >= raw - 1e-6 then return m * p end end
	return 10 * p
end
-- the time marks: minutes between two, at most 4 of them
local TIME_STEPS = { 0.5, 1, 2, 5, 10, 15, 20, 30, 60, 120, 240, 480 }
local function timeStep(minutes)
	for _, st in ipairs(TIME_STEPS) do if minutes / st <= 4 then return st end end
	return 960
end
local function samplesOf(s) local g = s and s.graph; return type(g) == "table" and #g > 0 and g or nil end
-- drawn again only when a sample, the farm, your best or the size is new; before the first sample nothing is drawn
local function paintGraph(f, s, width, best)
	local g = samplesOf(s)
	if not g then f.ftpG = nil return end
	if f.ftpG == g and f.ftpAt == g.at and f.ftpW == width and f.ftpBest == (best or false) and f.ftpFont == fonts.s then return end
	f.ftpG, f.ftpAt, f.ftpW, f.ftpBest, f.ftpFont = g, g.at, width, best or false, fonts.s
	f.draws = f.draws + 1
	local n, high = #g, best or 0
	for i = 1, n do high = math.max(high, tonumber(g[i]) or 0) end
	local step = api.goldNiceStep(high)
	local marks = math.max(math.ceil(high / step - 1e-6), 1)
	local top = step * marks
	local size = math.max(fonts.s - 2, 8)
	-- the gold marks at the left
	local left = 0
	for i = 0, 3 do
		local m = f.gold[i]
		lineFont(m.text, size)
		m.text:SetText(i <= marks and plainCoins(step * i) or "")
		if i <= marks then left = math.max(left, m.text:GetStringWidth() or 0) end
	end
	left = math.floor(left + 5)
	local w, base = math.max(width - left - 6, 20), size + 5
	local h = GRAPH_H - base - 4
	local function y(v) return base + v / top * h end
	for i = 0, 3 do
		local m = f.gold[i]
		m.line:SetShown(i <= marks)
		if i <= marks then
			m.line:ClearAllPoints()
			m.line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", left, y(step * i))
			m.line:SetSize(w, 1)
			m.text:ClearAllPoints()
			m.text:SetPoint("RIGHT", f, "BOTTOMLEFT", left - 4, y(step * i))
		end
	end
	-- the time: the last sample is at the right edge
	local last = math.max((g.at or 60) - (g.step or 30), 60)
	local xs, ys = {}, {}
	for i = 1, n do
		xs[i] = left + math.max((last - (n - i) * (g.step or 30)) / last, 0) * w
		ys[i] = y(tonumber(g[i]) or 0)
	end
	local minutes = last / 60
	local mark = timeStep(minutes)
	local ends = f.time[0]
	lineFont(ends, size)
	local round = math.floor(last / 30 + 0.5) / 2
	ends:SetText((round >= 10 or round % 1 == 0) and ("%d min"):format(math.floor(round)) or clock(round * 60))
	ends:ClearAllPoints()
	ends:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", left + w + 4, 0)
	local free = left + w - (ends:GetStringWidth() or 0) - 12
	for i = 1, 4 do
		local fs, at = f.time[i], (i - 1) * mark
		local x = left + at / minutes * w
		lineFont(fs, size)
		fs:SetText(at < minutes and x < free and (mark < 1 and clock(at * 60) or ("%d"):format(at)) or "")
		fs:ClearAllPoints()
		fs:SetPoint("BOTTOM", f, "BOTTOMLEFT", x, 0)
	end
	-- the area under the line
	local k, count = 1, n > 1 and math.floor((xs[n] - xs[1]) / BAR) or 0
	for i = 1, math.max(count, #f.bars) do
		local t = f.bars[i]
		if i <= count then
			if not t then t = flat(f, "BACKGROUND", GOLD_C, 0.16); f.bars[i] = t end
			local x = xs[1] + (i - 0.5) * BAR
			while k < n - 1 and xs[k + 1] < x do k = k + 1 end
			local v = ys[k] + (ys[k + 1] - ys[k]) * (x - xs[k]) / math.max(xs[k + 1] - xs[k], 0.01)
			t:ClearAllPoints()
			t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", xs[1] + (i - 1) * BAR, base)
			t:SetSize(BAR, math.max(v - base, 0.01))
			t:Show()
		else
			t:Hide()
		end
	end
	drawLine(f, xs, ys, 2)
	-- your best farm here: a line of dashes
	local dashes = best and math.floor(w / 8) or 0
	for i = 1, math.max(dashes, #f.dash) do
		local t = f.dash[i]
		if i <= dashes then
			if not t then t = flat(f, "BORDER", { 0.86, 0.83, 0.77 }, 0.9); f.dash[i] = t end
			t:ClearAllPoints()
			t:SetPoint("LEFT", f, "BOTTOMLEFT", left + (i - 1) * 8, y(best))
			t:SetSize(4, 1)
			t:Show()
		else
			t:Hide()
		end
	end
	lineFont(f.best, size)
	f.best:SetText(best and ("your best here: " .. plainCoins(best)) or "")
	f.best:ClearAllPoints()
	if best and y(best) - base > size + 3 then f.best:SetPoint("TOP", f, "BOTTOMLEFT", left + w / 2, y(best) - 2)
	elseif best then f.best:SetPoint("BOTTOM", f, "BOTTOMLEFT", left + w / 2, y(best) + 2) end
end
-- the folded card's small graph: only the line
local function paintSpark(f, s, w, h)
	local g = samplesOf(s)
	f:SetShown(g ~= nil and #g > 1)
	if not g or #g < 2 or (f.ftpG == g and f.ftpAt == g.at) then return end
	f.ftpG, f.ftpAt = g, g.at
	local lo, hi = math.huge, 0
	for i = 1, #g do lo, hi = math.min(lo, g[i]), math.max(hi, g[i]) end
	local xs, ys = {}, {}
	for i = 1, #g do
		xs[i] = 2 + (i - 1) / (#g - 1) * (w - 5)
		ys[i] = 3 + (hi > lo and (g[i] - lo) / (hi - lo) or 0.5) * (h - 6)
	end
	drawLine(f, xs, ys, 1.5)
end

local function createLook()
	local T = api.trail
	local C = T.C
	local f = CreateFrame("Frame", nil, content)
	f:SetAllPoints()
	L = { f = f, hintW = 200, parts = {}, btn = {}, rows = {}, stats = {}, stops = {} }
	local function part(key, region) L[key] = region; L.parts[#L.parts + 1] = region; return region end
	-- the head: a click folds the card (as the old header did), a right-click opens the menu
	local head = part("head", CreateFrame("Button", nil, f))
	head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	head:SetScript("OnClick", function(_, mouse) api.goldCardClick(mouse, true) end)
	tipOn(head, sessionTip)
	part("bag", T.icon(f, 30))
	part("title", label(f, C.head)):SetText("Gold per Hour")
	part("sub", label(f, SOFT_C))
	for _, k in ipairs({ "pause", "reset", "journal" }) do
		local d = BUTTONS[k]
		L.btn[k] = part(k, iconButton(f, d[1], d[2], d[3]))
	end
	local fold = part("fold", CreateFrame("Button", nil, f))
	fold:SetSize(16, 20)
	fold.icon = fold:CreateTexture(nil, "ARTWORK")
	fold.icon:SetSize(12, 12)
	fold.icon:SetPoint("CENTER")
	fold.icon:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow") -- (points right)
	fold.icon:SetVertexColor(0.8, 0.77, 0.7)
	fold:SetScript("OnClick", setCollapsed)
	tipOn(fold, function(t) t:AddLine(db.goldCollapsed and "Open the card" or "Fold the card", 1, 0.82, 0) end)
	-- the number and what it is against your best farm here
	part("rate", label(f, C.big))
	L.rate.ftpTotal, L.rate.ftpSession = false, false
	part("diff", label(f, C.good, "RIGHT"))
	part("diffText", label(f, SOFT_C, "RIGHT"))
	-- the graph
	local g = part("graph", CreateFrame("Frame", nil, f))
	g.bars, g.lines, g.dash, g.gold, g.time, g.draws, g.ftpG = {}, {}, {}, {}, {}, 0, nil
	for i = 0, 3 do g.gold[i] = { line = flat(g, "BORDER", { 1, 1, 1 }, i == 0 and 0.28 or 0.1), text = label(g, DIM_C, "RIGHT") } end
	for i = 0, 4 do g.time[i] = label(g, DIM_C) end
	g.best = label(g, C.head)
	g.dot = disc(g, "OVERLAY", { 1, 0.95, 0.82 }, 1, 6)
	g.halo = disc(g, "ARTWORK", C.big, 0.28, 14)
	g.halo:SetPoint("CENTER", g.dot, "CENTER")
	local sp = part("spark", CreateFrame("Frame", nil, f))
	sp.lines, sp.ftpG = {}, nil
	sp.dot = disc(sp, "OVERLAY", { 1, 0.95, 0.82 }, 1, 5)
	-- coin and items
	part("looted", label(f, C.head))
	part("coinBar", flat(f, "ARTWORK", COIN_C)):SetHeight(5)
	part("itemBar", flat(f, "ARTWORK", ITEM_C)):SetHeight(5)
	part("coin", label(f, SOFT_C))
	part("items", label(f, SOFT_C, "RIGHT"))
	part("coinDot", disc(f, "ARTWORK", COIN_C, 1, 6))
	part("itemDot", disc(f, "ARTWORK", ITEM_C, 1, 6))
	for i = 1, 3 do
		local r = part("item" .. i, CreateFrame("Frame", nil, f))
		r.icon = T.icon(r, 20)
		r.icon:SetPoint("LEFT")
		r.name = label(r, { 1, 1, 1 })
		r.value = label(r, C.big, "RIGHT")
		r.bar = T.bar(r, 2)
		L.rows[i] = r
	end
	part("more", label(f, DIM_C))
	part("moreGold", label(f, { 0.79, 0.71, 0.54 }, "RIGHT"))
	-- the goal
	part("line", flat(f, "ARTWORK", { 1, 1, 1 }, 0.12)):SetHeight(1)
	local goal = part("goal", CreateFrame("Button", nil, f))
	goal:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	goal:SetScript("OnClick", BUTTONS.goal[2])
	tipOn(goal, BUTTONS.goal[3])
	goal.text = label(goal, SOFT_C)
	goal.right = label(goal, SOFT_C, "RIGHT")
	goal.row = T.row(goal)
	goal.walk = flat(goal.row, "BORDER", C.done)
	goal.dot = disc(goal.row, "OVERLAY", { 1, 0.95, 0.82 }, 1, 7)
	goal.core = disc(goal.row, "OVERLAY", C.big, 1, 6)
	goal.next = label(goal, SOFT_C)
	for i = 1, 4 do L.stops[i] = label(goal, SOFT_C, i == 4 and "RIGHT" or "CENTER") end
	part("setGoal", api.goldPill(f, 20, "Set a goal", BUTTONS.goal[2], BUTTONS.goal[3]))
	L.setGoal:Look({ 0.19, 0.14, 0.07 }, { 0.541, 0.416, 0.184 }, C.big)
	part("hint", label(f, DIM_C))
	part("start", label(f, C.head)):SetText("Loot a mob to start.")
	-- paused: one big button to go on
	local go = part("go", CreateFrame("Button", nil, f))
	go:SetSize(38, 38)
	go.halo = go:CreateTexture(nil, "BACKGROUND")
	go.halo:SetTexture(TEX .. "TrailGlow")
	go.halo:SetVertexColor(C.done[1], C.done[2], C.done[3], 0.7)
	go.halo:SetPoint("CENTER")
	go.halo:SetSize(58, 58)
	disc(go, "BORDER", C.done, 1, 38):SetPoint("CENTER")
	go.icon = go:CreateTexture(nil, "ARTWORK")
	go.icon:SetTexture(TEX .. "TrailPlay")
	go.icon:SetVertexColor(0.10, 0.07, 0.035)
	go.icon:SetSize(22, 22)
	go.icon:SetPoint("CENTER", 1, 0)
	go:SetScript("OnClick", BUTTONS.pause[2])
	tipOn(go, BUTTONS.pause[3])
	-- the goal is reached
	local done = part("done", CreateFrame("Frame", nil, f))
	done.glow = done:CreateTexture(nil, "BACKGROUND")
	done.glow:SetTexture(TEX .. "TrailGlow")
	done.glow:SetVertexColor(C.done[1], C.done[2], C.done[3], 0.55)
	done.glow:SetSize(130, 110)
	done.glow:SetPoint("TOP", 0, 18)
	done.star = done:CreateTexture(nil, "ARTWORK")
	done.star:SetTexture(TEX .. "Icons\\Star")
	done.star:SetSize(46, 46)
	done.star:SetPoint("TOP", 0, 0)
	done.text = label(done, C.big)
	done.text:SetPoint("TOP", 0, -48)
	done.sum = label(done, C.head)
	done.sum:SetPoint("TOP", done.text, "BOTTOM", 0, -2)
	for i, name in ipairs({ "time", "an hour", "kills" }) do
		L.stats[i] = { big = part("stat" .. i, label(f, C.head, "CENTER")), name = part("statName" .. i, label(f, DIM_C, "CENTER")) }
		L.stats[i].name:SetText(name)
	end
	part("newGoal", api.goldPill(f, 24, "New goal", BUTTONS.goal[2], BUTTONS.goal[3]))
	L.newGoal:Look(C.done, C.done, { 0.10, 0.07, 0.035 })
	part("again", api.goldPill(f, 24, "Start again", function() api.goldGoalAgain() end, function(t)
		t:AddLine("Start again", 1, 0.82, 0)
		t:AddLine("The same goal from zero, and a new count. This farm goes to the Log tab (5 minutes or more).", 0.8, 0.8, 0.8, true)
	end))
	L.again:Look({ 0.133, 0.145, 0.165 }, { 0.357, 0.373, 0.404 }, C.head)
	-- folded: the goal as a bar at the card's bottom
	part("foldBar", T.bar(f, 3))
	head:SetFrameLevel((f:GetFrameLevel() or 1) + 1)
	for _, b in ipairs({ L.pause, L.reset, L.journal, fold }) do b:SetFrameLevel((f:GetFrameLevel() or 1) + 4) end
end
api.goldCardParts = function() return L end -- (tests)

local function hereOf(s) return mainZone(s) or (GetRealZoneText and plain(GetRealZoneText())) or nil end
local function folded() return not content.ftpDungeon and db.goldCollapsed == true end
local function stateOf(s, gs)
	if gs and gs.done then return "done" end
	if s.paused then return "paused" end
	if (s.money or 0) <= 0 and next(s.items or {}) == nil then return "new" end
	return "run"
end
api.goldCardState = function() return stateOf(session() or newSession(), api.goldGoalState()) end -- (tests)
-- what the layout depends on: another one needs the layout again
local function shapeOf(s, gs)
	local n = 0
	for _ in pairs(s.items or {}) do n = n + 1; if n > 3 then break end end
	return table.concat({ stateOf(s, gs), n, gs and "goal" or "", samplesOf(s) and "graph" or "", folded() and "fold" or "" }, "|")
end
-- a number that must fit beside what stands at its right
local function setBig(fs, text, size, most)
	if fs.ftpText == text and fs.ftpSize == size and fs.ftpMost == most then return end
	fs.ftpText, fs.ftpSize, fs.ftpMost = text, size, most
	headFont(fs, size)
	fs:SetText(text)
	local w = fs:GetStringWidth() or 0
	if w > most and w > 0 then headFont(fs, math.max(math.floor(size * most / w), 10)) end
end
-- 3.3.4: the goal's trail: the start, a stop at each quarter, and a light where you are now
local function paintTrail(gs, paused)
	local T, G = api.trail, L.goal
	local C = T.C
	local w, size, big = L.goalW, 14, 20
	local q = math.min(math.floor(gs.part * 4 + 1e-9), 4) -- (quarters done)
	local step = (w - big) / 4
	local key = table.concat({ q, gs.goal, w, fonts.s }, ":")
	if G.ftpKey ~= key then
		G.ftpKey = key
		local list = {}
		for i = 0, 4 do
			local state = i <= q and "done" or i == q + 1 and "next" or "todo"
			list[i + 1] = { state = state, icon = i == 4 and state ~= "done" and TEX .. "TrailGoal" or nil, size = i == 4 and big or nil }
		end
		G.row:Set(list, w, { size = size, nextSize = big, thick = 3 })
		for i, fs in ipairs(L.stops) do
			lineFont(fs, math.max(fonts.s - 1, 8))
			fs:SetText(plainCoins(gs.goal * i / 4))
			local c = i == q + 1 and C.big or SOFT_C
			fs:SetTextColor(c[1], c[2], c[3])
			fs:ClearAllPoints()
			if i == 4 then fs:SetPoint("TOPRIGHT", G.row, "BOTTOMRIGHT", 0, -1)
			else fs:SetPoint("TOP", G.row, "BOTTOMLEFT", big / 2 + i * step, -1) end
		end
		-- the piece to the next stop is only walked in part
		local piece = q < 4 and G.row.lines[q + 1]
		if piece then piece:SetColorTexture(C.line[1], C.line[2], C.line[3], 1) end
		G.core:SetShown(q < 3)
		if q < 3 then
			local node = G.row.nodes[q + 2]
			G.core:SetParent(node)
			G.core:ClearAllPoints()
			G.core:SetPoint("CENTER", node, "CENTER")
		end
	end
	G.walk:SetShown(q < 4)
	G.dot:SetShown(q < 4)
	if q < 4 then
		local from, to = big / 2 + q * step + size / 2, big / 2 + (q + 1) * step - big / 2
		local at = from + (to - from) * math.min(math.max(gs.part * 4 - q, 0), 1)
		G.walk:ClearAllPoints()
		G.walk:SetPoint("LEFT", G.row, "LEFT", from, 0)
		G.walk:SetSize(math.max(at - from, 0.01), 3)
		G.dot:ClearAllPoints()
		G.dot:SetPoint("CENTER", G.row, "LEFT", at, 0)
	end
	G.row:SetAlpha(paused and 0.65 or 1)
	-- (the next stop: when you get there at your gold an hour)
	local rate = perHour()
	local stop = gs.goal * (q + 1) / 4
	local soon = not paused and rate > 0 and " in " .. clock((stop - gs.have) / rate * 3600) or ""
	G.next:SetText(paused and "Time and loot do not count now." or ("Next stop: |cfff4c654%s|r%s"):format(plainCoins(stop), soon))
	G.text:SetText(("|cfff2e6c8%s|r earned of %s"):format(plainCoins(gs.have), plainCoins(gs.goal)))
	G.right:SetText(gs.left and not paused and ("|cfff2e6c8%s|r left"):format(clock(gs.left)) or "")
end
local function paintLook()
	local s = session() or newSession()
	local gs = api.goldGoalState()
	local st, T = stateOf(s, gs), api.trail
	local C = T.C
	local hour, items = perHour(s), itemsValue(s)
	local secs, w = elapsed(s), L.w
	local spent, kills = clock(secs), ("%d kills"):format(s.kills or 0)
	local fold = folded()
	L.bag:Set(BAG_ICON, st == "paused" and C.todo or C.big)
	-- the lines under the title
	local zone = not content.ftpDungeon and hereOf(s) or nil
	if fold then
		fitText(L.sub, L.subW, (s.paused and "|cffff9d45Paused|r  ·  " or "") .. spent .. (gs and (gs.done and "  ·  goal reached" or ("  ·  goal %d%%"):format(math.floor(gs.part * 100))) or ""),
			gs and not gs.done and ("%s  ·  %d%%"):format(spent, math.floor(gs.part * 100)) or spent, spent)
	elseif st == "paused" then
		L.sub:SetText("|cffff9d45Paused for " .. clock(math.max(now() - s.paused, 0)) .. "|r")
	else
		local short = spent .. "  ·  " .. kills
		fitText(L.sub, L.subW, zone and (zone .. "  ·  " .. short) or short, short)
	end
	-- the number; against your best farm here once it means something (a minute)
	local best = api.goldBestLogged(hereOf(s))
	if fold then setBig(L.rate, plainCoins(hour), fonts.h + 5, L.subW)
	elseif st == "run" then
		local side = best and secs >= 60
		setBig(L.rate, plainCoins(hour), math.floor(fonts.h * 2.2), side and w * 0.56 or w)
		L.diff:SetShown(side and true or false)
		L.diffText:SetShown(side and true or false)
		if side then
			local more = hour - best
			local c = more >= 0 and C.good or SOFT_C
			L.diff:SetText((more >= 0 and "+" or "-") .. plainCoins(math.abs(more)))
			L.diff:SetTextColor(c[1], c[2], c[3])
			local word = more >= 0 and "over" or "under"
			fitText(L.diffText, w * 0.42, word .. " your best here", word .. " your best")
		end
	elseif st == "paused" then
		setBig(L.rate, plainCoins(hour), math.floor(fonts.h * 2), w - 50)
		L.hint:SetText("Stopped at " .. spent .. "  ·  " .. kills)
	end
	if st == "paused" and not fold then L.rate:SetTextColor(0.72, 0.65, 0.48) else L.rate:SetTextColor(C.big[1], C.big[2], C.big[3]) end
	glow(L.rate, s, (s.money or 0) + items)
	if api.goldRoundButton then api.goldRoundButton(L.pause, s.paused and "Play" or "Pause") end
	if fold then
		paintSpark(L.spark, s, 54, 20)
		if gs then L.foldBar:Set(gs.part, C.done) end
		return
	end
	if st == "new" then fitText(L.hint, L.hintW, secs < 60 and "The graph starts at 1:00" or "", secs < 60 and "Graph at 1:00" or "") end
	if st == "done" then
		L.done.text:SetText("Goal reached")
		L.done.sum:SetText(("%s earned of %s"):format(plainCoins(gs.have), plainCoins(gs.goal)))
		for i, v in ipairs({ spent, plainCoins(hour), tostring(s.kills or 0) }) do L.stats[i].big:SetText(v) end
	end
	if st ~= "run" then return end
	paintGraph(L.graph, s, w, best)
	-- coin and items: the parts add up to the sum, and the rows to the items
	local money = s.money or 0
	local two, sum, unit = api.goldAddUp({ money, items })
	L.looted:SetText("Looted " .. plainCoins(sum))
	L.coin:SetText("Coin " .. plainCoins(two[1]))
	L.items:SetText("Items " .. plainCoins(two[2]))
	local share = sum > 0 and two[1] / sum or 0
	local cw = math.floor(w * share + 0.5)
	L.coinBar:SetWidth(math.max(cw - (share < 1 and 1 or 0), 0.01))
	L.coinBar:SetShown(cw > 1)
	L.itemBar:SetWidth(math.max(w - cw - (cw > 1 and 1 or 0), 0.01))
	L.itemBar:SetShown(w - cw > 1)
	local all = topItems(s, math.huge)
	local vals, rest = {}, 0
	for i, x in ipairs(all) do if i <= 3 then vals[i] = x.v else rest = rest + x.v end end
	vals[#vals + 1] = rest
	local shown = api.goldAddUp(vals, unit, two[2])
	for i, r in ipairs(L.rows) do
		local x = all[i]
		if x then
			local info = itemInfo(x.id)
			local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info and info.quality or 1]
			r.icon:Set(itemIcon(x.id), info and info.quality > 1 and col and col.r and { col.r, col.g, col.b } or { 0.6, 0.585, 0.54 })
			r.name:SetText(((col and col.hex) or "|cffffffff") .. (info and info.name or ("item " .. x.id)) .. "|r  |cffb5b1a8x" .. x.n .. "|r")
			r.value:SetText(x.v <= 0 and "|cff808080-|r" or shown[i] > 0 and plainCoins(shown[i]) or "<1s")
			r.bar:Set(all[1].v > 0 and x.v / all[1].v or 0, ITEM_C)
		end
	end
	if #all > 3 then
		L.more:SetText(#all == 4 and "1 more item" or ("%d more items"):format(#all - 3))
		L.moreGold:SetText(plainCoins(shown[4]))
	end
end
local function paintLookGoal(gs)
	local G = L.goal
	if gs and G:IsShown() and L.goalW and not folded() then paintTrail(gs, not gs.done and (session() or {}).paused ~= nil) end
	if gs then reached(L.done, gs) end
end
-- its rows from y px under the content's top; returns their height
local function layoutLook(dungeon, y, width)
	local s = session() or newSession()
	local gs = api.goldGoalState()
	local st, fold = stateOf(s, gs), folded()
	local w = math.max(width - 2 * PAD, 40)
	L.w, L.shape = w, shapeOf(s, gs)
	for _, p in ipairs(L.parts) do p:Hide() end
	local function at(p, x, py, pw, ph)
		p:ClearAllPoints()
		p:SetPoint("TOPLEFT", L.f, "TOPLEFT", x, -py)
		if pw then p:SetWidth(pw) end -- (0: a text as wide as it is)
		if ph then p:SetHeight(ph) end
		p:Show()
		return p
	end
	local function right(p, rx, py)
		p:ClearAllPoints()
		p:SetPoint("TOPRIGHT", L.f, "TOPLEFT", rx, -py)
		p:Show()
		return p
	end
	local edge = PAD + w -- the right edge
	if api.goldRoundButton then for _, b in pairs(L.btn) do if b.ftpLook then api.goldRoundButton(b, b.ftpLook) end end end
	if L.fold.icon.SetRotation then L.fold.icon:SetRotation(fold and -math.pi / 2 or math.pi / 2) end
	if fold then
		local size = fonts.h + fonts.s + 4
		at(L.head, 0, 0, width, size + 12)
		L.bag:SetSize(size, size)
		at(L.bag, PAD - 2, 6)
		right(L.fold, edge + 4, 6 + (size - 20) / 2)
		L.subW = w - size - 6 - 54 - 20
		at(L.rate, PAD + size + 5, 5, L.subW)
		lineFont(L.sub, fonts.s)
		at(L.sub, PAD + size + 5, 5 + fonts.h + 6, L.subW)
		right(L.spark, edge - 16, 6 + (size - 20) / 2):SetSize(54, 20)
		y = 6 + size + 8
		if gs then at(L.foldBar, PAD - 2, y - 3, w + 4); y = y + 2 end
		paintLook()
		return y - PAD + 2 -- (the caller adds the padding)
	end
	-- the head: the bag, the title, the buttons; the zone, time and kills under them
	local x = edge + 4
	if not dungeon then right(L.fold, x, y); x = x - 18 else x = edge end
	for _, k in ipairs(st == "paused" and { "journal", "reset" } or st == "done" and { "journal", "pause" } or { "journal", "reset", "pause" }) do
		right(L.btn[k], x, y)
		x = x - ICON - 3
	end
	if st == "done" then
		at(L.head, PAD, y, math.max(x - PAD, 1), 24)
		at(L.done, PAD, y, w, 50)
		headFont(L.done.text, fonts.h + 5)
		lineFont(L.done.sum, fonts.l)
		y = y + 48 + fonts.h + 5 + 4 + fonts.l + 8
	else
		local size = 30
		at(L.head, PAD, y, math.max(x - PAD, 1), size + 2)
		L.bag:SetSize(size, size)
		at(L.bag, PAD, y)
		headFont(L.title)
		at(L.title, PAD + size + 6, y + 1, x - PAD - size - 6)
		fitText(L.title, x - PAD - size - 6, "Gold per Hour", "Gold / h", "Gold")
		lineFont(L.sub, fonts.s)
		L.subW = w - size - 6
		at(L.sub, PAD + size + 6, y + math.max(fonts.h + 5, 20), L.subW)
		y = y + math.max(size, 20 + fonts.s + 2) + 5
	end
	if st == "new" then
		lineFont(L.start, fonts.l + 1)
		at(L.start, PAD, y, w)
		y = y + fonts.l + 7
	elseif st == "run" then
		at(L.rate, PAD, y, 0)
		local big = math.floor(fonts.h * 2.2)
		headFont(L.diff, fonts.h)
		right(L.diff, edge, y + 2)
		lineFont(L.diffText, math.max(fonts.s - 1, 8))
		right(L.diffText, edge, y + 4 + fonts.h)
		y = y + big + 6
		if samplesOf(s) then
			at(L.graph, PAD, y, w, GRAPH_H)
			y = y + GRAPH_H + 7
		elseif elapsed(s) < 60 then
			lineFont(L.hint, fonts.s)
			L.hint:SetText("The graph starts at 1:00")
			at(L.hint, PAD, y, w)
			y = y + fonts.s + 7
		end
		headFont(L.looted, fonts.h - 1)
		at(L.looted, PAD, y, w)
		y = y + fonts.h + 4
		at(L.coinBar, PAD, y)
		right(L.itemBar, edge, y)
		y = y + 9
		lineFont(L.coin, fonts.s)
		lineFont(L.items, fonts.s)
		at(L.coin, PAD + 10, y)
		L.coinDot:ClearAllPoints()
		L.coinDot:SetPoint("RIGHT", L.coin, "LEFT", -4, 0)
		L.coinDot:Show()
		right(L.items, edge, y)
		L.itemDot:ClearAllPoints()
		L.itemDot:SetPoint("RIGHT", L.items, "LEFT", -4, 0)
		L.itemDot:Show()
		y = y + fonts.s + 7
		local n = #topItems(s, 4)
		for i = 1, math.min(n, 3) do
			local r = L.rows[i]
			local h = math.max(fonts.l + 9, 21)
			at(r, PAD, y, w, h)
			r.icon:SetSize(h - 1, h - 1)
			lineFont(r.name)
			lineFont(r.value)
			r.value:ClearAllPoints()
			r.value:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -1)
			r.name:ClearAllPoints()
			r.name:SetPoint("TOPLEFT", r, "TOPLEFT", h + 5, -1)
			r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
			r.bar:ClearAllPoints()
			r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", h + 5, 2)
			r.bar:SetWidth(math.max(w - h - 5, 10))
			y = y + h + 3
		end
		if n > 3 then
			lineFont(L.more, fonts.s)
			lineFont(L.moreGold, fonts.s)
			at(L.more, PAD + 27, y)
			right(L.moreGold, edge, y)
			y = y + fonts.s + 5
		end
	elseif st == "paused" then
		at(L.rate, PAD, y, 0)
		right(L.go, edge - 4, y)
		lineFont(L.hint, fonts.s)
		at(L.hint, PAD, y + fonts.h * 2 + 3, w - 50)
		y = y + math.max(fonts.h * 2 + fonts.s + 8, 44)
	end
	if gs then
		local G = L.goal
		if st ~= "done" and st ~= "paused" then
			at(L.line, PAD, y + 1, w)
			y = y + 7
		end
		local top = 0
		G.text:SetShown(st ~= "done" and st ~= "paused")
		G.right:SetShown(st ~= "done" and st ~= "paused")
		G.next:SetShown(st ~= "done")
		if st ~= "done" and st ~= "paused" then
			lineFont(G.text, fonts.s)
			lineFont(G.right, fonts.s)
			G.text:ClearAllPoints(); G.text:SetPoint("TOPLEFT")
			G.right:ClearAllPoints(); G.right:SetPoint("TOPRIGHT")
			top = fonts.s + 5
		end
		G.row:ClearAllPoints()
		G.row:SetPoint("TOPLEFT", G, "TOPLEFT", 0, -top)
		top = top + 20 + fonts.s + 3
		if st ~= "done" then
			lineFont(G.next, fonts.s)
			G.next:ClearAllPoints()
			G.next:SetPoint("TOPLEFT", G, "TOPLEFT", 0, -top - 2)
			top = top + fonts.s + 5
		end
		L.goalW = w
		at(G, PAD, y, w, top)
		y = y + top + 3
	elseif st == "paused" then
		-- (no goal: the hint stands alone, the big button says what to do)
		y = y + 2
	else
		at(L.setGoal, PAD, y)
		if st == "new" then
			lineFont(L.hint, fonts.s)
			at(L.hint, PAD + (L.setGoal:GetWidth() or 0) + 8, y + 4, math.max(w - (L.setGoal:GetWidth() or 0) - 8, 1))
			L.hintW = math.max(w - (L.setGoal:GetWidth() or 0) - 8, 1)
		end
		y = y + 24
	end
	if st == "done" then
		at(L.line, PAD, y + 2, w)
		y = y + 9
		for i, x3 in ipairs(L.stats) do
			headFont(x3.big, fonts.h + 1)
			lineFont(x3.name, fonts.s)
			at(x3.big, PAD + (i - 1) * w / 3, y, w / 3)
			at(x3.name, PAD + (i - 1) * w / 3, y + fonts.h + 4, w / 3)
		end
		y = y + fonts.h + fonts.s + 12
		at(L.newGoal, PAD, y, (w - 6) / 2)
		at(L.again, PAD + (w + 6) / 2, y, (w - 6) / 2)
		y = y + 27
	end
	paintLook()
	api.goldPaintGoal()
	return y
end
-- the same goal again, from zero
function api.goldGoalAgain()
	local g = api.goldGoal()
	if g then api.goldSetGoal(g) end
	api.goldReset()
end

---------------------------------------------------------------------------------------------------------------------
-- both looks
---------------------------------------------------------------------------------------------------------------------
local function createContent(host)
	content = CreateFrame("Frame", nil, host)
	content:EnableMouse(true)
	content:SetScript("OnEnter", function(self) tip(self, sessionTip) end)
	content:SetScript("OnLeave", hideTip)
	content:SetScript("OnMouseUp", function(_, mouse) api.goldCardClick(mouse) end)
	content.line = content:CreateTexture(nil, "ARTWORK")
	content.line:SetHeight(1)
	content.line:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -2)
	content.line:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD, -2)
end
-- on the Dungeon Card a click goes on to the card (hide the bosses; right-click: its menu). onHead: the title folds
function api.goldCardClick(mouse, onHead)
	local host = content.ftpDungeon and content.ftpHost
	local click = host and host:GetScript("OnMouseUp")
	if click then click(host, mouse)
	elseif content.ftpDungeon then return
	elseif mouse == "RightButton" then hideTip(); api.goldCardMenu(content)
	elseif onHead then hideTip(); setCollapsed() end
end
-- the Gold per Hour card's right-click menu (on the Dungeon Card: that card's own)
function api.goldCardMenu(owner)
	if not (api.contextMenu and api.cardThemeItem) then return end
	api.contextMenu(owner, function(_, menuRoot)
		menuRoot:CreateTitle("Gold per Hour")
		api.cardThemeItem(menuRoot)
		menuRoot:CreateButton("Set a gold goal", function() api.goldAskGoal() end)
		if api.goldGoal() then menuRoot:CreateButton("Clear the gold goal", function() api.goldSetGoal(nil) end) end
	end)
end
api.goldPaintCard = function()
	if not content then return end
	if content.ftpClassic then return paintOld() end
	-- (another state since the last layout: its parts are not placed yet)
	if shapeOf(session() or newSession(), api.goldGoalState()) ~= L.shape then
		if api.applyLayout then api.applyLayout() end
		return
	end
	paintLook()
end
api.goldPaintGoal = function()
	local gs = content and api.goldGoalState()
	if not gs then return end
	if content.ftpClassic then paintOldGoal(gs) else paintLookGoal(gs) end
end
api.goldCardFolded = function() return content ~= nil and content.ftpClassic == false and folded() end
-- once a second while the rows show; another number of rows or another state needs the layout again
local function refreshContent()
	if content.ftpClassic then
		local n = paintOld()
		api.goldPaintGoal()
		if n ~= content.ftpRows and api.applyLayout then api.applyLayout() end
		return
	end
	local s = session() or newSession()
	if shapeOf(s, api.goldGoalState()) ~= L.shape and api.applyLayout then api.applyLayout() return end
	paintLook()
	api.goldPaintGoal()
end
api.goldRefreshContent = refreshContent -- (tests)
-- the rows on host, from y px under the content's top; returns their height
function layoutContent(host, dungeon, y, width)
	if not content then createContent(host) end
	if content.ftpHost ~= host then
		content:SetParent(host)
		content:SetFrameLevel((host:GetFrameLevel() or 1) + 1)
	end
	content.ftpHost, content.ftpDungeon = host, dungeon
	content.line:SetShown(dungeon)
	readFonts()
	local classic = classicLook()
	content.ftpClassic = classic
	if classic then
		content.line:SetColorTexture(0.541, 0.416, 0.184, 0.7)
		if not old then createOld() end
		if L then L.f:Hide() end
		old:Show()
		y = layoutOld(y)
		content.ftpRows = #topItems(session(), 3)
	else
		content.line:SetColorTexture(1, 1, 1, 0.12)
		if not L then createLook() end
		if old then old:Hide() end
		L.f:Show()
		y = layoutLook(dungeon, y, width or 260)
	end
	content:Show()
	return y
end
end

-- 3.2.10 (user: "Ask in the dungeon card if you're solo-farming gold, and want to show the gold per hour feature in the
-- dungeon, incorporated into this card."): alone in a dungeon the Dungeon Card asks. Yes: a new farm starts (the old one
-- goes to the Log tab) and the rows show at the card's bottom. The answer stays for the same dungeon until you have
-- been away for 30 minutes, so a reset and a new run do not ask again and the farm counts on.
do
local DUNGEON_KEEP = 1800
local function dungeonKey()
	local kind, name, id = (api.dungeonInstance or function() end)()
	if kind ~= "party" then return nil end
	return tostring(id or name or "?"), name
end
local function dungeonAnswer()
	local key = dungeonKey()
	local a = key and api.goldMine("goldDungeons")
	if type(a) ~= "table" or a.key ~= key or now() - (tonumber(a.at) or 0) > DUNGEON_KEEP then return nil end
	a.at = now()
	return a
end
api.goldDungeonKey = dungeonKey
function api.goldDungeonOn()
	local a = dungeonAnswer()
	return a ~= nil and a.on == true
end
function api.goldDungeonSet(on)
	local key, name = dungeonKey()
	if not (key and db) then return end
	local a = dungeonAnswer()
	if not a then a = api.goldMine("goldDungeons", { key = key, at = now() }) end
	local opens = on and not a.on
	a.on = on and true or false
	if a.on and not a.started then
		a.started = true
		api.goldReset()
		if type(name) == "string" then session().zones = { [name] = 1 } end -- (the Log tab's zone)
	end
	if a.on or not cardOn() then api.goldCardClock(a.on) end
	if api.applyLayout then api.applyLayout() end
	if opens and api.dungeonGoldOpen then api.dungeonGoldOpen() end -- (slides open)
end
function api.dungeonGoldFrame() return content and content.ftpDungeon and content or nil end
-- 3.3.4 (user: "Instead of asking if the player is solo farming, ask if they want to track GPH while in the dungeon."):
-- asked in a group too
local question = { gold = true, text = "Track gold per hour in this dungeon?", choices = { { "Yes", true }, { "No", false } },
	pick = function(answer) api.goldDungeonSet(answer) end }
-- the question for the Dungeon Card (Dungeon.lua), nil when there is nothing to ask
function api.goldDungeonQuestion()
	local key = dungeonKey()
	if not key or not db or db.dungeonGoldAsk == false or dungeonAnswer() then return nil end
	return question
end
-- the rows on the Dungeon Card, top px under its body's top; their height (0: not on)
function api.dungeonGoldLayout(host, top, width)
	if not api.goldDungeonOn() then api.dungeonGoldHide() return 0 end
	local h = layoutContent(host, true, 12, width)
	content:ClearAllPoints()
	content:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -top)
	content:SetSize(width, h)
	return h
end
function api.dungeonGoldHide()
	if content and content.ftpDungeon then content:Hide() end
end
end

function api.layoutGoldCard(anchor, base, alpha)
	local here = inWorld() or (db ~= nil and db.dungeonCard == false and api.goldDungeonKey() ~= nil)
	local on = cardOn() and here and anchor ~= nil and anchor.IsShown and anchor:IsShown()
	if not on then
		if card then card:Hide() end
		return 0
	end
	if not card then createCard() end
	local ui = UIParent:GetEffectiveScale()
	local s = anchor:GetEffectiveScale() / ui
	local width = anchor:GetWidth() or 260
	card:SetScale(s)
	card:SetFrameStrata(anchor:GetFrameStrata())
	card:SetFrameLevel(anchor:GetFrameLevel() + 5)
	card:SetAlpha(api.cardAlpha and api.cardAlpha() or alpha or 1)
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -base / s)
	-- (the Trail look has its own head on the card: Quests' header only shows with the original look)
	local classic = not api.trail or (api.cardClassic ~= nil and api.cardClassic())
	local height = 0
	header:SetShown(classic)
	if classic then
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
		header:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
		local qh = api.ownQuestsHeaderFrame and api.ownQuestsHeaderFrame()
		local qhh = qh and qh.GetHeight and qh:GetHeight()
		if qhh and qhh > 0 then header:SetHeight(qhh) end
		if api.cardMirrorHeaderArt then api.cardMirrorHeaderArt(header) end
		if header.SetCollapsed then pcall(header.SetCollapsed, header, db.goldCollapsed and true or false) end
		header.Text:SetText("Gold per Hour")
		height = (header:GetHeight() or 26) + 4
	end
	if classic and db.goldCollapsed then
		body:Hide()
	else
		local cardH = layoutContent(body, false, PAD, width) + PAD - 2
		content:ClearAllPoints()
		content:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
		content:SetSize(width, cardH)
		body:ClearAllPoints()
		body:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -height)
		body:SetSize(width, cardH)
		slices(width, cardH)
		body:Show()
		height = height + cardH + 8
	end
	card:SetSize(width, height)
	card:Show()
	return height * s
end
function api.goldCardToggle(on)
	if on == nil then on = not cardOn() end
	api.goldMine("goldCards", on and true or false)
	if on and not session() then newSession() end
	api.goldCardClock(on)
	if api.applyLayout then api.applyLayout() end
end

---------------------------------------------------------------------------------------------------------------------
-- the bag on the Quests header
---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (user: "Don't hide the lootbag icon on tracker in dungeons"): in a dungeon the bag stays, and its click shows or
-- hides the gold rows on the Dungeon Card (with that card switched off: the own card, as outside)
do -- (the file is near Lua's 200 locals)
local function onDungeonCard() return db ~= nil and db.dungeonCard ~= false and api.goldDungeonKey() ~= nil end
local function goldShown()
	if onDungeonCard() then return api.goldDungeonOn() and db.dungeonBossesHidden ~= true and not db.dungeonCollapsed end
	return cardOn()
end
local function bagClick()
	if not onDungeonCard() then api.goldCardToggle() return end
	local on = not goldShown()
	if on then db.dungeonBossesHidden, db.dungeonCollapsed = nil, nil end -- (hidden details come back with the rows)
	api.goldDungeonSet(on)
end
local bag
function api.goldBagFrame() return bag end
-- placed by LayerButton.lua (its place()): right after the word "Quests", before the layer button (user: "Move the
-- lootbag icon before the layerswap icon"); the layer button then goes right of the bag
function api.placeGoldBag(layerBtn)
	local header = api.ownQuestsHeaderFrame and api.ownQuestsHeaderFrame()
	local want = header and db and db.goldButton ~= false and (inWorld() or api.goldDungeonKey() ~= nil)
	if not want then
		if bag then bag:Hide(); bag.anchoredTo = false end
		return
	end
	if not bag then
		bag = CreateFrame("Button", "ForeverTrackerPlusGoldBag", header)
		bag:SetSize(16, 16)
		bag.icon = bag:CreateTexture(nil, "ARTWORK")
		bag.icon:SetAllPoints()
		bag.icon:SetTexture(BAG_ICON)
		bag:SetHighlightTexture(BAG_ICON, "ADD")
		bag:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		bag:SetScript("OnClick", function(self, mouse)
			if mouse == "RightButton" then api.goldJournalToggle() else bagClick() end
			if self:IsMouseOver() and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
		end)
		bag:SetScript("OnEnter", function(self)
			tip(self, function(t)
				t:AddLine("Gold per Hour", 1, 0.82, 0)
				local s = session()
				if s then t:AddLine(coins(perHour(s)) .. " an hour  (" .. clock(elapsed(s)) .. ")", 1, 1, 1) end
				t:AddLine("Click: " .. (goldShown() and "hide" or "show") .. (onDungeonCard() and " gold per hour on the dungeon card" or " the Gold per Hour card"), 0.6, 0.85, 1)
				t:AddLine("Right-click: open the Gold Journal", 0.6, 0.85, 1)
			end)
		end)
		bag:SetScript("OnLeave", hideTip)
	end
	bag:SetParent(header)
	bag:ClearAllPoints()
	if header.text then bag:SetPoint("LEFT", header.text, "RIGHT", 5, 0)
	else bag:SetPoint("LEFT", header, "LEFT", 60, 0) end
	bag.anchoredTo = false
	bag:SetFrameLevel((header:GetFrameLevel() or 1) + 3)
	bag:Show()
end
end

---------------------------------------------------------------------------------------------------------------------
-- the Gold Journal window
---------------------------------------------------------------------------------------------------------------------
local view = { tab = "farm", offset = 0, open = {} }
local FARM_COLS = {
	{ key = "item", title = "Item", w = 200 }, { key = "type", title = "Type", w = 60 },
	{ key = "source", title = "Best source", w = 170 }, { key = "lvl", title = "Lvl", w = 50, j = "CENTER" },
	{ key = "chance", title = "Chance", w = 54, j = "RIGHT" }, { key = "each", title = "Each", w = 72, j = "RIGHT" },
	{ key = "hour", title = "Est. /hour", w = 78, j = "RIGHT" }, { key = "zone", title = "Zone", w = 110, j = "RIGHT" },
}
local CRAFT_COLS = {
	{ key = "item", title = "Item", w = 220 }, { key = "profit", title = "Profit", w = 80, j = "RIGHT" },
	{ key = "sells", title = "Sells for", w = 80, j = "RIGHT" }, { key = "mats", title = "Mats cost", w = 80, j = "RIGHT" },
	{ key = "de", title = "Disenchant profit", w = 146, j = "RIGHT" },
	{ key = "skill", title = "Skill-up", w = 58, j = "CENTER" }, { key = "prof", title = "Profession", w = 96 },
}
-- 3.2.10 (idea 1): the Log tab
local LOG_COLS = {
	{ key = "when", title = "When", w = 130 }, { key = "char", title = "Character", w = 120 },
	{ key = "zone", title = "Zone", w = 130 }, { key = "time", title = "Time", w = 64, j = "RIGHT" },
	{ key = "hour", title = "Gold /hour", w = 86, j = "RIGHT" }, { key = "total", title = "Total", w = 86, j = "RIGHT" },
	{ key = "kills", title = "Kills", w = 50, j = "RIGHT", gap = 14 }, { key = "top", title = "Best item", w = 136 },
}
local FARM_CHECKS = {
	{ "allLevels", "All levels", "mobs above your level too" },
	{ "otherProfs", "Other profs", "herbs, ore and skins without that profession" },
	{ "givesXP", "Gives XP", "only mobs that give you experience" },
	{ "knownRates", "Known rates", "only mobs with 50 kills or more behind their rates" },
	{ "rare", "Rare drops", "gear, recipes and gems too" },
	-- 3.2.10 (user: "Add a checkbox to hide/show dungeon farms."): ticked shows them (the default); the stored key is
	-- the opposite, so an old profile shows them
	{ "hideDungeons", "Dungeons", "dungeon, raid and battleground mobs too", invert = true },
	{ "worldEpics", "World Epic Drops", "epics any mob can drop, like Destiny or Plans: Lionheart Helm. Very rare: about 1 in 2000 kills or less" },
}
local CRAFT_CHECKS = { { "gray", "Gray recipes", "recipes that no longer give skill too" } }
local function opts()
	db.goldOpts = type(db.goldOpts) == "table" and db.goldOpts or {}
	return db.goldOpts
end

local function typeName(r)
	if r.kind == "herb" then return "Herb" elseif r.kind == "ore" then return "Ore" elseif r.kind == "skin" then return "Skin" end
	if r.kind == "node" then return "Object" end
	if r.kind == "fish" then return r.via and "Inside" or "Fish" end
	if r.via then return "Inside" end
	return r.mob and "Mob" or "Drop"
end
local function itemText(id, extra)
	local info = itemInfo(id)
	local col = info and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality or 1]
	return ((col and col.hex) or "|cffffffff") .. (info and info.name or ("item " .. id)) .. "|r" .. (extra or "")
end
DE.itemText, api.goldItemText = itemText, itemText
-- the visible list: rows, with a row's other sources (or drops) under it when it is open
-- (speed) the ranked list is kept for 30 seconds while the tab and ticks stay the same: scrolling and the + do not
-- rank the 3,800 mobs again
local cache = { key = nil, at = 0, rows = nil }
local function ranked()
	local o = opts()
	local key = view.tab
	if view.tab == "log" then cache.key = nil end -- (the log is cheap and changes each second: never kept)
	for _, k in ipairs({ "allLevels", "otherProfs", "givesXP", "knownRates", "rare", "byMob", "gray", "hideDungeons", "worldEpics" }) do
		key = key .. (o[k] and "1" or "0")
	end
	local t = GetTime and GetTime() or 0
	if cache.key ~= key or not cache.rows or t - cache.at > 30 then
		if view.tab == "log" then cache.rows = logRows()
		elseif view.tab == "craft" then
			quality.missed = nil
			cache.rows = api.goldCraftRows(o)
			cache.craftLate = quality.missed -- (an item not loaded yet: no Disenchant value; made again when it is)
		else
			-- (speed) a list not made yet: the old list stays (with "Updating") and the background makes the new one
			local rows, src = api.goldFarmRowsReady({ allLevels = o.allLevels, otherProfs = o.otherProfs, givesXP = o.givesXP,
				knownRates = o.knownRates, rare = o.rare, byMob = o.byMob, hideDungeons = o.hideDungeons, worldEpics = o.worldEpics })
			-- the same kept list as last time: the sorted view stays (an open does not sort 3,000 rows again)
			if rows and cache.src == src and cache.farmRows then
				cache.waiting = nil
				cache.rows, cache.key, cache.at = cache.farmRows, key, t
				return cache.rows
			end
			if not rows then
				cache.waiting = true
				if cache.farmRows then return cache.farmRows end
				return {}
			end
			cache.rows, cache.farmRows, cache.src = rows, rows, src
		end
		cache.waiting = nil
		cache.key, cache.at, cache.view = key, t, nil
	end
	return cache.rows
end
api.goldJournalForget = function() cache.rows = nil end

-- 3.2.10 (user: "Clickable list headers to filter by that."): click a column's title to sort by it (again: the other
-- way); right-click Type, Best source, Zone or Profession to show only one of its values. The sort is kept
-- (db.goldOpts.sort_<tab>, asc_<tab>); a filter lasts while the game runs (view.filter[tab][column]).
local FILTERABLE = { type = true, source = true, zone = true, prof = true, char = true }
view.filter = { farm = {}, craft = {}, log = {} }
local function plainText(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function itemName(id) local info = id and itemInfo(id); return info and info.name or ("item " .. tostring(id)) end
local lowName -- (speed) the Item sort asks each name once, not 3,000 times each open
do
	local names = {}
	lowName = function(id)
		local n = id and names[id]
		if n then return n end
		local info = id and itemInfo(id)
		n = (info and info.name or ("item " .. tostring(id))):lower()
		if info and id then names[id] = n end
		return n
	end
end
local function sourceKind(r)
	if r.kind == "herb" or r.kind == "ore" or r.kind == "skin" then return "Gathering" end
	return r.where or "World"
end
local function zoneOf(r)
	if r.zone then return r.zone end
	if r.map and not mapIsRough(r.map) then local z = mapName(r.map); if z ~= "" then return z end end
	return r.zones or ""
end
-- a column's value: for sorting (a number or a lower-case text) and, for filterable columns, its labels
local function colValue(r, key)
	if view.tab == "log" then
		if key == "when" then return r.t or 0
		elseif key == "char" then return tostring(r.char or ""):lower(), { tostring(r.char or "") }
		elseif key == "zone" then return tostring(r.zone or ""):lower(), { r.zone or "?" }
		elseif key == "time" then return r.secs or 0
		elseif key == "hour" then return r.hour or 0
		elseif key == "total" then return r.total or 0
		elseif key == "kills" then return r.kills or 0
		elseif key == "top" then return r.top and itemName(r.top):lower() or "" end
		return 0
	end
	if view.tab == "craft" then
		if key == "item" then return itemName(r.id):lower()
		elseif key == "profit" then return DE.sure(r)
		elseif key == "sells" then return r.sells or -1e12
		elseif key == "mats" then return r.mats or 0
		elseif key == "de" then return not r.deProfit and -1e13 or r.missing and r.deProfit - 1e12 or r.deProfit
		elseif key == "skill" then return r.diff or 1
		elseif key == "prof" then return tostring(r.prof or ""):lower(), { tostring(r.prof or "") } end
		return 0
	end
	if key == "item" then return r.mob and r.mob:lower() or lowName(r.id)
	elseif key == "type" then return typeName(r):lower(), { typeName(r) }
	elseif key == "source" then
		local name = r.mob and itemName(r.source) or tostring(r.source or "")
		return (sourceKind(r) .. " " .. name):lower(), { sourceKind(r) }
	elseif key == "lvl" then return r.lmin or r.skill or -1
	elseif key == "chance" then return type(r.chance) == "number" and r.chance or -1
	elseif key == "each" then return r.each or 0
	elseif key == "hour" then return r.hour or 0
	elseif key == "zone" then
		local z = zoneOf(r)
		local list = {}
		if r.zones and not r.zone and not r.map then
			for part in tostring(r.zones):gmatch("[^,]+") do list[#list + 1] = (part:gsub("^%s+", ""):gsub("%s+$", "")) end
		elseif z ~= "" then list[1] = z end
		return z:lower(), list
	end
	return 0
end
local function passes(r, filters)
	for key, want in pairs(filters) do
		local _, labels = colValue(r, key)
		local hit = false
		for _, l in ipairs(labels or {}) do if l == want then hit = true break end end
		if not hit then return false end
	end
	return true
end
-- the ranked rows, filtered and sorted as the titles say (kept with the ranked list)
local function viewRows()
	local rows = ranked()
	local o = opts()
	local sortKey, asc = o["sort_" .. view.tab], o["asc_" .. view.tab] == true
	local filters = view.filter[view.tab]
	local fkey = ""
	for k, v in pairs(filters) do fkey = fkey .. k .. "=" .. v .. ";" end
	local vkey = tostring(sortKey) .. tostring(asc) .. fkey
	if cache.view and cache.viewKey == vkey and cache.viewOf == rows then return cache.view end
	local out = {}
	for _, r in ipairs(rows) do if passes(r, filters) then out[#out + 1] = r end end
	if sortKey then
		local vals = {}
		for _, r in ipairs(out) do vals[r] = colValue(r, sortKey) end
		table.sort(out, function(a, b)
			local va, vb = vals[a], vals[b]
			if va ~= vb then
				if type(va) ~= type(vb) then va, vb = tostring(va), tostring(vb) end
				if asc then return va < vb end
				return va > vb
			end
			return (a.hour or a.profit or 0) > (b.hour or b.profit or 0)
		end)
	end
	cache.view, cache.viewKey, cache.viewOf = out, vkey, rows
	return out
end
-- the values a column can be filtered to, most rows first
local function filterValues(key)
	local count = {}
	for _, r in ipairs(ranked()) do
		local _, labels = colValue(r, key)
		for _, l in ipairs(labels or {}) do if l ~= "" then count[l] = (count[l] or 0) + 1 end end
	end
	local list = {}
	for v, n in pairs(count) do list[#list + 1] = { v = v, n = n } end
	table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.v < b.v end)
	return list
end
api.goldFilterValues = filterValues
api.goldSetSort = function(key, asc) local o = opts(); o["sort_" .. view.tab] = key; o["asc_" .. view.tab] = asc or nil end
api.goldSetFilter = function(key, value) view.filter[view.tab][key] = value end

-- the cells of a Craft row
local function cellTexts(r)
	local d = DIFF[r.diff or 1] or DIFF[1]
	local profit = r.profit and ((r.missing and "|cff808080~" or r.profit >= 0 and "" or "|cffff6060") .. coins(r.profit) .. "|r") or "|cff808080?|r"
	return {
		item = itemText(r.id, r.q and r.q > 1 and (" |cffccccccx" .. (r.q % 1 == 0 and r.q or ("%.1f"):format(r.q)) .. "|r") or ""),
		profit = profit, sells = r.sells and coins(r.sells) or "|cff808080-|r",
		mats = (r.missing and "~" or "") .. coins(r.mats or 0), skill = d[2] .. d[1] .. "|r", prof = r.prof or "",
		-- (user: "Yes, show profit") the value of the dust, essence and shards less the mats; the value is in the tooltip
		-- green: craft and disenchant makes money and beats selling; yellow: it makes money, selling makes more;
		-- red: it loses money
		de = r.de and ((r.deBest and "|cff40ff40" or r.deProfit > 0 and "|cffffd100" or "|cffff6060")
			.. (r.deProfit > 0 and "+" or "") .. coins(r.deProfit) .. "|r" .. (not r.missing and DE.pct(r.deProfit, r.mats) and ("  " .. DE.pct(r.deProfit, r.mats)) or ""))
			or "|cff808080-|r",
	}
end
api.goldCellTexts = cellTexts -- (tests)

local function farmTip(t, r)
	local x = r.sub or r
	local id = r.mob and not r.sub and r.source or x.id
	if r.mob and not r.sub then
		t:AddLine(r.mob, 1, 0.82, 0)
		if r.dummy then
			t:AddLine(("An Engineering device: place %s, kill it, loot it."):format(itemText(r.dummy)), 1, 1, 1, true)
			t:AddDoubleLine("Loot of one dummy", coins(r.loot or 0), 1, 1, 1, 1, 1, 1)
			t:AddDoubleLine("One dummy costs", "-" .. coins(r.dummyCost or 0), 1, 1, 1, 1, 0.5, 0.5)
			t:AddDoubleLine("Profit a dummy", coins(r.each or 0), 1, 0.82, 0, 1, 1, 1)
			t:AddLine(("%d dummies an hour (about 2 minutes each)"):format(DUMMY_HOUR), 0.8, 0.8, 0.8)
		end
		local z = zoneOf(r)
		t:AddLine(sourceText(r.where, z ~= "" and z or ""), 1, 1, 1)
		t:AddLine(("%d kills looted by players  ·  %s a kill"):format(r.kills or 0, coins(r.each or 0)), 1, 1, 1)
		for i = 1, math.min(#r.drops, 12) do
			local d = r.drops[i]
			t:AddDoubleLine(itemText(d.id) .. (" |cff999999%d%%|r"):format(math.floor(d.chance * 100 + 0.5)), coins(d.hour) .. " /h", 1, 1, 1, 1, 1, 1)
		end
	else
		local info = itemInfo(id)
		if info and info.link and t.SetHyperlink then pcall(t.SetHyperlink, t, info.link) else t:AddLine(itemText(id)) end
		t:AddLine(" ")
		if x.kind == "mob" and x.via then
			t:AddLine(("From %s: %s of %d kills"):format(sourceText(x.where, x.source), api.goldPct(x.chance), x.kills or 0), 1, 1, 1)
			t:AddLine(("Inside %s: %s of them"):format(itemText(x.via), api.goldPct(x.viaRate)), 1, 1, 1)
			local z = zoneOf(x)
			if z ~= "" then t:AddLine("Where: " .. z, 1, 1, 1) end
		elseif x.kind == "fish" then
			t:AddLine(("Fishing: %s of %d catches"):format(api.goldPct(x.chance), x.kills or 0), 1, 1, 1)
			if x.via then t:AddLine(("Inside %s: %s of them"):format(itemText(x.via), api.goldPct(x.viaRate)), 1, 1, 1) end
			local z = zoneOf(x)
			if z ~= "" then t:AddLine(("Where: %s, open water (Fishing %d or more)"):format(z, x.skill or 1), 1, 1, 1) end
		elseif x.kind == "node" then
			t:AddLine(("From %s: %s of %d opened"):format(sourceText(x.where, x.source), api.goldPct(x.chance), x.kills or 0), 1, 1, 1)
			local z = zoneOf(x)
			if z ~= "" then t:AddLine(("Where: %s (%d spots, under the water)"):format(z, x.spawns or 0), 1, 1, 1) end
		elseif x.unknown then
			t:AddLine(("From %s trash: its chance a kill is not known yet"):format(tostring(x.zone or "?")), 1, 1, 1, true)
		elseif x.journal then
			t:AddLine(("From %s: %s (the Gear Finder's chance)"):format(sourceText(x.where, x.source), api.goldPct(x.chance)), 1, 1, 1)
			t:AddLine(("Where: %s, at most %d kills an hour"):format(tostring(x.zone or "?"), x.kph or BOSS_KILLS_HOUR), 1, 1, 1)
		elseif x.kind == "mob" then
			t:AddLine(("From %s: %s of %d kills"):format(sourceText(x.where, x.source), api.goldPct(x.chance), x.kills or 0), 1, 1, 1)
			local z = zoneOf(x)
			if z ~= "" then t:AddLine("Where: " .. z, 1, 1, 1) end
		elseif x.zones then
			t:AddLine("Where: " .. x.zones, 1, 1, 1)
		end
		-- (user: "Golden Pearls"): a clam or box names what it holds (trade goods first)
		local holds = ns.goldContains and ns.goldContains[id]
		local ol = openList(id)
		if ol then
			t:AddLine("Open it for:", 1, 0.82, 0)
			for i = 1, math.min(#ol, 8) do
				local c = ol[i]
				local p = worth(c.id)
				t:AddDoubleLine(itemText(c.id) .. " |cff999999" .. api.goldPct(c.rate) .. "|r", p and coins(p) or "", 1, 1, 1, 1, 1, 1)
			end
			local ov = openValue(id)
			if ov then t:AddDoubleLine("One opened is worth", coins(ov), 1, 0.82, 0, 1, 1, 1) end
			if ns.goldOpen[id][2] then
				t:AddLine(canOpen(id) and "Needs Lockpicking: you can open it." or "Needs Lockpicking (rogues): priced at its auction price for you.", 0.8, 0.8, 0.8, true)
			end
			holds = nil
		end
		if holds then
			local list = {}
			for _, h in ipairs(holds) do list[#list + 1] = h end
			table.sort(list, function(a, b)
				local ta, tb = itemClass(a) == 7, itemClass(b) == 7
				if ta ~= tb then return ta end
				return a < b
			end)
			local names = {}
			for i = 1, math.min(#list, 6) do names[#names + 1] = itemText(list[i]) end
			t:AddLine("Open it for: " .. table.concat(names, ", ") .. (#list > 6 and (" and %d more"):format(#list - 6) or ""), 1, 1, 1, true)
		end
		local _, src = worth(id)
		t:AddLine(src == "vendor" and "Priced at the vendor price (no auction addon)" or ("Auction price: " .. coins(x.each or 0)), 0.8, 0.8, 0.8)
	end
	if x.perHour then t:AddLine(("Rare: this counts %d an hour"):format(x.perHour), 1, 0.82, 0) end
	t:AddLine(("Rates assume %d kills (a rare %d, a dungeon boss %d), %d nodes or %d fishing catches an hour; mobs below you die faster."):format(KILLS_HOUR, RARE_KILLS_HOUR, BOSS_KILLS_HOUR, NODES_HOUR, CATCHES_HOUR), 0.55, 0.55, 0.55, true)
end
local function craftTip(t, r)
	local info = itemInfo(r.id)
	if info and info.link and t.SetHyperlink then pcall(t.SetHyperlink, t, info.link) else t:AddLine(itemText(r.id)) end
	t:AddLine(" ")
	t:AddLine("Materials:", 1, 0.82, 0)
	for i = 1, #(r.reagents or {}) - 1, 2 do
		local id, n = r.reagents[i], r.reagents[i + 1]
		local c = reagentCost(id)
		t:AddDoubleLine(("|T%s:14|t %s x%d"):format(itemIcon(id), itemText(id), n), c and coins(c * n) or "|cffff6060no price|r", 1, 1, 1, 1, 1, 1)
	end
	if r.de then
		t:AddLine(" ")
		t:AddDoubleLine("Disenchant value (average)", coins(r.de), 1, 0.82, 0, 1, 1, 1)
		local gain = r.deProfit or 0
		if r.deBest then t:AddLine("Disenchanting it pays more than selling it.", 0.25, 1, 0.25, true)
		elseif gain > 0 then t:AddLine("It pays, but selling it pays more.", 1, 0.82, 0, true)
		else t:AddLine("Disenchanting it loses money.", 1, 0.4, 0.4, true) end
		if r.missing then t:AddLine("A material has no price, so the real profit is lower.", 1, 0.5, 0.25, true) end
		DE.tip(t, r)
		t:AddLine(" ")
	end
	t:AddLine("Sells for: the auction price less the 5% cut. Disenchant profit: the average dust, essence and shards at auction prices (before the 5% cut), less the mats.", 0.55, 0.55, 0.55, true)
end
api.goldCraftTip = craftTip -- (tests)
local function logTip(t, r)
	t:AddLine(r.now and "The farm running now" or ("Farm of " .. (date and r.t and date("%d %b %Y %H:%M", r.t) or "?")), 1, 0.82, 0)
	t:AddDoubleLine("Where", tostring(r.zone or "?"), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Character", (tostring(r.char or "?"):gsub("%-$", "")), 1, 1, 1, 1, 1, 1) -- (Forever has no realm name)
	t:AddDoubleLine("Time", clock(r.secs or 0), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Coin looted", coins(r.money or 0), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Items looted (value then)", coins(r.items or 0), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Gold an hour", coins(r.hour or 0), 1, 1, 1, 1, 1, 1)
	t:AddDoubleLine("Kills", tostring(r.kills or 0), 1, 1, 1, 1, 1, 1)
end
local function setWaypoint(map, x, y, label)
	if not (map and x and y and C_Map and C_Map.CanSetUserWaypointOnMap and UiMapPoint) then return end
	local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, map)
	if not ok or not can then return end
	local okP, set = pcall(root.setPin, map, x, y) -- (3.3.4: in a fight the game blocks it: it waits for the end)
	if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r: waypoint set for " .. tostring(label)
		.. (okP and set == false and " (when the fight ends)" or "")) end
end

api.goldFarmTip, api.goldLogTip = farmTip, logTip

local function infoLine()
	local lv = playerLevel()
	local cls = UnitClass and plain(UnitClass("player")) or ""
	local fac = UnitFactionGroup and plain(UnitFactionGroup("player")) or ""
	local parts = { ("Level %d %s (%s)"):format(lv, cls, fac) }
	local sk = skills()
	local list = {}
	for _, v in pairs(sk) do list[#list + 1] = v end
	table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
	for _, v in ipairs(list) do parts[#parts + 1] = ("%s %d/%d"):format(v.name, v.rank, v.max) end
	return table.concat(parts, "  ·  ")
end
-- 3.3.4 (user picked the concept picture): the journal in the look of our windows (Config.lua's colours). Farm and Log:
-- a short list on the left, one page on the right for the picked farm; Craft keeps its table. Under them one line with
-- the best for you now, this session and the best farm in your zone.
-- (a function of its own: the file is near Lua's 200 locals; at most 60 of the file's locals may be used in it)
local function buildJournal()
local C = {
	window = { 0.086, 0.071, 0.055 }, edge = { 0.541, 0.416, 0.184 }, inner = { 0.227, 0.173, 0.086 },
	titleTop = { 0.176, 0.153, 0.122 }, titleBottom = { 0.102, 0.082, 0.067 }, titleLine = { 0.353, 0.267, 0.125 },
	gold = { 0.941, 0.753, 0.376 }, big = { 0.957, 0.776, 0.329 }, head = { 0.949, 0.902, 0.784 }, label = { 0.86, 0.83, 0.77 },
	quiet = { 0.64, 0.604, 0.537 }, panel = { 0.059, 0.047, 0.039 }, panelEdge = { 0.231, 0.192, 0.157 },
	ctrlTop = { 0.173, 0.149, 0.125 }, ctrlBottom = { 0.082, 0.067, 0.055 }, ctrlEdge = { 0.353, 0.298, 0.227 },
	on = { 0.788, 0.635, 0.29 }, onTop = { 0.878, 0.722, 0.373 }, onBottom = { 0.71, 0.533, 0.204 }, dark = { 0.102, 0.071, 0.035 },
	bar = { 0.69, 0.529, 0.224 }, done = { 1, 0.616, 0.27 }, brown = { 0.54, 0.416, 0.22 }, ring = { 0.6, 0.585, 0.54 },
	chip = { 0.106, 0.086, 0.067 }, chipOn = { 0.23, 0.17, 0.07 },
}
local W, H, ROW_H = 880, 650, 44
local LIST_W, PAGE_W, TOP, BODY_H = 456, 384, -98, 473 -- the list, the page, and where both begin
local CRAFT_H = 24
local win, menu
local refresh
local function rows() return view.tab == "craft" and 17 or 10 end -- rows a page

---------------------------------------------------------------------------------------------------------------------
-- parts
---------------------------------------------------------------------------------------------------------------------
local function solid(parent, layer, c, a, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end
local function fade(t, top, bottom, a)
	t:SetColorTexture(1, 1, 1, 1)
	local ok = t.SetGradient and CreateColor and pcall(t.SetGradient, t, "VERTICAL",
		CreateColor(bottom[1], bottom[2], bottom[3], a or 1), CreateColor(top[1], top[2], top[3], a or 1))
	if not ok then t:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, a or 1) end
end
local function frameLine(f, c, inset)
	inset = inset or 0
	local out = {}
	for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = solid(f, "BORDER", c)
		for _, at in ipairs(p) do t:SetPoint(at, f, at, at:find("LEFT") and inset or -inset, at:find("TOP") and -inset or inset) end
		if i < 3 then t:SetHeight(1) else t:SetWidth(1) end
		out[i] = t
	end
	return out
end
local function words(parent, font, color, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", font)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	fs:SetTextColor(color[1], color[2], color[3])
	return fs
end
local function grow(fs, scale) if api.trail then api.trail.big(fs, scale) end return fs end
-- a round picture with a ring; :Set(texture, ring colour)
local function round(parent, size)
	if api.trail then return api.trail.icon(parent, size) end
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.pic = f:CreateTexture(nil, "ARTWORK")
	f.pic:SetAllPoints()
	function f:Set(file) if api.softIcon then api.softIcon(self.pic, file) else self.pic:SetTexture(file) end end
	return f
end
local function thinBar(parent, height)
	if api.trail then return api.trail.bar(parent, height) end
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(height)
	f.fill = solid(f, "ARTWORK", C.bar)
	f.fill:SetPoint("LEFT")
	f.fill:SetHeight(height)
	function f:Set(share) self.fill:SetWidth(math.max((self:GetWidth() or 0) * share, 0.01)) end
	return f
end
local function ringOf(id)
	local info = id and itemInfo(id)
	local q = info and info.quality or 1
	local col = q > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	return col and col.r and { col.r, col.g, col.b } or C.ring
end
-- a tick or a tab: SetOn(on) draws it picked; SetChecked is the same
local function switch(b, text, tipLines)
	b.SetChecked = b.SetOn
	b:SetScript("OnEnter", function(self)
		self.text:SetAlpha(0.8)
		if tipLines then tip(self, function(t) t:AddLine(text, 1, 0.82, 0); t:AddLine(tipLines, 1, 1, 1, true) end) end
	end)
	b:SetScript("OnLeave", function(self) self.text:SetAlpha(1); hideTip() end)
	b:SetOn(false)
	return b
end
local function chip(parent, text, onClick, tipLines)
	local b = api.goldPill(parent, 22, text, onClick)
	b.dot = b:CreateTexture(nil, "ARTWORK")
	b.dot:SetTexture(TEX .. "CircleHD")
	b.dot:SetSize(6, 6)
	b.dot:SetPoint("LEFT", 9, 0)
	b.text:ClearAllPoints()
	b.text:SetPoint("LEFT", 20, 0)
	b:SetWidth((b.text:GetStringWidth() or 60) + 30)
	function b:SetOn(on)
		self.on = on and true or false
		self:Look(on and C.chipOn or C.chip, on and C.edge or C.panelEdge, on and C.big or C.label)
		local c = on and C.big or C.quiet
		self.dot:SetVertexColor(c[1], c[2], c[3], on and 1 or 0.6)
	end
	return switch(b, text, tipLines)
end
-- buttons side by side in one box, one of them picked
local function segment(parent, text, width, onClick, tipLines)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 24)
	b.ground = b:CreateTexture(nil, "BACKGROUND")
	b.ground:SetAllPoints()
	frameLine(b, C.ctrlEdge)
	b.text = words(b, "GameFontNormalSmall", C.head, "CENTER")
	b.text:SetPoint("CENTER")
	b.text:SetText(text)
	b:SetScript("OnClick", onClick)
	function b:SetOn(on)
		self.on = on and true or false
		fade(self.ground, on and C.onTop or C.ctrlTop, on and C.onBottom or C.ctrlBottom)
		local c = on and C.dark or C.head
		self.text:SetTextColor(c[1], c[2], c[3])
		self.text:SetShadowOffset(on and 0 or 1, on and 0 or -1)
	end
	return switch(b, text, tipLines)
end
local function pinButton(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.pic = b:CreateTexture(nil, "ARTWORK")
	b.pic:SetAllPoints()
	b.pic:SetTexture(TEX .. "MapPin")
	b:SetHighlightTexture(TEX .. "MapPin", "ADD")
	b:SetScript("OnClick", function(self)
		local x = self.spot
		if type(x) == "table" and x.map and x.x then setWaypoint(x.map, x.x, x.y, x.mob or x.source) end
	end)
	b:SetScript("OnEnter", function(self) tip(self, function(t) t:AddLine("Put a waypoint on its spot", 1, 0.82, 0) end) end)
	b:SetScript("OnLeave", hideTip)
	return b
end

---------------------------------------------------------------------------------------------------------------------
-- what a farm is, in words
---------------------------------------------------------------------------------------------------------------------
local function levelText(x)
	if not x.lmin then return x.skill and ("skill " .. x.skill) or nil end
	return levelColor(x.lmin, x.lmax, playerLevel()) .. "level " .. (x.lmin == x.lmax and x.lmin or (x.lmin .. "-" .. (x.lmax or x.lmin))) .. "|r"
end
local function join(...)
	local out = {}
	for i = 1, select("#", ...) do local v = select(i, ...); if v and v ~= "" then out[#out + 1] = v end end
	return table.concat(out, "  ·  ")
end
-- a row's place: "World: Felwood" for a mob, "World: Entropic Horror  ·  Felwood" for an item
local function placeText(x)
	local zone = zoneOf(x)
	if x.mob then return sourceText(x.where, zone) end
	if x.kind == "herb" then return join("Herb nodes", zone) elseif x.kind == "ore" then return join("Mining nodes", zone)
	elseif x.kind == "skin" then return "Skinning: beasts" elseif x.kind == "fish" then return sourceText("Fishing", zone) end
	return join(sourceText(x.where, x.source) .. (x.via and (" (in " .. itemName(x.via) .. ")") or ""), zone)
end
local function nameOf(x) return x.mob and x.mob or itemText(x.id) end
local function pictureOf(x) return itemIcon(x.mob and x.source or x.id) end
-- how many an hour, what one gives, and the word for one
local function paceOf(x)
	local first = x.mob and x.drops and x.drops[1]
	if x.kind == "herb" or x.kind == "ore" then return x.perHour or NODES_HOUR, nil, "node"
	elseif x.kind == "node" then return NODES_HOUR, (x.hour or 0) / NODES_HOUR, "open"
	elseif x.kind == "fish" then return CATCHES_HOUR, (x.hour or 0) / CATCHES_HOUR, "catch" end
	local n = x.kph or first and first.kph or x.perKill and x.perKill > 0 and x.hour / x.perKill or nil
	return n, n and n > 0 and x.hour / n or nil, "kill"
end
api.goldPaceOf = paceOf -- (tests)
-- what one hour gives: { { id, hour, note } }, the most first; the gold adds up to the farm's
local function partsOf(x)
	local out = {}
	for _, d in ipairs(x.mob and x.drops or x.parts or { x }) do
		local chance = type(d.chance) == "number" and (api.goldPct(d.chance) .. " of " .. (x.kind == "fish" and "catches" or x.kind == "node" and "opens" or "kills"))
			or d.count and ("about %d an hour"):format(math.floor(d.count + 0.5)) or nil
		out[#out + 1] = { id = d.id, hour = d.hour or 0, row = d, note = join(chance, d.each and (plainCoins(d.each) .. " each")) }
	end
	return out
end
api.goldPartsOf = partsOf -- (tests)
-- how sure the number is -> text, sure or not
local function sureText(x)
	if x.unknown then return "Its chance a kill is not known yet", false end
	if x.journal then return "Known rate: the Gear Finder's chance", true end
	if x.kind == "herb" or x.kind == "ore" or x.kind == "skin" then return "An estimate for a usual hour", true end
	local n = x.kills or 0
	local what = x.kind == "fish" and "catches" or x.kind == "node" and "opens" or "kills"
	if n >= 50 then return ("Known rate: %d %s by players"):format(n, what), true end
	return ("Not sure yet: only %d %s by players"):format(n, what), false
end
-- the picture of a dungeon, raid or battleground, by its name
local artKeys
local function artKey(zone)
	if type(zone) ~= "string" or zone == "" then return nil end
	if not artKeys then
		artKeys = {}
		for key, e in pairs(ns.lootData and ns.lootData.instances or {}) do artKeys[placeKey(RAID_NAMES[e.name] or e.name or key)] = key end
		for _, name in pairs(BG_MAPS) do artKeys[placeKey(name)] = "_" .. name:gsub(" ", "") end
	end
	local want = placeKey(zone)
	if want == "" then return nil end
	if artKeys[want] then return artKeys[want] end
	local best -- (one wing of a place that has several)
	for name, key in pairs(artKeys) do if name:sub(1, #want) == want and (not best or key < best) then best = key end end
	return best
end
-- one click from the list to the farm: a new count on the card, and a waypoint out in the world
function api.goldStartFarm(x)
	if api.goldDungeonKey() ~= nil and db.dungeonCard ~= false then
		db.dungeonBossesHidden, db.dungeonCollapsed = nil, nil
		api.goldReset()
		api.goldDungeonSet(true)
	else
		db.goldCollapsed = nil
		api.goldReset() -- (a farm of 5 minutes or more goes to the log)
		api.goldCardToggle(true)
	end
	if x and x.map and x.x then setWaypoint(x.map, x.x, x.y, x.mob or x.source) end
	if win then win:Hide() end
end

---------------------------------------------------------------------------------------------------------------------
-- the page of the picked farm
---------------------------------------------------------------------------------------------------------------------
local SLOTS_H = 152
local SHARE_C = { C.done, C.big, C.brown }
local function createPage(parent)
	local p = CreateFrame("Frame", nil, parent)
	p:SetAllPoints()
	p.art = api.trail and api.trail.picture(p) or CreateFrame("Frame", nil, p)
	p.art:SetPoint("TOPLEFT", 1, -1)
	p.art:SetSize(PAGE_W - 2, 128)
	p.top = CreateFrame("Frame", nil, p) -- (text over the picture)
	p.top:SetAllPoints()
	p.top:SetFrameLevel((p:GetFrameLevel() or 1) + 5)
	local t = p.top
	p.label = words(t, "GameFontHighlightSmall", C.gold)
	p.label:SetPoint("TOPLEFT", 16, -14)
	p.icon = round(t, 48)
	p.icon:SetPoint("TOPRIGHT", -16, -14)
	p.pin = pinButton(t, 18)
	p.name = grow(words(t, "GameFontNormalLarge", C.head), 1.25)
	p.name:SetTextColor(C.head[1], C.head[2], C.head[3])
	p.name:SetPoint("TOPLEFT", 16, -66)
	p.name:SetWidth(PAGE_W - 32)
	p.place = words(t, "GameFontHighlight", C.label)
	p.place:SetPoint("TOPLEFT", 16, -90)
	p.place:SetWidth(PAGE_W - 32)
	p.big = grow(words(t, "GameFontNormalLarge", C.big), 2.2)
	p.big:SetPoint("TOPLEFT", 16, -110)
	p.pace = words(t, "GameFontHighlight", C.label, "RIGHT")
	p.pace:SetPoint("TOPRIGHT", -16, -114)
	p.each = words(t, "GameFontHighlight", C.label, "RIGHT")
	p.each:SetPoint("TOPRIGHT", -16, -130)
	p.what = words(t, "GameFontHighlightSmall", C.label)
	p.what:SetPoint("TOPLEFT", 16, -156)
	p.what:SetText("What one hour gives you")
	p.count = words(t, "GameFontHighlightSmall", C.quiet, "RIGHT")
	p.count:SetPoint("TOPRIGHT", -16, -156)
	p.shares = {}
	-- the drops, and an item's other sources
	p.slots = {}
	for i = 1, 5 do
		local r = CreateFrame("Button", nil, t)
		r:SetSize(PAGE_W - 24, 38)
		r.hover = solid(r, "HIGHLIGHT", { 1, 0.9, 0.6 }, 0.06)
		r.hover:SetAllPoints()
		r.icon = round(r, 30)
		r.icon:SetPoint("LEFT", 4, 0)
		r.name = words(r, "GameFontHighlight", { 1, 1, 1 })
		r.note = words(r, "GameFontHighlightSmall", C.quiet)
		r.gold = words(r, "GameFontNormal", C.big, "RIGHT")
		r.gold:SetPoint("RIGHT", -4, 0)
		r.gold:SetWidth(84)
		r.dot = r:CreateTexture(nil, "ARTWORK")
		r.dot:SetTexture(TEX .. "CircleHD")
		r.dot:SetSize(8, 8)
		r.dot:SetPoint("RIGHT", -92, 0)
		r:SetScript("OnClick", function(self)
			if type(self.source) == "table" then view.src, view.scroll = self.source, 0; hideTip(); refresh() end
		end)
		r:SetScript("OnEnter", function(self)
			if type(self.tipRow) == "table" then tip(self, function(tt) api.goldFarmTip(tt, self.tipRow) end) end
		end)
		r:SetScript("OnLeave", hideTip)
		p.slots[i] = r
	end
	p.rule = solid(t, "ARTWORK", C.panelEdge)
	p.rule:SetHeight(1)
	p.rule:SetPoint("TOPLEFT", 16, -(182 + SLOTS_H))
	p.rule:SetPoint("TOPRIGHT", -16, -(182 + SLOTS_H))
	p.notes = {}
	for i = 1, 3 do
		local n = { icon = t:CreateTexture(nil, "ARTWORK"), text = words(t, "GameFontHighlight", C.label) }
		n.icon:SetSize(16, 16)
		n.icon:SetPoint("TOPLEFT", 18, -(192 + SLOTS_H + (i - 1) * 21))
		n.text:SetPoint("LEFT", n.icon, "RIGHT", 10, 0)
		n.text:SetWidth(PAGE_W - 62)
		p.notes[i] = n
	end
	local b = segment(t, "Start this farm", PAGE_W - 32, function() if type(p.farm) == "table" then api.goldStartFarm(p.farm) end end,
		"Opens your Gold per Hour card with a new count. In the world it sets a waypoint too. The farm before goes to the Log tab (5 minutes or more).")
	b:SetHeight(34)
	b:SetWidth(PAGE_W - 32 - 128)
	b:SetPoint("BOTTOMLEFT", 16, 14)
	b:SetOn(true)
	p.start = b
	-- 3.3.4: its spawns and a route through them (GoldLuck.lua)
	local m = segment(t, "Show on map", 122, function() if type(p.farm) == "table" then api.goldFarmOnMap(p.farm) end end,
		"The mob's spawns on the world map, with a route through them (needs Questie). Else a waypoint.")
	m:SetHeight(34)
	m:SetPoint("LEFT", b, "RIGHT", 6, 0)
	m:SetOn(false)
	parent:EnableMouseWheel(true)
	parent:SetScript("OnMouseWheel", function(_, d)
		if view.tab ~= "farm" then return end
		view.scroll = math.max(0, (view.scroll or 0) - d)
		refresh()
	end)
	return p
end
-- r: the picked row; best: it is the best for you now
local function paintPage(p, r, best)
	p:SetShown(r ~= nil)
	if not r then return end
	-- an item has more sources: one of them can be picked
	local sources = {}
	if not r.mob and r.others and #r.others > 0 then
		sources[1] = r
		for _, o in ipairs(r.others) do sources[#sources + 1] = o end
		-- (the picked farm first, then the best places; without a number last)
		table.sort(sources, function(a, b)
			if a == r or b == r then return a == r and b ~= r end
			return (a.unknown and -1 or a.hour or 0) > (b.unknown and -1 or b.hour or 0)
		end)
	end
	local x = r
	for _, o in ipairs(sources) do if o == view.src then x = o end end
	p.farm = x
	p.label:SetText(best and x == r and "Best for you now" or "")
	local art = x.where and INSIDE[x.where] and api.trail and p.art:SetPlace(artKey(zoneOf(x)))
	p.art:SetShown(art and true or false)
	p.icon:SetShown(not art)
	p.icon:Set(pictureOf(x), ringOf(x.mob and x.source or x.id))
	p.name:SetText(nameOf(x))
	p.place:SetText(join(placeText(x), levelText(x)))
	local spot = x.map and x.x
	p.pin.spot = x
	p.pin:SetShown(spot and true or false)
	p.pin:ClearAllPoints()
	if art then p.pin:SetPoint("TOPRIGHT", -16, -14) else p.pin:SetPoint("RIGHT", p.icon, "LEFT", -8, 0) end
	local parts = partsOf(x)
	local vals = {}
	for i, d in ipairs(parts) do vals[i] = d.hour end
	local gold, sum, unit = api.goldAddUp(vals)
	p.big:SetText(x.unknown and "?" or plainCoins(sum))
	local n, each, word = paceOf(x)
	p.pace:SetText(n and not x.unknown and ("%d %s an hour"):format(math.floor(n + 0.5), word == "catch" and "catches" or n >= 1.5 and word .. "s" or word) or "")
	p.each:SetText(each and not x.unknown and ("%s a %s"):format(plainCoins(each), word) or "")
	-- the bar: the three best, then the rest
	local at, w = 16, PAGE_W - 32
	for i = 1, 4 do
		local t = p.shares[i]
		if not t then t = solid(p.top, "ARTWORK", SHARE_C[i] or C.ctrlEdge); t:SetHeight(9); p.shares[i] = t end
		local v = 0
		for k = i, i < 4 and i or #vals do v = v + (vals[k] or 0) end
		local px = sum > 0 and v / sum * w or 0
		t:SetShown(px >= 1)
		if px >= 1 then
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", at, -171)
			t:SetWidth(math.max(math.min(px, 16 + w - at) - (at + px < 15 + w and 2 or 0), 1))
			at = at + px
		end
	end
	-- the slots: the drops (more than 4: the wheel moves them and one line has the rest), then the other sources
	local list, y = {}, 184
	local others = {}
	for _, o in ipairs(sources) do if o ~= x then others[#others + 1] = o end end
	local count = ""
	local scroll = view.scroll or 0
	if #others > 0 then
		for i, d in ipairs(parts) do if i <= 1 then list[1] = { part = d, i = i, h = 38 } end end
		local room = 4
		scroll = math.min(scroll, math.max(#others - room, 0))
		for i = 1, math.min(room, #others) do list[#list + 1] = { source = others[scroll + i], h = 28 } end
		count = ("other places %d-%d of %d"):format(scroll + 1, math.min(scroll + room, #others), #others)
	elseif #parts > 4 then
		scroll = math.min(scroll, #parts - 3)
		local rest, left = 0, #parts - 3
		for i = 1, #parts do
			if i > scroll and i <= scroll + 3 then list[#list + 1] = { part = parts[i], i = i, h = 38 } else rest = rest + gold[i] end
		end
		list[4] = { rest = rest, left = left, h = 30 }
		count = ("%d drops"):format(#parts)
	else
		for i, d in ipairs(parts) do list[i] = { part = d, i = i, h = 38 } end
	end
	view.scroll = scroll
	p.count:SetText(count)
	for i, s in ipairs(p.slots) do
		local e = list[i]
		s:SetShown(e ~= nil)
		s.source, s.tipRow = false, false
		if e then
			s:SetHeight(e.h)
			s:ClearAllPoints()
			s:SetPoint("TOPLEFT", 12, -y)
			y = y + e.h
			s.name:ClearAllPoints()
			s.note:ClearAllPoints()
			local small = e.h < 38
			s.icon:SetShown(not small)
			s.dot:SetShown(e.part ~= nil)
			local tx = small and 8 or 44
			s.name:SetPoint(small and "LEFT" or "TOPLEFT", tx, small and 0 or -4)
			s.name:SetWidth(PAGE_W - 24 - tx - 104)
			s.note:SetPoint("TOPLEFT", tx, -21)
			s.note:SetWidth(PAGE_W - 24 - tx - 104)
			if e.part then
				local d, v = e.part, gold[e.i]
				s.icon:Set(itemIcon(d.id), ringOf(d.id))
				s.name:SetText(itemText(d.id))
				s.note:SetText(d.note)
				s.gold:SetText(x.unknown and "?" or v > 0 and plainCoins(v) or d.hour > 0 and "<" .. plainCoins(unit) or "0c")
				local c = SHARE_C[e.i] or C.ctrlEdge
				s.dot:SetVertexColor(c[1], c[2], c[3], 1)
				s.tipRow = x.mob and { sub = d.row, parent = x } or x
			elseif e.source then
				local o = e.source
				s.name:SetText(placeText(o))
				s.note:SetText("")
				s.gold:SetText(o.unknown and "?" or plainCoins(o.hour or 0))
				s.source, s.tipRow = o, { sub = o, parent = r }
			else
				s.name:SetText(("|cffa39a89%d more items (scroll)|r"):format(e.left))
				s.note:SetText("")
				s.gold:SetText(plainCoins(e.rest))
			end
		end
	end
	-- the notes: how sure, what you made there, what is taken off
	local notes = {}
	local text, sure = sureText(x)
	notes[1] = { sure and "TrailCheck" or "Icons\\Warning", text }
	local made, e = api.goldBestLogged(zoneOf(x))
	if made then
		notes[2] = { "Icons\\Star", ("You made |cfff4c654%s an hour|r in %s%s"):format(plainCoins(made), tostring(e.zone),
			date and e.t and (" on " .. date("%d %b", e.t):gsub("^0", "")) or "") }
	end
	if x.dummy then notes[#notes + 1] = { "Icons\\Coins", ("The cost is taken off: %s a dummy"):format(plainCoins(x.dummyCost or 0)) } end
	for i, note in ipairs(p.notes) do
		note.icon:SetShown(notes[i] ~= nil)
		note.text:SetText(notes[i] and notes[i][2] or "")
		if notes[i] then note.icon:SetTexture(TEX .. notes[i][1]) end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- the log's page: your best farm, the last farms as bars, and the picked one
---------------------------------------------------------------------------------------------------------------------
local CHART_H, BARS = 130, 7
local function dayOf(e) return date and e.t and (date("%d %b", e.t):gsub("^0", "")) or "?" end
-- the farms to draw, oldest first: the newest ones, with the best saved one always among them
function api.goldLogBars(list, most)
	local all, best = {}, nil
	for _, e in ipairs(list) do
		all[#all + 1] = e
		if not e.now and (not best or e.hour > best.hour) then best = e end
	end
	table.sort(all, function(a, b)
		if (a.now or false) ~= (b.now or false) then return a.now == true end
		return (a.t or 0) > (b.t or 0)
	end)
	local out, has = {}, false
	for i = 1, math.min(most, #all) do out[i] = all[i]; has = has or all[i] == best end
	if best and not has then out[#out] = best end
	local back = {}
	for i = #out, 1, -1 do back[#back + 1] = out[i] end
	return back, best
end
local function createLogPage(parent)
	local p = CreateFrame("Frame", nil, parent)
	p:SetAllPoints()
	p.star = p:CreateTexture(nil, "ARTWORK")
	p.star:SetTexture(TEX .. "Icons\\Star")
	p.star:SetSize(38, 38)
	p.star:SetPoint("TOPLEFT", 14, -14)
	p.label = words(p, "GameFontHighlightSmall", C.label)
	p.label:SetPoint("TOPLEFT", 60, -17)
	p.zone = words(p, "GameFontHighlight", C.head)
	p.zone:SetPoint("TOPLEFT", 60, -32)
	p.zone:SetWidth(PAGE_W - 76)
	p.big = grow(words(p, "GameFontNormalLarge", C.big), 2.2)
	p.big:SetPoint("TOPLEFT", 16, -58)
	p.unit = words(p, "GameFontHighlight", C.label)
	p.unit:SetPoint("LEFT", p.big, "RIGHT", 10, -4)
	p.unit:SetText("an hour")
	local chart = CreateFrame("Frame", nil, p)
	chart:SetPoint("TOPLEFT", 16, -122)
	chart:SetSize(PAGE_W - 32, CHART_H)
	p.chart = chart
	chart.marks, chart.bars = {}, {}
	for i = 0, 3 do
		chart.marks[i] = { line = solid(chart, "BACKGROUND", { 1, 1, 1 }, i == 0 and 0.25 or 0.1), text = words(chart, "GameFontHighlightSmall", C.quiet, "RIGHT") }
	end
	for i = 1, BARS do
		local b = CreateFrame("Button", nil, chart)
		b.fill = solid(b, "ARTWORK", C.brown)
		b.fill:SetPoint("BOTTOMLEFT")
		b.fill:SetPoint("BOTTOMRIGHT")
		b.value = words(b, "GameFontHighlightSmall", C.label, "CENTER")
		b.value:SetPoint("BOTTOM", b.fill, "TOP", 0, 3)
		b.day = words(b, "GameFontHighlightSmall", C.quiet, "CENTER")
		b.day:SetPoint("TOP", b, "BOTTOM", 0, -5)
		b:SetScript("OnClick", function(self) if type(self.row) == "table" then view.pick = self.row; refresh() end end)
		b:SetScript("OnEnter", function(self) if type(self.row) == "table" then tip(self, function(t) api.goldLogTip(t, self.row) end) end end)
		b:SetScript("OnLeave", hideTip)
		chart.bars[i] = b
	end
	p.rule = solid(p, "ARTWORK", C.panelEdge)
	p.rule:SetHeight(1)
	p.rule:SetPoint("TOPLEFT", 16, -286)
	p.rule:SetPoint("TOPRIGHT", -16, -286)
	p.name = words(p, "GameFontNormal", C.gold)
	p.name:SetPoint("TOPLEFT", 16, -298)
	p.name:SetWidth(PAGE_W - 32)
	p.facts = {}
	for i = 1, 7 do
		local f = { name = words(p, "GameFontHighlight", C.quiet), value = words(p, "GameFontHighlight", C.label, "RIGHT") }
		f.name:SetPoint("TOPLEFT", 16, -(300 + i * 20))
		f.value:SetPoint("TOPRIGHT", -16, -(300 + i * 20))
		f.value:SetWidth(PAGE_W - 140)
		p.facts[i] = f
	end
	return p
end
local function paintLogPage(p, list, r)
	p:SetShown(#list > 0)
	if #list == 0 then return end
	local bars, best = api.goldLogBars(list, BARS)
	p.star:SetShown(best ~= nil)
	p.unit:SetShown(best ~= nil)
	p.label:SetText(best and "Your best farm, " .. dayOf(best) or "")
	p.zone:SetText(best and tostring(best.zone or "?") or "No farm saved yet")
	p.big:SetText(best and plainCoins(best.hour) or "")
	local high = 0
	for _, e in ipairs(bars) do high = math.max(high, e.hour) end
	local step = api.goldNiceStep(high)
	local marks = math.max(math.ceil(high / step - 1e-6), 1)
	local chart, left = p.chart, 44
	-- (room over the highest bar for its number)
	local w, h = PAGE_W - 32 - left, CHART_H - 14
	for i = 0, 3 do
		local m, y = chart.marks[i], h * i / marks
		m.line:SetShown(i <= marks)
		m.text:SetText(i <= marks and plainCoins(step * i) or "")
		if i <= marks then
			m.line:ClearAllPoints()
			m.line:SetPoint("BOTTOMLEFT", left, y)
			m.line:SetSize(w, 1)
			m.text:ClearAllPoints()
			m.text:SetPoint("RIGHT", chart, "BOTTOMLEFT", left - 6, y)
		end
	end
	local each = w / math.max(#bars, 4)
	local month
	for i, b in ipairs(chart.bars) do
		local e = bars[i]
		b:SetShown(e ~= nil)
		b.row = e or false
		if e then
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", left + (i - 1) * each + 4, 0)
			b:SetSize(math.max(each - 8, 4), h)
			b.fill:SetHeight(math.max(h * e.hour / (step * marks), 1))
			local c = e.now and C.done or e == best and C.big or C.brown
			b.fill:SetColorTexture(c[1], c[2], c[3], 1)
			b.value:SetText(e.hour >= 10000 and ("%dg"):format(math.floor(e.hour / 10000)) or ("%ds"):format(math.floor(e.hour / 100)))
			local vc = e.now and C.done or e == best and C.big or C.label
			b.value:SetTextColor(vc[1], vc[2], vc[3])
			-- (the month only where it changes)
			local day = dayOf(e)
			local d, mon = day:match("^(%d+) (.+)$")
			b.day:SetText(e.now and "|cffffffffNow|r" or mon and mon == month and d or day)
			month = mon or month
		end
	end
	p.name:SetText(r and (tostring(r.zone or "?") .. (r.now and ", running now" or date and r.t and (", " .. dayOf(r) .. date(" %H:%M", r.t)) or "")) or "")
	local facts = r and { { "Gold an hour", plainCoins(r.hour or 0) }, { "Coin", plainCoins(r.money or 0) },
		{ "Items (their value then)", plainCoins(r.items or 0) }, { "Time", clock(r.secs or 0) }, { "Kills", tostring(r.kills or 0) },
		{ "Best item", r.top and itemText(r.top) or "-" }, { "Character", (tostring(r.char or "?"):gsub("%-$", "")) } } or {}
	for i, f in ipairs(p.facts) do
		f.name:SetText(facts[i] and facts[i][1] or "")
		f.value:SetText(facts[i] and facts[i][2] or "")
	end
end

---------------------------------------------------------------------------------------------------------------------
-- the window
---------------------------------------------------------------------------------------------------------------------
local function toTab(tab) view.tab, view.offset, view.pick, view.src, view.scroll = tab, 0, nil, nil, 0; refresh() end
local function setTick(fn) fn(); view.offset, view.pick, view.src, view.scroll = 0, nil, nil, 0; refresh() end
-- a small line of the foot: a quiet label, then a name and its gold; more in the tooltip
local function makeTile(parent, onClick)
	local t = CreateFrame("Button", nil, parent)
	t.label = words(t, "GameFontHighlightSmall", C.quiet)
	t.label:SetPoint("TOPLEFT", 0, -2)
	t.label:SetPoint("RIGHT", -8, 0)
	t.big = words(t, "GameFontNormal", C.big, "RIGHT")
	t.big:SetPoint("BOTTOMRIGHT", -12, 5)
	t.name = words(t, "GameFontHighlight", C.label)
	t.name:SetPoint("BOTTOMLEFT", 0, 5)
	t.name:SetPoint("RIGHT", t.big, "LEFT", -8, 0)
	t.bar = thinBar(t, 2)
	t.bar:SetPoint("BOTTOMLEFT", 0, 0)
	t.bar:SetPoint("BOTTOMRIGHT", -12, 0)
	function t:Fill(label, name, big, small, part)
		self.label:SetText(label or "")
		self.name:SetText(name or "")
		self.big:SetText(big or "")
		self.small = small or ""
		self.bar:SetShown(part ~= nil)
		if part then self.bar:Set(math.min(math.max(part, 0), 1), C.done) end
	end
	t:SetScript("OnClick", function(self) hideTip(); onClick(self) end)
	t:SetScript("OnEnter", function(self)
		self.name:SetAlpha(0.8)
		tip(self, function(tt)
			tt:AddLine(self.label.GetText and self.label:GetText() or "", 1, 0.82, 0)
			if type(self.small) == "string" and self.small ~= "" then tt:AddLine(self.small, 1, 1, 1, true) end
			if type(self.hint) == "string" then tt:AddLine(self.hint, 0.6, 0.85, 1) end
		end)
	end)
	t:SetScript("OnLeave", function(self) self.name:SetAlpha(1); hideTip() end)
	return t
end
-- a row of the Farm and Log lists
local function makeRow(parent, i)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 0, -(4 + (i - 1) * ROW_H))
	r:SetPoint("RIGHT", 0, 0)
	r.pick = CreateFrame("Frame", nil, r)
	r.pick:SetAllPoints()
	r.pick.ground = r.pick:CreateTexture(nil, "BACKGROUND")
	r.pick.ground:SetAllPoints()
	fade(r.pick.ground, { 0.25, 0.18, 0.08 }, { 0.17, 0.125, 0.06 })
	frameLine(r.pick, C.gold)
	r.pick:Hide()
	r.line = solid(r, "BORDER", C.panelEdge)
	r.line:SetHeight(1)
	r.line:SetPoint("BOTTOMLEFT")
	r.line:SetPoint("BOTTOMRIGHT")
	r.hover = solid(r, "HIGHLIGHT", { 1, 0.9, 0.6 }, 0.06)
	r.hover:SetAllPoints()
	r.top = CreateFrame("Frame", nil, r)
	r.top:SetAllPoints()
	r.top:SetFrameLevel((r:GetFrameLevel() or 1) + 3)
	r.icon = round(r.top, 32)
	r.icon:SetPoint("LEFT", 6, 0)
	r.name = words(r.top, "GameFontHighlight", { 1, 1, 1 })
	r.name:SetPoint("TOPLEFT", 46, -7)
	r.name:SetWidth(LIST_W - 46 - 130)
	r.sub = words(r.top, "GameFontHighlightSmall", C.quiet)
	r.sub:SetPoint("TOPLEFT", 46, -24)
	r.sub:SetWidth(LIST_W - 46 - 130)
	r.value = words(r.top, "GameFontNormalLarge", C.big, "RIGHT")
	r.value:SetPoint("TOPRIGHT", -8, -7)
	r.total = words(r.top, "GameFontHighlightSmall", C.quiet, "RIGHT")
	r.total:SetPoint("TOPRIGHT", -8, -27)
	r.bar = thinBar(r.top, 3)
	r.bar:SetPoint("BOTTOMRIGHT", -8, 8)
	r.bar:SetWidth(88)
	r.pin = pinButton(r.top, 16)
	r.pin:SetPoint("RIGHT", -106, 0)
	-- the Log tab's X (in the pin's place): the first click turns it red, the second deletes the farm
	r.del = CreateFrame("Button", nil, r.top)
	r.del:SetSize(14, 14)
	r.del:SetPoint("RIGHT", -107, 0)
	r.del.tex = r.del:CreateTexture(nil, "ARTWORK")
	r.del.tex:SetAllPoints()
	r.del.tex:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
	function r.del:Arm(e)
		self.armed = e or false
		self.tex:SetDesaturated(not e)
		self.tex:SetAlpha(e and 1 or 0.6)
	end
	r.del:Arm(nil)
	local function delTip(self)
		tip(self, function(t)
			t:AddLine("Delete this farm", 1, 0.82, 0)
			if self.armed then t:AddLine("Click again to delete it. You cannot undo this.", 1, 0.4, 0.3)
			else t:AddLine("Click twice to delete it from the log.", 1, 1, 1) end
		end)
	end
	r.del:SetScript("OnEnter", delTip)
	r.del:SetScript("OnLeave", function(self) self:Arm(nil); hideTip() end)
	r.del:SetScript("OnClick", function(self)
		local e = r.row
		if not (e and e.log and not e.now) then return end
		if self.armed ~= e then self:Arm(e); delTip(self) return end
		self:Arm(nil)
		hideTip()
		api.goldLogDelete(e)
		-- (the rows from this one on come up by one row: Animations.lua "logdelete")
		local function slide(k)
			for n = i, #win.rows do win.rows[n]:SetPoint("TOPLEFT", 0, -(4 + (n - 1 + k) * ROW_H)) end
		end
		if not (api.animLogDelete and api.animLogDelete(r, refresh, slide)) then refresh() end
	end)
	r:SetScript("OnClick", function(self)
		if self.row then view.pick, view.src, view.scroll = self.row, nil, 0; refresh() end
	end)
	r:SetScript("OnEnter", function(self)
		if not self.row then return end
		tip(self, function(t) if view.tab == "log" then logTip(t, self.row) else farmTip(t, self.row) end end)
	end)
	r:SetScript("OnLeave", hideTip)
	return r
end
-- a column is picked to sort by: again, the other way
local TEXT_KEYS = { item = true, type = true, source = true, zone = true, prof = true, char = true, top = true }
local function sortBy(key)
	local o = opts()
	local sk = "sort_" .. view.tab
	if (o[sk] or view.tab == "farm" and "hour" or nil) == key then o[sk], o["asc_" .. view.tab] = key, not o["asc_" .. view.tab] or nil
	else o[sk], o["asc_" .. view.tab] = key, TEXT_KEYS[key] or nil end
	view.offset = 0
	refresh()
end
api.goldSortBy = sortBy -- (tests)
-- the Craft table's titles and rows
local function makeCraft(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetPoint("TOPLEFT", 14, TOP)
	f:SetSize(W - 28, BODY_H)
	local line = solid(f, "ARTWORK", C.titleLine)
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 0, -20)
	line:SetPoint("TOPRIGHT", 0, -20)
	win.heads, win.craftRows = {}, {}
	local x = 34
	for i, c in ipairs(CRAFT_COLS) do
		local h = CreateFrame("Button", nil, f)
		h:SetHeight(18)
		h:SetPoint("TOPLEFT", x, 0)
		h:SetWidth(c.w)
		c.x = x
		x = x + c.w + 8
		h.text = words(h, "GameFontNormalSmall", C.gold, c.j)
		h.text:SetAllPoints()
		h.key = c.key
		h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		h:SetScript("OnClick", function(self, mouse)
			if mouse == "RightButton" then
				if FILTERABLE[c.key] then api.goldFilterMenu(self, c.key) end
				return
			end
			sortBy(c.key)
		end)
		h:SetScript("OnEnter", function(self)
			tip(self, function(t)
				t:AddLine(c.title, 1, 0.82, 0)
				t:AddLine("Click: sort by this (again: the other way)", 0.6, 0.85, 1)
				if FILTERABLE[c.key] then t:AddLine("Right-click: show only one of its values", 0.6, 0.85, 1) end
				local v = view.filter.craft[c.key]
				if v then t:AddLine("Showing only: " .. v, 0.4, 1, 0.4) end
			end)
		end)
		h:SetScript("OnLeave", hideTip)
		win.heads[i] = h
	end
	for i = 1, 17 do
		local r = CreateFrame("Button", nil, f)
		r:SetHeight(CRAFT_H)
		r:SetPoint("TOPLEFT", 0, -(23 + (i - 1) * CRAFT_H))
		r:SetPoint("RIGHT", 0, 0)
		r.line = solid(r, "BORDER", C.panelEdge)
		r.line:SetHeight(1)
		r.line:SetPoint("BOTTOMLEFT")
		r.line:SetPoint("BOTTOMRIGHT")
		r.hover = solid(r, "HIGHLIGHT", { 1, 0.9, 0.6 }, 0.06)
		r.hover:SetAllPoints()
		r.icon = round(r, 20)
		r.icon:SetPoint("LEFT", 6, 0)
		r.cells = {}
		for k, c in ipairs(CRAFT_COLS) do
			local fs = words(r, "GameFontHighlightSmall", { 1, 1, 1 }, c.j)
			fs:SetPoint("LEFT", c.x, 0)
			fs:SetWidth(c.w)
			r.cells[k] = fs
		end
		r.bar = thinBar(r, 2)
		r.bar:SetPoint("BOTTOMLEFT", CRAFT_COLS[2].x, 2)
		r.bar:SetWidth(CRAFT_COLS[2].w)
		r:SetScript("OnEnter", function(self)
			if self.row then
				tip(self, function(t)
					craftTip(t, self.row)
					t:AddLine("Click: search the materials you miss in Auctionator (at the auction house)", 0.6, 0.85, 1, true)
				end)
			end
		end)
		r:SetScript("OnMouseUp", function(self, mouse) if mouse == "LeftButton" and self.row then api.goldBuyMaterials(self.row) end end)
		r:SetScript("OnLeave", hideTip)
		win.craftRows[i] = r
	end
	return f
end
-- the best rows of a list, however it is sorted now: the most gold an hour, the craft with the most profit
function api.goldBestRow(list, craft)
	local best
	for _, r in ipairs(list) do
		if craft then
			if r.profit and not r.missing and (not best or r.profit > best.profit) then best = r end
		elseif not r.unknown and (r.hour or 0) > 0 and (not best or r.hour > best.hour) then best = r end
	end
	return best
end
local function createJournal()
	win = CreateFrame("Frame", "ForeverTrackerPlusGoldJournal", UIParent)
	win:SetSize(W, H)
	win:SetPoint("CENTER")
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:EnableMouse(true)
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	solid(win, "BACKGROUND", C.window, 0.98, -8):SetAllPoints()
	frameLine(win, C.edge)
	frameLine(win, C.inner, 3)
	if UISpecialFrames then table.insert(UISpecialFrames, "ForeverTrackerPlusGoldJournal") end
	-- the title bar: the bag, the name, your character, the tabs
	local bar = win:CreateTexture(nil, "BACKGROUND", nil, -6)
	bar:SetPoint("TOPLEFT", 4, -4)
	bar:SetPoint("TOPRIGHT", -4, -4)
	bar:SetHeight(52)
	fade(bar, C.titleTop, C.titleBottom)
	local under = solid(win, "BORDER", C.titleLine)
	under:SetPoint("TOPLEFT", 4, -56)
	under:SetPoint("TOPRIGHT", -4, -56)
	under:SetHeight(1)
	local bag = round(win, 38)
	bag:SetPoint("TOPLEFT", 14, -11)
	bag:Set(BAG_ICON, C.big)
	win.title = grow(words(win, "GameFontNormalLarge", C.gold), 1.15)
	win.title:SetPoint("TOPLEFT", 62, -12)
	win.title:SetText("Gold Journal")
	win.title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	win.info = words(win, "GameFontHighlightSmall", C.quiet)
	win.info:SetPoint("TOPLEFT", 62, -35)
	win.info:SetWidth(W - 62 - 270)
	local infoTip = CreateFrame("Frame", nil, win) -- (many professions: the whole line in a tooltip)
	infoTip:SetPoint("TOPLEFT", 14, -8)
	infoTip:SetSize(W - 290, 44)
	infoTip:SetScript("OnEnter", function(self) tip(self, function(t) t:AddLine("Gold Journal", 1, 0.82, 0); t:AddLine(infoLine(), 1, 1, 1, true) end) end)
	infoTip:SetScript("OnLeave", hideTip)
	if infoTip.SetMouseClickEnabled then infoTip:SetMouseClickEnabled(false) end -- (a drag goes on to the window)
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -10, -16)
	close:SetScript("OnClick", function() win:Hide() end)
	win.logBtn = segment(win, "Log", 62, function() toTab("log") end, "your past farms")
	win.logBtn:SetPoint("TOPRIGHT", -50, -17)
	win.craftBtn = segment(win, "Craft", 62, function() toTab("craft") end, "the recipes you know, by profit")
	win.craftBtn:SetPoint("RIGHT", win.logBtn, "LEFT", 1, 0)
	win.farmBtn = segment(win, "Farm", 62, function() toTab("farm") end, "mobs, herbs, ore and skins, by gold an hour")
	win.farmBtn:SetPoint("RIGHT", win.craftBtn, "LEFT", 1, 0)
	-- the ticks
	win.checks = {}
	for _, set in ipairs({ { "farm", FARM_CHECKS }, { "craft", CRAFT_CHECKS } }) do
		local prev
		for _, c in ipairs(set[2]) do
			local key, inv = c[1], c.invert == true
			local function get() return (opts()[key] == true) ~= inv end
			local cb = chip(win, c[2], function() setTick(function() opts()[key] = get() == inv or nil end) end, c[3])
			cb.get, cb.tab = get, set[1]
			if prev then cb:SetPoint("LEFT", prev, "RIGHT", 6, 0) else cb:SetPoint("TOPLEFT", 14, -66) end
			win.checks[#win.checks + 1] = cb
			prev = cb
		end
	end
	win.byItem = segment(win, "By item", 74, function() setTick(function() opts().byMob = nil end) end, "one row per item, from its best source")
	win.byItem:SetPoint("TOPLEFT", 14, TOP)
	win.byMob = segment(win, "By mob", 74, function() setTick(function() opts().byMob = true end) end, "one row per mob, with all its drops")
	win.byMob:SetPoint("LEFT", win.byItem, "RIGHT", -1, 0)
	-- the list's order and its filters (the column titles did this before)
	local sort = CreateFrame("Button", nil, win)
	sort:SetSize(230, 24)
	sort:SetPoint("TOPLEFT", 14 + LIST_W - 230, TOP)
	sort.text = words(sort, "GameFontHighlight", C.head, "RIGHT")
	sort.text:SetPoint("RIGHT", -8, 0)
	sort.text:SetWidth(222)
	sort:SetScript("OnClick", function(self) hideTip(); api.goldSortMenu(self) end)
	sort:SetScript("OnEnter", function(self)
		tip(self, function(t)
			t:AddLine("Order and filter", 1, 0.82, 0)
			t:AddLine("Click: sort the list, or show only one kind or zone", 0.6, 0.85, 1)
		end)
	end)
	sort:SetScript("OnLeave", hideTip)
	win.sort = sort
	-- the list and the page
	win.list = CreateFrame("Frame", nil, win)
	win.list:SetPoint("TOPLEFT", 14, TOP - 28)
	win.list:SetSize(LIST_W, BODY_H - 28)
	local headLine = solid(win.list, "ARTWORK", C.titleLine)
	headLine:SetHeight(1)
	headLine:SetPoint("TOPLEFT")
	headLine:SetPoint("TOPRIGHT")
	win.rows = {}
	for i = 1, 10 do win.rows[i] = makeRow(win.list, i) end
	win.page = CreateFrame("Frame", nil, win)
	win.page:SetPoint("TOPRIGHT", -14, TOP)
	win.page:SetSize(PAGE_W, BODY_H)
	solid(win.page, "BACKGROUND", C.panel, 1, -8):SetAllPoints()
	frameLine(win.page, C.titleLine)
	win.farmPage = createPage(win.page)
	win.logPage = createLogPage(win.page)
	win.craft = makeCraft(win)
	for _, f in ipairs({ win.list, win.craft }) do
		f:EnableMouseWheel(true)
		f:SetScript("OnMouseWheel", function(_, d) view.offset = math.max(0, view.offset - d * 3); refresh() end)
	end
	win.empty = words(win, "GameFontHighlight", C.quiet, "CENTER")
	win.empty:SetWordWrap(true)
	-- the line under them: 1 the tab's best, 2 this session (with the goal's bar), 3 the best farm in your zone
	win.tiles = {}
	local tw = (W - 28) / 3
	for i, fn in ipairs({
		function(self)
			if view.tab == "farm" and self.pickRow then view.pick, view.src, view.scroll = self.pickRow, nil, 0; refresh()
			elseif view.tab == "log" and self.pickRow then view.pick = self.pickRow; refresh() end
		end,
		function() toTab("log") end,
		function(self) if self.pickRow then toTab("farm"); view.pick, view.free = self.pickRow, self.pickRow; refresh() end end,
	}) do
		local t = makeTile(win, fn)
		t:SetSize(tw, 36)
		t:SetPoint("TOPLEFT", 14 + (i - 1) * tw, TOP - BODY_H - 6)
		t.pickRow = false
		win.tiles[i] = t
	end
	win.foot = words(win, "GameFontHighlightSmall", C.quiet)
	win.foot:SetPoint("BOTTOMLEFT", 16, 14)
	win.foot:SetWidth(W - 220)
	local function turn(name, step, ...)
		local b = CreateFrame("Button", nil, win)
		b:SetSize(22, 22)
		b:SetPoint(...)
		b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-Up")
		b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-Down")
		b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "Page-Disabled")
		b:SetScript("OnClick", function() view.offset = math.max(0, view.offset + step * rows()); refresh() end)
		return b
	end
	win.next = turn("Next", 1, "BOTTOMRIGHT", -14, 8)
	win.prev = turn("Prev", -1, "RIGHT", win.next, "LEFT", -4, 0)
	win.pages = words(win, "GameFontHighlightSmall", C.label, "RIGHT")
	win.pages:SetPoint("RIGHT", win.prev, "LEFT", -8, 0)
	win:SetScript("OnShow", function() cache.rows = nil; refresh() end)
	win:Hide()
end

---------------------------------------------------------------------------------------------------------------------
-- the menu: the order, or one column's values (the wheel scrolls it)
---------------------------------------------------------------------------------------------------------------------
local MENU_ROWS = 14
-- list: { { text, click (returns true: the menu stays) }, ... }; the first one stays at the top
local function openMenu(anchor, key, list)
	if not menu then
		menu = CreateFrame("Frame", "ForeverTrackerPlusGoldFilter", win)
		menu:SetFrameStrata("DIALOG")
		menu:SetWidth(210)
		menu:EnableMouse(true)
		menu:EnableMouseWheel(true)
		solid(menu, "BACKGROUND", C.window, 1, -8):SetAllPoints()
		frameLine(menu, C.edge)
		menu.items = {}
		for i = 1, MENU_ROWS + 1 do
			local b = CreateFrame("Button", nil, menu)
			b:SetHeight(18)
			b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 18)
			b:SetPoint("RIGHT", -6, 0)
			b.text = words(b, "GameFontHighlightSmall", C.label)
			b.text:SetPoint("LEFT", 4, 0)
			b.text:SetPoint("RIGHT", -4, 0)
			b.hover = solid(b, "HIGHLIGHT", { 1, 0.9, 0.6 }, 0.1)
			b.hover:SetAllPoints()
			b:SetScript("OnClick", function(self)
				if type(self.click) == "function" and not self.click() then menu:Hide() end
			end)
			menu.items[i] = b
		end
		function menu.paint()
			for i, b in ipairs(menu.items) do
				local e = menu.list[i == 1 and 1 or menu.offset + i]
				b:SetShown(e ~= nil)
				if e then b.text:SetText(e[1]); b.click = e[2] end
			end
			menu:SetHeight(12 + 18 * math.min(#menu.list, MENU_ROWS + 1))
		end
		menu:SetScript("OnMouseWheel", function(self, d)
			self.offset = math.max(0, math.min(self.offset - d * 3, math.max(0, #self.list - MENU_ROWS - 1)))
			self.paint()
		end)
		menu:Hide()
		menu.key = false
	end
	if menu:IsShown() and menu.key == key then menu:Hide() return end
	menu.key, menu.offset, menu.list, menu.tab, menu.anchor = key, 0, list, view.tab, anchor
	menu:ClearAllPoints()
	menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
	menu.paint()
	menu:Show()
end
-- "All", then each value with its row count
function api.goldFilterMenu(anchor, key)
	local cur = view.filter[view.tab][key]
	local function set(v) return function() view.filter[view.tab][key] = v; view.offset = 0; refresh() end end
	local list = { { (cur and "" or "|cff66ff66") .. "All|r", set(nil) } }
	for _, v in ipairs(filterValues(key)) do
		list[#list + 1] = { (cur == v.v and "|cff66ff66" or "") .. v.v .. "|r |cff999999(" .. v.n .. ")|r", set(v.v) }
	end
	openMenu(anchor, key, list)
end
local function sortState()
	local o = opts()
	return o["sort_" .. view.tab] or view.tab == "farm" and "hour" or nil, o["asc_" .. view.tab] == true
end
local function arrowText(asc) return asc and " |TInterface\\Buttons\\Arrow-Up-Up:10:10:0:-2|t" or " |TInterface\\Buttons\\Arrow-Down-Up:10:10:0:2|t" end
function api.goldSortMenu(anchor)
	local key, asc = sortState()
	local list = {}
	local cols = view.tab == "log" and LOG_COLS or FARM_COLS
	for _, c in ipairs(cols) do
		list[#list + 1] = { (key == c.key and "|cffffd100" or "") .. "Sort: " .. c.title .. "|r" .. (key == c.key and arrowText(asc) or ""),
			function() sortBy(c.key) end }
	end
	for _, c in ipairs(cols) do
		if FILTERABLE[c.key] then
			local f = view.filter[view.tab][c.key]
			list[#list + 1] = { "|cff8fc0f0Only one: " .. c.title .. "|r" .. (f and "  |cff66ff66" .. f .. "|r" or ""),
				function() api.goldFilterMenu(anchor, c.key) return true end }
		end
	end
	openMenu(anchor, "sort", list)
end

---------------------------------------------------------------------------------------------------------------------
-- drawing it
---------------------------------------------------------------------------------------------------------------------
local function paintSession()
	if not win then return end
	local t = win.tiles[2]
	local s = session()
	t.hint = "Click: your past farms"
	if not s then t:Fill("This session", "No farm running", "", "Click the bag on the Quests header to start one.") return end
	local gs = api.goldGoalState and api.goldGoalState()
	local small = ("Coin %s  ·  Items %s"):format(coins(s.money or 0), coins(itemsValue(s)))
	if gs then small = small .. ("  ·  goal: earned %s / %s"):format(coins(gs.have), coins(gs.goal)) end
	t:Fill(s.paused and "This session |cffff9d45(paused)|r" or "This session", ("%s  ·  %d kills"):format(clock(elapsed(s)), s.kills or 0),
		plainCoins(perHour(s)) .. " /h", small, gs and gs.part or nil)
end
api.goldPaintJournalSession = paintSession
local function paintTiles(best)
	local t1, t3 = win.tiles[1], win.tiles[3]
	t1.pickRow, t1.hint = best or false, false
	if view.tab == "craft" then
		if best then t1:Fill("Most profitable craft", itemText(best.id), plainCoins(best.profit) .. " each", tostring(best.prof or ""))
		else t1:Fill("Most profitable craft", "Nothing to show") end
	elseif view.tab == "log" then
		if best then t1:Fill("Your best farm", tostring(best.zone or "?"), plainCoins(best.hour) .. " /h", dayOf(best) .. "  ·  " .. clock(best.secs or 0))
		else t1:Fill("Your best farm", "None saved yet", "", "Click Start again on the card to save a farm.") end
	elseif best then
		t1.hint = "Click: show it"
		t1:Fill("Best for you now", nameOf(best), plainCoins(best.hour) .. " /h", best.mob and "most from " .. itemText(best.source) or placeText(best))
	else t1:Fill("Best for you now", "Nothing to show") end
	paintSession()
	local near, zone = api.goldBestHere()
	t3.pickRow, t3.hint = near or false, near and "Click: show it" or false
	local label = "Best farm in " .. tostring(zone or "your zone")
	if near then t3:Fill(label, itemText(near.id), plainCoins(near.hour) .. " /h", placeText(near))
	else t3:Fill(label, "Nothing for you here", "", "with your ticks on the Farm tab") end
end
local function keyOf(r) return r.log and (r.now and "now" or r) or r.mob and "m" .. (r.npc or 0) or "i" .. (r.id or 0) end
-- the row the page shows: the picked one (its new self when the list was made again), else the best
local function picked(list, fallback)
	if view.pick then
		local key = keyOf(view.pick)
		for _, r in ipairs(list) do if keyOf(r) == key then view.pick = r return r end end
		if view.pick == view.free then return view.pick end -- (the best farm in your zone: maybe not in this list)
		view.pick = nil
	end
	return fallback
end
local function paintList(list, log, pick, most)
	local many, first = false, nil -- (more than one character in the log: say whose farm it is)
	if log then for _, e in ipairs(list) do first = first or e.char; many = many or e.char ~= first end end
	for i, r in ipairs(win.rows) do
		local x = list[view.offset + i]
		r.row = x
		r:SetShown(x ~= nil)
		if x then
			r.pick:SetShown(x == pick)
			r.pin:SetShown(not log and x.map and x.x and true or false)
			r.pin.spot = x
			r.del:SetShown(log and not x.now)
			if r.del.armed and r.del.armed ~= x then r.del:Arm(nil) end -- (another farm is in this row now)
			r.bar:SetShown(not log)
			r.total:SetShown(log)
			if log then
				r.icon:Set(x.top and itemIcon(x.top) or BAG_ICON, ringOf(x.top))
				r.name:SetText(tostring(x.zone or "?"))
				r.sub:SetText(join(x.now and "|cffff9d45Now|r" or dayOf(x), clock(x.secs or 0), ("%d kills"):format(x.kills or 0),
					many and (tostring(x.char or ""):match("^[^-]+")) or nil))
				r.value:SetText(plainCoins(x.hour or 0))
				r.total:SetText(plainCoins(x.total or 0))
			else
				r.icon:Set(pictureOf(x), ringOf(x.mob and x.source or x.id))
				r.name:SetText(nameOf(x))
				r.sub:SetText(join(placeText(x), levelText(x)))
				r.value:SetText(x.unknown and "?" or plainCoins(x.hour or 0))
				r.bar:Set(most > 0 and (x.hour or 0) / most or 0, x == pick and C.big or C.bar)
			end
		end
	end
end
local function paintCraft(list, most)
	local key, asc = sortState()
	for i, h in ipairs(win.heads) do
		local c = CRAFT_COLS[i]
		local f = view.filter.craft[c.key]
		h.text:SetText((f and "|cff66ff66" or key == c.key and "|cffffffff" or "|cfff0c060") .. c.title .. (f and "*" or "") .. "|r" .. (key == c.key and arrowText(asc) or ""))
	end
	for i, r in ipairs(win.craftRows) do
		local x = list[view.offset + i]
		r.row = x
		r:SetShown(x ~= nil)
		if x then
			local t = cellTexts(x)
			for k, fs in ipairs(r.cells) do fs:SetText(t[CRAFT_COLS[k].key] or "") end
			r.icon:Set(itemIcon(x.id), ringOf(x.id))
			local v = not x.missing and x.profit or 0
			r.bar:SetShown(v > 0 and most > 0)
			if v > 0 and most > 0 then r.bar:Set(v / most, C.bar) end
		end
	end
end
refresh = function()
	if not (win and win:IsShown()) then return end
	local farm, craft, log = view.tab == "farm", view.tab == "craft", view.tab == "log"
	local list = viewRows()
	quality.missed = nil
	if menu and menu:IsShown() and menu.tab ~= view.tab then menu:Hide() end
	local o = opts()
	win.info:SetText(infoLine())
	win.farmBtn:SetOn(farm)
	win.craftBtn:SetOn(craft)
	win.logBtn:SetOn(log)
	for _, c in ipairs(win.checks) do
		c:SetShown(c.tab == view.tab)
		c:SetChecked(c.get())
	end
	win.byItem:SetShown(farm)
	win.byMob:SetShown(farm)
	win.byItem:SetOn(not o.byMob)
	win.byMob:SetOn(o.byMob == true)
	win.sort:SetShown(not craft)
	win.list:SetShown(not craft)
	win.page:SetShown(not craft)
	win.craft:SetShown(craft)
	local n, size = #list, rows()
	if view.offset >= n then view.offset = math.max(0, math.floor((n - 1) / size) * size) end
	local best
	if log then
		local _
		_, best = api.goldLogBars(list, 1)
	else best = api.goldBestRow(list, craft) end
	paintTiles(best)
	local most = best and (craft and best.profit or best.hour) or 0
	local cols = craft and CRAFT_COLS or log and LOG_COLS or FARM_COLS
	local filters = view.filter[view.tab]
	if craft then paintCraft(list, most)
	else
		local pick = picked(list, log and list[1] or best or list[1])
		paintList(list, log, pick, most)
		win.logPage:SetShown(log)
		win.farmPage:SetShown(farm)
		if log then paintLogPage(win.logPage, list, pick) else paintPage(win.farmPage, pick, pick ~= nil and pick == best) end
		local key, asc = sortState()
		local title = log and "Newest first" or "Est. /hour"
		for _, c in ipairs(cols) do if c.key == key then title = c.title .. arrowText(asc) end end
		win.sort.text:SetText((next(filters) and "|cff66ff66Filter|r  ·  " or "") .. title .. (key and "" or arrowText(false)))
	end
	if n == 0 then
		if next(filters) then win.empty:SetText(craft and "Nothing shows with this filter. Right-click the green title to change it."
			or "Nothing shows with this filter. Click the order at the top right of the list to change it.")
		elseif log then win.empty:SetText("No farms saved yet. A farm is saved when you click Start again on the Gold per Hour card (after 5 minutes or more).")
		elseif farm then win.empty:SetText("Nothing to farm here yet. Install TSM or Auctionator for prices, or tick All levels.")
		elseif not api.goldHasRecipes() then win.empty:SetText("Open each of your profession windows once. Then your recipes show here.")
		else win.empty:SetText("No recipes to show. Tick Gray recipes to see all.") end
		if cache.waiting and farm then win.empty:SetText("Making the list. It shows in a moment.") end
		win.empty:ClearAllPoints()
		win.empty:SetWidth(craft and 520 or LIST_W - 60)
		win.empty:SetPoint("CENTER", craft and win.craft or win.list, "CENTER")
	end
	win.empty:SetShown(n == 0)
	-- 3.2.10 (user picked idea 5, "Price age warning"): the prices' age; old prices in orange with what to do
	local src = api.auctionSource and api.auctionSource()
	local priceText = "|cffff8040No auction addon: prices are vendor prices. Install TSM or Auctionator.|r"
	if src then
		local age = api.auctionAge and api.auctionAge()
		local ageText = age and api.auctionAgeText(age)
		if age and age > PRICE_OLD then
			priceText = ("|cffff8040%s prices are %s old: %s.|r"):format(src, ageText,
				src == "TSM" and "run the TSM app to update them" or "scan the auction house with Auctionator")
		else priceText = "Prices: " .. src .. (ageText and (", " .. ageText .. " old") or "") .. (farm and ". The rates are cautious." or ".") end
	end
	local shown = {}
	for _, c in ipairs(cols) do if filters[c.key] then shown[#shown + 1] = c.title .. " = " .. filters[c.key] end end
	win.foot:SetText(cache.waiting and farm and "|cffffd100Updating the list for your ticks. It shows in a moment.|r"
		or #shown > 0 and "|cff66ff66Showing only " .. table.concat(shown, ", ") .. ".|r" or priceText)
	win.pages:SetText(n == 0 and "" or ("%d-%d of %d"):format(view.offset + 1, math.min(view.offset + size, n), n))
	win.prev:SetEnabled(view.offset > 0)
	win.next:SetEnabled(view.offset + size < n)
	win.late = quality.missed or craft and cache.craftLate -- (a shown name is not loaded yet)
	win.again = win.late and win.again or nil
end
api.goldJournalRefresh = function() refresh() end
-- once a second: draws again while a shown name is missing (at most 20 times in a row)
function api.goldJournalNames()
	if not (win and win:IsShown() and win.late) or (win.again or 0) >= 20 then return end
	win.again = (win.again or 0) + 1
	if view.tab == "craft" and cache.craftLate then cache.rows = nil end
	refresh()
end
api.goldOnFarmBuilt = function(fixed) -- (fixed: items loaded since, so the shown list changed)
	nearMemo.at = -1e9
	if win and win:IsShown() and (cache.waiting or fixed and view.tab == "farm") then cache.rows = nil; refresh() end
	if api.goldPaintCard then api.goldPaintCard() end
end
function api.goldJournalToggle(show)
	if not win then createJournal() end
	if show == nil then show = not win:IsShown() end
	if show then win:Show() else win:Hide() end
end
api.goldJournalFrame = function() return win end
api.goldJournalShown = function() return win and win:IsShown() and view.tab == "farm" or false end
api.goldCardShown = function() return content and content:IsVisible() and not api.goldCardFolded() and true or false end
api.goldJournalView = function() return view end
end
buildJournal()

---------------------------------------------------------------------------------------------------------------------
-- events
---------------------------------------------------------------------------------------------------------------------
ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	api.goldLogNames()
	api.goldLoginFarm()
	-- (speed) the farm lists made again in the background (warmStep): each frame while one is being made, else every
	-- 5 seconds a look; the first 20 seconds after login are left to the game
	local warm, idle = CreateFrame("Frame"), -15
	local pumped = 0
	pcall(warm.RegisterEvent, warm, "ITEM_DATA_LOAD_RESULT")
	warm:SetScript("OnEvent", function(_, _, id, success) quality.came(id, success) end)
	warm:SetScript("OnUpdate", ftpTimed("Tracker/GoldFarm warm", function(_, el)
		if #quality.queue > 0 then
			pumped = pumped + (el or 0)
			if pumped >= 0.1 then pumped = 0; quality.pump() end
		end
		if not api.goldWarmBusy() then
			idle = idle + (el or 0)
			if idle < 5 then return end
			idle = 0
		end
		warmStep()
	end))
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "CHAT_MSG_MONEY", "CHAT_MSG_LOOT", "LOOT_OPENED", "LOOT_READY", "TRADE_SKILL_SHOW",
		"TRADE_SKILL_LIST_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "UNIT_SPELLCAST_SENT",
		"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
		"BAG_UPDATE_DELAYED", "NEW_RECIPE_LEARNED" }) do
		pcall(f.RegisterEvent, f, e)
	end
	local reading
	local function readRecipes(soft)
		reading = nil
		local ok, n = pcall(api.goldCaptureRecipes, soft)
		if not ok or n == 0 then return end
		cache.rows = nil
		if view.tab == "craft" then api.goldJournalRefresh() end
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/GoldFarm", function(_, event, msg, a2, a3, a4)
		if event == "CHAT_MSG_MONEY" then api.goldOnMoney(msg)
		elseif event == "UNIT_SPELLCAST_SENT" then api.goldOnSpell(event, msg, a4) -- (unit, target, castGUID, spellID)
		elseif event:find("^UNIT_SPELLCAST") then api.goldOnSpell(event, msg, a3) -- (unit, castGUID, spellID)
		elseif event == "BAG_UPDATE_DELAYED" then api.goldDisenchantCheck()
		elseif event == "CHAT_MSG_LOOT" then api.goldOnLoot(msg)
		elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
			-- (both can come for one loot: each corpse is counted once)
			pcall(api.goldOnLootOpened)
		elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
			-- (3.3.1) a burst of updates is read once, half a second later
			if event == "TRADE_SKILL_SHOW" then captured.key = nil end
			if not reading then
				reading = true
				if C_Timer and C_Timer.After then C_Timer.After(0.5, function() readRecipes(true) end) else readRecipes(true) end
			end
		elseif event == "NEW_RECIPE_LEARNED" then captured.key = nil
		else
			if api.applyLayerSwapButton then api.applyLayerSwapButton() else api.placeGoldBag(nil) end
		end
	end))
	-- the card's time and rate, once a second while it shows
	local acc, mins = 0, 0
	f:SetScript("OnUpdate", function(_, elapsedS)
		acc = acc + (tonumber(elapsedS) or 0)
		if acc < 1 then return end
		acc = 0
		api.goldClockTick()
		if content and content:IsVisible() then pcall(api.goldRefreshContent) end
		local journal = api.goldJournalFrame()
		if journal and journal:IsShown() then pcall(api.goldPaintJournalSession); pcall(api.goldJournalNames) end
		-- the minutes spent in each zone while counting (the session log's zone)
		mins = mins + 1
		if mins >= 60 then
			mins = 0
			local s = counting()
			local z = GetRealZoneText and plain(GetRealZoneText())
			local farming = api.goldDungeonOn() -- (also keeps the dungeon's answer fresh while you are inside)
			if s and (inWorld() or farming) and type(z) == "string" and z ~= "" then
				s.zones = type(s.zones) == "table" and s.zones or {}
				s.zones[z] = (s.zones[z] or 0) + 1
			end
		end
	end)
end

if api.addSlash then
	api.addSlash("gold", "open the Gold Journal (farms and crafts by gold an hour)", function() api.goldJournalToggle(true) end)
end
