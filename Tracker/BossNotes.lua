-- ForeverTrackerPlus 3.2.6: summoned and event bosses (user: "Faction tags and summoned bosses", from the list of what
-- the journal addons have; ideas only). Our own short notes on well-known game facts: how a boss is called up, or that
-- it only comes with an event. No classic dungeon boss is for one faction only, so there are no faction tags.
-- optional: not needed for the clear (the dungeon card's boss count and CLEARED leave it out, as a rare)
-- By NPC ID; by name for an entry with no NPC ID in our loot data.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local T05 = "Summoned with a brazier from the Tier 0.5 quest chain"
local SCOURGE = "Only during the Scourge Invasion event"
local BY_NPC = {
	-- Tier 0.5 bosses
	[16059] = { how = "Summoned in the Ring of Law with the Banner of Provocation (Tier 0.5 quest chain)", optional = true }, -- Theldren
	[16097] = { how = T05, optional = true }, -- Isalien
	[16080] = { how = T05, optional = true }, -- Mor Grayhoof
	[16118] = { how = T05, optional = true }, -- Kormok
	[16042] = { how = "Summoned with the Brazier of Invocation (Tier 0.5 quest chain, Lord Valthalak's amulet)", optional = true }, -- Lord Valthalak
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
	["Sothos and Jarien's Heirlooms - Tier 0.5 Sets"] = { how = T05, optional = true },
	["Atiesh"] = { how = "Only with the staff Atiesh, Greatstaff of the Guardian", optional = true },
}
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
