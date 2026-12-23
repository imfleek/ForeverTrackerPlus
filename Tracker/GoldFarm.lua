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
local PAGE = 16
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
					each = p, perHour = RARE_NODE_HOUR[h.id], hour = (RARE_NODE_HOUR[h.id] or NODES_HOUR * NODE_YIELD) * p })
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
					each = p, perHour = RARE_NODE_HOUR[o.id],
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
						chance = "skin", each = p, hour = kph * (SKIN_YIELD * p + HIDE_YIELD * hide) })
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
local card, header, body, slices, rate, line2, buttons, itemRowsF, goalRow
local content -- the rows of the card; on the Gold per Hour card, or on the Dungeon Card in a dungeon (content.ftpHost)
local PAD, ICON = 10, 20
local GOLD_C = { 0.957, 0.776, 0.329 } -- the card's gold
local function cardOn() return db ~= nil and api.goldMine("goldCards") == true end
local function setCollapsed() db.goldCollapsed = not db.goldCollapsed or nil; if api.applyLayout then api.applyLayout() end end
local function iconButton(parent, tex, onClick, tipFn)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(ICON, ICON)
	if api.trailButton then api.trailButton(b, tex) end -- (Dungeon.lua: the Boss trail look's round button)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", function(self) tip(self, tipFn) end)
	b:SetScript("OnLeave", hideTip)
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
local function paintCard()
	local s = session() or newSession()
	local hour = perHour(s)
	local classic = api.cardClassic and api.cardClassic() -- (Dungeon.lua: the original look)
	rate:SetText(coins(hour) .. (classic and (" |cffcccccc/ hour|r" .. (s.paused and "  |cffff8040paused|r" or "")) or ""))
	local items = itemsValue(s)
	-- (Animations.lua) loot came in: the number glows; not on the first paint or after a reset
	local total = (s.money or 0) + items
	if rate.ftpTotal and rate.ftpSession == s and total > rate.ftpTotal and api.animGoldRate then api.animGoldRate(rate, total - rate.ftpTotal, coins) end
	rate.ftpTotal, rate.ftpSession = total, s
	line2:SetText(("%s  ·  %d kills"):format(clock(elapsed(s)), s.kills or 0) .. (s.paused and "  ·  |cffff9d45paused|r" or ""))
	content.split:SetText(("Coin %s  ·  Items %s"):format(coins(s.money or 0), coins(items)))
	if classic then
		line2:SetText(("Time %s  ·  Coin %s  ·  Items %s  ·  %d kills"):format(clock(elapsed(s)), coins(s.money or 0), coins(items), s.kills or 0))
	end
	local want = s.paused and "Play" or "Pause"
	if buttons.pause.tex ~= want then
		buttons.pause.tex = want
		if api.trailButton then api.trailButton(buttons.pause, want) end
	end
	return topItems(s, 3)
end
api.goldPaintCard = function() if content then return paintCard() end end
-- the goal line and bar ("26g 74s" ... "Goal 50g  ·  1:45 left")
function api.goldPaintGoal()
	if not goalRow then return end
	local gs = api.goldGoalState()
	if not gs then return end
	local left
	if gs.done then left = "  ·  |cff40ff40reached|r"
	elseif gs.left then left = "  ·  " .. clock(gs.left) .. " left"
	else left = "" end -- (no gold an hour yet: no time)
	goalRow.text:SetText(coins(gs.have))
	goalRow.right:SetText("Goal " .. coins(gs.goal) .. left)
	local classic = api.cardClassic and api.cardClassic()
	if classic then
		goalRow.text:SetText(("Goal: earned %s / %s"):format(coins(gs.have), coins(gs.goal)) .. left)
		goalRow.right:SetText("")
	end
	local w = goalRow:GetWidth() or 0
	goalRow.fill:ClearAllPoints()
	goalRow.fill:SetPoint("BOTTOMLEFT")
	goalRow.fill:SetHeight(classic and 3 or 5)
	goalRow.fill:SetWidth(math.max(1, w * gs.part))
	if gs.done then goalRow.fill:SetColorTexture(0.25, 0.9, 0.25, 0.9) else goalRow.fill:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 1) end
	-- (Animations.lua) the goal just reached: the light runs along the bar once; not when it was reached before you
	-- set it, or at the first paint
	if goalRow.lastGoal == gs.goal and goalRow.lastDone == false and gs.done and api.animGoalReached then api.animGoalReached(goalRow) end
	goalRow.lastGoal, goalRow.lastDone = gs.goal, gs.done
end

