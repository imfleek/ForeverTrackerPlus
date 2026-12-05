-- ForeverTrackerPlus 3.2.6: what is in WoW Forever now (user: "Our addon should only show dungeons, raids,
-- reputations, gear and quests that are available in the current progression phase of World of Warcraft Forever. Add a
-- checkbox to show future content, in those areas.").
-- The game has no API for this (no phase number; C_GameRules and C_Seasons do not say it), so this is our own list,
-- from Blizzard's WoW Forever roadmap as of 3 December 2026: every dungeon is out; the first raids (Barrow Deeps,
-- Hyjal Summit, Onyxia's Lair) open on 9 December 2026; the old raids (Molten Core, Blackwing Lair, Zul'Gurub,
-- Ahn'Qiraj, Naxxramas, the old Onyxia's Lair) and the old world bosses have no date. Update OPENS and LATER with
-- each new release. The user's list (3 December 2026) says the same: live now: every dungeon (the new level 60 ones
-- Blackmaw Hold and Shaper's Terrace too), Tarnished Undermine Reals, Dungeon Set 2 (Tier 0.5), Onyxia attunement,
-- the trade factions, the battlegrounds and the honor system; locked until 9 December 2026: Barrow Deeps, Hyjal
-- Summit and Onyxia's Lair.
-- What is hidden (unless db.showFutureContent, "Future content" in the loot journal and on Quest list > Dungeons):
--   the loot journal: the instances, sets and reputations below; its searches, the Gear finder and the quests of a
--   hidden instance; the character sheet's better drops (GearSources.lua); "Drops from" on item tooltips
--   (LootExtras.lua) for drops of a hidden instance.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

-- opens on a date (year * 10000 + month * 100 + day, the realm's date)
local OPENS = {
	BarrowDeepsRaid = 20261209, MountHyjal = 20261209, OnyxiasLairNew = 20261209,
	foreverTier = 20261209, -- the Forever tier sets (Forever Tier 1, Scale of the Gods): the new raids' loot
}
-- not in WoW Forever yet, no date (loot data keys: instances, collections; "fac:" .. faction key)
local LATER = {
	MoltenCore = true, BlackwingLair = true, Onyxia = true, ["Zul'Gurub"] = true, TheRuinsofAhnQiraj = true,
	TheTempleofAhnQiraj = true, Naxxramas = true, WorldBosses = true,
	tier = true, zgSets = true, aqSets = true, laterSets = true, -- the raids' sets (Tier 1 to 3, Zul'Gurub, Ahn'Qiraj)
	["fac:ZandalarTribe"] = true, ["fac:BroodOfNozdormu"] = true, ["fac:HydraxianWaterlords"] = true, -- the raids' factions
}
api.phaseOpens, api.phaseLater = OPENS, LATER -- (tests)

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
-- today, as 20261203 (the realm's calendar, else the computer's)
local function today()
	local cal = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
	if cal then
		local ok, t = pcall(cal)
		if ok and type(t) == "table" and type(t.year) == "number" and not isSecret(t.year) then
			return t.year * 10000 + (t.month or 1) * 100 + (t.monthDay or 1)
		end
	end
	local okT, t = pcall(date, "*t", GetServerTime and GetServerTime() or time())
	if okT and type(t) == "table" then return t.year * 10000 + t.month * 100 + t.day end
	return 0
end
api.phaseToday = today -- (tests)

-- is it in WoW Forever now? (true for anything not in our lists)
function api.contentOut(key)
	if type(key) ~= "string" then return true end
	if LATER[key] then return false end
	local d = OPENS[key]
	if d and today() < d then return false end
	return true
end
-- when it opens: 20261209, or nil (out now, or no date)
function api.contentOpens(key)
	local d = OPENS[key]
	if d and today() < d then return d end
	return nil
end
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
	"November", "December" }
-- 20261209 -> "9 December 2026"
function api.phaseDateText(d)
	if type(d) ~= "number" then return "" end
	return ("%d %s %d"):format(d % 100, MONTHS[math.floor(d / 100) % 100] or "?", math.floor(d / 10000))
end
-- one line for a locked thing: "Opens on 9 December 2026" or "Not in WoW Forever yet"
function api.contentSoonText(key)
	local d = api.contentOpens(key)
	return d and ("Opens on " .. api.phaseDateText(d)) or "Not in WoW Forever yet"
end
-- shown? out now, or future content is on
function api.contentLive(key)
	return api.contentOut(key) or api.showFuture()
end
function api.showFuture() return ns.db and ns.db.showFutureContent == true or false end
local listeners = {}
function api.onShowFutureChanged(fn) listeners[#listeners + 1] = fn end
function api.setShowFuture(v)
	if not ns.db then return end
	ns.db.showFutureContent = v and true or nil
	for _, fn in ipairs(listeners) do pcall(fn) end
end
-- an item: does any of its drops show (no known drop: yes)
function api.itemLive(id)
	if api.showFuture() then return true end
	local list = api.lootSources and api.lootSources(id)
	if not list or #list == 0 then return true end
	for _, s in ipairs(list) do
		if s.reals or not s.key or api.contentOut(s.key) then return true end
	end
	return false
end
-- one line for tooltips: what is out and what comes
function api.foreverPhaseText()
	local d = today()
	if d < 20261209 then
		return "WoW Forever now: every dungeon. Barrow Deeps, Hyjal Summit and Onyxia's Lair open on 9 December 2026. Molten Core and the other old raids have no date yet."
	end
	return "WoW Forever now: every dungeon, and the raids Barrow Deeps, Hyjal Summit and Onyxia's Lair. Molten Core and the other old raids have no date yet."
end
