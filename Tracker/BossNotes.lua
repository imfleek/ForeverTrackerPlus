-- ForeverTrackerPlus 3.2.6: summoned and event bosses (user: "Faction tags and summoned bosses", from the list of what
-- the journal addons have; ideas only). Our own short notes on well-known game facts: how a boss is called up, or that
-- it only comes with an event. No classic dungeon boss is for one faction only, so there are no faction tags.
-- optional: not needed for the clear (the dungeon card's boss count and CLEARED leave it out, as a rare)
-- By NPC ID; by name for an entry with no NPC ID in our loot data.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

-- 3.3.11 (user: "All plus weeklies"): the room the brazier is used in; later the Brazier of Invocation calls them again
local function T05(room) return ("Summoned in %s with a brazier from Bodley's Tier 0.5 quests"):format(room) end
local SCOURGE = "Only during the Scourge Invasion event"
local BY_NPC = {
	-- Tier 0.5 bosses
	[16059] = { how = "Summoned in the Ring of Law with the Banner of Provocation (Tier 0.5 quest chain)", optional = true }, -- Theldren
	[16097] = { how = T05("the Shrine of Eldretharr, Alzzin's open-air room"), optional = true }, -- Isalien
	[16080] = { how = T05("War Master Voone's room"), optional = true }, -- Mor Grayhoof
	[16118] = { how = T05("Ras Frostwhisper's room"), optional = true }, -- Kormok
	[16042] = { how = T05("The Beast's room"), optional = true }, -- Lord Valthalak
	-- dungeons
	[7273] = { how = "Summoned: strike the gong at his pool with the Mallet of Zul'Farrak", optional = true }, -- Gahz'rilla
	[8443] = { how = "Summoned in the ritual with the Egg of Hakkar (the quest \"The God Hakkar\")", optional = true }, -- Avatar of Hakkar
	[10584] = { how = "Summoned at the Roughshod Pike with Omokk's Head (Warosh's quest)", optional = true }, -- Urok Doomhowl
	[7355] = { how = "Summoned: ring the gong; he comes after the waves", optional = true }, -- Tuten'kash
	[3654] = { how = "Comes when Naralex wakes up: escort the Disciple of Naralex" }, -- Mutanus the Devourer
	[14506] = { how = "Warlocks only: summoned in the Dreadsteed ritual (the warlock mount quest)", optional = true }, -- Lord Hel'nurath
	-- 3.3.4: not in every run, so not needed for the clear
	[11143] = { how = "Summoned: open the mailboxes in Stratholme with their keys", optional = true }, -- Postmaster Malown
	[11120] = { how = "Summoned: comes when you read the blacksmithing plans", optional = true }, -- Crimson Hammersmith
	[11121] = { how = "Summoned: comes when you read the blacksmithing plans", optional = true }, -- Black Guard Swordsmith
	[14861] = { how = "Comes with Kirtonos: light his brazier with the Blood of Innocents", optional = true }, -- Blood Steward of Kirtonos
	[10506] = { how = "Summoned: light his brazier with the Blood of Innocents", optional = true }, -- Kirtonos the Herald
	[14516] = { how = "Summoned in the paladin mount quest (\"Judgment and Redemption\")", optional = true }, -- Death Knight Darkreaver
	-- 3.3.14 (user: "Fix them all"): one of several, chests, outside the door or a side fight: not in every run
	[9027] = { how = "The Ring of Law: one of six bosses each time", optional = true }, -- Gorosh the Dervish
	[9028] = { how = "The Ring of Law: one of six bosses each time", optional = true }, -- Grizzle
	[9029] = { how = "The Ring of Law: one of six bosses each time", optional = true }, -- Eviscerator
	[9030] = { how = "The Ring of Law: one of six bosses each time", optional = true }, -- Ok'thor the Breaker
	[9031] = { how = "The Ring of Law: one of six bosses each time", optional = true }, -- Anub'shiah
	[9032] = { how = "The Ring of Law: one of six bosses each time", optional = true }, -- Hedrum the Creeper
	[9438] = { how = "A chest in the vault, not a boss", optional = true }, -- Dark Coffer
	[9476] = { how = "Comes when you open the relic coffers in the vault", optional = true }, -- Watchman Doomgrip
	[9537] = { how = "The side bosses of the Grim Guzzler tavern", optional = true }, -- Guzzler
	[9042] = { how = "A side boss, not needed for the clear", optional = true }, -- Verek
	[14324] = { how = "The chest you get when King Gordok is dead", optional = true }, -- Tribute
	[12876] = { how = "Summoned with the Fathom Stone (a quest)", optional = true }, -- Baron Aquanis
	[4438] = { how = "Not needed for the clear", optional = true }, -- Razorfen Spearhide
	[4627] = { how = "One of Arugal's summoned helpers", optional = true }, -- Arugal's Voidwalker
	[3865] = { how = "The horses in the stable", optional = true }, -- Fel Steed / Shadow Charger
	[11082] = { how = "Carries a mailbox key", optional = true }, -- Stratholme Courier
	[7274] = { how = "Has the key to the prisoners' cages", optional = true }, -- Sandfury Executioner
	[7604] = { how = "Your helper on the stairs: he fights you only if you choose it", optional = true }, -- Sergeant Bly
	[6231] = { how = "Walks outside the dungeon's door", optional = true }, -- Techbot
	[13718] = { how = "Walks outside the dungeon's door", optional = true }, -- The Nameless Prophet
	[13742] = { how = "Outside the dungeon's door", optional = true }, -- Kolk
	[13741] = { how = "Outside the dungeon's door", optional = true }, -- Gelk
	[13740] = { how = "Outside the dungeon's door", optional = true }, -- Magra
	[5708] = { how = "Flies in the pit, not needed for the clear", optional = true }, -- Spawn of Hakkar
	[6906] = { how = "The Lost Dwarves are friends of the Alliance: only the Horde fights them", optional = true }, -- Baelog
	[6907] = { how = "The Lost Dwarves are friends of the Alliance: only the Horde fights them", optional = true }, -- Eric "The Swift"
	[6908] = { how = "The Lost Dwarves are friends of the Alliance: only the Horde fights them", optional = true }, -- Olaf
	[10264] = { how = "Comes when you take the Father Flame in the Rookery", optional = true }, -- Solakar Flamewreath
	-- raids
	[12018] = { how = "Comes when the seven runes are doused with Aqual Quintessence (Hydraxian Waterlords)" }, -- Majordomo Executus
	[11502] = { how = "Summoned by Majordomo Executus: talk to him after you beat him" }, -- Ragnaros
	[15114] = { how = "Summoned with a Mudskunk Lure at Pagle's Pointe (fishing)", optional = true }, -- Gahz'ranka
	[15082] = { how = "Edge of Madness: one of four each time, summoned with Gurubashi Mojo Madness", optional = true }, -- Gri'lek
	[15083] = { how = "Edge of Madness: one of four each time, summoned with Gurubashi Mojo Madness", optional = true }, -- Hazza'rah
	[15084] = { how = "Edge of Madness: one of four each time, summoned with Gurubashi Mojo Madness", optional = true }, -- Renataki
	[15085] = { how = "Edge of Madness: one of four each time, summoned with Gurubashi Mojo Madness", optional = true }, -- Wushoolay
	-- Scourge Invasion
	[14690] = { how = SCOURGE, optional = true, event = "scourge" }, -- Revanchion
	[14686] = { how = SCOURGE, optional = true, event = "scourge" }, -- Lady Falther'ess
	[14693] = { how = SCOURGE, optional = true, event = "scourge" }, -- Scorn
	[14695] = { how = SCOURGE, optional = true, event = "scourge" }, -- Lord Blackwood
	[14682] = { how = SCOURGE, optional = true, event = "scourge" }, -- Sever
	[14684] = { how = SCOURGE, optional = true, event = "scourge" }, -- Balzaphon
}
local BY_NAME = {
	["Sothos and Jarien's Heirlooms - Tier 0.5 Sets"] = { how = T05("Balnazzar's room, once he is dead,") .. ". They fight together: a tank on each", optional = true },
	["Atiesh"] = { how = "Only with the staff Atiesh, Greatstaff of the Guardian", optional = true },
}
-- 3.3.15 (user: "Take all", 31 Dec): BossTactics.lua is generated, so its corrections stand here. The Council of Thorns:
-- the auras reach 30 yards (Wowhead's spell pages), not 20; the times are from fights
do
	local t = type(ns.bossTactics) == "table" and ns.bossTactics["Council of Thorns"]
	if t then
		if t.fight then t.fight = t.fight:gsub("20 yards", "30 yards") end
		for _, a in ipairs(t.abil or {}) do if a.text then a.text = a.text:gsub("20 yards", "30 yards") end end
		t.notes = t.notes or {}
		t.notes[#t.notes + 1] = "Save big cooldowns for Baelin: he is stunned for 10 seconds at 1:06, 2:16 and 3:26 and takes more damage."
		t.notes[#t.notes + 1] = "Treants come at 0:16 and then every 35 seconds, Hurricane about 0:30, 1:19 and 2:07: walk out of it."
	end
end

-- a boss's note: { how, optional, event } or nil
function api.bossNote(b)
	if type(b) ~= "table" then return nil end
	return (type(b.npc) == "number" and BY_NPC[b.npc]) or (type(b.name) == "string" and BY_NAME[b.name]) or nil
end
-- does a boss count for the clear (not a rare, not summoned or event only)?
function api.bossCounts(b)
	if type(b) ~= "table" or b.rare then return false end
	local n = api.bossNote(b)
	return not (n and n.optional)
end

-- 3.2.6 (user: "Don't show scourge invasion bosses when that event is not active."): is the event on today? The game's
-- calendar (its holidays and world events: one whose title has "Scourge" or "Invasion"); checked once a minute.
-- Without a calendar answer it is off.
local EVENT_WORDS = { scourge = { "Scourge", "Invasion" } }
local eventCache = {}
local calendarOpened = false
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function calendarHas(words)
	local C = rawget(_G, "C_Calendar")
	local DT = rawget(_G, "C_DateAndTime")
	if not (type(C) == "table" and C.GetNumDayEvents and C.GetDayEvent and DT and DT.GetCurrentCalendarTime) then return false end
	-- (the calendar loads its month once opened; offset 0 is the month it shows: this one)
	if not calendarOpened and C.OpenCalendar then calendarOpened = true; pcall(C.OpenCalendar) end
	local okT, t = pcall(DT.GetCurrentCalendarTime)
	if not (okT and type(t) == "table" and type(t.monthDay) == "number" and not isSecret(t.monthDay)) then return false end
	local okN, n = pcall(C.GetNumDayEvents, 0, t.monthDay)
	if not (okN and type(n) == "number") or isSecret(n) then return false end
	for i = 1, n do
		local okE, ev = pcall(C.GetDayEvent, 0, t.monthDay, i)
		local title = okE and type(ev) == "table" and ev.title
		if type(title) == "string" and not isSecret(title) then
			for _, w in ipairs(words) do if title:find(w, 1, true) then return true end end
		end
	end
	return false
end
function api.dungeonEventOn(note)
	local kind = type(note) == "table" and note.event
	local words = EVENT_WORDS[kind]
	if not words then return true end
	local now = GetTime and GetTime() or 0
	local c = eventCache[kind]
	if c and now - c.at < 60 then return c.on end
	local ok, on = pcall(calendarHas, words)
	on = ok and on or false
	eventCache[kind] = { at = now, on = on }
	return on
end
api.dungeonEventForget = function() wipe(eventCache) end -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (the "Trail" look the user picked): the boss card, our own frame beside the portrait in place of the tooltip
-- (DungeonBosses.lua shows it; TooltipSkin.lua api.tipCard draws it): the place's picture with the boss's name, the
-- dangers first (Deadly red, Important gold), how the fight goes, then the loot, what you want on top with a star. Once
-- killed: what dropped, who rolled what and who won it. Shift: every ability in full in place of the loot.
--   api.showBossCard(owner, boss, { unit =, other =, killed =, trash = }) -> true when it shows
--   api.bossCardOwner() -> the frame it shows for, or nil;  api.hideBossCard()
---------------------------------------------------------------------------------------------------------------------
local WIDTH, LOOT, DANGERS, TEXT_MAX = 360, 8, 4, 130
local card, cardOwner, waits = nil, nil, 0
local DEADLY, IMPORTANT = { 1, 0.42, 0.36 }, { 0.957, 0.776, 0.329 }
local GREY, GREEN = { 0.6, 0.6, 0.6 }, { 0.373, 0.816, 0.408 }
local QUALITY = { [2] = { 0.12, 1, 0 }, [3] = { 0.235, 0.55, 1 }, [4] = { 0.706, 0.361, 1 }, [5] = { 1, 0.5, 0 } }
local KIND = { need = "|cffff8040Need|r", greed = "|cffe0d060Greed|r", de = "|cffc080ffDisenchant|r", pass = "|cff9d9d9dPass|r" }

local function plain(t)
	return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("%s+", " "))
end
-- the first sentences that fit; a text with no end in reach is cut at a word
local function short(t)
	if type(t) ~= "string" or isSecret(t) then return nil end
	t = plain(t)
	if #t <= TEXT_MAX then return t end
	local at
	for stop in t:gmatch("()[%.!%?]%s") do if stop <= TEXT_MAX then at = stop end end
	if at then return t:sub(1, at) end
	return (t:sub(1, TEXT_MAX):gsub("%s+%S*$", "")) .. " ..."
end
api.bossShortText = short -- (tests)
local function danger(a)
	local tags = ", " .. (a.tags or "") .. ","
	if tags:find(", Deadly,", 1, true) then return 1 end
	if tags:find(", Important,", 1, true) then return 2 end
	return 3
end
local function itemRow(id)
	local info = api.lootItemInfo and api.lootItemInfo(id)
	return info and info.name or "Loading item ...", info and QUALITY[info.quality] or { 0.85, 0.85, 0.85 }
end
local function chanceText(b, id) return api.lootDropText and api.lootDropText(b.npc, id, b.drop) or "" end

-- the rows, and true when a spell's text or an item is still on its way
local function bossRows(b, o, all)
	local rows, missing = {}, false
	local itemRow = function(id)
		if api.lootItemInfo and not api.lootItemInfo(id) and not (api.lootItemMissing and api.lootItemMissing(id)) then missing = true end
		return itemRow(id)
	end
	local function add(x) rows[#rows + 1] = x end
	local types = ns.lootData and ns.lootData.bossTypes
	local kind = b.npc and type(types) == "table" and types[b.npc]
	local facts = {}
	-- (999 in the data: a skull, the game shows no level)
	if b.lvl then facts[#facts + 1] = b.lvl >= 99 and "Boss" or "Level " .. tostring(b.lvl) end
	if b.rare then facts[#facts + 1] = "Rare" end
	if kind then facts[#facts + 1] = kind end
	add({ k = "picture", key = api.lootHere and api.lootHere() or nil, name = o.other and o.unit or b.name, right = table.concat(facts, ", ") })
	if o.other then add({ k = "text", text = ("%s and %s: two units"):format(o.unit, o.other), size = 11, color = GREY, wrap = true }) end
	-- 3.2.6 (user: "summoned bosses"): how it is summoned, or its event
	local note = api.bossNote(b)
	if note then
		add({ k = "text", text = note.how, size = 11, color = { 0.72, 0.6, 1 }, wrap = true, tight = note.optional })
		if note.optional then add({ k = "text", text = "Not needed for the clear", size = 11, color = GREY }) end
	end
	-- 3.3.11: its item for this week's "In Demand" quest (WeeklyDemand.lua)
	local weekly, have = (api.weeklyDemandLine or function() end)(b)
	if weekly then add({ k = "text", text = weekly, size = 11, color = have and GREEN or { 1, 0.82, 0 }, wrap = true }) end
	if o.killed then add({ k = "text", text = "Killed this run", color = GREEN }) end

	-- the abilities, the dangers first
	local list, seen = {}, {}
	for i, a in ipairs(api.bossAbilities and api.bossAbilities(b.npc, b.name) or {}) do
		local key = tostring(a.name) .. (isSecret(a.desc) and "" or tostring(a.desc))
		if not a.tactic and not seen[key] then
			seen[key] = true
			list[#list + 1] = { a = a, d = danger(a), i = i }
		end
	end
	table.sort(list, function(x, y) if x.d ~= y.d then return x.d < y.d end return x.i < y.i end)
	local detail = all and #list > 0
	local rest = {}
	for i, x in ipairs(list) do
		local a = x.a
		if detail or i <= DANGERS then
			local text = a.desc
			if isSecret(text) then text = nil end
			if not text then
				if a.id and C_Spell and C_Spell.RequestLoadSpellData then missing = true; pcall(C_Spell.RequestLoadSpellData, a.id) end
				text = detail and "The game has no text for it" or nil
			elseif detail then text = plain(text) else text = short(text) end
			if detail then
				local extra = {}
				if a.cast then extra[#extra + 1] = a.cast end
				if a.tags then extra[#extra + 1] = a.tags end
				if #extra > 0 then text = "|cffa39a89" .. table.concat(extra, ", ") .. "|r\n" .. text end
			end
			add({ k = "ability", icon = a.icon, name = a.name, text = text, pill = x.d == 1 and "Deadly" or x.d == 2 and "Important" or nil,
				color = x.d == 1 and DEADLY or x.d == 2 and IMPORTANT or nil })
		else rest[#rest + 1] = a.name end
	end
	if #rest > 0 then
		local names = {}
		for i = 1, math.min(#rest, 6) do names[i] = rest[i] end
		add({ k = "text", text = "Also: " .. table.concat(names, ", ") .. (#rest > 6 and ", ..." or ""), size = 11, color = { 0.72, 0.7, 0.66 }, wrap = true })
	end
	-- 3.2.6 (user: "Update + 1, 2"): how the fight goes (BossTactics.lua)
	local how = api.bossTacticsText and api.bossTacticsText(b.name)
	if how then
		if rows[#rows].k ~= "picture" then add({ k = "rule" }) end
		add({ k = "head", text = "The fight" })
		add({ k = "text", text = how, wrap = true })
	end

	if not detail then
		-- 3.2.6 (user: "Tooltip after killing should show what dropped, who rolled what, and won won it.")
		local dropped = {}
		local history = o.killed and api.lootHistoryBossDrops
		if history then
			local run = api.dungeonRunInfo and api.dungeonRunInfo()
			local drops = history(b.name, run and run.wall or 0)
			add({ k = "rule" })
			add({ k = "head", text = "Dropped" })
			if #drops == 0 then add({ k = "text", text = "Nothing blue or better seen", color = GREY }) end
			for _, x in ipairs(drops) do
				dropped[x.id] = true
				local name, color = itemRow(x.id)
				add({ k = "text", text = name, color = color, right = x.mine and "Won by |cff5fd068You|r" or x.won and ("Won by |cff5fd068%s|r"):format(x.won)
					or "|cff9d9d9dnot won yet|r", tight = true })
				local rolls = {}
				for _, r in ipairs(x.rolls or {}) do rolls[#rolls + 1] = r end
				table.sort(rolls, function(p, q) return (p.r or -1) > (q.r or -1) end)
				for _, r in ipairs(rolls) do
					local won = x.won and r.p == x.won
					add({ k = "text", text = won and ("|cff5fd068%s|r"):format(r.p) or tostring(r.p), size = 11, indent = 14, tight = true,
						right = (KIND[r.k] or tostring(r.k or "?")) .. (r.r and ("  %d"):format(r.r) or "") })
				end
			end
		end
		-- the loot: what you want first, then the likeliest
		local loot = {}
		for _, id in ipairs(b.items or {}) do
			if type(id) == "number" and not dropped[id] then
				local fav, bis = api.lootFav and api.lootFav(id), api.lootVerdict and api.lootVerdict(id)
				loot[#loot + 1] = { id = id, want = (fav or bis) and true or false, bis = bis, chance = api.lootDropChance and api.lootDropChance(b.npc, id, b.drop) or 0 }
			end
		end
		table.sort(loot, function(x, y)
			if x.want ~= y.want then return x.want end
			if x.chance ~= y.chance then return x.chance > y.chance end
			return x.id < y.id
		end)
		if #loot > 0 then
			add({ k = "rule" })
			-- 3.3.3 (user: "when you kill a boss show what could've dropped still")
			add({ k = "head", text = history and (next(dropped) and "Could also have dropped" or "Could have dropped") or "Could drop",
				right = ("%d item%s"):format(#loot, #loot == 1 and "" or "s") })
			for i = 1, math.min(#loot, LOOT) do
				local e = loot[i]
				local name, color = itemRow(e.id)
				add({ k = "bar", text = name, color = color, star = e.want, tag = e.bis and "best in slot" or nil,
					share = e.chance > 0 and e.chance / 100 or nil, right = chanceText(b, e.id) })
			end
			if #loot > LOOT then add({ k = "text", text = ("and %d more"):format(#loot - LOOT), size = 11, color = GREY, indent = 22 }) end
		end
	end

	-- the clicks
	local keys = { k = "keys" }
	if not o.trash then keys[#keys + 1] = { "Click", ns.db and ns.db.bossSkull == false and "target" or "target, skull" } end
	keys[#keys + 1] = { "Shift-click", "3D model" }
	if #list > 0 and not detail then keys[#keys + 1] = { "Shift", "all abilities" } end
	if o.other then keys[#keys + 1] = { "Right-click", "show " .. o.other } end
	if rawget(_G, "ForeverDungeonJournal_NS") then keys[#keys + 1] = { "Shift-right-click", "its loot page" } end
	add(keys)
	return rows, missing
end
api.bossCardRows = bossRows -- (tests)

-- left of the portrait, level with it; right of it when the left has no room; smaller when it is taller than the screen
local function placeBossCard(owner)
	card:ClearAllPoints()
	local ui = UIParent:GetHeight() or 768
	local h = card:GetHeight() or 0
	local scale = h > ui - 20 and h > 0 and (ui - 20) / h or 1
	card:SetScale(scale)
	local l, r, t = api.tipRect(owner)
	if not l then card:SetPoint("TOPRIGHT", owner, "TOPLEFT", -8, 0) return end
	if l - 8 - WIDTH * scale >= 0 then card:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (l - 8) / scale, t / scale)
	else card:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (r + 8) / scale, t / scale) end
end
function api.showBossCard(owner, b, o)
	if not (owner and type(b) == "table" and api.tipCard) then return false end
	if not card then
		card = api.tipCard("ForeverTrackerPlusBossCard")
		if not card then return false end
	end
	if cardOwner ~= owner then waits = 0 end
	local all = IsShiftKeyDown and IsShiftKeyDown() and true or false
	local ok, rows, missing = pcall(bossRows, b, o or {}, all)
	local okD = ok and pcall(card.Draw, card, rows, WIDTH)
	if not okD then card.sig = nil; api.hideBossCard() return false end
	cardOwner = owner
	placeBossCard(owner)
	card:Show()
	-- (a spell's text or an item the game has not loaded yet: asked for, drawn again a moment later, 5 times at most)
	if missing and waits < 5 and C_Timer and C_Timer.After then
		waits = waits + 1
		C_Timer.After(0.3, function()
			if cardOwner == owner and card:IsShown() then api.showBossCard(owner, b, o) end
		end)
	end
	return true
end
function api.hideBossCard()
	cardOwner = nil
	if card then card:Hide() end
end
function api.bossCardOwner() return card and card:IsShown() and cardOwner or nil end
api.bossCard = function() return card end -- (tests, NpcPanel.lua)