local layoutContent
do -- (the file is near Lua's 200 locals: createContent and what follows it stay in blocks)
local function createContent(host)
	content = CreateFrame("Frame", nil, host)
	content:EnableMouse(true)
	content:SetScript("OnEnter", function(self) tip(self, sessionTip) end)
	content:SetScript("OnLeave", hideTip)
	-- on the Dungeon Card a click goes on to the card (hide the bosses; right-click: its menu)
	content:SetScript("OnMouseUp", function(self, mouse)
		local host = self.ftpDungeon and self.ftpHost
		local click = host and host:GetScript("OnMouseUp")
		if click then click(host, mouse)
		elseif mouse == "RightButton" and not self.ftpDungeon then hideTip(); api.goldCardMenu(self) end
	end)
	content.line = content:CreateTexture(nil, "ARTWORK")
	content.line:SetColorTexture(1, 1, 1, 0.12)
	content.line:SetHeight(1)
	content.line:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -2)
	content.line:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD, -2)
	rate = content:CreateFontString(nil, "OVERLAY")
	rate:SetJustifyH("LEFT")
	rate:SetWordWrap(false)
	rate:SetShadowOffset(1, -1)
	rate:SetTextColor(GOLD_C[1], GOLD_C[2], GOLD_C[3])
	content.label = content:CreateFontString(nil, "OVERLAY") -- (on the Dungeon Card; the own card's header says it)
	content.label:SetJustifyH("LEFT")
	content.label:SetShadowOffset(1, -1)
	content.label:SetTextColor(0.95, 0.92, 0.85)
	content.graph = CreateFrame("Frame", nil, content)
	content.graph.bars, content.graph.lines = {}, {}
	content.graph.dot = content.graph:CreateTexture(nil, "OVERLAY")
	content.graph.dot:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleHD")
	content.graph.dot:SetVertexColor(1, 0.95, 0.8, 1)
	content.graph.dot:SetSize(6, 6)
	rate.ftpTotal, rate.ftpSession = false, false
	line2 = content:CreateFontString(nil, "OVERLAY")
	line2:SetJustifyH("LEFT")
	line2:SetWordWrap(false)
	line2:SetTextColor(0.8, 0.8, 0.8)
	content.split = content:CreateFontString(nil, "OVERLAY") -- the coin and the items' value (user: "Put both back")
	content.split:SetJustifyH("LEFT")
	content.split:SetWordWrap(false)
	content.split:SetTextColor(0.8, 0.8, 0.8)
	buttons = {
		pause = iconButton(content, "Pause", function() api.goldPause() end, function(t)
			local s = session()
			t:AddLine(s and s.paused and "Go on counting" or "Pause", 1, 0.82, 0)
			t:AddLine("The time and loot stop counting while paused.", 0.8, 0.8, 0.8)
		end),
		reset = iconButton(content, "Reset", function() api.goldReset() end, function(t)
			t:AddLine("Start again", 1, 0.82, 0)
			t:AddLine("Sets the time and loot back to zero.", 0.8, 0.8, 0.8)
		end),
		goal = iconButton(content, "Goal", function(_, mouse)
			if mouse == "RightButton" then api.goldSetGoal(nil) else api.goldAskGoal() end
		end, function(t)
			t:AddLine("Gold goal", 1, 0.82, 0)
			local g = api.goldGoal()
			t:AddLine(g and ("Your goal: " .. coins(g)) or "No goal set.", 1, 1, 1)
			t:AddLine("Click: set a goal for this character", 0.6, 0.85, 1)
			if g then t:AddLine("Right-click: clear the goal", 0.6, 0.85, 1) end
		end),
		journal = iconButton(content, "Book", function() api.goldJournalToggle() end, function(t)
			t:AddLine("Gold Journal", 1, 0.82, 0)
			t:AddLine("The best farms and crafts for you.", 0.8, 0.8, 0.8)
		end),
	}
	buttons.goal:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	goalRow = CreateFrame("Frame", nil, content)
	goalRow.text = goalRow:CreateFontString(nil, "OVERLAY")
	goalRow.text:SetJustifyH("LEFT")
	goalRow.text:SetWordWrap(false)
	goalRow.text:SetShadowOffset(1, -1)
	goalRow.right = goalRow:CreateFontString(nil, "OVERLAY")
	goalRow.right:SetJustifyH("RIGHT")
	goalRow.right:SetWordWrap(false)
	goalRow.right:SetShadowOffset(1, -1)
	goalRow.right:SetTextColor(0.81, 0.79, 0.75)
	goalRow.right:SetPoint("TOPRIGHT")
	goalRow.back = goalRow:CreateTexture(nil, "BACKGROUND")
	goalRow.back:SetColorTexture(0.23, 0.235, 0.25, 1)
	goalRow.fill = goalRow:CreateTexture(nil, "ARTWORK")
	goalRow.fill:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 1)
	itemRowsF = {}
	for i = 1, 3 do
		local r = CreateFrame("Frame", nil, content)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetPoint("LEFT")
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		r.name = r:CreateFontString(nil, "OVERLAY")
		r.name:SetJustifyH("LEFT")
		r.name:SetWordWrap(false)
		r.value = r:CreateFontString(nil, "OVERLAY")
		r.value:SetJustifyH("RIGHT")
		r.value:SetTextColor(GOLD_C[1], GOLD_C[2], GOLD_C[3])
		itemRowsF[i] = r
	end
end
-- the Gold per Hour card's right-click menu (on the Dungeon Card: that card's own)
function api.goldCardMenu(owner)
	if not (api.contextMenu and api.cardThemeItem) then return end
	api.contextMenu(owner, function(_, menuRoot)
		menuRoot:CreateTitle("Gold per Hour")
		api.cardThemeItem(menuRoot)
	end)
end
local function paintItem(r, x)
	local info = itemInfo(x.id)
	local tex = itemIcon(x.id)
	if api.softIcon then api.softIcon(r.icon, tex) else r.icon:SetTexture(tex) end
	local q = info and info.quality or 1
	local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
	r.name:SetText(((col and col.hex) or "|cffffffff") .. (info and info.name or ("item " .. x.id)) .. "|r  |cffb5b1a8x" .. x.n .. "|r")
	r.value:SetText(x.v > 0 and coins(x.v) or "|cff808080-|r")
end
-- the graph: a line through the samples over a faint area, a light dot at the end; drawn again only when a sample, the
-- farm or the size is new. Under 2 samples: a low, level line
local GRAPH_H, BAR = 34, 4
local function paintGraph(width)
	local f = content.graph
	width = width or f.ftpW
	if not width or (api.cardClassic and api.cardClassic()) then return end
	local s = session()
	local g = s and type(s.graph) == "table" and s.graph or {}
	if f.ftpG == g and f.ftpAt == g.at and f.ftpW == width then return end
	f.ftpG, f.ftpAt, f.ftpW = g, g.at, width
	local pts = {}
	for i = 1, #g do pts[i] = tonumber(g[i]) or 0 end
	local lo, hi = math.huge, 0
	for _, v in ipairs(pts) do lo, hi = math.min(lo, v), math.max(hi, v) end
	lo = lo * 0.8
	if #pts < 2 then pts = { 0, 0 }; lo, hi = 0, 1 end
	local n = #pts
	local step = width / (n - 1)
	local function y(v) return 4 + (hi > lo and (v - lo) / (hi - lo) or 0) * (GRAPH_H - 9) end
	local bars = math.floor(width / BAR)
	for i = 1, math.max(bars, #f.bars) do
		local t = f.bars[i]
		if i <= bars then
			if not t then t = f:CreateTexture(nil, "BACKGROUND"); f.bars[i] = t end
			local at = math.min((i - 0.5) * BAR / step, n - 1 - 1e-6)
			local k = math.floor(at)
			t:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 0.16)
			t:ClearAllPoints()
			t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (i - 1) * BAR, 0)
			t:SetSize(BAR, y(pts[k + 1] + (pts[k + 2] - pts[k + 1]) * (at - k)))
			t:Show()
		else
			t:Hide()
		end
	end
	for i = 1, f.CreateLine and math.max(n - 1, #f.lines) or 0 do
		local l = f.lines[i]
		if i < n then
			if not l then
				l = f:CreateLine(nil, "ARTWORK")
				if not l then break end
				f.lines[i] = l
				l:SetThickness(2)
			end
			l:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 1)
			l:SetStartPoint("BOTTOMLEFT", f, (i - 1) * step, y(pts[i]))
			l:SetEndPoint("BOTTOMLEFT", f, i * step, y(pts[i + 1]))
			l:Show()
		elseif l then
			l:Hide()
		end
	end
	f.dot:ClearAllPoints()
	f.dot:SetPoint("CENTER", f, "BOTTOMLEFT", width - 2, y(pts[n]))
end
-- once a second while the rows show; another number of item rows needs the layout again
local function refreshContent()
	local top = paintCard()
	api.goldPaintGoal()
	paintGraph()
	if #top ~= content.ftpRows then
		if api.applyLayout then api.applyLayout() end
		return
	end
	for i, x in ipairs(top) do paintItem(itemRowsF[i], x) end
end
api.goldRefreshContent = refreshContent -- (tests)
-- the rows (gold an hour, buttons, time and kills, goal, best items) on host, from y px under the content's top;
-- returns their height
function layoutContent(host, dungeon, y, width)
	if not content then createContent(host) end
	if content.ftpHost ~= host then
		content:SetParent(host)
		content:SetFrameLevel((host:GetFrameLevel() or 1) + 1)
		content.ftpHost, content.ftpDungeon = host, dungeon
	end
	content.line:SetShown(dungeon)
	local hFile, hSize, hFlags = (api.cardFontOf or function() return STANDARD_TEXT_FONT, 14, "" end)("ObjectiveTrackerHeaderFont", 14)
	local lFile, lSize, lFlags = (api.cardFontOf or function() return STANDARD_TEXT_FONT, 12, "" end)("ObjectiveTrackerLineFont", 12)
	-- the original look (Dungeon.lua api.cardClassic): a small number, one line of facts, no graph
	local classic = api.cardClassic and api.cardClassic() or false
	local icon = classic and 18 or ICON
	rate:SetFont(hFile, hSize + (classic and 2 or 8), hFlags) -- (3.3.4: the number is the card's headline)
	if classic then
		rate:SetTextColor(1, 1, 1)
		content.line:SetColorTexture(0.541, 0.416, 0.184, 0.7)
		goalRow.back:SetColorTexture(0, 0, 0, 0.45)
	else
		rate:SetTextColor(GOLD_C[1], GOLD_C[2], GOLD_C[3])
		content.line:SetColorTexture(1, 1, 1, 0.12)
		goalRow.back:SetColorTexture(0.23, 0.235, 0.25, 1)
	end
	content.split:SetShown(not classic)
	content.graph:SetShown(not classic)
	if api.trailButton then
		for _, b in pairs(buttons) do if b.ftpLook then api.trailButton(b, b.ftpLook) end end
	end
	content.label:SetFont(hFile, hSize, hFlags)
	content.label:SetText("Gold per Hour") -- (only after SetFont: without a font the game stops with "Font not set")
	line2:SetFont(lFile, math.max(lSize - 1, 9), lFlags)
	content.split:SetFont(lFile, math.max(lSize - 1, 9), lFlags)
	local top = paintCard()
	-- the buttons at the right, level with the rate
	local prev
	for _, k in ipairs({ "journal", "goal", "reset", "pause" }) do
		local b = buttons[k]
		b:ClearAllPoints()
		if prev then b:SetPoint("RIGHT", prev, "LEFT", -3, 0) else b:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD, -y) end
		prev = b
	end
	-- on the Dungeon Card the buttons share their line with "Gold per Hour", on the own card with the number
	content.label:SetShown(dungeon and not classic)
	rate:ClearAllPoints()
	if dungeon and not classic then
		content.label:ClearAllPoints()
		content.label:SetPoint("LEFT", content, "TOPLEFT", PAD, -(y + icon / 2))
		y = y + icon + 4
		rate:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
		rate:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
	else
		rate:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
		rate:SetPoint("RIGHT", prev, "LEFT", -4, 0)
	end
	y = y + hSize + (classic and 6 or 13)
	line2:ClearAllPoints()
	line2:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
	line2:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
	y = y + lSize + (classic and 4 or 3)
	content.split:ClearAllPoints()
	content.split:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
	content.split:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
	if not classic then y = y + lSize + 6 end
	local gw = math.max((width or 260) - 2 * PAD, 40)
	content.graph:ClearAllPoints()
	content.graph:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
	content.graph:SetSize(gw, GRAPH_H)
	paintGraph(gw)
	if not classic then y = y + GRAPH_H + 6 end
	local gs = api.goldGoalState()
	if gs then
		goalRow:ClearAllPoints()
		goalRow:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
		goalRow:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
		goalRow:SetHeight(lSize + (classic and 8 or 10))
		goalRow.text:SetFont(lFile, math.max(lSize - 1, 9), lFlags)
		goalRow.text:ClearAllPoints()
		goalRow.text:SetPoint("TOPLEFT")
		goalRow.right:SetFont(lFile, math.max(lSize - 1, 9), lFlags)
		goalRow.back:ClearAllPoints()
		goalRow.back:SetPoint("BOTTOMLEFT")
		goalRow.back:SetPoint("BOTTOMRIGHT")
		goalRow.back:SetHeight(classic and 3 or 5)
		api.goldPaintGoal()
		goalRow:Show()
		y = y + lSize + (classic and 10 or 16)
	else
		goalRow:Hide()
	end
	for i, r in ipairs(itemRowsF) do
		local x = top[i]
		if x then
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
			r:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
			r:SetHeight(lSize + 4)
			r.name:SetFont(lFile, lSize, lFlags)
			r.value:SetFont(lFile, lSize, lFlags)
			r.value:ClearAllPoints()
			r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
			r.name:ClearAllPoints()
			r.icon:SetSize(lSize + 2, lSize + 2)
			r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
			r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
			if classic then r.value:SetTextColor(1, 1, 1) else r.value:SetTextColor(GOLD_C[1], GOLD_C[2], GOLD_C[3]) end
			paintItem(r, x)
			r:Show()
			y = y + lSize + 6
		else
			r:Hide()
		end
	end
	content.ftpRows = #top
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
	header:ClearAllPoints()
	header:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
	header:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
	local qh = api.ownQuestsHeaderFrame and api.ownQuestsHeaderFrame()
	local qhh = qh and qh.GetHeight and qh:GetHeight()
	if qhh and qhh > 0 then header:SetHeight(qhh) end
	if api.cardMirrorHeaderArt then api.cardMirrorHeaderArt(header) end
	if header.SetCollapsed then pcall(header.SetCollapsed, header, db.goldCollapsed and true or false) end
	header.Text:SetText("Gold per Hour")
	local height = (header:GetHeight() or 26) + 4
	if db.goldCollapsed then
		body:Hide()
	else
		local cardH = layoutContent(body, false, PAD, width) + PAD - 2
		content:ClearAllPoints()
		content:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
		content:SetSize(width, cardH)
		body:ClearAllPoints()
		body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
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
local win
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
api.goldJournalShown = function() return win and win:IsShown() and view.tab == "farm" or false end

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

local function flatRows()
	if view.tab ~= "farm" then return viewRows() end
	local rows = viewRows()
	local out = {}
	for _, r in ipairs(rows) do
		out[#out + 1] = r
		local key = (r.mob and ("m" .. (r.npc or 0))) or ("i" .. r.id)
		r.key = key
		local subs = r.mob and r.drops or r.others
		if view.open[key] and subs then
			for _, x in ipairs(subs) do out[#out + 1] = { sub = x, parent = r } end
		end
	end
	return out
end
local function cellTexts(r, lv)
	if view.tab == "log" then
		local when = r.now and "|cff40ff40Now|r" or (date and r.t and date("%d %b %H:%M", r.t) or "?")
		local name = tostring(r.char or ""):match("^[^-]+") or ""
		return {
			when = when, char = name, zone = r.zone or "|cff999999?|r", time = clock(r.secs or 0), hour = coins(r.hour or 0),
			total = coins(r.total or 0), kills = tostring(r.kills or 0), top = r.top and itemText(r.top) or "",
		}
	end
	if view.tab == "craft" then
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
	local sub = r.sub
	local x = sub or r
	local chance
	if type(x.chance) == "number" then chance = confidenceColor(x.kills or 0) .. api.goldPct(x.chance) .. "|r"
	elseif type(x.chance) == "string" then chance = "|cff999999" .. x.chance .. "|r"
	else chance = "|cff999999" .. tostring(x.kills or 0) .. " kills|r" end
	local lvl = "-"
	if x.lmin then lvl = levelColor(x.lmin, x.lmax, lv) .. (x.lmin == x.lmax and x.lmin or (x.lmin .. "-" .. x.lmax)) .. "|r"
	elseif x.skill then lvl = "|cff999999" .. x.skill .. "|r" end
	local item
	if sub then
		item = "    " .. (r.parent and r.parent.mob and itemText(sub.id) or (sourceText(sub.where, sub.source)
			.. (sub.via and (" |cff999999(" .. itemName(sub.via) .. ")|r") or "")))
	elseif r.mob then
		item = "|cffffffff" .. r.mob .. "|r" .. (#r.drops > 1 and (" |cff999999(" .. #r.drops .. ")|r") or "")
	else
		item = itemText(r.id, r.others and #r.others > 0 and (" |cff999999(" .. #r.others .. ")|r") or "")
	end
	local source = (x.kind == "mob" or x.kind == "node" or x.kind == "fish") and sourceText(x.where, x.source) or ("|cff999999" .. tostring(x.source or "") .. "|r")
	if x.via then source = source .. " |cff999999(" .. itemName(x.via) .. ")|r" end
	if r.mob and not sub then source = sourceText(r.where, "top " .. itemText(r.source)) end
	if sub and r.parent and r.parent.mob then source = "" end
	if sub and r.parent and not r.parent.mob then source = "" end
	local zone = zoneOf(x)
	if x.where and INSIDE[x.where] then zone = (KIND_COLOR[x.where] or "") .. (zone ~= "" and zone or x.where) .. "|r"
	elseif not x.zone and not x.map and x.zones then zone = "|cff999999" .. zone .. "|r" end
	return {
		item = item, type = sub and "" or typeName(r), source = source, lvl = lvl, chance = chance,
		each = x.perKill and r.mob and not sub and coins(x.each) or coins(x.each or 0), hour = x.unknown and "|cff999999?|r" or coins(x.hour or 0),
		zone = zone,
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
			t:AddLine(("From %s: %s (the loot journal's chance)"):format(sourceText(x.where, x.source), api.goldPct(x.chance)), 1, 1, 1)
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
	if x.map and x.x then t:AddLine("Click: put a waypoint on its spot", 0.6, 0.85, 1) end
	local subs = r.mob and r.drops or r.others
	if not r.sub and subs and #subs > 0 then t:AddLine("Click the +: " .. (r.mob and "its drops" or "its other sources"), 0.6, 0.85, 1) end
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

local refreshJournal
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
-- 3.2.10 (user, of the concept drawing: "Yes, build it"): the journal's own look: a dark warm window with a gold edge,
-- three tiles at the top (the best for you now, this session, the best farm in your zone), round-cornered toggle chips
-- for the tabs and ticks, and rows with a framed icon, a quiet line under each and a gold bar under the gold an hour.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local C = {
	bg = { 0.078, 0.066, 0.047, 0.97 }, edge = { 0.62, 0.46, 0.17, 1 },
	tile = { 0.118, 0.098, 0.070, 0.95 }, tileEdge = { 0.34, 0.26, 0.12, 1 },
	chipOn = { 0.23, 0.17, 0.06, 1 }, chipOnEdge = { 0.79, 0.60, 0.18, 1 },
	chipOff = { 0.10, 0.08, 0.055, 1 }, chipOffEdge = { 0.34, 0.26, 0.12, 1 },
	line = { 0.18, 0.14, 0.09, 1 }, bar = { 0.79, 0.60, 0.18, 0.85 }, head = { 0.85, 0.70, 0.35 },
	muted = { 0.62, 0.58, 0.48 },
}
local function paintBackdrop(f, bg, edge, edgeSize)
	if not f.SetBackdrop then return end
	f:SetBackdrop({ bgFile = WHITE, edgeFile = EDGE, tile = false, edgeSize = edgeSize or 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
	f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
end
-- a toggle chip: SetOn(on) draws it picked; SetChecked is the same (the ticks call that)
local function chip(parent, text, onClick, tipLines)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetHeight(20)
	b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.text:SetPoint("CENTER", 0, 0)
	b.text:SetText(text)
	local w = b.text.GetStringWidth and b.text:GetStringWidth() or 0
	if type(w) ~= "number" or w <= 0 then w = #text * 6 end
	b:SetWidth(math.max(44, w + 22))
	b:SetScript("OnClick", onClick)
	paintBackdrop(b, C.chipOff, C.chipOffEdge, 10)
	function b:SetOn(on)
		self.on = on and true or false
		local bg, edge = on and C.chipOn or C.chipOff, on and C.chipOnEdge or C.chipOffEdge
		if self.SetBackdropColor then
			self:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
			self:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
		end
		if on then self.text:SetTextColor(1, 0.82, 0.29) else self.text:SetTextColor(0.80, 0.75, 0.62) end
	end
	b.SetChecked = b.SetOn
	b:SetScript("OnEnter", function(self)
		if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.85, 0.4, 1) end
		if tipLines then tip(self, function(t) t:AddLine(text, 1, 0.82, 0); t:AddLine(tipLines, 1, 1, 1, true) end) end
	end)
	b:SetScript("OnLeave", function(self) self:SetOn(self.on); hideTip() end)
	b:SetOn(false)
	return b
end
local function makeCheck(parent, label, tipText, get, set)
	local c = chip(parent, label, function(self) set(not get()); view.offset = 0; refreshJournal() end, tipText)
	c.get = get
	return c
end
-- a tile: a small grey label, a name line, a big line (gold), a small line and an optional bar
local function makeTile(parent)
	local t = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	paintBackdrop(t, C.tile, C.tileEdge, 10)
	t.label = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	t.label:SetPoint("TOPLEFT", 10, -7)
	t.label:SetPoint("RIGHT", -10, 0)
	t.label:SetJustifyH("LEFT")
	t.label:SetWordWrap(false)
	t.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	t.name = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.name:SetPoint("TOPLEFT", t.label, "BOTTOMLEFT", 0, -3)
	t.name:SetPoint("RIGHT", -10, 0)
	t.name:SetJustifyH("LEFT")
	t.name:SetWordWrap(false)
	t.big = t:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	t.big:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -3)
	t.big:SetPoint("RIGHT", -10, 0)
	t.big:SetJustifyH("LEFT")
	t.big:SetWordWrap(false)
	t.small = t:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	t.small:SetPoint("BOTTOMLEFT", 10, 7)
	t.small:SetPoint("RIGHT", -10, 0)
	t.small:SetJustifyH("LEFT")
	t.small:SetWordWrap(false)
	t.small:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	t.barBack = t:CreateTexture(nil, "ARTWORK")
	t.barBack:SetColorTexture(0.16, 0.13, 0.085, 1)
	t.barBack:SetHeight(4)
	t.barBack:SetPoint("BOTTOMLEFT", t.small, "TOPLEFT", 0, 4)
	t.barBack:SetPoint("RIGHT", -10, 0)
	t.bar = t:CreateTexture(nil, "OVERLAY")
	t.bar:SetColorTexture(C.bar[1], C.bar[2], C.bar[3], 1)
	t.bar:SetHeight(4)
	t.bar:SetPoint("LEFT", t.barBack, "LEFT", 0, 0)
	function t:Fill(label, name, big, small, part)
		self.label:SetText(label or "")
		self.name:SetText(name or "")
		self.big:SetText(big or "")
		self.small:SetText(small or "")
		if part then
			self.barBack:Show()
			local w = self.barBack:GetWidth() or 0
			self.bar:SetWidth(math.max(1, w * math.min(math.max(part, 0), 1)))
			self.bar:Show()
		else
			self.barBack:Hide()
			self.bar:Hide()
		end
	end
	return t
end
local W, H, ROW_H = 900, 618, 24
local TOP_TILES, TOP_CHIPS, TOP_LIST = -52, -144, -174
local function createJournal()
	win = CreateFrame("Frame", "ForeverTrackerPlusGoldJournal", UIParent, "BackdropTemplate")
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
	paintBackdrop(win, C.bg, C.edge, 16)
	if UISpecialFrames then table.insert(UISpecialFrames, "ForeverTrackerPlusGoldJournal") end
	-- the title: the bag in a gold ring, the name, your character
	local ring = win:CreateTexture(nil, "ARTWORK")
	ring:SetSize(34, 34)
	ring:SetPoint("TOPLEFT", 12, -10)
	ring:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\CircleHD")
	ring:SetVertexColor(0.42, 0.25, 0.11, 1)
	local logo = win:CreateTexture(nil, "OVERLAY")
	logo:SetSize(28, 28)
	logo:SetPoint("CENTER", ring, "CENTER", 0, 0)
	logo:SetTexture(BAG_ICON)
	win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	win.title:SetPoint("TOPLEFT", ring, "TOPRIGHT", 8, -2)
	win.title:SetText("Gold Journal")
	win.title:SetTextColor(1, 0.82, 0.29)
	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -4, -4)
	-- the tabs, at the top right
	win.logBtn = chip(win, "Log", function() view.tab, view.offset = "log", 0; refreshJournal() end, "your past farms")
	win.logBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
	win.craftBtn = chip(win, "Craft", function() view.tab, view.offset = "craft", 0; refreshJournal() end, "the recipes you know, by profit")
	win.craftBtn:SetPoint("RIGHT", win.logBtn, "LEFT", -5, 0)
	win.farmBtn = chip(win, "Farm", function() view.tab, view.offset = "farm", 0; refreshJournal() end, "mobs, herbs, ore and skins, by gold an hour")
	win.farmBtn:SetPoint("RIGHT", win.craftBtn, "LEFT", -5, 0)
	win.info = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.info:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -3)
	win.info:SetWidth(W - 54 - 16) -- (user: "no need to wordwrap": the whole width, it sits under the tabs)
	win.info:SetJustifyH("LEFT")
	win.info:SetWordWrap(false)
	win.info:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	-- the three tiles
	win.tiles = {}
	local tw = (W - 28 - 16) / 3
	for i = 1, 3 do
		local t = makeTile(win)
		t:SetSize(tw, 82)
		t:SetPoint("TOPLEFT", 14 + (i - 1) * (tw + 8), TOP_TILES)
		win.tiles[i] = t
	end
	-- the chips: the ticks on the left, By item / By mob on the right
	win.checks = {}
	for _, set in ipairs({ { "farm", FARM_CHECKS }, { "craft", CRAFT_CHECKS } }) do
		local prev
		for _, c in ipairs(set[2]) do
			local key = c[1]
			local inv = c.invert
			local cb = makeCheck(win, c[2], c[3], function() return (opts()[key] == true) ~= (inv == true) end,
				function(v) if inv then v = not v end opts()[key] = v or nil end)
			if prev then cb:SetPoint("LEFT", prev, "RIGHT", 5, 0) else cb:SetPoint("TOPLEFT", 14, TOP_CHIPS) end
			cb.tab = set[1]
			win.checks[#win.checks + 1] = cb
			prev = cb
		end
	end
	win.byMob = chip(win, "By mob", function() opts().byMob = true; view.offset = 0; refreshJournal() end, "one row per mob, with its drops under the +")
	win.byMob:SetPoint("TOPRIGHT", -14, TOP_CHIPS)
	win.byItem = chip(win, "By item", function() opts().byMob = nil; view.offset = 0; refreshJournal() end, "one row per item, from its best source")
	win.byItem:SetPoint("RIGHT", win.byMob, "LEFT", -5, 0)
	-- (kept for older code and tests: the tiles now say these)
	win.best = win.tiles[1].name
	win.near = win.tiles[3].name
	-- the column titles and the rows
	win.list = CreateFrame("Frame", nil, win)
	win.list:SetPoint("TOPLEFT", 14, TOP_LIST)
	win.list:SetPoint("BOTTOMRIGHT", -14, 34)
	win.list:EnableMouseWheel(true)
	win.list:SetScript("OnMouseWheel", function(_, d)
		view.offset = math.max(0, view.offset - d * 3)
		refreshJournal()
	end)
	local headLine = win.list:CreateTexture(nil, "ARTWORK")
	headLine:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.6)
	headLine:SetHeight(1)
	headLine:SetPoint("TOPLEFT", 0, -18)
	headLine:SetPoint("TOPRIGHT", 0, -18)
	win.heads = {}
	for i = 1, 8 do
		local h = CreateFrame("Button", nil, win.list)
		h:SetHeight(16)
		h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		h.text:SetAllPoints()
		h.text:SetWordWrap(false)
		h.text:SetTextColor(C.head[1], C.head[2], C.head[3])
		h:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		h:SetScript("OnClick", function(self, mouse)
			local key = self.key
			if not key then return end
			if mouse == "RightButton" then
				if FILTERABLE[key] then api.goldFilterMenu(self, key) end
				return
			end
			local o = opts()
			local sk = "sort_" .. view.tab
			if o[sk] == key then o["asc_" .. view.tab] = not o["asc_" .. view.tab] or nil
			else o[sk] = key; o["asc_" .. view.tab] = (key == "item" or key == "type" or key == "source" or key == "zone" or key == "prof") or nil end
			view.offset = 0
			refreshJournal()
		end)
		h:SetScript("OnEnter", function(self)
			tip(self, function(t)
				t:AddLine(self.title or "", 1, 0.82, 0)
				t:AddLine("Click: sort by this (again: the other way)", 0.6, 0.85, 1)
				if FILTERABLE[self.key] then t:AddLine("Right-click: show only one of its values", 0.6, 0.85, 1) end
				local f = view.filter[view.tab][self.key]
				if f then t:AddLine("Showing only: " .. f, 0.4, 1, 0.4) end
			end)
		end)
		h:SetScript("OnLeave", hideTip)
		win.heads[i] = h
	end
	win.rows = {}
	for i = 1, PAGE do
		local r = CreateFrame("Button", nil, win.list)
		r:SetHeight(ROW_H)
		r:SetPoint("TOPLEFT", 0, -(20 + (i - 1) * ROW_H))
		r:SetPoint("RIGHT", 0, 0)
		r.bg = r:CreateTexture(nil, "BACKGROUND")
		r.bg:SetAllPoints()
		r.bg:SetColorTexture(1, 0.85, 0.5, i % 2 == 0 and 0.025 or 0)
		r.line = r:CreateTexture(nil, "BORDER")
		r.line:SetColorTexture(C.line[1], C.line[2], C.line[3], C.line[4])
		r.line:SetHeight(1)
		r.line:SetPoint("BOTTOMLEFT")
		r.line:SetPoint("BOTTOMRIGHT")
		r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		r.plus = CreateFrame("Button", nil, r)
		r.plus:SetSize(14, 14)
		r.plus:SetPoint("LEFT", 2, 0)
		r.plus:SetScript("OnClick", function(self)
			local row = self:GetParent().row
			if row and row.key then view.open[row.key] = not view.open[row.key] or nil; refreshJournal() end
		end)
		-- the Log tab's X (in the plus button's place): the first click turns it red, the second deletes the farm
		r.del = CreateFrame("Button", nil, r)
		r.del:SetSize(14, 14)
		r.del:SetPoint("LEFT", 2, 0)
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
			local e = self:GetParent().row
			if not (e and e.log and not e.now) then return end
			if self.armed ~= e then self:Arm(e); delTip(self) return end
			self:Arm(nil)
			hideTip()
			api.goldLogDelete(e)
			-- (the rows from this one on come up by one row: Animations.lua "logdelete")
			local function slide(k)
				for n = i, #win.rows do win.rows[n]:SetPoint("TOPLEFT", 0, -(20 + (n - 1 + k) * ROW_H)) end
			end
			if not (api.animLogDelete and api.animLogDelete(r, refreshJournal, slide)) then refreshJournal() end
		end)
		-- the icon
		r.iconFrame = r:CreateTexture(nil, "BORDER")
		r.iconFrame:SetSize(20, 20)
		r.iconFrame:SetPoint("LEFT", 19, 0)
		r.iconFrame:SetColorTexture(0, 0, 0, 0) -- 3.3.4 (user): no square behind the picture
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(18, 18)
		r.icon:SetPoint("CENTER", r.iconFrame, "CENTER", 0, 0)
		if r.icon.SetTexCoord then r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		-- the gold bar under the gold an hour (the profit on Craft)
		r.bar = r:CreateTexture(nil, "ARTWORK")
		r.bar:SetColorTexture(C.bar[1], C.bar[2], C.bar[3], C.bar[4])
		r.bar:SetHeight(2)
		r.cells = {}
		for c = 1, 8 do
			local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			fs:SetWordWrap(false)
			r.cells[c] = fs
		end
		r:SetScript("OnClick", function(self)
			local row = self.row
			local x2 = row and (row.sub or row)
			if x2 and x2.map and x2.x then setWaypoint(x2.map, x2.x, x2.y, x2.source or x2.mob) end
		end)
		r:SetScript("OnEnter", function(self)
			if not self.row then return end
			tip(self, function(t)
				if view.tab == "craft" then craftTip(t, self.row)
				elseif view.tab == "log" then logTip(t, self.row)
				else farmTip(t, self.row) end
			end)
		end)
		r:SetScript("OnLeave", hideTip)
		win.rows[i] = r
	end
	win.empty = win.list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	win.empty:SetPoint("CENTER")
	win.empty:SetWidth(520)
	win.foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.foot:SetPoint("BOTTOMLEFT", 16, 14)
	win.foot:SetJustifyH("LEFT")
	win.foot:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	win.next = CreateFrame("Button", nil, win)
	win.next:SetSize(22, 22)
	win.next:SetPoint("BOTTOMRIGHT", -12, 8)
	win.next:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
	win.next:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
	win.next:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Disabled")
	win.next:SetScript("OnClick", function() view.offset = view.offset + PAGE; refreshJournal() end)
	win.prev = CreateFrame("Button", nil, win)
	win.prev:SetSize(22, 22)
	win.prev:SetPoint("RIGHT", win.next, "LEFT", -2, 0)
	win.prev:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
	win.prev:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
	win.prev:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
	win.prev:SetScript("OnClick", function() view.offset = math.max(0, view.offset - PAGE); refreshJournal() end)
	win.pages = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	win.pages:SetPoint("RIGHT", win.prev, "LEFT", -6, 0)
	win.pages:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	win:SetScript("OnShow", function() cache.rows = nil; refreshJournal() end)
	win:Hide()
end
-- the filter list under a column title: "All", then each value with its row count (the wheel scrolls it)
local menu
local MENU_ROWS = 14
function api.goldFilterMenu(anchor, key)
	if not menu then
		menu = CreateFrame("Frame", "ForeverTrackerPlusGoldFilter", win, "BackdropTemplate")
		menu:SetFrameStrata("DIALOG")
		menu:SetWidth(190)
		menu:EnableMouse(true)
		menu:EnableMouseWheel(true)
		paintBackdrop(menu, C.bg, C.chipOnEdge, 12)
		menu.items = {}
		for i = 1, MENU_ROWS + 1 do
			local b = CreateFrame("Button", nil, menu)
			b:SetHeight(16)
			b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 16)
			b:SetPoint("RIGHT", -6, 0)
			b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			b.text:SetAllPoints()
			b.text:SetJustifyH("LEFT")
			b.text:SetWordWrap(false)
			b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			b:SetScript("OnClick", function(self)
				view.filter[view.tab][menu.key] = self.value
				view.offset = 0
				menu:Hide()
				refreshJournal()
			end)
			menu.items[i] = b
		end
		menu:SetScript("OnMouseWheel", function(self, d)
			self.offset = math.max(0, math.min(self.offset - d * 3, math.max(0, #self.values - MENU_ROWS)))
			self.paint()
		end)
		menu.paint = function()
			local cur = view.filter[view.tab][menu.key]
			local first = menu.items[1]
			first.value = nil
			first.text:SetText((cur and "" or "|cff66ff66") .. "All|r")
			for i = 2, MENU_ROWS + 1 do
				local b, v = menu.items[i], menu.values[menu.offset + i - 1]
				if v then
					b.value = v.v
					b.text:SetText((cur == v.v and "|cff66ff66" or "") .. v.v .. "|r |cff999999(" .. v.n .. ")|r")
					b:Show()
				else
					b:Hide()
				end
			end
			menu:SetHeight(12 + 16 * (math.min(#menu.values, MENU_ROWS) + 1))
		end
	end
	if menu:IsShown() and menu.key == key then menu:Hide() return end
	menu.key, menu.offset, menu.values = key, 0, filterValues(key)
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	menu.paint()
	menu:Show()
end

local function lockButton(b, on) b:SetOn(on) end -- the picked tab or view
local paintTiles
-- the three tiles: 1 the best for you now (the tab's best), 2 this session (with the goal bar), 3 the best farm in
-- your zone
local function paintSession()
	if not win then return end
	local t = win.tiles[2]
	local s = session()
	if not s then t:Fill("This session", "No farm running", "", "Click the bag on the Quests header to start one.") return end
	local gs = api.goldGoalState and api.goldGoalState()
	local small = ("%s  ·  %d kills"):format(clock(elapsed(s)), s.kills or 0)
	if gs then small = small .. ("  ·  goal: earned %s / %s"):format(coins(gs.have), coins(gs.goal)) end
	t:Fill(s.paused and "This session |cffff8040(paused)|r" or "This session",
		("Coin %s  ·  Items %s"):format(coins(s.money or 0), coins(itemsValue(s))),
		coins(perHour(s)) .. " |cffbbbbbb/h|r", small, gs and gs.part or nil)
end
api.goldPaintJournalSession = paintSession
paintTiles = function(rows, farm, craft, log)
	local t1, t3 = win.tiles[1], win.tiles[3]
	local first = rows[1]
	if first and first.sub then first = nil end
	if farm and first then
		if first.mob then
			t1:Fill("Best for you now", "|cffffffff" .. first.mob .. "|r", coins(first.hour) .. " |cffbbbbbb/h|r",
				"most from " .. itemText(first.source))
		else
			local src = first.kind == "mob" and sourceText(first.where, first.source) or tostring(first.source or "")
			t1:Fill("Best for you now", itemText(first.id), coins(first.hour) .. " |cffbbbbbb/h|r", src .. (zoneOf(first) ~= "" and ("  ·  " .. zoneOf(first)) or ""))
		end
	elseif craft then
		first = nil
		for _, r in ipairs(rows) do
			if r.profit and not r.missing and not r.sub and (not first or r.profit > first.profit) then first = r end
		end
		if first then t1:Fill("Most profitable craft", itemText(first.id), coins(first.profit) .. " |cffbbbbbbeach|r", tostring(first.prof or ""))
		else t1:Fill("Most profitable craft", "Nothing to show", "", "") end
	elseif log then
		local best
		for _, e in ipairs(db and type(db.goldLog) == "table" and db.goldLog or {}) do
			local h = ((e.money or 0) + (e.items or 0)) * 3600 / math.max(e.secs or 0, 60)
			if not best or h > best.h then best = { h = h, e = e } end
		end
		if best then
			t1:Fill("Your best farm", tostring(best.e.zone or "?"), coins(best.h) .. " |cffbbbbbb/h|r",
				(date and best.e.t and date("%d %b", best.e.t) or "?") .. "  ·  " .. clock(best.e.secs or 0))
		else
			t1:Fill("Your best farm", "None saved yet", "", "Click Start again on the card to save a farm.")
		end
	else
		t1:Fill("Best for you now", "Nothing to show", "", "")
	end
	paintSession()
	local near, zone = api.goldBestHere()
	local label = "Best farm in " .. tostring(zone or "your zone")
	if near then
		local src = near.kind == "mob" and sourceText(near.where, near.source) or ("|cff999999" .. tostring(near.source) .. "|r")
		t3:Fill(label, itemText(near.id), coins(near.hour) .. " |cffbbbbbb/h|r", src)
	else
		t3:Fill(label, "Nothing for you here", "", "with your ticks on the Farm tab")
	end
end
refreshJournal = function()
	if not (win and win:IsShown()) then return end
	local farm = view.tab == "farm"
	local rows = flatRows()
	quality.missed = nil
	if menu and menu:IsShown() and menu.tab ~= view.tab then menu:Hide() end
	if menu then menu.tab = view.tab end
	local o = opts()
	win.info:SetText(infoLine())
	local craft, log = view.tab == "craft", view.tab == "log"
	lockButton(win.farmBtn, farm)
	lockButton(win.craftBtn, craft)
	lockButton(win.logBtn, log)
	for _, c in ipairs(win.checks) do
		c:SetShown(c.tab == view.tab)
		c:SetChecked(c.get())
	end
	win.byItem:SetShown(farm)
	win.byMob:SetShown(farm)
	lockButton(win.byItem, not o.byMob)
	lockButton(win.byMob, o.byMob == true)
	local cols = farm and FARM_COLS or craft and CRAFT_COLS or LOG_COLS
	paintTiles(rows, farm, craft, log)
	-- column titles
	local x = 44
	local sortKey, asc = o["sort_" .. view.tab], o["asc_" .. view.tab] == true
	local filters = view.filter[view.tab]
	for i, h in ipairs(win.heads) do
		local c = cols[i]
		if c then
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", win.list, "TOPLEFT", (i == 1) and 44 or x, 0)
			h:SetWidth(i == 1 and c.w - 24 or c.w)
			h.text:SetJustifyH(c.j or "LEFT")
			h.key, h.title = c.key, c.title
			local mark = ""
			if sortKey == c.key then mark = asc and " |TInterface\\Buttons\\Arrow-Up-Up:10:10:0:-2|t" or " |TInterface\\Buttons\\Arrow-Down-Up:10:10:0:2|t" end
			local f = filters[c.key]
			h.text:SetText((f and "|cff66ff66" or (sortKey == c.key and "|cffffffff" or "")) .. c.title .. (f and "*|r" or (sortKey == c.key and "|r" or "")) .. mark)
			h:Show()
			x = (i == 1 and 20 or x) + (i == 1 and c.w + 4 or c.w) + (c.gap or 0)
		else
			h:Hide()
		end
	end
	local n = #rows
	if view.offset >= n then view.offset = math.max(0, n - PAGE) end
	local lv = playerLevel()
	-- the gold bars: each row's gold an hour (the profit on Craft) against the most in the list
	local barKey = craft and "profit" or "hour"
	local most = 0
	for _, r in ipairs(rows) do
		local v = (r.sub or r)[barKey]
		if type(v) == "number" and v > most then most = v end
	end
	for i, r in ipairs(win.rows) do
		local row = rows[view.offset + i]
		r.row = row
		if row then
			local t = cellTexts(row, lv)
			r.bar:Hide()
			local cx = 20
			for ci, fs in ipairs(r.cells) do
				local c = cols[ci]
				if c then
					fs:ClearAllPoints()
					local left = ci == 1 and 44 or cx
					fs:SetPoint("LEFT", r, "LEFT", left, 0)
					fs:SetWidth(ci == 1 and c.w - 24 or c.w)
					fs:SetJustifyH(c.j or "LEFT")
					fs:SetText(t[c.key] or "")
					fs:Show()
					if c.key == barKey then
						local v = (row.sub or row)[barKey]
						r.bar:ClearAllPoints()
						if type(v) == "number" and v > 0 and most > 0 then
							r.bar:SetPoint("TOPRIGHT", fs, "BOTTOMRIGHT", 0, -1)
							r.bar:SetWidth(math.max(2, (c.w - 8) * v / most))
							r.bar:SetAlpha(row.sub and 0.45 or 1)
							r.bar:Show()
						else
							r.bar:Hide()
						end
					end
					cx = (ci == 1 and 20 or cx) + (ci == 1 and c.w + 4 or c.w) + (c.gap or 0)
				else
					fs:Hide()
				end
			end
			local iconId = row.log and row.top or row.sub and row.sub.id or (row.mob and row.source) or row.id
			local tex = iconId and itemIcon(iconId) or BAG_ICON
			if api.softIcon then api.softIcon(r.icon, tex) else r.icon:SetTexture(tex) end
			r.icon:SetShown(not (row.sub and row.parent and not row.parent.mob))
			r.iconFrame:SetShown(r.icon:IsShown())
			local subs = not row.sub and (row.mob and row.drops or row.others)
			local hasSubs = farm and subs and #subs > (row.mob and 1 or 0)
			r.plus:SetShown(hasSubs and true or false)
			r.del:SetShown(row.log and not row.now and true or false)
			if r.del.armed and r.del.armed ~= row then r.del:Arm(nil) end -- (another farm is in this row now)
			if hasSubs then
				local st = view.open[row.key] and "Minus" or "Plus"
				r.plus:SetNormalTexture("Interface\\Buttons\\UI-" .. st .. "Button-Up")
				r.plus:SetPushedTexture("Interface\\Buttons\\UI-" .. st .. "Button-Down")
			end
			r:Show()
		else
			r:Hide()
		end
	end
	if n == 0 then
		if next(filters) then
			win.empty:SetText("Nothing shows with this filter. Right-click the green title to change it.")
		elseif log then
			win.empty:SetText("No farms saved yet. A farm is saved when you click Start again on the Gold per Hour card (after 5 minutes or more).")
		elseif farm then
			win.empty:SetText("Nothing to farm here yet. Install TSM or Auctionator for prices, or tick All levels.")
		elseif not api.goldHasRecipes() then
			win.empty:SetText("Open each of your profession windows once. Then your recipes show here.")
		else
			win.empty:SetText("No recipes to show. Tick Gray recipes to see all.")
		end
		win.empty:Show()
	else
		win.empty:Hide()
	end
	local src = api.auctionSource and api.auctionSource()
	local shown = {}
	for _, c in ipairs(cols) do
		if filters[c.key] then shown[#shown + 1] = c.title .. " = " .. filters[c.key] end
	end
	-- 3.2.10 (user picked idea 5, "Price age warning"): the prices' age; old prices in orange with what to do
	local priceText
	if src then
		local age = api.auctionAge and api.auctionAge()
		local ageText = age and api.auctionAgeText(age)
		if age and age > PRICE_OLD then
			priceText = ("|cffff8040%s prices are %s old: %s.|r"):format(src, ageText,
				src == "TSM" and "run the TSM app to update them" or "scan the auction house with Auctionator")
		else
			priceText = "Prices: " .. src .. (ageText and (", " .. ageText .. " old") or "") .. ". Each and /hour use cautious drop rates."
		end
	end
	if cache.waiting and farm then
		win.foot:SetText("|cffffd100Updating the list for your ticks. It shows in a moment.|r")
		if n == 0 then win.empty:SetText("Making the list. It shows in a moment."); win.empty:Show() end
	else win.foot:SetText(#shown > 0 and ("|cff66ff66Showing only " .. table.concat(shown, ", ") .. ".|r Right-click the title to change.")
		or priceText or "|cffff8040No auction addon: prices are vendor prices. Install TSM or Auctionator.|r") end
	win.pages:SetText(n == 0 and "" or ("%d-%d of %d"):format(view.offset + 1, math.min(view.offset + PAGE, n), n))
	win.prev:SetEnabled(view.offset > 0)
	win.next:SetEnabled(view.offset + PAGE < n)
	win.late = quality.missed or craft and cache.craftLate -- (a shown name is not loaded yet)
	win.again = win.late and win.again or nil
end
api.goldJournalRefresh = function() refreshJournal() end
-- once a second: draws again while a shown name is missing (at most 20 times in a row)
function api.goldJournalNames()
	if not (win and win:IsShown() and win.late) or (win.again or 0) >= 20 then return end
	win.again = (win.again or 0) + 1
	if view.tab == "craft" and cache.craftLate then cache.rows = nil end
	refreshJournal()
end
api.goldOnFarmBuilt = function(fixed) -- (fixed: items loaded since, so the shown list changed)
	nearMemo.at = -1e9
	if win and win:IsShown() and (cache.waiting or fixed and view.tab == "farm") then cache.rows = nil; refreshJournal() end
	if api.goldPaintCard then api.goldPaintCard() end
end
function api.goldJournalToggle(show)
	if not win then createJournal() end
	if show == nil then show = not win:IsShown() end
	if show then win:Show() else win:Hide() end
end
api.goldJournalFrame = function() return win end
api.goldCardShown = function() return content and content:IsVisible() and true or false end
api.goldJournalView = function() return view end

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
		if win and win:IsShown() and view.tab == "craft" then refreshJournal() end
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
		if win and win:IsShown() then pcall(api.goldPaintJournalSession); pcall(api.goldJournalNames) end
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
