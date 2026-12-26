-- ForeverTrackerPlus 3.2.6: our own loot window (user: "No DJ, own loot window. Also build the additional features
-- DungeonJournal has into our loot window. Such as Tier Sets, Tarnished Undermine Reals, & PVP."). The concept the user
-- saw: a gold-edged window, the bosses on the left, their loot on the right, favourites, best-in-slot marks and an
-- "Only my wants" filter.
-- Three columns: what (dungeons, raids, Forever dungeons and raids, sets, Tarnished Undermine Reals, PvP), then its
-- bosses or groups, then the items. Data: LootData.lua (AtlasLootClassic, GPL). Item names come from the game.
-- Items: click with chat open links it; Shift-click links it (or the game's own modified click); Ctrl-click tries it
-- on; right-click or the star makes it a favourite (db.lootFavourites, LootCore.lua). Your spec's best in slot
-- (DungeonLoot.lua api.lootVerdict) shows as BiS / Pre-BiS. A green check: you have it (bags or bank).
-- Sets: each set's pieces under its name, only your class's sets unless "All classes" is on. PvP: your faction's.
-- Tarnished Undermine Reals: the cost of each item, how many Reals you have, the vendor and a waypoint to it.
-- Open: the book on the dungeon card, shift-right-click a boss there, the "Loot you want" line, /ftp loot.
-- 3.2.6 later (user picked, ideas from DungeonJournal; nothing of it copied):
--   a second bar: "Slot" (one slot or kind; 3.2.8: no level dropdown, the stats search is for your level)
--     (db.lootSlot);
--   per dungeon two more groups after the bosses: "Shared loot" (an item 3 or more of its bosses drop, taken off their
--     lists) and "Recipes";
--   pins: Alt-click an item: it stays at the top of that dungeon's every page (db.lootPins);
--   item tooltips compare with your gear while Shift is held;
--   Reputation: AtlasLoot's factions, each standing's rewards, a check on the standings you have;
--   Find items by stats: tick stats, every boss of every dungeon (for your level, if that is on) with items that have
--     them all (the game's GetItemStats; items not seen yet are asked for and come in);
--   Abilities: a boss's abilities (BossSpells.lua spell IDs, the game's spell text; LootExtras.lua api.bossAbilities),
--     the footer's button.
-- 3.2.6 (user asked for a journal-style look "within our Forever artstyle"; ideas only): a home
--   page of dungeon tiles (the game's own Encounter Journal pictures, by level, Forever ones marked), a path bar
--   (Dungeons > dungeon > boss: click a part to go back), and tabs under the window (Dungeons, Raids, Item Sets, Reals,
--   PvP, Reputation, Gear Finder, Record); the three columns show the dungeon, set or search you picked.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

-- 3.2.10 (user: "Make the gear finder window wider, the suggestion area can use 30% room. Our gear finder character
-- pane can use 70%."): 1100 wide (was 860); the sheet takes 70% of its width, the right panel 30%
-- 3.3.4: the "Trail" look (user: the concept pictures of the gear sheet and of one slot). Its helpers sit in one table, G:
-- Lua allows 200 locals in a file and 60 outer ones in a function
local T = api.trail
local G = { TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\", stripH = 78, bossOffset = 0 }
G.ICON = G.TEX .. "Icons\\"
function G.tex(parent, layer, file, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	if not pcall(t.SetTexture, t, G.TEX .. file, "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(G.TEX .. file) end
	return t
end
-- an item quality's ring colour
local RING = { [2] = { 0.12, 1, 0 }, [3] = { 0.235, 0.55, 1 }, [4] = { 0.706, 0.36, 1 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 } }
function G.ring(q) return RING[q or 1] or { 0.62, 0.62, 0.62 } end
function G.pct(c) return ("%s%%"):format(c >= 10 and math.floor(c + 0.5) or c) end
-- "12 gold", or the short coins below one gold
function G.gold(c)
	c = tonumber(c) or 0
	return c >= 10000 and ("%d gold"):format(math.floor(c / 10000 + 0.5)) or api.lootShortCoins(c)
end
-- a text as wide as its words, w at most; returns its width
function G.fit(fs, w)
	fs:SetWidth(0)
	local n = math.max(math.min(math.ceil(tonumber((fs:GetStringWidth())) or 0) + 2, w), 1)
	fs:SetWidth(n)
	return n
end
-- a pill (two round ends and a middle): paint(edge colour, fill colour)
function G.pill(f, h)
	local function part(inset, sub)
		local d = h - 2 * inset
		local a, b, m = G.tex(f, "BACKGROUND", "CircleHD", sub), G.tex(f, "BACKGROUND", "CircleHD", sub), f:CreateTexture(nil, "BACKGROUND", nil, sub)
		a:SetSize(d, d); a:SetPoint("LEFT", inset, 0)
		b:SetSize(d, d); b:SetPoint("RIGHT", -inset, 0)
		m:SetPoint("TOPLEFT", h / 2, -inset); m:SetPoint("BOTTOMRIGHT", -h / 2, inset)
		return function(c)
			a:SetVertexColor(c[1], c[2], c[3], 1); b:SetVertexColor(c[1], c[2], c[3], 1); m:SetColorTexture(c[1], c[2], c[3], 1)
		end
	end
	local edge, fill = part(0, 0), part(1, 1)
	return function(e, c) edge(e); fill(c) end
end
-- a gradient from left to right (Config.lua's, where the kit has it)
function G.across(t, c, left, right)
	local kit = api.themeKit
	if kit and kit.hGradient then kit.hGradient(t, c, left, right) else t:SetColorTexture(c[1], c[2], c[3], (left + right) / 2) end
end

local W, H = 1100, 566
local TOP = 70 -- the columns start under the two bars
local NAV_W, SUB_W = 210, 200
local DOLL_W = 720 -- 3.2.10: the Gear Finder's character sheet (its first width; drawSheet sets 70% of the room)
local DOLL_SHARE = 0.7
local DOLL_GAP = 190 -- the room between the two slot columns, where you drag your character to turn it
local ROW_H, ITEM_H = 20, 34
local REAL_CURRENCY = 3469 -- Tarnished Undermine Real (a game fact)
local REAL_VENDOR = { name = "Pix Xizzix", where = "Booty Bay", map = 1434, x = 0.285, y = 0.758 } -- (a game fact)
local wayTarget -- 3.2.6: the Waypoint button's place now: a faction's quartermaster, else Pix Xizzix
-- 3.2.6: the home page's tiles: the game's own dungeon pictures (its Encounter Journal art, game files; file IDs where
-- the game has no path); a dungeon without one gets our own dark tile
local EJ = "Interface\\EncounterJournal\\UI-EJ-DUNGEONBUTTON-"
local ART = {
	Ragefire = 608211, TheDeadmines = 522352, ShadowfangKeep = 522358, TheStockade = 608223, WailingCaverns = 608229,
	BlackfathomDeeps = EJ .. "BlackfathomDeeps", BlackrockDepths = EJ .. "BlackrockDepths", Gnomeregan = EJ .. "Gnomeregan",
	DireMaulEast = EJ .. "DireMaul", DireMaulNorth = EJ .. "DireMaul", DireMaulWest = EJ .. "DireMaul",
	LowerBlackrockSpire = EJ .. "LowerBlackrockSpire", UpperBlackrockSpire = EJ .. "UpperBlackrockSpire",
	Maraudon = EJ .. "Maraudon", RazorfenDowns = EJ .. "RazorfenDowns", RazorfenKraul = EJ .. "RazorfenKraul",
	ScarletMonasteryArmory = EJ .. "ScarletMonastery", ScarletMonasteryCathedral = EJ .. "ScarletMonastery",
	ScarletMonasteryGraveyard = EJ .. "ScarletMonastery", ScarletMonasteryLibrary = EJ .. "ScarletMonastery",
	Scholomance = EJ .. "Scholomance", Stratholme = EJ .. "Stratholme", ["TheTempleOfAtal'Hakkar"] = EJ .. "SunkenTemple",
	Uldaman = EJ .. "Uldaman", ["Zul'Farrak"] = EJ .. "ZulFarrak",
	MoltenCore = EJ .. "MoltenCore", BlackwingLair = EJ .. "BlackwingLair", Onyxia = EJ .. "OnyxiasLair",
	["Zul'Gurub"] = EJ .. "ZulGurub", TheRuinsofAhnQiraj = EJ .. "RuinsofAhnQiraj",
	TheTempleofAhnQiraj = EJ .. "TempleofAhnQiraj", Naxxramas = EJ .. "Naxxramas",
}
-- the new Forever raids have no game picture: ours (Textures/Raids, 512x256, used with permission), the whole file
local RAID_ART = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Raids\\"
local FULL = {}
for key, file in pairs({ BarrowDeepsRaid = "BarrowDeeps", MountHyjal = "HyjalSummit", OnyxiasLairNew = "OnyxiasLair" }) do
	ART[key] = RAID_ART .. file
	FULL[key] = true
end
-- the Forever dungeons (user: "Do we need dungeon pictures for the 8 forever dungeons? If so use theirs."): our own
-- pictures (Textures/Dungeons, 512x256, used with permission)
local DUNGEON_ART = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Dungeons\\"
for key, file in pairs({ TheAlcazPrison = "AlcazPrison", TheBlackmawHold = "BlackmawHold",
	TheKrolDokStronghold = "KroldokStronghold", ShapersTerrace = "ShapersTerrace", TheDrownedCity = "TheDrownedCity" }) do
	ART[key] = DUNGEON_ART .. file
	FULL[key] = true
end
-- the game's own loading screens (file IDs; facts used with permission): the picture's place in the file (left,
-- right, top, bottom) and its real width / height; the tile shows its middle cut to 2:1
local LOADSCREEN = {}
local function crop(l, r, t, b, aspect)
	if aspect > 2 then
		local w = (r - l) * 2 / aspect
		local m = (l + r) / 2
		return { m - w / 2, m + w / 2, t, b }
	end
	local h = (b - t) * aspect / 2
	local m = (t + b) / 2
	return { l, r, m - h / 2, m + h / 2 }
end
for key, x in pairs({
	TheCityOfDalaran = { 7963775, 0, 1, 0.1591, 0.8385, 2.615 }, ExcavationSiteWetlands = { 7963777, 0, 1, 0.1591, 0.8385, 2.615 },
	TheHallOfThanes = { 7963781, 0, 1, 0.1591, 0.8385, 2.615 }, TheRuinsOfLordaeron = { 7963782, 0, 1, 0.1591, 0.8385, 2.615 },
	-- (user: "Lower Blackrock Spire is missing a picture."): the game's Blackrock Spire loading screen
	LowerBlackrockSpire = { 131825, 0.03, 0.97, 0.27, 0.775, 2.482 },
	-- (user: "Warsong Gulch / Arathi Basin / Alterac Valley should use the loading screen for ..."): the game's own
	-- battleground loading screens (file IDs from the game's file list), cut the same way as Blackrock Spire's
	_WarsongGulch = { 131883, 0.03, 0.97, 0.27, 0.775, 2.482 }, _ArathiBasin = { 131820, 0.03, 0.97, 0.27, 0.775, 2.482 },
	_AlteracValley = { 131861, 0.03, 0.97, 0.27, 0.775, 2.482 },
	-- the game's general dungeon loading screen, for "Search every dungeon"
	_Dungeon = { 131838, 0.03, 0.97, 0.27, 0.775, 2.482 },
}) do
	ART[key] = x[1]
	LOADSCREEN[key] = crop(x[2], x[3], x[4], x[5], x[6])
end
-- 3.2.6 (user: "Try the wider versions."): the game's newer wide Warsong Gulch and Arathi Basin loading screens
-- (2048x1024, shown at 16:9: the middle cut to 2:1) first; a client without them: the old ones. FILE_COORDS: the cut
-- of one file, when a key has more than one
local FILE_COORDS = {}
-- (user: "I still see world of warcraft logos, expansion logos, bottom of logo, top and bottom bars on some."): a wide
-- loading screen has a gold frame, the logo at the top (to about 0.29 of its height) and a bottom bar (from about 0.81):
-- the part inside, its middle 2:1. A classic one: 0.27 to 0.775 (the logo reaches below its top bar; a thin bar at the bottom)
local WIDE_CUT = crop(0.02, 0.98, 0.29, 0.80, 3.346)
api.lootWideCut = WIDE_CUT -- (tests)
for key, wide in pairs({ _WarsongGulch = 2827086, _ArathiBasin = 2820825 }) do
	FILE_COORDS[wide] = WIDE_CUT
	FILE_COORDS[ART[key]] = LOADSCREEN[key]
	ART[key] = { wide, ART[key] }
end
-- (user: "Are there no more options for tile arts?" -> "Both"): sharper pictures first, where the client has them: the
-- game's newer wide loading screens (no bars, shown at 16:9: the middle cut to 2:1), then its dungeon finder pictures
-- (256x128, all of it 2:1), then the old 175x95 dungeon picture. FILE_MAX: how wide each file stays sharp
local FILE_MAX = {}
local BETTER = {
	UpperBlackrockSpire = { 1035275, 1042050 }, Scholomance = { 633152, 340686 },
	ScarletMonasteryGraveyard = { 645156, 340685 }, ScarletMonasteryCathedral = { 645156, 340685 },
	ScarletMonasteryArmory = { 643908, 340685 }, ScarletMonasteryLibrary = { 643908, 340685 },
	TheDeadmines = { 337488 }, BlackfathomDeeps = { 340655 }, BlackrockDepths = { 340656 }, Gnomeregan = { 340665 },
	DireMaulEast = { 340663 }, DireMaulNorth = { 340663 }, DireMaulWest = { 340663 }, Maraudon = { 340677 },
	Ragefire = { 340682 }, RazorfenDowns = { 340683 }, RazorfenKraul = { 340684 }, ShadowfangKeep = { 340687 },
	TheStockade = { 340688 }, Stratholme = { 340689 }, ["TheTempleOfAtal'Hakkar"] = { 340690 }, Uldaman = { 340697 },
	WailingCaverns = { 340702 }, ["Zul'Farrak"] = { 340704 }, MoltenCore = { 340678 }, BlackwingLair = { 340659 },
	Naxxramas = { 340679 }, ["Zul'Gurub"] = { 340705 }, TheRuinsofAhnQiraj = { 340649 }, TheTempleofAhnQiraj = { 340650 },
}
local WIDE_FILES = { [1035275] = true, [633152] = true, [645156] = true, [643908] = true }
for key, list in pairs(BETTER) do
	local tries = {}
	for _, file in ipairs(list) do
		tries[#tries + 1] = file
		FILE_COORDS[file] = WIDE_FILES[file] and WIDE_CUT or { 0, 1, 0, 1 }
		FILE_MAX[file] = WIDE_FILES[file] and 560 or 384
	end
	tries[#tries + 1] = ART[key]
	ART[key] = tries
end
for _, file in pairs({ 2827086, 2820825 }) do FILE_MAX[file] = 560 end
api.lootTileFileCoords = FILE_COORDS -- (tests)
api.lootTileBetterArt = BETTER -- (tests)
-- (user: "Add tile art to World Bosses."): the game's own loading screens, the first one the game has (4:3)
local LS = "Interface\\Glues\\LoadingScreens\\"
ART.WorldBosses = { LS .. "LoadScreenKalimdor", LS .. "LoadScreenEasternKingdom", LS .. "LoadScreenEnviroment" }
-- (user: "Remove the top bar, bottom bar, and Warcraft logo from the tile arts."): a classic loading screen's
-- picture sits between a black top bar (with the Warcraft logo) and a black bottom bar; the cut keeps 0.2 to 0.8 of
-- the height (below the logo, above the bottom bar), then the middle 2:1 of that
local LS_CUT = crop(0.03, 0.97, 0.27, 0.775, 2.482)
api.lootLoadScreenCut = LS_CUT -- (tests)
LOADSCREEN.WorldBosses = LS_CUT
-- the tiles with a soft blur (user: "Dungeons that use loading screens should have a soft blur"; "Add the soft blur
-- to The Drowned City, Krol'Duk Stronghold, and Alcaz Prison.")
local SOFT = { TheDrownedCity = true, TheKrolDokStronghold = true, TheAlcazPrison = true }
for key in pairs(LOADSCREEN) do SOFT[key] = true end
api.lootTileSoft = SOFT -- (tests)
-- set a tile's picture: a path, a file ID, or a list to try in turn; the one used, or nil
local function setArt(tex, art)
	if type(art) ~= "table" then
		local ok = tex:SetTexture(art)
		return ok ~= false and art or nil
	end
	for _, a in ipairs(art) do if tex:SetTexture(a) ~= false then return a end end
	return nil
end
api.lootTileArt = ART -- (tests)
local ART_COORDS = { 0, 0.68359375, 0, 0.7421875 } -- the picture on the game's 256x128 file
local ART_ASPECT = 175 / 95 -- (that picture's own width / height)
-- the part of a picture (coords co, its shape aspect) that fills a w x h place without stretching it: the middle
function api.lootArtFit(co, aspect, w, h)
	w, h = tonumber(w) or 0, tonumber(h) or 0
	if w <= 0 or h <= 0 or not aspect then return co end
	local want = w / h
	if math.abs(want - aspect) < 0.005 then return co end
	if want > aspect then
		-- the place is wider: keep the width, cut top and bottom
		local keep = (co[4] - co[3]) * aspect / want
		local m = (co[3] + co[4]) / 2
		return { co[1], co[2], m - keep / 2, m + keep / 2 }
	end
	local keep = (co[2] - co[1]) * want / aspect
	local m = (co[1] + co[2]) / 2
	return { m - keep / 2, m + keep / 2, co[3], co[4] }
end
-- 3.3.4: a place's picture (dungeon, raid, battleground key) on any texture, cut to w x h; false: there is none.
-- The Trail look's picture headers use it (Trail.lua T.picture :SetPlace)
function api.placeArt(tex, key, w, h)
	local art = key and ART[key]
	local used = art and setArt(tex, art)
	if not used then return false end
	local full = FULL[key]
	local co = full and { 0, 1, 0, 1 } or FILE_COORDS[used] or LOADSCREEN[key] or ART_COORDS
	local aspect = (full or FILE_COORDS[used] or LOADSCREEN[key]) and 2 or ART_ASPECT
	co = api.lootArtFit(co, aspect, w, h)
	tex:SetTexCoord(co[1], co[2], co[3], co[4])
	return true
end
local TILE_MIN, GAP = 180, 12
-- the tabs on the right of the window (the world map's tab look; user: "Move the tabs to the right side of the window.
-- Copy the style that we use for the worldmap"); grid: a home page of tiles (user: "Put the raids tab into the
-- dungeons tab. Add a Raids header next to Dungeons ... Rename the dungeons tab to instances")
-- 3.2.6 (user: "Add tiles to every tab, making them all similar to Instances."): every tab opens on a page of tiles
-- 3.2.6 (user: "Remove our loot journal. Keep the gear finder portion section."): only the Gear Finder is left
local TABS = {
	{ key = "gear", text = "Gear Finder", grid = true, icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Magnifier" },
}
local TAB_OF_HEAD = { ["Dungeons"] = "instances", ["Forever dungeons"] = "instances", ["Raids"] = "instances",
	["Forever raids"] = "instances", ["Sets"] = "sets", ["Tarnished Undermine Reals"] = "reals", ["PvP"] = "pvp",
	["Reputation"] = "rep", ["Search"] = "gear" }
local function tabDef(key) for _, t in ipairs(TABS) do if t.key == key then return t end end return TABS[1] end
local Q = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000", [6] = "e6cc80" }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function data() return ns.lootData end
local function db() return ns.db or {} end
local function faction()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	return type(f) == "string" and not isSecret(f) and f or "Alliance"
end

-- the navigation: { kind = "head", text } or { kind = "inst", key, text } or { kind = "col", key, text } ---------------
local navList
local function myLevel()
	local l = UnitLevel and UnitLevel("player")
	return type(l) == "number" and not isSecret(l) and l or 60
end
-- "for my level": from the level you may enter to the top of its range (the instance you are in always shows)
-- 3.2.6: in WoW Forever now (Phases.lua)
local function live(key) return not api.contentLive or api.contentLive(key) end
local function levelOk(key, e, anyPhase)
	if not anyPhase and not live(key) then return false end
	if api.lootHere and api.lootHere() == key then return true end
	local l = db().lootLevel60 and 60 or myLevel() -- (3.2.8: the level dropdown: your level or level 60)
	if not e.lvl then return l >= 60 end -- the raids (no range in the data): level 60
	return l >= (e.lvl[1] or 0) and l <= (e.lvl[3] or 60)
end
api.lootLevelOk = levelOk -- (tests)
local function buildNav()
	local d = data()
	if not d then return {} end
	local out, seenHead = {}, {}
	out[#out + 1] = { kind = "head", text = "Search" }
	-- 3.2.6 (user: "Remove \"Search every dungeon\""): no row on the left or tile; the page is kept for Enter in the
	-- search box (its row shows only while you are on it)
	out[#out + 1] = { kind = "allsearch", key = "allsearch", text = "Search every dungeon", quiet = true }
	out[#out + 1] = { kind = "stats", key = "statsearch", text = "Find items by stats" }
	-- 3.2.6 (user: "Gear finder + history")
	out[#out + 1] = { kind = "gear", key = "gearfinder", text = "Gear finder" }
	-- 3.2.6: each entry's tab (the Record tab: the loot history)
	local tab = "instances"
	for _, e in ipairs(out) do
		if e.kind == "head" then tab = TAB_OF_HEAD[e.text] or tab end
		e.tab = e.kind == "history" and "record" or tab
	end
	return out
end

-- the stats you can search for: parts of the game's stat keys (GetItemStats: ITEM_MOD_STRENGTH_SHORT, ...)
local STATS = {
	{ key = "str", name = "Strength", m = { "STRENGTH" } }, { key = "agi", name = "Agility", m = { "AGILITY" } },
	{ key = "sta", name = "Stamina", m = { "STAMINA" } }, { key = "int", name = "Intellect", m = { "INTELLECT" } },
	{ key = "spi", name = "Spirit", m = { "SPIRIT" } }, { key = "ap", name = "Attack Power", m = { "ATTACK_POWER" } },
	{ key = "sp", name = "Spell Damage", m = { "SPELL_DAMAGE", "SPELL_POWER" } }, { key = "heal", name = "Healing", m = { "HEALING" } },
	{ key = "crit", name = "Critical Strike", m = { "CRIT" } }, { key = "hit", name = "Hit", m = { "HIT" } },
	{ key = "mp5", name = "Mana per 5 sec.", m = { "MANA_REGEN", "POWER_REGEN0" } }, { key = "def", name = "Defense", m = { "DEFENSE" } },
	{ key = "fire", name = "Fire Resistance", m = { "FIRE", "RESISTANCE2" } }, { key = "nature", name = "Nature Resistance", m = { "NATURE", "RESISTANCE3" } },
	{ key = "frost", name = "Frost Resistance", m = { "FROST", "RESISTANCE4" } }, { key = "shadow", name = "Shadow Resistance", m = { "SHADOW", "RESISTANCE5" } },
	{ key = "arcane", name = "Arcane Resistance", m = { "ARCANE", "RESISTANCE6" } },
}
-- the slots and kinds of the Slot menu: equip locations, or the item class (9: recipes)
local SLOTS = {
	{ key = "head", name = "Head", locs = { "INVTYPE_HEAD" } }, { key = "neck", name = "Neck", locs = { "INVTYPE_NECK" } },
	{ key = "shoulder", name = "Shoulder", locs = { "INVTYPE_SHOULDER" } }, { key = "back", name = "Back", locs = { "INVTYPE_CLOAK" } },
	{ key = "chest", name = "Chest", locs = { "INVTYPE_CHEST", "INVTYPE_ROBE" } }, { key = "wrist", name = "Wrist", locs = { "INVTYPE_WRIST" } },
	{ key = "hands", name = "Hands", locs = { "INVTYPE_HAND" } }, { key = "waist", name = "Waist", locs = { "INVTYPE_WAIST" } },
	{ key = "legs", name = "Legs", locs = { "INVTYPE_LEGS" } }, { key = "feet", name = "Feet", locs = { "INVTYPE_FEET" } },
	{ key = "finger", name = "Finger", locs = { "INVTYPE_FINGER" } }, { key = "trinket", name = "Trinket", locs = { "INVTYPE_TRINKET" } },
	{ key = "onehand", name = "One-hand", locs = { "INVTYPE_WEAPON", "INVTYPE_WEAPONMAINHAND", "INVTYPE_WEAPONOFFHAND" } },
	{ key = "twohand", name = "Two-hand", locs = { "INVTYPE_2HWEAPON" } },
	{ key = "offhand", name = "Off hand, shield", locs = { "INVTYPE_SHIELD", "INVTYPE_HOLDABLE" } },
	{ key = "ranged", name = "Ranged, wand, relic", locs = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" } },
	{ key = "recipe", name = "Recipes", class = 9 }, { key = "other", name = "Other (not gear)", other = true },
}
local slotByKey = {}
for _, sl in ipairs(SLOTS) do slotByKey[sl.key] = sl end
local GEAR_SLOTS = {} -- the Gear finder's slots: the gear ones of SLOTS
for _, sl in ipairs(SLOTS) do if sl.locs then GEAR_SLOTS[#GEAR_SLOTS + 1] = sl end end
-- each one's character slot (for your spec's best items, GearSources.lua)
local GEAR_INV = { head = 1, neck = 2, shoulder = 3, back = 15, chest = 5, wrist = 9, hands = 10, waist = 6, legs = 7,
	feet = 8, finger = 11, trinket = 13, onehand = 16, twohand = 16, offhand = 17, ranged = 18 }
-- the Gear finder's last list (it is slow to make)
local gearCache = { at = 0 }
function api.lootGearForget() gearCache.key = nil end
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE", "BAG_UPDATE_DELAYED" }) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", function() gearCache.key = nil end)
end
local function instant(id)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn then return nil end
	local ok, _, _, _, loc, _, classID, subID = pcall(fn, id)
	if not ok then return nil end
	return loc, classID, subID
end
-- 3.2.6 (user: "Librams aren't recipes"): a recipe is class 9 but not its "Book" kind (librams, class books)
local function isRecipe(id)
	local _, classID, subID = instant(id)
	return classID == 9 and subID ~= 0
end
local function slotOk(id)
	local sl = slotByKey[db().lootSlot or ""]
	if not sl then return true end
	local loc, classID = instant(id)
	if sl.class == 9 then return isRecipe(id) end
	if sl.class then return classID == sl.class end
	if sl.other then return classID ~= 9 and (loc == nil or loc == "") end
	for _, l in ipairs(sl.locs) do if loc == l then return true end end
	return false
end
api.lootSlotOk = slotOk -- (tests)
local function itemIcon(id)
	if type(id) ~= "number" then return nil end
	if C_Item and C_Item.GetItemIconByID then
		local ok, ic = pcall(C_Item.GetItemIconByID, id)
		if ok and ic and not isSecret(ic) then return ic end
	end
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if fn then
		local ok, _, _, _, _, ic = pcall(fn, id)
		if ok and ic and not isSecret(ic) then return ic end
	end
	return nil
end
-- 3.2.6 (user picked "Enchants for the gear planner"): the enchants that fit the item you wear in the slot (its item
-- class, inventory type and subclass: VendorData.lua masks), best for your spec first (Rewards.lua
-- api.specStatsScore); enchants with no number (procs, spikes) last. 8 at most.
local INVTYPE_NUM = { INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_BODY = 4, INVTYPE_CHEST = 5,
	INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11,
	INVTYPE_TRINKET = 12, INVTYPE_WEAPON = 13, INVTYPE_SHIELD = 14, INVTYPE_RANGED = 15, INVTYPE_CLOAK = 16,
	INVTYPE_2HWEAPON = 17, INVTYPE_TABARD = 19, INVTYPE_ROBE = 20, INVTYPE_WEAPONMAINHAND = 21,
	INVTYPE_WEAPONOFFHAND = 22, INVTYPE_HOLDABLE = 23, INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26 }
local function hasBit(mask, n)
	if not mask or mask == 0 then return true end
	if type(n) ~= "number" then return false end
	return math.floor(mask / 2 ^ n) % 2 == 1
end
local function enchantFits(o, classID, subID, invNum)
	if o.c ~= 0 and o.c ~= classID then return false end
	if o.t ~= 0 and not hasBit(o.t, invNum) then return false end
	if o.m ~= 0 and not hasBit(o.m, subID) then return false end
	return true
end
-- can anything on our lists go on this item?
function G.takesEnchant(id)
	local d = data()
	if not (d and d.enchants and type(id) == "number") then return false end
	local loc, classID, subID = instant(id)
	local invNum = INVTYPE_NUM[loc or ""]
	if not (invNum and classID) then return false end
	for _, o in ipairs(d.enchants) do if enchantFits(o, classID, subID, invNum) then return true end end
	return false
end
-- 3.3.4 (user: "Let the player select enchants."): sk: the sheet's slot (your pick for it comes first), shown: the item the
-- sheet shows there (the enchants fit that one, else what you wear), all: every enchant that fits, to choose from
local function enchantRows(slotKey, sk, shown, all)
	local d = data()
	local inv = GEAR_INV[slotKey]
	if not (d and d.enchants and inv and GetInventoryItemID) then return {} end
	local worn = G.takesEnchant(shown) and shown or nil
	if not worn then
		local okW, w = pcall(GetInventoryItemID, "player", inv)
		if not okW or type(w) ~= "number" or isSecret(w) then return {} end
		worn = w
	end
	local loc, classID, subID = instant(worn)
	local invNum = INVTYPE_NUM[loc or ""]
	if not (invNum and classID) then return {} end
	-- 3.2.6 (user: "Enchants not relevant to that specialization are showing."): with your spec's weights, only
	-- enchants that score for it; a weapon proc (Crusader, Lifestealing: no numbers) only for a fighter's spec
	local score = api.specStatsScore
	local fighter = true
	if score then
		local phys = (score({ ITEM_MOD_STRENGTH_SHORT = 10 }) or 0) + (score({ ITEM_MOD_AGILITY_SHORT = 10 }) or 0)
		local caster = (score({ ITEM_MOD_INTELLECT_SHORT = 10 }) or 0) + (score({ ITEM_MOD_SPELL_POWER_SHORT = 10 }) or 0)
		fighter = phys >= caster
	end
	local list, seen = {}, {}
	-- 3.2.8 (user: "Don't show items that aren't available to the users faction. or enchants ..."): an enchant whose
	-- item or reputation is the other side's is left out
	local okF, fac = pcall(UnitFactionGroup or function() end, "player")
	local function mine(o)
		if o.i and api.lootItemForMe and not api.lootItemForMe(o.i) then return false end
		local rs = api.lootRepSideByName and api.lootRepSideByName(type(o.src) == "string" and o.src:match("^(.-):") or nil)
		return not (rs and okF and (fac == "Alliance" or fac == "Horde") and rs ~= fac)
	end
	-- 3.2.8 (user: "fix the bis enchants too"): the chosen guide's enchants for the slot first, each with the guide's
	-- word for it ("Defensive", "Offensive", "AoE"); our own picks by your spec's stats after them
	local guided = {}
	local gslot = (slotKey == "onehand" or slotKey == "twohand") and "weapon" or slotKey
	-- 3.2.10 (user: "Use [the] enchant recommendations for our enchant list"): the recommended enchant first, "BiS"
	local pick = api.enchantPick and api.enchantPick(gslot)
	local po = pick and api.lootEnchantByPick(pick)
	if po and mine(po) then
		seen[po.n] = true
		local st = po.e and d.enchantStats[po.e]
		local cur = api.lootWornEnchant and api.lootWornEnchant(inv)
		guided[#guided + 1] = { kind = "enchant", o = po, text = st and st[1] or "", label = "BiS",
			worn = cur ~= nil and cur == po.e }
	end
	for _, x in ipairs(api.bisGuideEnchants and api.bisGuideEnchants(gslot) or {}) do
		local ref, o = x[1], nil
		for _, e in ipairs(d.enchants) do
			if (ref > 0 and e.i == ref) or (ref < 0 and e.s == -ref) then o = e; break end
		end
		if not o then
			local name
			if ref > 0 then
				local info = api.lootItemInfo and api.lootItemInfo(ref)
				name = info and info.name
			else
				local fn = (C_Spell and C_Spell.GetSpellName) or rawget(_G, "GetSpellInfo")
				local ok, nm = pcall(fn or function() end, -ref)
				if ok and type(nm) == "string" and not isSecret(nm) then name = nm end
			end
			o = { n = name or (ref > 0 and ("Item " .. ref) or ("Spell " .. -ref)), i = ref > 0 and ref or nil, s = ref < 0 and -ref or nil }
		end
		if not seen[o.n] and mine(o) then
			seen[o.n] = true
			local st = o.e and d.enchantStats[o.e]
			guided[#guided + 1] = { kind = "enchant", o = o, text = st and st[1] or "", label = x[2] }
		end
	end
	for _, o in ipairs(d.enchants) do
		if enchantFits(o, classID, subID, invNum) and not seen[o.n] and mine(o) then
			local st = d.enchantStats[o.e]
			local sc = st and not st[3] and score and score(st[2]) or nil
			local keep = not score or (st and st[3] and fighter) or (sc and sc > 0)
			if keep then
				seen[o.n] = true
				list[#list + 1] = { kind = "enchant", o = o, text = st and st[1] or "", score = sc }
			end
		end
	end
	table.sort(list, function(a, b)
		local sa, sb = a.score or -1, b.score or -1
		if sa ~= sb then return sa > sb end
		return (a.o.req or 0) > (b.o.req or 0)
	end)
	local best = list[1] and list[1].score or 0
	local out = {}
	for _, x in ipairs(guided) do out[#out + 1] = x end
	-- 3.2.10 (user: "remove our pre-raid list and our own enchant list suggestions. List our source's choices only."):
	-- the recommended enchant and the guide's picks only; our own picks by your stats only when there are none
	-- (3.3.4: with all, what else fits comes after them, so there is something to choose from)
	if #guided > 0 and not all then list = {} end
	for _, x in ipairs(list) do
		if #out >= (all and 14 or 8) + #guided then break end
		if all then x.label = "Also fits" end
		if not (best > 0 and x.score and x.score < best * 0.2) then out[#out + 1] = x end
	end
	local cur = all and api.lootWornEnchant and api.lootWornEnchant(inv)
	if cur then for _, x in ipairs(out) do x.worn = x.o.e == cur end end
	local own = sk and G.enchPick and G.enchPick(sk, worn)
	if own then
		local mineRow
		for i, x in ipairs(out) do if api.gearEnchSame(x.o, own) then mineRow = table.remove(out, i) break end end
		local st = own.e and d.enchantStats[own.e]
		mineRow = mineRow or { kind = "enchant", o = own, text = st and st[1] or "" }
		mineRow.label, mineRow.picked = "Your pick", true
		mineRow.worn = own.e ~= nil and own.e == (api.lootWornEnchant and api.lootWornEnchant(inv))
		table.insert(out, 1, mineRow)
	end
	if #out > 0 then
		table.insert(out, 1, { kind = "head", text = "Enchants", sub = po and "the best in slot enchant first, then the guide's picks"
			or #guided > 0 and (api.bisGuideNames[api.bisGuide()] .. "'s picks")
			or "for what you wear, best for your spec first" })
	end
	return out
end
api.lootEnchantRows = enchantRows -- (tests)
-- 3.2.10: our entry for a recommended enchant { enchant ID, spell } (the spell's own entry first); else the spell's name
function api.lootEnchantByPick(p)
	local d = data()
	if not (d and d.enchants and type(p) == "table") then return nil end
	local o
	for _, e in ipairs(d.enchants) do
		if e.e == p[1] and (e.s == p[2] or not o) then o = e; if e.s == p[2] then break end end
	end
	if o then return o end
	local fn = (C_Spell and C_Spell.GetSpellName) or rawget(_G, "GetSpellInfo")
	local ok, nm = pcall(fn or function() end, p[2])
	if ok and type(nm) == "string" and not isSecret(nm) then return { e = p[1], s = p[2], n = nm } end
end
-- the enchant on the item you wear in a character slot (its ID), or nil
function api.lootWornEnchant(inv)
	if not (inv and GetInventoryItemLink) then return nil end
	local ok, link = pcall(GetInventoryItemLink, "player", inv)
	if not ok or type(link) ~= "string" or isSecret(link) then return nil end
	local e = tonumber(link:match("item:%-?%d+:(%d*)"))
	return e and e > 0 and e or nil
end
-- can anything on our lists go on the item you wear in a character slot?
function api.lootSlotEnchantable(inv)
	local d = data()
	if not (d and d.enchants and GetInventoryItemID) then return false end
	local ok, worn = pcall(GetInventoryItemID, "player", inv)
	if not ok or type(worn) ~= "number" or isSecret(worn) then return false end
	return G.takesEnchant(worn)
end
-- the enchant you picked for a sheet slot, when it fits this item; nil: none
function G.enchPick(sk, id)
	local o = api.gearEnchPick and api.gearEnchPick(sk)
	if not o then return nil end
	if not o.c or type(id) ~= "number" then return o end
	local loc, classID, subID = instant(id)
	local num = INVTYPE_NUM[loc or ""]
	return num and classID and enchantFits(o, classID, subID, num) and o or nil
end
-- a recommended or worn enchant's name and picture
function api.lootEnchantLook(o)
	if not o then return nil end
	local icon = o.i and itemIcon(o.i)
	if not icon and o.s then
		local fn = (C_Spell and C_Spell.GetSpellTexture) or rawget(_G, "GetSpellTexture")
		local ok, ic = pcall(fn or function() end, o.s)
		if ok and ic and not isSecret(ic) then icon = ic end
	end
	return icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Wand"
end
api.lootEnchantFits = enchantFits -- (tests)

-- per dungeon: its bosses, then the groups that are no boss (Trash, Keys, Books, Plans ...: "other", in the boss
-- list's grey-gold) and "Recipes"
-- 3.2.6 (user: "Put the shared loot inside bosses"): no "Shared loot" group: each boss lists all it drops
-- 3.2.6 (user: "Trash/Recipes/Keys/Books are not bosses.")
local NOT_BOSS_NAME = { Trash = true, ["Trash Mobs"] = true, Keys = true, Books = true, ["Class books"] = true,
	Plans = true, Misc = true, ["Misc Sets"] = true, Enchants = true, Recipes = true }
local function notBoss(b)
	if b.notBoss or NOT_BOSS_NAME[b.name] then return true end
	local n = type(b.name) == "string" and b.name or ""
	return n:find("Quest Rewards", 1, true) ~= nil or n:find("Quest)", 1, true) ~= nil
end
api.lootNotBoss = notBoss -- (tests)
local extraCache = {}
local function instGroups(key)
	local x = extraCache[key]
	if x then return x end
	local e = data().instances[key]
	local count = {}
	for _, b in ipairs(e.bosses) do
		local seen = {}
		for _, it in ipairs(b.items or {}) do
			if type(it) == "number" and not seen[it] then seen[it] = true; count[it] = (count[it] or 0) + 1 end
		end
	end
	local recipes, seenR = {}, {}
	for _, b in ipairs(e.bosses) do
		for _, it in ipairs(b.items or {}) do
			if type(it) == "number" and not seenR[it] and isRecipe(it) then seenR[it] = true; recipes[#recipes + 1] = it end
		end
	end
	local all, others = {}, {}
	for _, b in ipairs(e.bosses) do
		if notBoss(b) then others[#others + 1] = b else all[#all + 1] = b end
	end
	for _, b in ipairs(others) do all[#all + 1] = setmetatable({ other = true }, { __index = b }) end
	if #recipes > 0 then all[#all + 1] = { name = "Recipes", items = recipes, pseudo = "recipes", other = true } end
	-- 3.2.6 (user: "Dungeon quests in the loot journal"): its quests (Questie, Chains.lua api.dungeonQuestChains)
	-- (3.2.6: also every dungeon our copied quest data has, DungeonQuestData.lua)
	local hasArea = type(e.area) == "number" and e.area > 0
	if hasArea or (ns.dungeonQuestData and ns.dungeonQuestData.byInst[key]) then
		all[#all + 1] = { name = "Quests", items = {}, pseudo = "quests", area = hasArea and e.area or nil, inst = key }
	end
	x = { shared = {}, all = all }
	extraCache[key] = x
	return x
end
api.lootInstGroups = instGroups -- (tests)

-- 3.2.6 (user: "Search every dungeon"): every source of items whose name has the words (2 letters or more):
-- { { name (dungeon or collection), count, groups = { { name (boss or group), items = { { id, npc, cost } } } } } },
-- total. Items not loaded yet are asked for (they show on a later refresh).
local searchCache = { text = nil }
function api.lootSearchAll(text)
	text = type(text) == "string" and text or ""
	if #text < 2 then return {}, 0 end
	local d = data()
	if not d then return {}, 0 end
	local function hit(id)
		local info = api.lootItemInfo(id)
		return info and info.name:lower():find(text, 1, true) ~= nil or false
	end
	local out, total = {}, 0
	local function source(name, groupsIn)
		local src = { name = name, count = 0, groups = {} }
		for _, grp in ipairs(groupsIn) do
			local found, seen = {}, {}
			for _, x in ipairs(grp.items) do
				if not seen[x.id] and hit(x.id) then seen[x.id] = true; found[#found + 1] = x end
			end
			if #found > 0 then
				src.groups[#src.groups + 1] = { name = grp.name, items = found }
				src.count = src.count + #found
			end
		end
		if src.count > 0 then out[#out + 1] = src; total = total + src.count end
	end
	local function listOf(g)
		local items = {}
		for _, it in ipairs(g.items or {}) do
			if type(it) == "number" then items[#items + 1] = { id = it, npc = g.npc, drop = g.drop }
			elseif type(it) == "table" and type(it[1]) == "number" then items[#items + 1] = { id = it[1], cost = it[2], npc = g.npc, drop = g.drop } end
		end
		for _, sid in ipairs(g.sets or {}) do
			for _, id in ipairs((d.sets and d.sets[sid]) or (d.pvpSets and d.pvpSets[sid]) or {}) do items[#items + 1] = { id = id } end
		end
		return items
	end
	-- one refresh asks up to three times: the same words within half a second give the same answer
	local now = GetTime and GetTime() or 0
	if searchCache.text == text and searchCache.at and now - searchCache.at < 0.5 then return searchCache.out, searchCache.total end
	local keys = {}
	for key in pairs(d.instances) do if live(key) then keys[#keys + 1] = key end end
	table.sort(keys, function(a, b) return d.instances[a].name < d.instances[b].name end)
	for _, key in ipairs(keys) do
		local e = d.instances[key]
		local groupsIn = {}
		for _, b in ipairs(e.bosses) do groupsIn[#groupsIn + 1] = { name = b.name, items = listOf(b) } end
		source(e.name, groupsIn)
	end
	-- (the collections: sets, Reals, PvP, by name)
	local cols = {}
	for key, col in pairs(d.collections or {}) do if live(key) then cols[#cols + 1] = { key = key, col = col } end end
	table.sort(cols, function(a, b) return tostring(a.col.name or a.key) < tostring(b.col.name or b.key) end)
	for _, x in ipairs(cols) do
		do
			local groupsIn = {}
			for _, g in ipairs(x.col.groups or {}) do groupsIn[#groupsIn + 1] = { name = g.name, items = listOf(g) } end
			source(tostring(x.col.name or x.key), groupsIn)
		end
	end
	for _, f in ipairs(d.factions or {}) do
		local groupsIn = {}
		if not live("fac:" .. f.key) then groupsIn = nil end
		for _, g in ipairs(groupsIn and f.groups or {}) do groupsIn[#groupsIn + 1] = { name = g.name, items = listOf(g) } end
		source(f.name, groupsIn or {})
	end
	searchCache.text, searchCache.at, searchCache.out, searchCache.total = text, now, out, total
	return out, total
end

-- state ----------------------------------------------------------------------------------------------------------
local win
local sel = { nav = nil, sub = 1 }   -- nav: the key of an instance or a collection; sub: the boss or group index
-- 3.2.6: tab: the tab on the right; home: its home page of tiles; raids: the home page shows the raids
sel.tab, sel.home, sel.raids = "gear", true, false
local gridOffset = 0 -- 3.2.6: the tiles scrolled, in pixels (a row cut at the top or bottom shows in part)
local navOffset, subOffset, itemOffset = 0, 0, 0
local sheetPick -- 3.2.10: the Gear Finder sheet's picked slot (openSheetSlot)
local tabCache, tabCacheFor, tabCacheList, tabCacheNav
-- the entries of the tab (the column on the left; the Record tab has no head)
local function tabList()
	if tabCache and tabCacheList == navList and tabCacheFor == sel.tab and tabCacheNav == sel.nav then return tabCache end
	local out = {}
	for _, e in ipairs(navList or {}) do
		if e.tab == sel.tab and not (e.kind == "head" and e.tab == "record") and not (e.quiet and sel.nav ~= e.key) then
			out[#out + 1] = e
		end
	end
	tabCache, tabCacheFor, tabCacheList, tabCacheNav = out, sel.tab, navList, sel.nav
	return out
end
local function isHome() return sel.home and tabDef(sel.tab).grid and true or false end
-- go to a nav entry: its tab, out of the home page
local function goTo(key)
	sel.nav, sel.sub, subOffset, itemOffset = key, 1, 0, 0
	sel.home = false
	for _, e in ipairs(navList or {}) do if e.key == key and e.tab then sel.tab = e.tab end end
	local inst = ns.lootData and ns.lootData.instances[key]
	if inst then sel.raids = tostring(inst.content):find("Raid") ~= nil end
	if ns.db then ns.db.lootWindowSel, ns.db.lootWindowTab, ns.db.lootWindowRaids = key, sel.tab, sel.raids or nil end
end
local allClasses = false
local search = ""
local abilitiesMode = false -- the items column shows the boss's abilities (BossSpells.lua)
local questWhy -- the Quests group is empty because: "questie" (no Questie) or "reading"
local statsWaiting = 0 -- items the stat search (and the Gear finder) still waits for

local function navEntry()
	for _, n in ipairs(navList or {}) do if n.key == sel.nav then return n end end
end
local realsCache
-- 3.2.6 (user: "Add the sets"): the game's name (in your language), with the spec of a per-spec set (Forever's
-- Dungeon Set 2); else our English name (LootForever.lua)
local function setName(id)
	local d = data()
	local var = d and d.setVars and d.setVars[id]
	local fn = C_Item and C_Item.GetItemSetInfo or rawget(_G, "GetItemSetInfo")
	if fn then
		local ok, name = pcall(fn, id)
		if ok and type(name) == "string" and name ~= "" and not isSecret(name) then
			return var and ("%s (%s)"):format(name, var) or name
		end
	end
	return d and d.setNames and d.setNames[id] or ("Set %d"):format(id)
end
local function groups()
	local d = data()
	local n = navEntry()
	if not (d and n) then return {} end
	if n.kind == "inst" then return instGroups(n.key).all end
	if n.kind == "stats" then return STATS end
	if n.kind == "gear" then return GEAR_SLOTS end
	if n.kind == "allsearch" then
		local hits, total = api.lootSearchAll(search)
		local out = { { name = ("All results |cffb8a888%d|r"):format(total) } }
		for _, h in ipairs(hits) do out[#out + 1] = { name = ("%s |cffb8a888%d|r"):format(h.name, h.count), src = h.name } end
		return out
	end
	if n.kind == "history" then
		local out = { { name = "All dungeons", hkey = nil } }
		for _, x in ipairs(api.lootHistoryDungeons and api.lootHistoryDungeons() or {}) do
			out[#out + 1] = { name = ("%s |cffb8a888%d|r"):format(x.name, x.count), hkey = x.key }
		end
		return out
	end
	local mine = faction()
	local out = {}
	if n.kind == "fac" then
		for _, g in ipairs(n.fac.groups) do if not g.side or g.side == mine then out[#out + 1] = g end end
		return out
	end
	local c = d.collections[n.key]
	for _, g in ipairs(c and c.groups or {}) do
		if not g.side or g.side == mine then out[#out + 1] = g end
	end
	return out
end
local function pins()
	if not ns.db then return {} end
	ns.db.lootPins = type(ns.db.lootPins) == "table" and ns.db.lootPins or {}
	return ns.db.lootPins
end
local function statPicks()
	if not ns.db then return {} end
	ns.db.lootStats = type(ns.db.lootStats) == "table" and ns.db.lootStats or {}
	return ns.db.lootStats
end
-- 3.2.8 (user: "Replace the "Search items (everywhere)" searchbar with a searchbar that Searches for items by stat."):
-- typed text to stats: "stam, hit" or "agi crit" or "fire res"; a word matches a stat whose name starts with it (or
-- its short name: ap, sp, mp5, def). The longest run of words that matches one stat wins. { keys }, words not known
local STAT_ALIAS = { ap = "ap", sp = "sp", ["spell power"] = "sp", spell = "sp", mp5 = "mp5", mana = "mp5", def = "def",
	crit = "crit", heal = "heal", res = nil }
local function statOfPhrase(ph)
	if STAT_ALIAS[ph] then return STAT_ALIAS[ph] end
	for _, st in ipairs(STATS) do
		if st.key == ph or st.name:lower():sub(1, #ph) == ph then return st.key end
	end
	return nil
end
function api.lootParseStats(text)
	local words = {}
	for w in (text or ""):lower():gmatch("[^%s,%+/&]+") do if w ~= "and" then words[#words + 1] = w end end
	local keys, unknown, i = {}, {}, 1
	while i <= #words do
		local hit, j = nil, #words
		while j >= i do
			hit = statOfPhrase(table.concat(words, " ", i, j))
			if hit then break end
			j = j - 1
		end
		if hit then
			keys[#keys + 1] = hit
			i = j + 1
		else
			unknown[#unknown + 1] = words[i]
			i = i + 1
		end
	end
	return keys, unknown
end
-- 3.2.6 (user: "Find items by stats is stuck at reading 23 items, and seems laggy."): an item's stats are read once
-- (statKeys[id]: its stat names with a value); an item the game never sends (not in WoW Forever) is not waited for
-- (LootCore.lua api.lootItemMissing)
local statKeys = {}
local function hasStats(id, picked)
	local keys = statKeys[id]
	if not keys then
		local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
		if not fn then return false end
		local info = api.lootItemInfo(id)
		if not info then
			if not (api.lootItemMissing and api.lootItemMissing(id)) then statsWaiting = statsWaiting + 1 end
			return false
		end
		local ok, st = pcall(fn, info.link or ("item:" .. id))
		keys = {}
		if ok and type(st) == "table" then
			for k, v in pairs(st) do
				if type(k) == "string" and (tonumber(v) or 0) > 0 then keys[#keys + 1] = k end
			end
		end
		statKeys[id] = keys
	end
	for _, s in ipairs(picked) do
		local found = false
		for _, k in ipairs(keys) do
			for _, part in ipairs(s.m) do if k:find(part, 1, true) then found = true; break end end
			if found then break end
		end
		if not found then return false end
	end
	return true
end
local statsCache = { at = 0 }

local function matches(id)
	if search == "" then return true end
	local info = api.lootItemInfo(id)
	return info and info.name:lower():find(search, 1, true) ~= nil or false
end
-- the item rows of the selected group: { kind = "item", id, cost, npc } or { kind = "head", text, sub }
local function itemRows()
	local d = data()
	local n = navEntry()
	local g = groups()[sel.sub]
	if not (d and n and g) then return {} end
	local all = {}
	local skip = {}
	local function keep(id)
		-- 3.2.6 "Class only": only what your class can use (your armor type, your weapons; LootExtras.lua)
		if not allClasses and api.lootUsable and not api.lootUsable(id) then return false end
		-- 3.2.8 (user: "Don't show items that aren't available to the users faction. or enchants, gear, quest rewards etc")
		if api.lootItemForMe and not api.lootItemForMe(id) then return false end
		return slotOk(id) and matches(id)
	end
	local function addItem(id, cost, npc, drop)
		if skip[id] or not keep(id) then return end
		all[#all + 1] = { kind = "item", id = id, cost = n.key == "reals" and cost or nil, npc = npc, drop = drop }
	end
	local function head(text, sub) all[#all + 1] = { kind = "head", text = text, sub = sub } end
	if n.kind == "stats" then
		-- every boss of every dungeon (for your level, if that is on) with items that have all the ticked stats
		local picked = {}
		local mine = statPicks()
		local pk = {}
		for _, st in ipairs(STATS) do if mine[st.key] then picked[#picked + 1] = st; pk[#pk + 1] = st.key end end
		if #picked == 0 then statsWaiting = 0; return {} end
		-- (the same list while items still come in: built again once a second at most; when all came, kept)
		local ck = table.concat({ table.concat(pk, ","), myLevel(), tostring(db().lootLevel60), search, tostring(db().lootSlot), tostring(allClasses) }, "|")
		local now = GetTime and GetTime() or 0
		if statsCache.key == ck and (statsCache.waiting == 0 or now - statsCache.at < 1) then
			statsWaiting = statsCache.waiting
			return statsCache.rows
		end
		statsWaiting = 0
		local keys = {}
		for key, e in pairs(d.instances) do if levelOk(key, e) then keys[#keys + 1] = key end end
		table.sort(keys, function(a, b)
			local ea, eb = d.instances[a], d.instances[b]
			local la, lb = ea.lvl and ea.lvl[2] or 99, eb.lvl and eb.lvl[2] or 99
			if la ~= lb then return la < lb end
			return ea.name < eb.name
		end)
		for _, key in ipairs(keys) do
			local e = d.instances[key]
			for _, b in ipairs(e.bosses) do
				local found = {}
				for _, it in ipairs(b.items or {}) do
					if type(it) == "number" and keep(it) and hasStats(it, picked) then found[#found + 1] = it end
				end
				if #found > 0 then
					head(b.name, e.name)
					for _, id in ipairs(found) do all[#all + 1] = { kind = "item", id = id, npc = b.npc, drop = b.drop } end
				end
			end
		end
		statsCache.key, statsCache.at, statsCache.rows, statsCache.waiting = ck, now, all, statsWaiting
		-- (still waiting: drawn again in a second, also if no more items come)
		if statsWaiting > 0 and C_Timer and C_Timer.After and not statsCache.timer then
			statsCache.timer = true
			C_Timer.After(1.1, function() statsCache.timer = nil; if api.lootChanged then api.lootChanged() end end)
		end
		return all
	end
	-- 3.2.6 (user: "Search every dungeon"): the search box's words in every dungeon, raid and collection; the class and
	-- slot filters count, the level filter does not (an item you look for by name always shows)
	if n.kind == "allsearch" then
		local hits = api.lootSearchAll(search)
		local out = {}
		for _, h in ipairs(hits) do
			if not g.src or g.src == h.name then
				for _, grp in ipairs(h.groups) do
					local any = false
					for _, x in ipairs(grp.items) do
						if keep(x.id) then
							if not any then out[#out + 1] = { kind = "head", text = grp.name, sub = h.name }; any = true end
							out[#out + 1] = { kind = "item", id = x.id, npc = x.npc, drop = x.drop, cost = x.cost }
						end
					end
				end
			end
		end
		return out
	end
	-- 3.2.6 (user: "Gear finder"): for the slot picked, the drops better than what you wear (the reward arrows' score,
	-- Rewards.lua api.itemUpgradeGain), from every dungeon and raid (your level filter counts), up to 5 levels above
	-- yours; the best first, 60 at most
	-- 3.2.6 (user: "The gear finder is very laggy. Also it should only show BIS for items that are for that player's
	-- class and spec."): the list is kept 20 seconds (or until your gear, level, search or filters change), it is
	-- always for your class, and it is your spec's best in slot (GearSources.lua api.gearBisFor)
	if n.kind == "gear" and api.gearScopeWanted and api.gearScopeWanted() then
		return api.gearWithView(itemRows)
	end
	if n.kind == "gear" then
		statsWaiting = 0
		local view = api.gearViewing and api.gearViewing()
		local ck = table.concat({ tostring(g.key), myLevel(), search, tostring(api.gearAt60 and api.gearAt60()),
			tostring(view), api.bisGuide and api.bisGuide() or "",
			tostring(api.ourBisSpec and select(2, api.ourBisSpec())), api.gearHideKey and api.gearHideKey() or "" }, "|")
		-- 3.2.10: a sheet slot's enchant button: only what you can put on the item you wear there
		if isHome() and sheetPick and sheetPick.ench then
			local it = sheetPick.cell and sheetPick.cell.item
			local list = enchantRows(g.key, sheetPick.key, it and it.id, true)
			if #list == 0 then
				list = { { kind = "head", text = "No enchants", sub = "nothing on our lists fits the item here" } }
			end
			return list
		end
		local now = GetTime and GetTime() or 0
		if api.levelPicksOn and api.levelPicksOn() then ck = ck .. "|level" end
		if gearCache.key == ck and now - gearCache.at < 20 then return gearCache.rows end
		-- 3.3.3: below level 60: the gear you can get now (LevelPicks.lua)
		if api.levelPicksOn and api.levelPicksOn() then
			local rows, waiting = api.levelRows(GEAR_INV[g.key], matches)
			statsWaiting = statsWaiting + waiting
			if #rows == 0 then rows[1] = { kind = "head", text = "Nothing for this slot yet", sub = "no gear for your level: look again in a few levels" } end
			for _, e in ipairs(enchantRows(g.key)) do rows[#rows + 1] = e end
			if statsWaiting == 0 then gearCache.key, gearCache.at, gearCache.rows = ck, now, rows end
			return rows
		end
		-- 3.2.6 (user: "The gear finder should source upgrades from our bis lists, then our bis alternative lists; not stat
		-- weights."): the slot's best in slot, then its alternatives (GearSources.lua api.gearListFor), in list order, each
		-- with where it comes from; an item above your level says its level
		local inv = GEAR_INV[g.key]
		local locs = {}
		for _, l in ipairs(g.locs or {}) do locs[l] = true end
		local list, from = {}, nil
		if inv and api.gearListFor then list, from = api.gearListFor(inv) end
		if list.reading then statsWaiting = statsWaiting + 1 end
		local rows, heads, nAlt, lost = {}, {}, 0, 0
		for _, x0 in ipairs(list) do
			local x = x0
			-- (3.2.8: a best in slot item the game cannot show you: left out, the next item stands in for it)
			if x.tier == "bis" and ((api.lootItemMissing and api.lootItemMissing(x.id))
				or (not view and api.lootItemForMe and not api.lootItemForMe(x.id))) then
				lost, x = lost + 1, { id = x.id, tier = "skip" }
			end
			local loc = instant(x.id)
			-- (the off hand: a one-hand weapon too, when you can wear one there)
			local fits = not loc or locs[loc] or (inv == 17 and (loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"))
			-- (user: "In the gear finder, only show things available to the player's faction.")
			if fits and (view or not api.lootUsableIn or api.lootUsableIn(x.id, inv)) and matches(x.id)
				and (not api.lootItemForMe or api.lootItemForMe(x.id))
				-- (3.2.10, user: "Items you own should continue to show in the list, just with a completion marker."): an item
				-- you wear or have stays, with the green check (r.owned); it does not stand in for a best in slot item
				and x.tier ~= "skip" and (x.tier == "bis" or nAlt < 12) then
				local mine = not view and api.lootOwned and api.lootOwned(x.id)
				if x.tier ~= "bis" and lost > 0 and not mine then lost, x = lost - 1, { id = x.id, tier = "bis", standIn = true } end
				if not heads[x.tier] then
					heads[x.tier] = true
					local who = view and (select(2, api.ourBisSpec()) .. " " .. api.lootClassName(view)) or "your spec"
					rows[#rows + 1] = x.tier == "bis" and { kind = "head", text = "Best in slot for " .. who, sub = from or "pre-raid list" }
						or { kind = "head", text = "Alternatives", sub = ((from and from:find(" list$") and from ~= "pre-raid list" and from ~= "level-60 list")
							and (from:gsub(" list$", "") .. " list for ") or "our pre-raid list for ") .. who }
				end
				if x.tier == "alt" then nAlt = nAlt + 1 end
				local info = api.lootItemInfo(x.id)
				if not info then statsWaiting = statsWaiting + 1 end
				local where = api.gearWhere and api.gearWhere(x.id) or ""
				local need = info and info.minLevel or 0
				if need > myLevel() and not view then where = ("|cffff7060Level %d|r  %s"):format(need, where) end
				local src = api.lootSources and api.lootSources(x.id)
				src = src and src[1]
				-- 3.2.8 (user: "It should say classifiers to the right of item names, for example "Great""): the guide's word
				local w = not x.standIn and api.ourBisRank and api.ourBisRank(x.id) or nil
				local rank = x.tier == "bis" and ("|cffe8c860%s|r"):format(w or "BiS") or w and ("|cff9fc0e0%s|r"):format(w) or nil
				rows[#rows + 1] = { kind = "item", id = x.id, npc = src and src.npc, rank = rank, note = ("|cff9d9d9d%s|r"):format(where),
					step = w or x.tier == "bis" and "BiS" or "Alternative", where = api.gearWhere and api.gearWhere(x.id) or "",
					sfx = api.ourBisSuffix and api.ourBisSuffix(x.id) }
			end
		end
		if #rows == 0 then
			rows[1] = { kind = "head", text = "No list for this slot", sub = api.ourBisSpec and select(2, api.ourBisSpec()) == nil
				and "pick a spec (top right): the lists are per spec" or "nothing on our lists for your class here" }
		end
		for _, e in ipairs(enchantRows(g.key)) do rows[#rows + 1] = e end
		if statsWaiting == 0 then gearCache.key, gearCache.at, gearCache.rows = ck, now, rows end
		return rows
	end
	-- 3.2.6 (user: "history"): the boss drops seen in your runs (LootHistory.lua), newest first, 300 at most
	if n.kind == "history" then
		local rowsOut = {}
		for _, x in ipairs(api.lootHistory and api.lootHistory(g.hkey) or {}) do
			if #rowsOut >= 300 then break end
			if keep(x.id) then
				local when = date and date("%d %b", x.at or 0) or ""
				local who = x.mine and "  |cff5fd068you got it|r" or x.won and ("  |cffe8c860won by %s|r"):format(x.won) or ""
				rowsOut[#rowsOut + 1] = { kind = "item", id = x.id, npc = x.npc, hist = x,
					note = ("|cff9d9d9d%s, %s%s, %s|r%s"):format(tostring(x.boss), g.hkey and "" or (tostring(x.dn) .. ", "), when,
						(tostring(x.char):match("^([^%-]+)") or "?"), who) }
			end
		end
		return rowsOut
	end
	-- 3.2.6: a dungeon's quests: a heading per chain, a row per quest (done, in your log, what you need first)
	if g.pseudo == "quests" then
		local chains, why
		if api.dungeonQuestChains then chains, why = api.dungeonQuestChains(g.area, g.inst) else why = "questie" end
		if not chains then
			questWhy = why
			return {}
		end
		questWhy = nil
		local out = {}
		for _, c in ipairs(chains) do
			if #c > 1 then
				local nDone = 0
				for _, id in ipairs(c) do if api.guideQuestDone and api.guideQuestDone(id) then nDone = nDone + 1 end end
				local last = api.dungeonQuestInfo(c[#c])
				out[#out + 1] = { kind = "head", text = last.name, sub = ("%d steps, %d done"):format(#c, nDone) }
			end
			for _, id in ipairs(c) do
				local q = api.dungeonQuestInfo(id)
				if search == "" or q.name:lower():find(search, 1, true) then out[#out + 1] = { kind = "quest", q = q } end
			end
		end
		return out
	end
	-- pinned items of this dungeon first (Alt-click), on its every page
	if n.kind == "inst" then
		local pinned, inInst = pins(), {}
		for _, b in ipairs(d.instances[n.key].bosses) do
			for _, it in ipairs(b.items or {}) do
				if type(it) == "number" and pinned[it] and not inInst[it] then inInst[it] = b.npc or true end
			end
		end
		local list = {}
		for id, npc in pairs(inInst) do list[#list + 1] = { id = id, npc = type(npc) == "number" and npc or nil } end
		table.sort(list, function(a, b) return a.id < b.id end)
		local any = false
		for _, x in ipairs(list) do
			if keep(x.id) then
				if not any then head("Pinned", "Alt-click an item to pin or unpin it"); any = true end
				all[#all + 1] = { kind = "item", id = x.id, npc = x.npc, pinned = true }
			end
			skip[x.id] = true
		end
	end
	if g.crates then
		-- a crate, then what fills it (any one bundle), with the count
		for _, c in ipairs(g.crates) do
			head(c.name, ("+%d Merchant's Favor. Any one bundle fills it."):format(c.favor or 0))
			addItem(c.id)
			for _, b in ipairs(c.bundles or {}) do
				if not skip[b[1]] and keep(b[1]) then all[#all + 1] = { kind = "item", id = b[1], count = b[2] } end
			end
		end
	elseif g.recipes then
		for _, r in ipairs(g.recipes) do
			if keep(r.ri) then all[#all + 1] = { kind = "item", id = r.ri, note = ("|cff9d9d9dskill %d|r"):format(r.req or 0) } end
		end
	elseif g.sets then
		local setsTable = n.key:find("^pvp") and d.pvpSets or d.sets
		for _, sid in ipairs(g.sets) do
			local set = setsTable[sid] or d.sets[sid]
			if set and (allClasses or api.lootSetForMe(set, sid)) then
				local have = 0
				for _, id in ipairs(set) do if api.lootOwned(id) then have = have + 1 end end
				head(setName(sid), ("%d/%d"):format(have, #set))
				for _, id in ipairs(set) do addItem(id) end
			end
		end
	else
		for _, it in ipairs(g.items or {}) do
			if type(it) == "number" then addItem(it, nil, g.npc, g.drop)
			elseif it[1] == "h" then head(it[2])
			else addItem(it[1], it[2], g.npc, g.drop) end
		end
	end
	-- a heading with no item under it (all filtered out) is left out
	local out = {}
	for i, e in ipairs(all) do
		local nextE = all[i + 1]
		if e.kind == "item" or (nextE and nextE.kind == "item") then out[#out + 1] = e end
	end
	return out
end

-- drawing --------------------------------------------------------------------------------------------------------
local kit
-- 3.2.6 (user: "Tooltips should open smaller and to the top-right of the cursor. They should not collide eachother."):
-- the loot journal's tooltips are 80 % size (user: "Make the item & compare tooltips smaller by 80%. Open more to the
-- top-right corner.") with their bottom-left corner 24 px up and right of the cursor; the compare tooltips get the
-- same size, so they sit beside it (at another size the game's compare tooltips overlap it). Back to full size when
-- the tooltip hides.
local TIP_SCALE = 0.8
local tipScaled = false
local function compareTips() return { rawget(_G, "GameTooltip"), rawget(_G, "ShoppingTooltip1"), rawget(_G, "ShoppingTooltip2") } end
local function restoreTips()
	if not tipScaled then return end
	tipScaled = false
	for _, t in ipairs(compareTips()) do if type(t) == "table" and t.SetScale then pcall(t.SetScale, t, 1) end end
end
function api.lootTipOwner(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT", 24, 24)
	for _, t in ipairs(compareTips()) do if type(t) == "table" and t.SetScale then pcall(t.SetScale, t, TIP_SCALE) end end
	tipScaled = true
end
if type(GameTooltip) == "table" and GameTooltip.HookScript then pcall(GameTooltip.HookScript, GameTooltip, "OnHide", restoreTips) end
-- Shift pressed or let go over an item of the loot journal: its compare tooltips open or close
do
	local mod = CreateFrame("Frame")
	pcall(mod.RegisterEvent, mod, "MODIFIER_STATE_CHANGED")
	mod:SetScript("OnEvent", function(_, _, key, down)
		if not tipScaled or type(key) ~= "string" or not key:find("SHIFT") then return end
		local owner = GameTooltip.GetOwner and GameTooltip:GetOwner()
		if not (type(owner) == "table" and type(owner.id) == "number" and GameTooltip:IsShown()) then return end
		if down == 1 and GameTooltip_ShowCompareItem then pcall(GameTooltip_ShowCompareItem, GameTooltip)
		elseif down ~= 1 then
			for _, t in ipairs({ rawget(_G, "ShoppingTooltip1"), rawget(_G, "ShoppingTooltip2") }) do if t then t:Hide() end end
		end
	end)
	-- 3.2.6 (user: "Compare tooltip should only be showed if shift is held."): the game opens them by itself when
	-- its "always compare items" option is on; over the loot journal they close again unless Shift is down
	for _, name in ipairs({ "ShoppingTooltip1", "ShoppingTooltip2" }) do
		local t = rawget(_G, name)
		if type(t) == "table" and t.HookScript then
			pcall(t.HookScript, t, "OnShow", function(self)
				if tipScaled and not (IsShiftKeyDown and IsShiftKeyDown()) then self:Hide() end
			end)
		end
	end
end
api.lootTipScaled = function() return tipScaled end -- (tests)
local function makeText(parent, template, size, colour)
	local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
	if size then local f, _, fl = fs:GetFont(); if f then fs:SetFont(f, size, fl) end end
	if colour then fs:SetTextColor(colour[1], colour[2], colour[3]) end
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end
local function column(parent, x, w, rowH)
	local col = CreateFrame("Frame", nil, parent)
	col:SetPoint("TOPLEFT", x, -TOP)
	col:SetPoint("BOTTOMLEFT", x, 34)
	col:SetWidth(w)
	col.rows, col.rowH = {}, rowH
	col:EnableMouseWheel(true)
	-- the bar showing where in the list you are
	col.bar = col:CreateTexture(nil, "OVERLAY")
	col.bar:SetWidth(3)
	col.bar:SetColorTexture(0.541, 0.416, 0.184, 0.8)
	return col
end
local function visible(col) return math.max(math.floor((col:GetHeight() or 400) / col.rowH), 1) end
local shownRows = setmetatable({}, { __mode = "k" }) -- [column] = rows drawn (the item list's rows are not all one height)
local function scrollBar(col, offset, total)
	local n = shownRows[col] or visible(col)
	if total <= n then col.bar:Hide() return end
	local h = col:GetHeight() or 400
	local barH = math.max(h * n / total, 16)
	col.bar:ClearAllPoints()
	col.bar:SetPoint("TOPRIGHT", col, "TOPRIGHT", 0, -(h - barH) * offset / (total - n))
	col.bar:SetHeight(barH)
	col.bar:Show()
end

local refresh
local function navRow(col, i)
	local r = col.rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, col)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", -6, -(i - 1) * ROW_H)
	r.sel = r:CreateTexture(nil, "BACKGROUND")
	r.sel:SetAllPoints()
	r.sel:SetColorTexture(0.17, 0.13, 0.07, 1)
	r.mark = r:CreateTexture(nil, "ARTWORK")
	r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT")
	r.mark:SetWidth(2)
	r.mark:SetColorTexture(0.941, 0.753, 0.376, 1)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 0.9, 0.6, 0.08)
	r.text = makeText(r, "GameFontHighlightSmall", 12)
	r.text:SetPoint("LEFT", 8, 0)
	r.text:SetPoint("RIGHT", -18, 0)
	r.icon = r:CreateTexture(nil, "OVERLAY")
	r.icon:SetSize(14, 14)
	r.icon:SetPoint("RIGHT", -2, 0)
	r:SetScript("OnClick", function(self) if self.entry and col.pick then col.pick(self.entry); refresh() end end)
	col.rows[i] = r
	return r
end

local function drawNav()
	local col = win.nav
	local n = visible(col)
	local list = tabList() -- 3.2.6: only the tab's entries
	navOffset = math.max(math.min(navOffset, #list - n), 0)
	for i = 1, n do
		local r = navRow(col, i)
		local e = list[i + navOffset]
		if e then
			r.entry = e
			r.icon:Hide()
			if e.kind == "head" then
				r.text:SetText("|cfff0c060" .. e.text .. "|r")
				r.text:SetPoint("LEFT", 4, 0)
				r.sel:Hide(); r.mark:Hide()
				r:EnableMouse(false)
			else
				r.text:SetPoint("LEFT", 12, 0)
				r.text:SetText((e.pre or "") .. e.text)
				local on = e.key == sel.nav
				r.sel:SetShown(on); r.mark:SetShown(on)
				r:EnableMouse(true)
				-- the instance you are in
				local here = api.lootHere and api.lootHere()
				if here and e.key == here then
					r.icon:SetTexture("Interface\\COMMON\\Indicator-Green")
					r.icon:Show()
				end
			end
			r:Show()
		else
			r:Hide()
		end
	end
	for i = n + 1, #col.rows do col.rows[i]:Hide() end
	scrollBar(col, navOffset, #list)
end

-- the groups (bosses); col: win.sub, or win.nav for a dungeon (3.2.6: the boss list on the left)
local function drawSub(col)
	col = col or win.sub
	local list = groups()
	local n = visible(col)
	subOffset = math.max(math.min(subOffset, #list - n), 0)
	local nav = navEntry()
	for i = 1, n do
		local r = navRow(col, i)
		local idx = i + subOffset
		local g = list[idx]
		if g and g.head then
			-- 3.2.6: a heading (a class, an armor type): not a group you can pick
			r.entry = nil
			r.text:SetPoint("LEFT", 6, 0)
			r.icon:Hide()
			r.text:SetText("|cfff0c060" .. g.name .. "|r")
			r.sel:Hide(); r.mark:Hide()
			r:EnableMouse(false)
			r:Show()
		elseif g then
			r.entry = { kind = "sub", index = idx }
			r.text:SetPoint("LEFT", g.parent and 16 or 8, 0)
			local name = g.name
			r.icon:Hide()
			if nav and nav.kind == "inst" then
				local dead = api.lootHere and api.lootHere() == nav.key and api.dungeonRunKilled and api.dungeonRunKilled(g.name, g.npc)
				-- 3.2.6: summoned and event bosses (BossNotes.lua)
				local note = api.bossNote and api.bossNote(g)
				if note then name = name .. (note.event and " |cff9d9d9d(event)|r" or " |cffb085ff(summoned)|r") end
				if g.rare then name = name .. " |TInterface\\AddOns\\" .. ADDON .. "\\Textures\\SilverStar:12|t" end
				if dead then name = "|cff8a7d64" .. name .. "|r"; r.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); r.icon:Show() end
			end
			if g.pseudo or g.other then name = "|cffb8a888" .. name .. "|r" end
			if nav and nav.kind == "stats" then
				if statPicks()[g.key] then r.icon:SetTexture("Interface\\Buttons\\UI-CheckBox-Check"); r.icon:Show() end
			elseif nav and nav.kind == "fac" and g.standing then
				local mine = api.lootFactionStanding and api.lootFactionStanding(nav.fac.id, nav.fac.name)
				if mine and mine >= g.standing then r.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready"); r.icon:Show() end
			end
			r.text:SetText(name)
			local on = idx == sel.sub and not (nav and nav.kind == "stats")
			r.sel:SetShown(on); r.mark:SetShown(on)
			r:EnableMouse(true)
			r:Show()
		else
			r:Hide()
		end
	end
	for i = n + 1, #col.rows do col.rows[i]:Hide() end
	scrollBar(col, subOffset, #list)
end

-- the favourite star of an item row or card (r.id)
function G.makeStar(r, size)
	local star = CreateFrame("Button", nil, r)
	star:SetSize(size, size)
	star.t = star:CreateTexture(nil, "OVERLAY")
	star.t:SetAllPoints()
	star.t:SetTexture("Interface\\Common\\FavoritesIcon")
	star:SetScript("OnClick", function() if r.id then api.lootSetFav(r.id, not api.lootFav(r.id)) end end)
	star:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText(api.lootFav(r.id) and "Favourite" or "Not a favourite")
		GameTooltip:AddLine("Click: favourite or not. Favourites show on the dungeon card as \"Loot you want\".", 0.56, 0.75, 0.94, true)
		GameTooltip:Show()
	end)
	star:SetScript("OnLeave", function() GameTooltip:Hide() end)
	function star.Mark(self, fav)
		self.t:SetDesaturated(not fav)
		self.t:SetAlpha(fav and 1 or 0.35)
	end
	return star
end
-- an item row's tooltip and clicks (r.id, r.quest, r.ability, r.enchant, r.hist, r.sfx, r.upGain)
function G.wireRow(r)
	r:SetScript("OnEnter", function(self)
		if type(self.quest) == "table" then
			local q = self.quest
			self.ftpTip = true; api.lootTipOwner(self)
			GameTooltip:SetText(q.name, 1, 0.82, 0)
			if q.level > 0 then GameTooltip:AddLine(("Level %d"):format(q.level), 0.75, 0.75, 0.75) end
			if q.giver then GameTooltip:AddLine(("Starts at: %s%s"):format(q.giver, q.zone and (", " .. q.zone) or ""), 1, 1, 1, true) end
			if q.objective then GameTooltip:AddLine(q.objective, 1, 1, 1, true) end
			if q.turnin then GameTooltip:AddLine("Ends at: " .. q.turnin, 0.8, 0.8, 0.8, true) end
			if q.xp then GameTooltip:AddLine(("%d XP"):format(q.xp), 0.6, 0.6, 1) end
			if q.inside then GameTooltip:AddLine("Starts inside the dungeon", 0.75, 0.75, 0.75) end
			if q.warning then GameTooltip:AddLine(q.warning, 1, 0.4, 0.3, true) end
			for _, nm in ipairs(q.needs or {}) do GameTooltip:AddLine("Needs first: " .. nm, 1, 0.53, 0.4, true) end
			GameTooltip:AddLine(q.done and "Done" or q.inLog and "In your log" or "Not taken yet", 0.3, 0.9, 0.3)
			if q.map and not q.done then GameTooltip:AddLine("Click: a waypoint to where it starts", 0.56, 0.75, 0.94) end
			GameTooltip:Show()
			return
		end
		if type(self.ability) == "table" then
			local a = self.ability
			self.ftpTip = true; api.lootTipOwner(self)
			GameTooltip:SetText(a.name, 1, 0.82, 0)
			if a.tags then GameTooltip:AddLine(a.tags, 0.6, 0.8, 1) end
			if a.cast then GameTooltip:AddLine(a.cast, 0.75, 0.75, 0.75) end
			if type(a.desc) == "string" then GameTooltip:AddLine(a.desc, 1, 1, 1, true) end
			if a.id then GameTooltip:AddLine("Click with chat open: link it", 0.56, 0.75, 0.94) end
			GameTooltip:Show()
			return
		end
		if type(self.enchant) == "table" then
			local o = self.enchant
			self.ftpTip = true; api.lootTipOwner(self)
			if o.i then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. o.i)
			elseif o.s and GameTooltip.SetSpellByID then pcall(GameTooltip.SetSpellByID, GameTooltip, o.s)
			else GameTooltip:SetText(o.n, 1, 0.82, 0) end
			GameTooltip:AddLine(o.p and ("%s, skill %d"):format(o.p, o.req or 0) or o.src or "", 0.85, 0.85, 0.85)
			local hint = G.pickHint(self)
			if hint then GameTooltip:AddLine(hint, 0.56, 0.75, 0.94, true) end
			GameTooltip:Show()
			return
		end
		if not self.id then return end
		self.ftpTip = true; api.lootTipOwner(self)
		if self.sfx then pcall(GameTooltip.SetHyperlink, GameTooltip, api.lootSuffixLink(self.id, self.sfx))
		elseif GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
		else pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.id) end
		GameTooltip:AddLine(" ")
		if type(self.upGain) == "number" then GameTooltip:AddLine(("Upgrade for you (+%d)"):format(math.floor(self.upGain + 0.5)), 0.3, 1, 0.3) end
		-- 3.2.6: how often you saw it drop (LootHistory.lua)
		local seenN, last, got = 0, nil, 0
		if api.lootHistoryCount then seenN, last, got = api.lootHistoryCount(self.id) end
		if seenN > 0 then
			GameTooltip:AddLine(("Seen drop: %d time%s, last %s%s"):format(seenN, seenN == 1 and "" or "s",
				date and date("%d %b", last or 0) or "?", got > 0 and (", you got it %d"):format(got) or ""), 0.85, 0.85, 0.85)
		end
		-- 3.2.6: the vendor's price (VendorCosts.lua)
		local costLines = api.vendorCostLines and api.vendorCostLines(self.id)
		if costLines then
			for i, l in ipairs(costLines) do GameTooltip:AddLine(l, i == 1 and 0.91 or 0.85, i == 1 and 0.78 or 0.85, i == 1 and 0.38 or 0.85) end
		else
			local nav = navEntry()
			if nav and (nav.kind == "fac" or (nav.key or ""):find("^pvp")) then
				GameTooltip:AddLine("Price: open its vendor once (any character) to see it here.", 0.6, 0.6, 0.6, true)
			end
		end
		-- 3.2.6 (user: "Loot history tooltip should show party rolls, and who won the item.")
		local h = self.hist
		if type(h) == "table" and (h.rolls or h.won) then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Rolls", 1, 0.82, 0)
			local KIND = { need = "|cff5fd068Need|r", greed = "|cffe8c860Greed|r", de = "|cffb085ffDisenchant|r", pass = "|cff9d9d9dPass|r" }
			local list = {}
			for _, x in ipairs(h.rolls or {}) do list[#list + 1] = x end
			table.sort(list, function(a, b) return (a.r or -1) > (b.r or -1) end)
			for _, x in ipairs(list) do
				GameTooltip:AddDoubleLine(tostring(x.p) .. (h.won == x.p and "  |cff5fd068(won)|r" or ""),
					(KIND[x.k] or tostring(x.k)) .. (x.r and ("  %d"):format(x.r) or ""), 0.9, 0.9, 0.9, 0.9, 0.9, 0.9)
			end
			if h.won then GameTooltip:AddLine(("Won by %s"):format(h.won), 0.37, 0.82, 0.41) end
		end
		local hint = G.pickHint(self)
		if hint then GameTooltip:AddLine(hint, 0.37, 0.82, 0.41, true) end
		GameTooltip:AddLine("Click with chat open: link it. Ctrl-click: try it on. Right-click: favourite. Alt-click: pin it.", 0.56, 0.75, 0.94, true)
		GameTooltip:Show()
		-- (user: "Compare will only open if shift is held."): compare with your gear only while Shift is down
		if IsShiftKeyDown and IsShiftKeyDown() and GameTooltip_ShowCompareItem then pcall(GameTooltip_ShowCompareItem, GameTooltip) end
	end)
	r:SetScript("OnLeave", function()
		GameTooltip:Hide()
		for _, t in ipairs({ rawget(_G, "ShoppingTooltip1"), rawget(_G, "ShoppingTooltip2") }) do if t then t:Hide() end end
	end)
	r:SetScript("OnClick", function(self, button)
		if type(self.quest) == "table" then
			local q = self.quest
			if q.map and not q.done and api.guideWaypoint then api.guideWaypoint(q.map, q.x, q.y, q.giver or q.name) end
			return
		end
		if type(self.ability) == "table" then
			if not self.ability.id then return end
			local fn = (C_Spell and C_Spell.GetSpellLink) or rawget(_G, "GetSpellLink")
			local ok, link = pcall(fn or function() end, self.ability.id)
			local edit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
			if ok and link and edit and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
			return
		end
		if type(self.enchant) == "table" and button ~= "RightButton" and G.pickHint(self) then G.choose(self) return end
		if not self.id then return end
		if button == "RightButton" then api.lootSetFav(self.id, not api.lootFav(self.id)) return end
		if IsAltKeyDown and IsAltKeyDown() then
			pins()[self.id] = not pins()[self.id] or nil
			refresh()
			return
		end
		local info = api.lootItemInfo(self.id)
		local link = info and info.link
		if not link then return end
		if IsControlKeyDown() and DressUpItemLink then DressUpItemLink(link) return end
		if IsModifiedClick and HandleModifiedItemClick and IsShiftKeyDown() and HandleModifiedItemClick(link) then return end
		local edit = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
		if edit and ChatEdit_InsertLink then ChatEdit_InsertLink(link)
		elseif not (IsShiftKeyDown and IsShiftKeyDown()) and not IsControlKeyDown() and G.pickHint(self) then G.choose(self) end
	end)
end
-- 3.3.4 (user: "Let the player select gear to show instead within the list."): a click on a row of the picked slot's list
-- puts it on the sheet; again: back to the automatic choice (GearPicks.lua). What a click on row r does, in words; nil:
-- the row is not in a slot's list
function G.isPicked(r)
	local c = sheetPick and sheetPick.cell
	if not (c and api.gearPick) then return false end
	if type(r.enchant) == "table" then
		local o = api.gearEnchPick(sheetPick.key)
		return o ~= nil and api.gearEnchSame(o, r.enchant)
	end
	return r.id ~= nil and r.id ~= false and api.gearPick(c.key, c.place) == r.id
end
function G.pickHint(r)
	local c = sheetPick and sheetPick.cell
	if not (c and api.gearPick and sel.tab == "gear" and isHome()) then return nil end
	if type(r.enchant) == "table" then return G.isPicked(r) and "Click: back to the automatic enchant" or "Click: use this enchant for this slot" end
	if not r.id then return nil end
	if G.isPicked(r) then return "Click: back to the automatic choice" end
	-- (the sheet shows it already)
	if c.item and c.item.id == r.id then return nil end
	return "Click: show it on your sheet"
end
function G.choose(r)
	local c = sheetPick.cell
	local on = not G.isPicked(r)
	if type(r.enchant) == "table" then api.gearEnchPickSet(sheetPick.key, on and r.enchant or nil)
	else api.gearPickSet(c.key, c.place, on and r.id or nil) end
	GameTooltip:Hide()
	refresh()
end
local function itemRow(col, i)
	local r = col.rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, col)
	r:SetHeight(ITEM_H)
	r:SetPoint("TOPLEFT", 0, -(i - 1) * ITEM_H)
	r:SetPoint("TOPRIGHT", -6, -(i - 1) * ITEM_H)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.line = r:CreateTexture(nil, "BACKGROUND")
	r.line:SetPoint("BOTTOMLEFT"); r.line:SetPoint("BOTTOMRIGHT")
	r.line:SetHeight(1)
	r.line:SetColorTexture(0.165, 0.125, 0.078, 1)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 0.9, 0.6, 0.07)
	r.iconBorder = r:CreateTexture(nil, "ARTWORK")
	r.iconBorder:SetSize(28, 28)
	r.iconBorder:SetPoint("LEFT", 4, 0)
	r.iconBorder:SetAlpha(0) -- 3.3.4 (user): no square behind the picture; the name has the quality colour
	r.icon = r:CreateTexture(nil, "OVERLAY")
	r.icon:SetSize(26, 26)
	r.icon:SetPoint("CENTER", r.iconBorder)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = makeText(r, "GameFontHighlight", 13)
	r.name:SetPoint("TOPLEFT", 40, -3)
	r.name:SetPoint("RIGHT", -150, 0)
	-- 3.2.10 (user: "Wordwrap to avoid ..."): the name wraps too (two lines at most); the row grows with it
	r.name:SetWordWrap(true)
	r.name:SetJustifyV("TOP")
	if r.name.SetMaxLines then pcall(r.name.SetMaxLines, r.name, 2) end
	-- 3.2.6 (user: "Wordwrap so it never cuts off in gearfinder"): the second line wraps; the row grows with it
	-- (drawItems sets its width and the row's height)
	r.kind = makeText(r, "GameFontHighlightSmall", 11, { 0.6, 0.55, 0.45 })
	r.kind:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
	r.kind:SetJustifyH("LEFT")
	r.kind:SetJustifyV("TOP")
	r.kind:SetWordWrap(true)
	r.extra = makeText(r, "GameFontHighlightSmall", 12, { 0.85, 0.8, 0.7 })
	r.extra:SetJustifyH("RIGHT")
	r.extra:SetPoint("RIGHT", -64, 0)
	r.extra:SetWidth(78)
	r.extra:SetWordWrap(false)
	r.tag = makeText(r, "GameFontHighlightSmall", 11)
	r.tag:SetJustifyH("RIGHT")
	r.tag:SetPoint("RIGHT", -28, 0)
	r.owned = r:CreateTexture(nil, "OVERLAY")
	r.owned:SetSize(14, 14)
	r.owned:SetPoint("RIGHT", -112, 0)
	r.owned:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	r.pin = r:CreateTexture(nil, "OVERLAY")
	r.pin:SetSize(12, 12)
	r.pin:SetPoint("TOPLEFT", r.iconBorder, "TOPLEFT", -3, 3)
	-- 3.2.6 (user: "Upgrade arrows in the loot journal"): the green arrow of the quest rewards (Rewards.lua), bottom left
	-- of the icon, on an item better than what you wear
	r.up = r:CreateTexture(nil, "OVERLAY")
	r.up:SetSize(16, 16)
	r.up:SetPoint("BOTTOMLEFT", r.iconBorder, "BOTTOMLEFT", -4, -3)
	r.up:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
	r.up:SetTexCoord(0, 1, 1, 0) -- pointing up
	r.up:Hide()
	r.pin:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
	r.star = G.makeStar(r, 18)
	r.star:SetPoint("RIGHT", -4, 0)
	-- a set's name
	r.headText = makeText(r, "GameFontNormal", 13, { 0.941, 0.753, 0.376 })
	r.headText:SetPoint("BOTTOMLEFT", 6, 5)
	r.headSub = makeText(r, "GameFontHighlightSmall", 11, { 0.6, 0.55, 0.45 })
	r.headSub:SetPoint("LEFT", r.headText, "RIGHT", 8, 0)
	G.wireRow(r)
	col.rows[i] = r
	return r
end

local realIcon
-- 3.2.6: a short price: "12g 30s", "45s 10c", "8c"
function api.lootShortCoins(c)
	c = math.floor(tonumber(c) or 0)
	local g, si, co = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	if g > 0 then return si > 0 and ("%dg %ds"):format(g, si) or ("%dg"):format(g) end
	if si > 0 then return co > 0 and ("%ds %dc"):format(si, co) or ("%ds"):format(si) end
	return ("%dc"):format(co)
end
local function currencyIcon()
	if realIcon ~= nil then return realIcon end
	realIcon = false
	local fn = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
	local ok, info = pcall(fn or function() end, REAL_CURRENCY)
	if ok and type(info) == "table" and info.iconFileID then realIcon = info.iconFileID end
	return realIcon
end
local function realsHave()
	local fn = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
	local ok, info = pcall(fn or function() end, REAL_CURRENCY)
	if ok and type(info) == "table" and type(info.quantity) == "number" and not isSecret(info.quantity) then return info.quantity end
	return nil
end

local function bossAbilityRows()
	local n = navEntry()
	local g = groups()[sel.sub]
	if not (n and n.kind == "inst" and g and api.bossAbilities) then return nil end
	local list = api.bossAbilities(g.npc, g.name)
	if not list then return nil end
	local out = {}
	for _, a in ipairs(list) do out[#out + 1] = { kind = "ability", a = a } end
	return out
end
-- 3.2.6 (user: "In boss list old place, show the abilities"): the middle column of a dungeon: the boss's abilities
local abilOffset = 0
local rows = {}
-- 3.2.6 (user: "Add a filter dropdown to left of the Slot dropdown. Sort by upgrade, level, cost, reverse order
-- checkbox."): the items under each heading sorted (db.lootSort: "upgrade" best first, "level" required level low
-- first, "cost" cheapest first; db.lootSortRev: the other way round). An item with no value goes last.
local SORTS = { { "", "Sort: list order" }, { "upgrade", "Sort: upgrade" }, { "level", "Sort: level" }, { "cost", "Sort: cost" } }
local function sortValue(how, e)
	local info = api.lootItemInfo(e.id)
	if how == "upgrade" then
		local gain = e.gain
		if not gain and info and api.itemUpgradeGain then gain = api.itemUpgradeGain(info.link or ("item:" .. e.id)) end
		return type(gain) == "number" and -gain or nil
	elseif how == "level" then
		return info and ((info.minLevel or 0) * 1000 + (info.ilvl or 0)) or nil
	elseif how == "cost" then
		return e.cost or (api.vendorCostValue and api.vendorCostValue(e.id)) or (api.auctionPrice and api.auctionPrice(e.id)) or nil
	end
end
local function sortRows(list)
	local how = db().lootSort
	if not how or how == "" then return list end
	local rev = db().lootSortRev == true
	local out, seg = {}, {}
	local function flush()
		local vals = {}
		for i, e in ipairs(seg) do vals[e] = sortValue(how, e) or false; e._i = i end
		table.sort(seg, function(a, b)
			local va, vb = vals[a], vals[b]
			if va and vb and va ~= vb then if rev then return va > vb end return va < vb end
			if va and not vb then return true end
			if vb and not va then return false end
			return a._i < b._i
		end)
		for _, e in ipairs(seg) do out[#out + 1] = e end
		seg = {}
	end
	for _, e in ipairs(list) do
		if e.kind == "item" and e.id then seg[#seg + 1] = e else flush(); out[#out + 1] = e end
	end
	flush()
	return out
end
api.lootSortRows = sortRows -- (tests)
local function drawItems()
	local col = win.items
	for _, r in ipairs(type(rawget(col, "trail")) == "table" and col.trail or {}) do r:Hide() end
	rows = abilitiesMode and bossAbilityRows() or sortRows(itemRows())
	itemOffset = math.max(math.min(itemOffset, #rows - 1), 0)
	local colH = col:GetHeight() or 400
	if colH < 60 then colH = 400 end
	local textW = math.max(math.floor((col:GetWidth() or 500) - 6 - 40 - 150), 80)
	-- 3.2.6 (user: "Wordwrap so it never cuts off"): rows as tall as their text; as many as fit the column
	local function fill()
	local y, i = 0, 0
	while true do
		local e = rows[i + 1 + itemOffset]
		if not e or y >= colH - 4 then break end
		i = i + 1
		local r = itemRow(col, i)
		r.ability, r.quest, r.hist, r.enchant = nil, false, nil, nil
		if e.kind == "ability" then
			r.id, r.ability = nil, e.a
			r.headText:Hide(); r.headSub:Hide()
			for _, k in ipairs({ "owned", "star", "pin", "tag" }) do r[k]:Hide() end
			local tex = e.a.icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
			if api.softIcon then api.softIcon(r.icon, tex) else r.icon:SetTexture(tex) end
			r.iconBorder:SetColorTexture(0.541, 0.416, 0.184, 0.9)
			r.name:SetText("|cffffd100" .. e.a.name .. "|r")
			r.up:Hide()
			r.kind:SetText(type(e.a.desc) == "string" and e.a.desc or "")
			r.extra:SetText(type(e.a.cast) == "string" and e.a.cast or "")
			for _, k in ipairs({ "icon", "iconBorder", "name", "kind", "extra" }) do r[k]:Show() end
			r:Show()
		elseif e.kind == "enchant" then
			local o = e.o
			r.id, r.enchant = nil, o
			r.headText:Hide(); r.headSub:Hide()
			for _, k in ipairs({ "owned", "star", "pin", "tag" }) do r[k]:Hide() end
			r.up:Hide()
			local icon = o.i and itemIcon(o.i)
			if not icon and o.s then
				local fn = (C_Spell and C_Spell.GetSpellTexture) or rawget(_G, "GetSpellTexture")
				local ok, ic = pcall(fn or function() end, o.s)
				if ok and ic and not isSecret(ic) then icon = ic end
			end
			local tex = icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Heal"
			if api.softIcon then api.softIcon(r.icon, tex) else r.icon:SetTexture(tex) end
			r.iconBorder:SetColorTexture(0.541, 0.416, 0.184, 0.9)
			r.name:SetText("|cff5fd0ff" .. o.n .. "|r" .. (e.worn and "  |cff5fd068(on your item)|r" or ""))
			-- 3.2.6 (user: "Text is overlapping on enchants"): where it comes from goes on the wrapped line
			local from = o.p and ("%s %d"):format(o.p, o.req or 0) or (o.src or "")
			r.kind:SetText((e.label and ("|cffe8c860%s|r  "):format(e.label) or "") .. e.text .. (e.score and e.score > 0 and ("  |cff5fd068+%d|r"):format(math.floor(e.score + 0.5)) or "")
				.. (from ~= "" and ("  |cff9d9d9d%s|r"):format(from) or ""))
			r.extra:SetText("")
			for _, k in ipairs({ "icon", "iconBorder", "name", "kind", "extra" }) do r[k]:Show() end
			r:Show()
		elseif e.kind == "quest" then
			local q = e.q
			r.id, r.quest = nil, q
			r.headText:Hide(); r.headSub:Hide()
			for _, k in ipairs({ "owned", "star", "pin", "tag" }) do r[k]:Hide() end
			r.up:Hide()
			r.icon:SetTexture(q.done and "Interface\\RaidFrame\\ReadyCheck-Ready" or q.inLog and "Interface\\GossipFrame\\ActiveQuestIcon"
				or "Interface\\GossipFrame\\AvailableQuestIcon")
			r.iconBorder:SetColorTexture(0.541, 0.416, 0.184, 0.9)
			r.name:SetText((q.done and "|cff8a7d64" or "|cffffd100") .. (q.level > 0 and ("[%d] "):format(q.level) or "") .. q.name .. "|r")
			local line = q.giver and ("Starts at: %s%s"):format(q.giver, q.zone and (", " .. q.zone) or "") or ""
			if q.warning then line = "|cffff6650!|r " .. line end
			if q.needs and #q.needs > 0 then line = (line ~= "" and (line .. "  ") or "") .. "|cffff8866Needs first: " .. table.concat(q.needs, ", ") .. "|r" end
			r.kind:SetText(line)
			r.extra:SetText(q.done and "|cff5fd068done|r" or q.inLog and "|cffffd100in your log|r" or "")
			for _, k in ipairs({ "icon", "iconBorder", "name", "kind", "extra" }) do r[k]:Show() end
			r:Show()
		elseif e.kind == "head" then
			r.id = nil
			r.pin:Hide(); r.up:Hide()
			for _, k in ipairs({ "icon", "iconBorder", "name", "kind", "extra", "tag", "owned", "star" }) do r[k]:Hide() end
			r.headText:SetText(e.text); r.headText:Show()
			r.headSub:SetText(e.sub or ""); r.headSub:Show()
			r:Show()
		else
			r.id, r.hist = e.id, e.hist
			r.headText:Hide(); r.headSub:Hide()
			local info, icon = api.lootItemInfo(e.id)
			local q = info and info.quality or 1
			local tex = info and info.icon or icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
			if api.softIcon then api.softIcon(r.icon, tex) else r.icon:SetTexture(tex) end
			local hex = Q[q] or "ffffff"
			r.iconBorder:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 0.9)
			-- (3.2.8: the guide's random suffix after the name, "Master's Boots of Shadow Wrath")
			r.sfx = e.sfx or false
			r.name:SetText((info and ("|cff%s%s%s|r"):format(hex, info.name, e.sfx and (" " .. e.sfx) or "") or ("|cff9d9d9dItem %d (loading)|r"):format(e.id))
				.. (e.rank and ("  " .. e.rank) or ""))
			local kind = api.lootItemKind(info)
			if info and info.minLevel and info.minLevel > 1 then kind = kind ~= "" and (kind .. ", level " .. info.minLevel) or ("Level " .. info.minLevel) end
			-- 3.2.6 (user: "Add auction value to the loot window too"): with TradeSkillMaster or Auctionator, the item's
			-- auction price after its kind (their own tooltip lines stay theirs, so none is added to the tooltip)
			local ah = api.auctionPrice and api.auctionPrice(e.id)
			if ah then
				local price = ("|cffe8c860AH %s|r"):format(api.lootShortCoins(ah))
				kind = kind ~= "" and (kind .. "  " .. price) or price
			end
			-- 3.2.8 (user: "also show crafted costs for profession items. Show both if it's BOE and a profession item."):
			-- what its reagents cost ("+": a reagent has no price)
			local cc, ccMiss = nil, false
			if api.lootCraftCost then cc, ccMiss = api.lootCraftCost(e.id) end
			if cc then
				local price = ("|cffe8c860Craft %s%s|r"):format(api.lootShortCoins(cc), ccMiss and "+" or "")
				kind = kind ~= "" and (kind .. "  " .. price) or price
			end
			-- 3.2.6 (user: "Add item's honor, gold, or mark costs to PVP." / "vendor buy prices and items required to
			-- Reputations"): what its vendor asks (VendorCosts.lua: read when you open the vendor)
			local vc = api.vendorCostShort and api.vendorCostShort(e.id)
			if vc then kind = kind ~= "" and (kind .. "  |cffe8c860" .. vc .. "|r") or ("|cffe8c860" .. vc .. "|r") end
			if e.note then kind = kind ~= "" and (kind .. "  " .. e.note) or e.note end
			r.kind:SetText(kind)
			local extra = ""
			if e.count then
				extra = ("x%d"):format(e.count)
			elseif e.cost then
				local ic = currencyIcon()
				extra = ("%d %s"):format(e.cost, ic and ("|T%s:14|t"):format(ic) or "Reals")
			elseif e.npc or e.drop then
				local c = api.lootDropChance(e.npc, e.id, e.drop)
				if c then extra = ("%s%%"):format(c >= 10 and math.floor(c + 0.5) or c) end
			end
			r.extra:SetText(extra)
			local v = api.lootVerdict and api.lootVerdict(e.id)
			r.tag:SetText(v == "bis" and "|cff5fd068BiS|r" or v == "pre" and "|cffe8d050Pre-BiS|r" or "")
			local mine = api.lootOwned(e.id)
			r.owned:SetShown(mine)
			if mine then api.lootPaintOwned(r.owned, e.id) end
			r.pin:SetShown(pins()[e.id] == true)
			local up = false
			if ns.db and ns.db.rewardArrow ~= false and api.itemUpgradeGain then
				local gain = e.gain
				if not gain and info then gain = api.itemUpgradeGain(info.link or ("item:" .. e.id)) end
				if gain and gain > 0.5 then up = gain end
			end
			r.upGain = up
			r.up:SetShown(up ~= false)
			local fav = api.lootFav(e.id)
			r.star:Mark(fav)
			for _, k in ipairs({ "icon", "iconBorder", "name", "kind", "extra", "tag", "star" }) do r[k]:Show() end
			r:Show()
		end
		-- the row's height: the name, then the wrapped line
		local h = ITEM_H
		if e.kind ~= "head" then
			r.kind:SetWidth(textW)
			local nh = tonumber((r.name:GetStringHeight())) or 14
			local kt = r.kind:GetText()
			local kh = (type(kt) == "string" and kt ~= "") and (tonumber((r.kind:GetStringHeight())) or 12) or 0
			h = math.max(ITEM_H, math.ceil(3 + nh + 2 + kh + 5))
		end
		if i > 1 and y + h > colH then r:Hide(); i = i - 1; break end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 0, -y)
		r:SetPoint("TOPRIGHT", -6, -y)
		r:SetHeight(h)
		y = y + h
	end
	for j = i + 1, #col.rows do col.rows[j]:Hide() end
	return i, colH - y
	end
	local n, left = fill()
	-- at the end of the list: no empty space under it while rows above would fit
	local tries = 0
	while itemOffset > 0 and itemOffset + n >= #rows and left > ITEM_H and tries < 30 do
		itemOffset, tries = itemOffset - 1, tries + 1
		local n2, left2 = fill()
		if left2 < 0 or itemOffset + n2 < #rows then itemOffset = itemOffset + 1; n, left = fill(); break end
		n, left = n2, left2
	end
	shownRows[col] = n
	scrollBar(col, itemOffset, #rows)
	win.empty:SetShown(#rows == 0)
	local nav = navEntry()
	local emptyText = "No items."
	local curG = groups()[sel.sub]
	if nav and nav.kind == "inst" and curG and curG.pseudo == "quests" then
		emptyText = questWhy == "questie" and "The quests come from Questie: install or turn on Questie to see them."
			or questWhy == "reading" and "Reading Questie's quests ..." or "No quests here for your race and class."
	end
	if nav and nav.kind == "allsearch" then
		emptyText = #search < 2 and "Type an item's name (2 letters or more) in the search box: every dungeon, raid and collection is searched."
			or "No item has that name. Items still loading show in a moment."
	end
	if nav and nav.kind == "gear" then
		emptyText = statsWaiting > 0 and ("Reading %d items ..."):format(statsWaiting)
			or "No drop here is better than what you wear. Try another slot, or Level: all."
	elseif nav and nav.kind == "history" then
		emptyText = "No drops seen yet. Boss drops (green or better) in your runs show here."
	end
	win.empty:SetText(emptyText)
end

-- 3.3.4: the lists in the Trail look: a slot's list beside the sheet (rank words as steps, or the levels as stops) and
-- "Find items by stats". Same rows' clicks and tooltips as before (G.wireRow)
-- an item's price or chance, shown big on the right: text, words under it on the card, is it a drop chance, which price
function G.value(e)
	local id = e.id
	if e.npc or e.drop then
		local c = api.lootDropChance(e.npc, id, e.drop)
		if c then return G.pct(c), "drop chance", true end
	end
	local src = api.lootSources and api.lootSources(id)
	src = src and src[1]
	if src and type(src.reals) == "number" then
		local ic = currencyIcon()
		return ("%s%d Reals"):format(ic and ("|T%s:14|t "):format(ic) or "", src.reals), "to buy it"
	end
	local vc = api.vendorCost and api.vendorCost(id)
	if vc and (vc.m or vc.c) then
		if vc.m and not vc.c then return "|TInterface\\MoneyFrame\\UI-GoldIcon:14|t " .. G.gold(vc.m), "at the vendor", false, "vendor" end
		local cost = (api.vendorCostShort and api.vendorCostShort(id) or ""):gsub("%s*rank %d+", "")
		local st = vc.st and api.vendorStanding and api.vendorStanding(vc.st)
		if st then
			local at = cost:find(st, 1, true)
			if at then cost = cost:sub(1, at - 1) end
		end
		cost = cost:gsub("%s+$", "")
		if cost ~= "" then return cost, "at the vendor", false, "vendor" end
	end
	local ah = api.auctionPrice and api.auctionPrice(id)
	if ah then return "AH " .. api.lootShortCoins(ah), "auction house", false, "ah" end
	local cc, miss
	if api.lootCraftCost then cc, miss = api.lootCraftCost(id) end
	if cc then return ("Craft %s%s"):format(api.lootShortCoins(cc), miss and "+" or ""), "to craft it", false, "craft" end
	return e.word or ""
end
-- where it is from, with the prices the right side does not show, and the level it needs
function G.line(e, used)
	local id = e.id
	local src = api.lootSources and api.lootSources(id)
	src = src and src[1]
	local where = e.place
	if not where then
		if src and src.boss and not (ns.t05Prereq and ns.t05Prereq[id]) then where = ("%s, %s"):format(tostring(src.boss), tostring(src.inst))
		else
			where = tostring((api.gearWhereShort and api.gearWhereShort(id)) or e.where or "")
			local vc = api.vendorCost and api.vendorCost(id)
			if src and src.reals then where = "Pix Xizzix"
			elseif vc and vc.r and used == "vendor" and where:find("Rank", 1, true) then where = ("Rank %d"):format(vc.r) end
		end
	end
	local parts = { where ~= "" and where or nil }
	local ah = used ~= "ah" and api.auctionPrice and api.auctionPrice(id)
	if ah then parts[#parts + 1] = ("|cffe8c860AH %s|r"):format(api.lootShortCoins(ah)) end
	local cc, miss
	if used ~= "craft" and api.lootCraftCost then cc, miss = api.lootCraftCost(id) end
	if cc then parts[#parts + 1] = ("|cffe8c860Craft %s%s|r"):format(api.lootShortCoins(cc), miss and "+" or "") end
	if not e.lv then
		local info = api.lootItemInfo(id)
		local need = info and info.minLevel or 0
		if need > myLevel() and not (api.gearViewClass and api.gearViewClass()) then parts[#parts + 1] = ("|cffff7060Level %d|r"):format(need) end
	end
	return table.concat(parts, "  ")
end
function G.itemName(e)
	local info, icon = api.lootItemInfo(e.id)
	local q = info and info.quality or 1
	return info and ("|cff%s%s%s|r"):format(Q[q] or "ffffff", info.name, e.sfx and (" " .. e.sfx) or "") or ("|cff9d9d9dItem %d (loading)|r"):format(e.id),
		info and info.icon or icon or G.ICON .. "Question", q, info
end
-- a rank word's colour: gold for best in slot, blue for the next good ones, grey for the rest
function G.wordColour(w)
	if w:find("BiS", 1, true) or w == "Best" then return T.C.big end
	if w:find("Great", 1, true) or w == "Alternative" then return T.C.hint end
	return T.C.quiet
end
-- better than what you wear: the gain, or false
function G.upgrade(e, info)
	if not (ns.db and ns.db.rewardArrow ~= false and api.itemUpgradeGain) then return false end
	local gain = e.gain
	if not gain and info then gain = api.itemUpgradeGain(info.link or ("item:" .. e.id)) end
	return gain and gain > 0.5 and gain or false
end
function G.setSize(fs, size)
	if fs.ftpPt == size then return end
	fs.ftpPt = size
	local f, _, fl = fs:GetFont()
	if f then fs:SetFont(f, size, fl) end
end
function G.slotRow(col, i)
	local r = col.trail[i]
	if r then return r end
	r = CreateFrame("Button", nil, col)
	r.id, r.sfx, r.quest, r.ability, r.enchant, r.hist, r.upGain = false, false, false, false, false, false, false
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.bg = r:CreateTexture(nil, "BACKGROUND", nil, -2)
	r.bg:SetColorTexture(0.941, 0.753, 0.376, 0.12)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 0.9, 0.6, 0.06)
	r.line = r:CreateTexture(nil, "BORDER")
	r.line:SetHeight(1)
	-- the steps' side: a dot and the rank word, or a stop with the level on the trail
	r.dot = G.tex(r, "ARTWORK", "CircleHD")
	r.dot:SetSize(11, 11)
	r.dot:SetPoint("TOPLEFT", 8, -13)
	r.word = makeText(r, "GameFontNormal", 14)
	r.word:SetPoint("TOPLEFT", 26, -11)
	r.word:SetWordWrap(true)
	r.word:SetWidth(76)
	r.rail = r:CreateTexture(nil, "BACKGROUND", nil, -1)
	r.rail:SetWidth(2)
	r.rail:SetColorTexture(T.C.line[1], T.C.line[2], T.C.line[3], 1)
	r.node = T.node(r, 28)
	r.pic = T.icon(r, 34)
	r.over = CreateFrame("Frame", nil, r)
	r.over:SetFrameLevel((r:GetFrameLevel() or 1) + 4)
	r.over:SetAllPoints(r.pic)
	r.owned = G.tex(r.over, "OVERLAY", "TrailCheck")
	r.owned:SetSize(15, 15)
	r.owned:SetPoint("BOTTOMRIGHT", 3, -2)
	r.kindPic = r.over:CreateTexture(nil, "OVERLAY")
	r.kindPic:SetSize(18, 18)
	r.kindPic:SetPoint("TOPRIGHT", 7, 5)
	r.pin = r.over:CreateTexture(nil, "OVERLAY")
	r.pin:SetSize(12, 12)
	r.pin:SetPoint("TOPLEFT", -3, 3)
	r.pin:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
	r.up = r.over:CreateTexture(nil, "OVERLAY")
	r.up:SetSize(16, 16)
	r.up:SetPoint("BOTTOMLEFT", -5, -3)
	r.up:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
	r.up:SetTexCoord(0, 1, 1, 0) -- pointing up
	r.name = makeText(r, "GameFontHighlight", 14)
	r.name:SetWordWrap(true)
	r.kind = makeText(r, "GameFontHighlightSmall", 12, T.C.label)
	r.kind:SetWordWrap(true)
	r.kind:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
	r.best = r:CreateTexture(nil, "ARTWORK")
	r.best:SetHeight(16)
	r.best:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
	kit.gradient(r.best, { 0.878, 0.737, 0.384 }, { 0.69, 0.541, 0.208 })
	r.bestText = makeText(r, "GameFontNormalSmall", 11, { 0.102, 0.071, 0.035 })
	if r.bestText.SetShadowOffset then r.bestText:SetShadowOffset(0, 0) end
	r.bestText:SetPoint("CENTER", r.best, "CENTER")
	r.bestText:SetText("Best now")
	r.best:SetWidth((tonumber((r.bestText:GetStringWidth())) or 50) + 12)
	r.val = makeText(r, "GameFontNormal", 14)
	r.val:SetJustifyH("RIGHT")
	r.val:SetPoint("RIGHT", -44, 0)
	r.star = G.makeStar(r, 18)
	r.star:SetPoint("RIGHT", -12, 0)
	G.wireRow(r)
	col.trail[i] = r
	return r
end
local KIND_PIC = { i = "Gate", q = "Scroll", v = "CoinGold", c = "CoinGold", w = "CoinGold" }
-- one row: x = { e = entry, step = rank word, stop = level, now = you can get it now }; prev: the row over it; w: its
-- width; gut: the steps' side. Returns its height
function G.paintRow(r, x, prev, nextX, w, gut, mode)
	local e = x.e
	local newStep = not prev or prev.step ~= x.step or prev.stop ~= x.stop
	r.dot:SetShown(mode == "rank" and newStep and x.step ~= nil)
	r.word:SetShown(mode == "rank" and newStep and x.step ~= nil)
	if mode == "rank" and x.step then
		local c = G.wordColour(x.step)
		r.dot:SetVertexColor(c[1], c[2], c[3], 1)
		r.word:SetTextColor(c[1], c[2], c[3])
		r.word:SetText(x.step)
	end
	r.node:SetShown(mode == "level" and newStep)
	r.rail:SetShown(mode == "level")
	r.line:SetShown(prev ~= nil and mode ~= "level")
	r.line:ClearAllPoints()
	r.line:SetPoint("TOPLEFT", newStep and 0 or gut, 0); r.line:SetPoint("TOPRIGHT")
	local lc = newStep and kit.C.titleLine or T.C.line
	r.line:SetColorTexture(lc[1], lc[2], lc[3], newStep and 1 or 0.6)
	local best = e.best and true or false
	r.bg:SetShown(best)
	r.best:SetShown(best); r.bestText:SetShown(best)
	r.pic:ClearAllPoints()
	r.pic:SetPoint("LEFT", gut + 8, 0)
	r.name:ClearAllPoints()
	r.sfx, r.quest, r.ability, r.hist, r.enchant = e.sfx or false, false, false, false, false
	local value, big, valColour, line, name = "", false, T.C.head, "", ""
	if e.kind == "enchant" then
		local o = e.o
		r.id, r.enchant, r.upGain = false, o, false
		r.pic:Set(api.lootEnchantLook(o), T.C.gold)
		name = "|cff5fd0ff" .. tostring(o.n) .. "|r" .. (e.picked and "  |cff8fd0ff(your pick)|r" or "") .. (e.worn and "  |cff5fd068(on your item)|r" or "")
		line = o.p and ("%s %d"):format(o.p, o.req or 0) or (o.src or "")
		value, valColour = e.text or "", T.C.good
		if e.score and e.score > 0 then line = line .. ("  |cff5fd068+%d|r"):format(math.floor(e.score + 0.5)) end
		r.owned:Hide(); r.pin:Hide(); r.up:Hide(); r.star:Hide(); r.kindPic:Hide()
	else
		r.id = e.id
		local _, tex, q, info, used
		name, tex, q, info = G.itemName(e)
		if G.isPicked(r) then name = name .. "  |cff8fd0ff(your pick)|r" end
		r.pic:Set(tex, G.ring(q))
		value, _, big, used = G.value(e)
		line = G.line(e, used)
		if big then valColour = T.C.big end
		if x.stop and not x.now then value, big, valColour = big and value or ("Level %d"):format(x.stop), big, big and valColour or T.C.quiet end
		local mine = api.lootOwned and api.lootOwned(e.id) and true or false
		r.owned:SetShown(mine)
		if mine then api.lootPaintOwned(r.owned, e.id) end
		r.pin:SetShown(pins()[e.id] == true)
		r.upGain = G.upgrade(e, info)
		r.up:SetShown(r.upGain ~= false)
		local kp = e.src and KIND_PIC[e.src]
		r.kindPic:SetShown(kp ~= nil)
		if kp then r.kindPic:SetTexture(G.ICON .. kp) end
		r.star:Mark(api.lootFav(e.id))
		r.star:Show()
	end
	G.setSize(r.val, big and 20 or 14)
	r.val:SetTextColor(valColour[1], valColour[2], valColour[3])
	r.val:SetText(value)
	r.val:SetWidth(0)
	local vw = value ~= "" and math.min(math.ceil(tonumber((r.val:GetStringWidth())) or 50) + 2, math.floor(w * 0.35)) or 0
	r.val:SetWidth(math.max(vw, 1))
	local tx = gut + 54
	local tw = math.max(w - tx - vw - 58, 80)
	local pill = best and (r.best:GetWidth() or 60) + 8 or 0
	r.name:SetText(name)
	G.fit(r.name, tw - pill)
	r.kind:SetWidth(tw)
	r.kind:SetText(line)
	local nh = math.max(math.ceil(tonumber((r.name:GetStringHeight())) or 14), 13)
	local kh = line ~= "" and math.max(math.ceil(tonumber((r.kind:GetStringHeight())) or 12), 11) or 0
	local textH = nh + (kh > 0 and kh + 2 or 0)
	local h = math.max(textH + 14, 48)
	if mode == "rank" and newStep and x.step then h = math.max(h, 18 + math.ceil(tonumber((r.word:GetStringHeight())) or 14)) end
	r.name:SetPoint("TOPLEFT", tx, -math.floor((h - textH) / 2))
	r.bg:ClearAllPoints()
	r.bg:SetPoint("TOPLEFT", gut, -2); r.bg:SetPoint("BOTTOMRIGHT", -4, 2)
	-- (what opens later steps back)
	local a = x.stop and not x.now and 0.7 or 1
	r.pic:SetAlpha(a); r.name:SetAlpha(a); r.kind:SetAlpha(a); r.val:SetAlpha(a)
	if mode == "level" then
		if newStep then
			r.node:Set({ state = x.now and "next" or "todo", text = tostring(x.stop), size = x.now and 38 or 30, color = x.now and T.C.gold or nil })
			r.node:ClearAllPoints()
			r.node:SetPoint("CENTER", r, "LEFT", 32, 0)
		end
		r.rail:ClearAllPoints()
		r.rail:SetPoint("TOP", r, prev and "TOPLEFT" or "LEFT", 32, 0)
		r.rail:SetPoint("BOTTOM", r, nextX and "BOTTOMLEFT" or "LEFT", 32, 0)
	end
	return h
end
-- the list's rows into a column, from itemOffset; cols: 1 or 2 side by side
function G.fillRows(col, list, gut, mode, cols)
	if type(rawget(col, "trail")) ~= "table" then col.trail = {} end
	for _, r in ipairs(col.rows) do r:Hide() end
	local colH, colW = col:GetHeight() or 400, col:GetWidth() or 500
	if colH < 60 then colH = 400 end
	if colW < 200 then colW = 800 end
	local w = math.floor((colW - 8 - (cols - 1) * 24) / cols)
	itemOffset = math.max(math.min(itemOffset, #list - 1), 0)
	itemOffset = itemOffset - itemOffset % cols
	local function fill()
		local y, n = 0, 0
		while list[itemOffset + n + 1] and y < colH - 4 do
			local rowH, made = 0, 0
			for k = 1, cols do
				local at = itemOffset + n + k
				local x = list[at]
				if x then
					local r = G.slotRow(col, n + k)
					local h = G.paintRow(r, x, n + k > cols and list[at - cols] or nil, list[at + 1], w, gut, mode)
					rowH, made = math.max(rowH, h), made + 1
				end
			end
			if n > 0 and y + rowH > colH then
				for k = 1, made do col.trail[n + k]:Hide() end
				break
			end
			for k = 1, made do
				local r = col.trail[n + k]
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", (k - 1) * (w + 24), -y)
				r:SetSize(w, rowH)
				r:Show()
			end
			n, y = n + made, y + rowH
		end
		return n, colH - y
	end
	local n, left = fill()
	-- at the end of the list: no empty space under it while rows above would fit
	local tries = 0
	while itemOffset > 0 and itemOffset + n >= #list and left > 48 and tries < 30 do
		itemOffset, tries = itemOffset - cols, tries + 1
		local n2, left2 = fill()
		if itemOffset + n2 < #list then itemOffset = itemOffset + cols; n, left = fill(); break end
		n, left = n2, left2
	end
	for j = n + 1, #col.trail do col.trail[j]:Hide(); col.trail[j].id = false end
	shownRows[col] = n
	scrollBar(col, itemOffset, #list)
end
-- an item's stats in the game's own words ("+16 Strength, +7 Agility"), the main ones first
function G.stats(info, id)
	local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
	local ok, st = pcall(fn or function() end, info and info.link or ("item:" .. id))
	if not ok or type(st) ~= "table" then return "" end
	local found = {}
	for k, v in pairs(st) do
		local name = type(k) == "string" and rawget(_G, k)
		v = not isSecret(v) and tonumber(v) or 0
		if type(name) == "string" and v > 0 then
			local at = 99
			for i, s in ipairs(STATS) do for _, part in ipairs(s.m) do if k:find(part, 1, true) then at = math.min(at, i) end end end
			-- (armor and damage are on every item of its kind: the tooltip has them)
			if at < 99 then found[#found + 1] = { at, ("+%s %s"):format(v == math.floor(v) and ("%d"):format(v) or ("%.1f"):format(v), name) } end
		end
	end
	table.sort(found, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
	local out = {}
	for i = 1, math.min(#found, 5) do out[i] = found[i][2] end
	return table.concat(out, ", ")
end
-- the best item's card over the list (x: its row, as in G.paintRow)
function G.paintHero(h, x, w)
	local e = x.e
	h.id, h.sfx = e.id, e.sfx or false
	local name, tex, q, info = G.itemName(e)
	h.pic:Set(tex, G.ring(q))
	local src = api.lootSources and api.lootSources(e.id)
	src = src and src[1]
	h.art:SetShown(src and src.key and api.placeArt(h.art, src.key, w, 96) or false)
	local mine = api.lootOwned and api.lootOwned(e.id) and true or false
	h.owned:SetShown(mine)
	if mine then api.lootPaintOwned(h.owned, e.id) end
	h.star:Mark(api.lootFav(e.id))
	h.upGain = G.upgrade(e, info)
	h.enchant = false
	h.tag:SetText(G.isPicked(h) and "Your pick" or x.step or "BiS")
	h.tagBg:SetWidth((tonumber((h.tag:GetStringWidth())) or 30) + 14)
	local value, sub, big, used = G.value(e)
	G.setSize(h.big, big and 30 or 18)
	h.big:SetText(value)
	h.bigSub:SetText(value ~= "" and sub or "")
	h.big:SetWidth(0)
	local vw = value ~= "" and math.max(tonumber((h.big:GetStringWidth())) or 60, tonumber((h.bigSub:GetStringWidth())) or 60) or 0
	local tw = math.max(w - 90 - 48 - vw - 16, 120)
	for _, t in ipairs({ h.name, h.stats, h.line }) do t:SetWidth(tw) end
	h.name:SetText(name)
	h.stats:SetText(G.stats(info, e.id))
	h.line:SetText(G.line(e, used))
	h.line:ClearAllPoints()
	h.line:SetPoint("TOPLEFT", h.stats:GetText() ~= "" and h.stats or h.name, "BOTTOMLEFT", 0, -3)
end
-- the slot's best enchant under its list
function G.paintEnchant(l, inv, slotKey, sk, shown)
	local first
	if inv and (api.lootSlotEnchantable(inv) or G.takesEnchant(shown)) then
		for _, e in ipairs(enchantRows(slotKey, sk, shown)) do if e.kind == "enchant" then first = e break end end
	end
	l:SetShown(first ~= nil)
	if not first then return end
	local o, cur = first.o, api.lootWornEnchant(inv)
	local on = cur ~= nil and cur == o.e
	l.id, l.enchant = false, o
	l.gem:Mark(on and "best" or cur and "other" or "none")
	l.name:SetText(o.n)
	l.from:SetText(o.p and ("%s %d"):format(o.p, o.req or 0) or (o.src or ""))
	l.val:SetText(first.text or "")
	local what = first.picked and "your pick" or "best"
	l.state:SetText(on and "|cff73f273on your item|r" or what .. (cur and ", another one is on it" or ", not on yet"))
end
-- where the item column sits: "slot": beside the sheet, under the slot's name or its best item's card; "stats": the
-- whole page under the stats; false: its own place
function G.dockPoints(x)
	local col, s = win.items, win.sheet
	x = x or 0
	col:ClearAllPoints()
	col:SetPoint("TOPLEFT", s.hero:IsShown() and s.hero or s.listHead, "BOTTOMLEFT", 0, -2)
	if s.enchLine:IsShown() then col:SetPoint("BOTTOMRIGHT", s.enchLine, "TOPRIGHT", -3, 2)
	else col:SetPoint("BOTTOMRIGHT", s.right, "BOTTOMRIGHT", -4 + x, 4) end
end
-- the picked slot's list
function G.drawSlot()
	local s, pick = win.sheet, sheetPick
	local sl = GEAR_SLOTS[pick.sub]
	local inv = GEAR_INV[sl.key]
	local level = not pick.ench and api.levelPicksOn and api.levelPicksOn() and api.levelTrail
	local list, note, sub, mode, gut = {}, nil, G.listSub or "", "rank", 104
	local hero
	if level then
		mode, gut = "level", 60
		local rows, waiting = api.levelTrail(inv, matches)
		statsWaiting = waiting
		local later = false
		for _, e in ipairs(rows) do
			later = later or not e.now
			list[#list + 1] = { e = e, stop = e.now and myLevel() or e.lv, now = e.now }
		end
		sub = later and "While you level. Grey: opens at that level" or "While you level"
		if #list == 0 then note = "Nothing for this slot yet\nno gear for your level: look again in a few levels" end
	else
		local listName
		for _, e in ipairs(sortRows(itemRows())) do
			if e.kind == "head" then
				if not note and e.text:find("^No") then note = e.text .. "\n" .. (e.sub or "") end
				listName = listName or (e.text ~= "Enchants" and not e.text:find("^No") and e.sub) or nil
			elseif pick.ench then list[#list + 1] = { e = e, step = e.label }
			elseif e.kind == "item" then list[#list + 1] = { e = e, step = e.step } end
		end
		if pick.ench then if #list > 0 and not list[1].step then gut, mode = 6, "plain" end
		else
			if listName then sub = sub ~= "" and (sub .. ", " .. listName) or listName end
			-- the card: the item the slot shows, else the list's first
			local at = #list > 0 and 1 or nil
			for i, x in ipairs(list) do if pick.cell.item and x.e.id == pick.cell.item.id then at = i break end end
			if at then hero = table.remove(list, at) end
		end
	end
	s.listHead.sub:SetText(sub)
	s.hero:SetShown(hero ~= nil)
	local view = api.gearViewClass and api.gearViewClass()
	if pick.ench or view then s.enchLine:Hide() else G.paintEnchant(s.enchLine, inv, sl.key, pick.key, pick.cell.item and pick.cell.item.id) end
	G.dockPoints(0)
	if hero then
		local w = s.right:GetWidth() or 800
		G.paintHero(s.hero, hero, w > 300 and w or 800)
	end
	G.fillRows(win.items, list, gut, mode, 1)
	win.empty:SetShown(#list == 0 and not hero)
	win.empty:SetText(statsWaiting > 0 and ("Reading %d items ..."):format(statsWaiting) or note or "No items.")
end
-- "Find items by stats": a button per stat, then the items that have them all
function G.drawChips()
	local f = G.chips
	if not f then
		f = CreateFrame("Frame", nil, win.page)
		f:SetPoint("TOPLEFT", win.page, "TOPLEFT", 12, -(TOP + 4)); f:SetPoint("TOPRIGHT", win.page, "TOPRIGHT", -12, -(TOP + 4))
		f.list = {}
		G.chips = f
		for i, st in ipairs(STATS) do
			local b = CreateFrame("Button", nil, f)
			b.key = st.key
			b.paint = G.pill(b, 24)
			b.text = makeText(b, "GameFontHighlightSmall", 13)
			b.text:SetPoint("CENTER")
			b.text:SetText(st.name)
			b:SetSize((tonumber((b.text:GetStringWidth())) or 60) + 24, 24)
			b.hl = b:CreateTexture(nil, "HIGHLIGHT")
			b.hl:SetPoint("TOPLEFT", 10, -1); b.hl:SetPoint("BOTTOMRIGHT", -10, 1)
			b.hl:SetColorTexture(1, 0.9, 0.6, 0.08)
			b:SetScript("OnClick", function() win.sub.pick({ index = i }); refresh() end)
			f.list[i] = b
		end
	end
	local w = (win:GetWidth() or W) - 24
	local x, y = 0, 0
	local picked = statPicks()
	for _, b in ipairs(f.list) do
		local bw = b:GetWidth() or 90
		if x > 0 and x + bw > w then x, y = 0, y + 32 end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", x, -y)
		x = x + bw + 8
		local on = picked[b.key] and true or false
		b.on = on
		b.paint(on and { 0.541, 0.416, 0.184 } or { 0.24, 0.22, 0.2 }, on and { 0.82, 0.67, 0.31 } or { 0.11, 0.095, 0.08 })
		local c = on and { 0.102, 0.071, 0.035 } or T.C.head
		b.text:SetTextColor(c[1], c[2], c[3])
		if b.text.SetShadowOffset then b.text:SetShadowOffset(on and 0 or 1, on and 0 or -1) end
	end
	f:SetHeight(y + 24)
	return y + 24
end
function G.drawStats()
	local chipsH = G.drawChips()
	G.chips:Show()
	local col = win.items
	col:ClearAllPoints()
	col:SetPoint("TOPLEFT", win.page, "TOPLEFT", 12, -(TOP + 4 + chipsH + 10))
	col:SetPoint("BOTTOMRIGHT", win.page, "BOTTOMRIGHT", -10, 34)
	-- (one flat list: each item with its boss and dungeon; the Sort menu sorts all of it)
	local flat, boss, dungeon = {}, "", ""
	for _, e in ipairs(itemRows()) do
		if e.kind == "head" then boss, dungeon = e.text, e.sub or ""
		else flat[#flat + 1] = { kind = "item", id = e.id, npc = e.npc, drop = e.drop, place = ("%s, %s"):format(boss, dungeon) } end
	end
	local list = {}
	for _, e in ipairs(sortRows(flat)) do list[#list + 1] = { e = e } end
	G.fillRows(col, list, 0, "plain", 2)
	local any = next(statPicks()) ~= nil
	win.empty:SetShown(#list == 0)
	win.empty:SetText(not any and "Tick one or more stats above: every item that has them all shows here, with the boss that drops it."
		or statsWaiting > 0 and ("Reading %d items ..."):format(statsWaiting) or "No item has all these stats.")
end

local sheetLine -- (3.2.10: the gear sheet's line in the footer)
local function drawTitle()
	local n = navEntry()
	local g = groups()[sel.sub]
	local d = data()
	-- the footer: Reals and the vendor, or the boss's buttons
	local footer = ""
	if n and n.kind == "fac" then
		local standing, _, value, top = api.lootFactionStanding(n.fac.id, n.fac.name)
		local label = standing and _G["FACTION_STANDING_LABEL" .. standing]
		footer = standing and ("Your standing: %s%s"):format(label or standing, top and top > 0 and ("  (%d / %d)"):format(value, top) or "")
			or "You have not met this faction yet."
		-- 3.2.6: its quartermaster (VendorData.lua), the one for your side first; the Waypoint button goes there
		local qm = d.repVendors and d.repVendors[n.fac.id]
		wayTarget = nil
		if qm and qm[1] then
			local v = qm[1]
			footer = footer .. ("   Quartermaster: %s%s"):format(v[2], v[6] and (", " .. v[6]) or "")
			if v[3] then wayTarget = { name = v[2], map = v[3], x = v[4] / 100, y = v[5] / 100 } end
		end
		win.way:SetShown(wayTarget ~= nil)
	elseif n and n.kind == "stats" then
		footer = statsWaiting > 0 and ("Still reading %d items: the list grows as they come in."):format(statsWaiting)
			or "Click a stat to turn it on or off. Your level (or level 60), slot and class filters count too."
		win.way:Hide()
	elseif n and n.kind == "allsearch" then
		footer = "Every dungeon, raid and collection. The class and slot filters count."
		win.way:Hide()
	elseif n and n.kind == "gear" then
		footer = statsWaiting > 0 and ("Still reading %d items: the list grows as they come in."):format(statsWaiting)
			or "" -- (3.2.8, user: "Remove this line in the gear finder list")
		win.way:Hide()
	elseif n and n.kind == "history" then
		footer = "Boss drops seen in your runs (all characters). Green: you got it. Hover: the party's rolls."
		win.way:Hide()
	elseif n and n.kind == "favor" then
		footer = "Turn in a filled Waylaid Crate for Merchant's Favor. Favor buys the recipes listed here."
		win.way:Hide()
	elseif n and n.kind == "col" and n.key:find("^pvp") then
		footer = "Prices show once you open the vendor (any character). Click a heading's group to see its items."
		win.way:Hide()
	elseif n and n.key == "reals" then
		wayTarget = nil
		local have = realsHave()
		footer = ("You have %s Tarnished Undermine Reals.  Vendor: %s, %s."):format(have and tostring(have) or "?", REAL_VENDOR.name, REAL_VENDOR.where)
		win.way:Show()
	else
		win.way:Hide()
		if n and n.kind == "inst" and g then
			footer = "Click an item with chat open to link it. Ctrl-click: try it on. Right-click: favourite."
			local note = api.bossNote and api.bossNote(g)
			if note then footer = "|cffb085ff" .. note.how .. ".|r" end
			if g.pseudo == "quests" then footer = "Click a quest: a waypoint to where it starts. Hover: what you need first." end
		end
	end
	-- 3.2.6 (user: "Loot journal fills"): the boss's level and creature type (the type seen in game first, then our
	-- loot data's English word) at the start of the footer
	if n and n.kind == "inst" and not isHome() and g and not g.pseudo and not g.other and not g.notBoss then
		local seen = g.npc and ns.db and type(ns.db.npcTypes) == "table" and ns.db.npcTypes[g.npc]
		local kind = seen or (g.npc and d and type(d.bossTypes) == "table" and d.bossTypes[g.npc]) or nil
		local lvl = tonumber(g.lvl)
		local parts = {}
		if lvl then parts[#parts + 1] = lvl >= 63 and "Level ??" or ("Level " .. lvl) end
		if kind then parts[#parts + 1] = kind end
		if #parts > 0 then footer = "|cffe8d8b0" .. table.concat(parts, " ") .. ".|r  " .. footer end
	end
	-- 3.2.6 (user: "Update + 1, 2, 3, 6, 7"): a dungeon's place and its "Way in" button (DungeonInfo.lua)
	local info = n and n.kind == "inst" and not isHome() and ns.dungeonInfo and ns.dungeonInfo[n.key]
	win.wayIn.target = info and info.way and { map = info.way[1], x = info.way[2], y = info.way[3],
		name = (n.text or "Dungeon") .. " entrance" } or nil
	win.wayIn:SetShown(win.wayIn.target ~= nil)
	if info and info.where and g and not g.pseudo and not (api.bossNote and api.bossNote(g)) then
		footer = "|cffb8a888" .. info.where .. ".|r  " .. footer
	end
	local abil = n and n.kind == "inst" and g and not g.pseudo and not g.other and api.bossAbilities and api.bossAbilities(g.npc, g.name)
	if not abil then abilitiesMode = false end
	if abilitiesMode then footer = "The boss's abilities. Hover one to read it. Some may be missing." end
	-- 3.2.6: a dungeon shows its abilities in the middle column, so no Abilities button
	if n and n.kind == "inst" then abil, abilitiesMode = nil, false end
	if isHome() then
		-- 3.2.8 (user: "Move "Click a tile to open it." to and replace "Best in slot first, then the alternatives, from our
		-- lists" text."): the footer keeps only the still to do & buy line
		footer = sel.tab ~= "instances" and ((api.lootShopText and api.lootShopText() or ""):gsub("^%s+", ""))
			or sel.raids and "Click a raid: its bosses and loot." or "Click a dungeon: its bosses and loot."
		win.way:Hide()
	end
	win.title:SetText("Gear Finder")
	-- 3.2.10 (user: "Move this line to after the Still to do & buy text."): on the gear sheet, the sheet's line
	-- ("Click a slot to see its list.", drawSheet) follows the to do & buy text
	-- 3.3.4: only while there is nothing to buy, so the costs stand alone (the count is the big score)
	if isHome() and sel.tab == "gear" and footer == "" then footer = sheetLine or "" end
	win.footer:SetText(footer)
	win.model:SetShown(not isHome() and n and n.kind == "inst" and g and g.d and not g.other and true or false)
	win.abil:SetShown(abil and true or false)
	win.abil:SetText(abilitiesMode and "Loot" or "Abilities")
	-- 3.2.6 (user: "Polish up the loot journal"): the shown footer buttons sit in one row from the right, with no gap
	-- for a hidden one, and the footer text ends before them
	local x = 22
	-- 3.2.10 (user: "Move \"Find items by stats >\" to the right side in the hint line box."): the footer's right end
	-- (not on that page itself)
	if win.statsLink then win.statsLink:SetShown(not (n and n.key == "statsearch")) end
	if win.simLink then win.simLink:SetShown(isHome() and sel.tab == "gear" and api.sheetExportReady() and true or false) end
	for _, b in ipairs({ win.statsLink, win.simLink, win.way, win.model, win.abil, win.wayIn }) do
		if b:IsShown() then
			b:ClearAllPoints()
			b:SetPoint("BOTTOMRIGHT", -x, 5)
			x = x + (b:GetWidth() or 80) + 6
		end
	end
	win.footer:SetPoint("RIGHT", win, "RIGHT", -(x + 4), 0)
	win.level.redraw()
	win.slot.redraw()
	win.slot:SetShown(not isHome())
	win.sort.redraw()
	win.sort:SetShown(not isHome())
	win.reverse.redraw()
	win.reverse:SetShown(not isHome() and (db().lootSort or "") ~= "")
	win.spec.redraw()
	win.spec:SetShown(sel.tab == "gear")
	win.class.redraw()
	win.class:SetShown(sel.tab == "gear")
	local back = sel.tab == "gear" and not isHome()
	win.back:SetShown(back)
	win.book:SetShown(not back)
	-- 3.2.6 (user: "Top bar"): the shown dropdowns in one row, right to left from the dials, no gap for a hidden one
	local right
	for _, x in ipairs({ { win.reverse, 14 }, { win.sort, 4 }, { win.slot, 8 }, { win.level, 8 }, { win.spec, 8 }, { win.class, 8 } }) do
		local b = x[1]
		if b:IsShown() then
			b:ClearAllPoints()
			if right then b:SetPoint("RIGHT", right, "LEFT", -x[2], 0)
			else b:SetPoint("RIGHT", win, "TOPRIGHT", win.closeButton and win.closeButton:IsShown() and -44 or -14, -21) end
			right = b
		end
	end
	win.title:SetPoint("RIGHT", right or win.closeButton, "LEFT", -8, 0)
	G.placeBar(n)
end
-- 3.3.4: the row under the title bar. On the sheet: whose lists, which one, what the enchant gems mean, the switches; on
-- a list page the path is on the left, so whose lists goes to the right ("Find items by stats" uses no list)
function G.placeBar(n)
	local home = isHome()
	local lists = home or not (n and n.kind == "stats")
	win.source:SetShown(lists); win.phase:SetShown(lists); win.listsFrom:SetShown(lists)
	win.legend:Hide()
	if not lists then return end
	win.source.redraw(); win.phase.redraw()
	-- (as wide as its list's name)
	win.phase:SetWidth(math.max(math.min(math.ceil(tonumber((win.phase.text:GetStringWidth())) or 80) + 34, 220), 100))
	win.listsFrom:ClearAllPoints(); win.source:ClearAllPoints(); win.phase:ClearAllPoints()
	if not home then
		win.phase:SetPoint("TOPRIGHT", win, "TOPRIGHT", -14, -42)
		win.source:SetPoint("RIGHT", win.phase, "LEFT", -8, 0)
		win.listsFrom:SetPoint("RIGHT", win.source, "LEFT", -8, 0)
		return
	end
	win.listsFrom:SetPoint("LEFT", win, "TOPLEFT", 14, -53)
	win.source:SetPoint("LEFT", win.listsFrom, "RIGHT", 8, 0)
	win.phase:SetPoint("LEFT", win.source, "RIGHT", 8, 0)
	-- (the gems' meaning: where there is room, and only with gems on the sheet: your own gear)
	local used = 14 + G.barWidth() + 14 + 28 + 18
	for _, t in ipairs({ win.showPvp, win.showRep, win.showT05 }) do used = used + (t:GetWidth() or 120) end
	win.legend:SetShown((win:GetWidth() or W) - used > (win.legend:GetWidth() or 190) + 8 and not (api.gearViewClass and api.gearViewClass()))
end
function G.barWidth()
	return (tonumber((win.listsFrom:GetStringWidth())) or 60) + 8 + (win.source:GetWidth() or 250) + 8 + (win.phase:GetWidth() or 120)
end

-- 3.2.6: the home page: a tile per instance -------------------------------------------------------------------------
-- 3.2.6 (user: "The tiles in the loot journal should be full art, similar to our dungeons and raid tiles."): each
-- tile of the other tabs borrows the picture of a place that fits it (the art the Instances tab already uses: no new
-- files). The value is an instance key of ART.
-- 3.2.6 (user: "Match relevant art to tiles more accurately."): the game's continent loading screens, for the tiles
-- tied to a zone and not a dungeon (as World Bosses uses them: 4:3, the middle cut to 2:1, a soft blur)
for key, file in pairs({ _Kalimdor = "LoadScreenKalimdor", _EasternKingdoms = "LoadScreenEasternKingdom",
	_Outdoors = "LoadScreenEnviroment" }) do
	ART[key] = LS .. file
	LOADSCREEN[key] = LS_CUT
	SOFT[key] = true
end

-- 3.2.6 (user: "Our gear finder tab should resemble a character sheet page."): the Gear Finder tab's home page. Your
-- slots as on the character sheet (left: head to off hand; right: hands to trinkets; ranged under the side panel),
-- each with its best drop from the dungeons and raids for your level (the reward arrows' score, the gain in percent).
-- On the right: the dungeon with the most upgrades (and the next ones, one page each). Click a slot: its full list.
local SHEET_LEFT = { { "head", 1, "Head" }, { "neck", 2, "Neck" }, { "shoulder", 3, "Shoulder" }, { "back", 15, "Back" },
	{ "chest", 5, "Chest" }, { "wrist", 9, "Wrist" }, { "mainhand", 16, "Main Hand" }, { "offhand", 17, "Off Hand" } }
local SHEET_RIGHT = { { "hands", 10, "Hands" }, { "waist", 6, "Waist" }, { "legs", 7, "Legs" }, { "feet", 8, "Feet" },
	{ "finger", 11, "Finger", 1 }, { "finger", 12, "Finger", 2 }, { "trinket", 13, "Trinket", 1 },
	{ "trinket", 14, "Trinket", 2 } }
local SHEET_RANGED = { "ranged", 18, "Ranged" }
local SHEET_OF_LOC = { INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
	INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands",
	INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger",
	INVTYPE_TRINKET = "trinket", INVTYPE_WEAPON = "mainhand", INVTYPE_2HWEAPON = "mainhand",
	INVTYPE_WEAPONMAINHAND = "mainhand", INVTYPE_SHIELD = "offhand", INVTYPE_HOLDABLE = "offhand",
	INVTYPE_WEAPONOFFHAND = "offhand", INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged",
	INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "ranged" }
-- the Gear finder slot list (GEAR_SLOTS key) a sheet slot opens
local SHEET_LIST = { mainhand = "onehand", finger = "finger", trinket = "trinket" }
local SLOT_ART = { head = "Head", neck = "Neck", shoulder = "Shoulder", back = "Chest", chest = "Chest",
	wrist = "Wrists", hands = "Hands", waist = "Waist", legs = "Legs", feet = "Feet", finger = "Finger",
	trinket = "Trinket", mainhand = "MainHand", offhand = "SecondaryHand", ranged = "Ranged" }
api.lootSheetSlots = { left = SHEET_LEFT, right = SHEET_RIGHT, ranged = SHEET_RANGED, ofLoc = SHEET_OF_LOC } -- (tests)
local sheetCache = { at = 0 }
do
	local forget = api.lootGearForget
	function api.lootGearForget() forget(); sheetCache.key = nil end
end
local sheetPage = 1
local sheetFrame -- (made on first use)
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE", "BAG_UPDATE_DELAYED" }) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", function() sheetCache.key = nil end)
end
-- { slots = { [sheet key] = { best first: { id, gain, pct, inst, boss } } }, dungeons = { most upgrades first:
-- { key, name, count, list = { { slot name, pct } } } }, places = dungeons looked in, waiting = items not read yet }
-- 3.2.6 (user: "The gear finder should source upgrades from our bis lists, then our bis alternative lists; not stat
-- weights."): each slot's items in list order (GearSources.lua api.gearListFor), up to the one you wear (what is under
-- it on the list is not better), that you can wear within 5 levels; the dungeons that drop the most of them
-- 3.2.6 (user: "Suggested Dungeon should open to that dungeon in ForeverDungeonJournal."): its name as DungeonJournal
-- has it (its dungeon list, names compared without "The", spaces and punctuation, and its short names), opened on its
-- bosses; else the journal opens on where the first item drops
local function plainName(s) return (tostring(s or ""):lower():gsub("^the ", ""):gsub("[^%w]", "")) end
local function journalName(fdj, name)
	if type(fdj.DB) ~= "table" then return nil end
	if fdj.DB[name] then return name end
	local want = plainName(name)
	for k in pairs(fdj.DB) do if type(k) == "string" and plainName(k) == want then return k end end
	for k, list in pairs(type(fdj.DUNGEON_SEARCH_ALIASES) == "table" and fdj.DUNGEON_SEARCH_ALIASES or {}) do
		for _, a in ipairs(type(list) == "table" and list or {}) do
			if plainName(a) == want and fdj.DB[k] then return k end
		end
	end
	return nil
end
function api.lootOpenInJournal(name, itemID)
	local fdj = rawget(_G, "ForeverDungeonJournal_NS")
	local frame = rawget(_G, "ForeverDungeonJournalFrame")
	if type(fdj) ~= "table" or not frame then return false end
	local jn = journalName(fdj, name)
	if jn and type(fdj.OpenBossPage) == "function" then
		if not frame:IsShown() then
			if type(fdj.ToggleJournal) == "function" then pcall(fdj.ToggleJournal) else frame:Show() end
		end
		return (pcall(fdj.OpenBossPage, jn, 1))
	end
	if itemID and type(fdj.OpenItemSource) == "function" then
		local ok, done = pcall(fdj.OpenItemSource, itemID)
		return ok and done and true or false
	end
	return false
end
api.lootJournalName = journalName -- (tests)
-- 3.3.3 (user: "Why can't I shift-rightclick bosses in our dungeon card to open that bosses loot in the dungeon journal
-- addon?"): DungeonJournal at a boss: in this dungeon by its name there, else in any dungeon with a boss of that name,
-- else this dungeon's first boss. False without DungeonJournal.
function api.openBossInJournal(boss)
	local fdj = rawget(_G, "ForeverDungeonJournal_NS")
	local frame = rawget(_G, "ForeverDungeonJournalFrame")
	if type(fdj) ~= "table" or not frame or type(fdj.DB) ~= "table" or type(fdj.OpenBossPage) ~= "function" then return false end
	if type(boss) ~= "table" or type(boss.name) ~= "string" then return false end
	local want = { [plainName(boss.name)] = true }
	if api.dungeonBossUnit then
		local a, b = api.dungeonBossUnit(boss)
		if a then want[plainName(a)] = true end
		if b then want[plainName(b)] = true end
	end
	local npc = tonumber(boss.npcID) or tonumber(boss.npc)
	local function indexIn(name)
		local e = fdj.DB[name]
		for i, b in ipairs(type(e) == "table" and type(e.bosses) == "table" and e.bosses or {}) do
			if type(b) == "table" then
				if (npc and b.npcID == npc) or want[plainName(b.name)] or (b.trash and boss.name == "Trash") then return i end
				for _, a in ipairs(type(b.aliases) == "table" and b.aliases or {}) do if want[plainName(a)] then return i end end
			end
		end
		return nil
	end
	local _, here = (api.lootHere or function() end)()
	local jn = here and journalName(fdj, here.name)
	local index = jn and indexIn(jn)
	if not index and boss.name ~= "Trash" then
		for name in pairs(fdj.DB) do
			local i = indexIn(name)
			if i then jn, index = name, i; break end
		end
	end
	if not jn then return false end
	if not frame:IsShown() then
		if type(fdj.ToggleJournal) == "function" then pcall(fdj.ToggleJournal) else frame:Show() end
	end
	return (pcall(fdj.OpenBossPage, jn, index or 1))
end

-- "AH 72g  Craft 40g+" (whole gold, else the short coins), or nil when neither is known
function api.lootPriceShort(id)
	local function coins(c) return c >= 10000 and ("%dg"):format(math.floor(c / 10000 + 0.5)) or api.lootShortCoins(c) end
	local parts = {}
	local ah = api.auctionPrice and api.auctionPrice(id)
	if ah then parts[#parts + 1] = "AH " .. coins(ah) end
	local cc, miss
	if api.lootCraftCost then cc, miss = api.lootCraftCost(id) end
	if cc then parts[#parts + 1] = "Craft " .. coins(cc) .. (miss and "+" or "") end
	if #parts == 0 then return nil end
	return "|cffe8c860" .. table.concat(parts, "  ") .. "|r"
end
local function sheetTag(x)
	if x.picked then return "|cff8fd0ffYour pick|r" end
	if x.collected then return "|cff5fd068BiS Collected|r" end
	if x.tier == "level" then return api.levelTag(x) end
	if x.standIn then return "|cffe8c860BiS|r" end
	-- (3.2.10: one of several good picks for a ring or trinket place the guide has no second best in slot item for)
	if x.option then return "|cffe8c860BiS Option|r" end
	-- (3.2.8: the guide's own word, "Offensive BiS" or "Good", when it has one)
	local w = x.id and api.ourBisRank and api.gearWithView(api.ourBisRank, x.id)
	if x.tier == "bis" then return "|cffe8c860" .. (w or "Best in slot") .. "|r" end
	return "|cff9fc0e0" .. (w or "Alternative") .. "|r"
end
-- 3.2.6 (user: "If for example Feralheart Legguards are your BIS, and you haven't acquired them or completed the 0.5 quest
-- chain, show in the suggested dungeons to acquire Wildheart Kilt"): the Tier 0 piece a Tier 0.5 piece is made from
-- (T05Prereq.lua), or nil when you own it already or did that chain step
local function questDone(q)
	local fn = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or rawget(_G, "IsQuestFlaggedCompleted")
	if type(fn) ~= "function" then return false end
	local ok, v = pcall(fn, q)
	return ok and v == true
end
function api.t05Needs(id)
	local p = ns.t05Prereq and ns.t05Prereq[id]
	if not p then return nil end
	local t0 = p[1]
	if (api.gearWearing and api.gearWearing(t0)) or (api.lootOwned and api.lootOwned(t0)) then return nil end
	local qs = ns.t05StepQuests and ns.t05StepQuests[p[2]]
	for _, q in ipairs(qs and qs[p[3]] or {}) do
		if questDone(q) then return nil end
	end
	return t0
end
-- 3.2.8 (user: "5"): the chance in percent of at least one of a dungeon's list items in one run (each item's drop
-- chance), or nil when no chance is known
function api.lootRunChance(list)
	local miss, any = 1, false
	for _, x in ipairs(list or {}) do
		local c = tonumber(x[5])
		if c and c > 0 then any = true; miss = miss * (1 - math.min(c, 100) / 100) end
	end
	if not any then return nil end
	return math.floor((1 - miss) * 100 + 0.5)
end
local function keepSheet(ck, now, res)
	if res.waiting == 0 then
		sheetCache.key, sheetCache.at, sheetCache.res = ck, now, res
	elseif C_Timer and C_Timer.After and not sheetCache.timer then
		-- (still reading items: drawn again in a second)
		sheetCache.timer = true
		C_Timer.After(1.1, function() sheetCache.timer = nil; if api.lootChanged then api.lootChanged() end end)
	end
	return res
end
-- 3.3.4 (user: "Let the player select gear to show instead within the list."): your picks (GearPicks.lua) on the finished
-- sheet: each takes its place, the automatic items move on, and the dungeons count the picked item instead
function G.applyPicks(res)
	if not api.gearPick then return res end
	local insts = data() and data().instances or {}
	local view = api.gearViewing and api.gearViewing()
	local any = false
	local function make(sk, inv, id)
		local g = api.gearSpecGroup and api.gearSpecGroup(id) or 1
		local info = api.lootItemInfo(id)
		if not info and not (api.lootItemMissing and api.lootItemMissing(id)) then res.waiting = res.waiting + 1 end
		local have = not view and ((api.gearWearing and api.gearWearing(id)) or (api.lootOwned and api.lootOwned(id))) and true or nil
		local e
		if res.level and res.cellOf then
			for _, x in ipairs(api.levelGearFor(inv)) do if x.id == id then e = res.cellOf(x) break end end
		end
		if not e then
			local tier = "alt"
			for _, x in ipairs(api.gearListFor(inv) or {}) do if x.id == id then tier = x.tier == "bis" and "bis" or "alt" break end end
			local src = api.lootSources and api.lootSources(id)
			src = src and src[1]
			e = { id = id, tier = tier, inst = src and src.key, boss = src and src.boss, npc = src and src.npc, g = g,
				instName = src and (src.inst or (src.reals and "Pix Xizzix: Tarnished Undermine Reals")) or (api.gearWhere and api.gearWhere(id)) or "",
				where = api.gearWhereShort and api.gearWhereShort(id), sfx = api.ourBisSuffix and api.ourBisSuffix(id) }
		end
		e.picked, e.collected = true, have
		return e
	end
	local byKey = {}
	for _, p in ipairs(res.dungeons) do byKey[p.key] = p end
	-- the dungeons' rows of a slot: out when drop says so
	local function dropRows(drop)
		for _, p in ipairs(res.dungeons) do
			for i = #p.list, 1, -1 do
				if drop(p.list[i]) then
					p.score = p.score * (#p.list - 1) / #p.list
					table.remove(p.list, i)
				end
			end
			p.count = #p.list
		end
	end
	for _, side in ipairs({ SHEET_LEFT, SHEET_RIGHT, { SHEET_RANGED } }) do
		for _, sl in ipairs(side) do
			local sk, place = sl[1], sl[4] or 1
			local id = api.gearPick(sk, place)
			if id then
				any = true
				local x = make(sk, sl[2], id)
				local out = res.slots[sk] or {}
				res.slots[sk] = out
				for i = #out, 1, -1 do if out[i].id == id then table.remove(out, i) end end
				place = math.min(place, #out + 1)
				table.insert(out, place, x)
				local gone = {}
				while #out > (sl[4] and 2 or 1) do gone[table.remove(out).id] = true end
				dropRows(function(r) return r[6] == sk and (not sl[4] or gone[r[3]] or r[4] and gone[r[4]] or r[3] == id) end)
				local t0 = not x.collected and api.t05Needs(id)
				local src = t0 and api.lootSources and api.lootSources(t0)
				src = src and src[1]
				local inst, item, need, npc, boss = x.inst, id, nil, x.npc, x.boss
				if src and src.key then inst, item, need, npc, boss = src.key, t0, id, src.npc, src.boss end
				if not x.collected and inst and insts[inst] then
					local p = byKey[inst]
					if not p then
						p = { key = inst, name = insts[inst].name, count = 0, score = 0, list = {} }
						byKey[inst] = p
						res.dungeons[#res.dungeons + 1] = p
					end
					p.list[#p.list + 1] = { sl[3], x.tier, item, need, npc and api.lootDropChance and api.lootDropChance(npc, item) or nil, sk, boss }
					p.count, p.score = #p.list, p.score + (x.tier == "bis" and 2 or 1)
				end
			end
		end
	end
	if not any then return res end
	local hand = api.gearPickHand()
	if hand == "two" then
		res.slots.offhand = nil
		res.unused = res.unused or {}
		res.unused.offhand = true
		dropRows(function(r) return r[6] == "offhand" end)
	end
	for i = #res.dungeons, 1, -1 do if #res.dungeons[i].list == 0 then table.remove(res.dungeons, i) end end
	table.sort(res.dungeons, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if a.score ~= b.score then return a.score > b.score end
		return a.name < b.name
	end)
	return res
end
local function gearSheet()
	local d = data()
	if not (d and api.gearListFor) then return { slots = {}, dungeons = {}, waiting = 0 } end
	-- 3.2.8 (user: other classes): another class's lists: built in its view, nothing of yours counts (worn, owned, level)
	if api.gearScopeWanted and api.gearScopeWanted() then return api.gearWithView(gearSheet) end
	local view = api.gearViewing and api.gearViewing()
	local at60 = api.gearAt60 and api.gearAt60()
	local ck = table.concat({ myLevel(), tostring(view), tostring(at60),
		tostring(api.ourBisSpec and select(2, api.ourBisSpec())), api.gearHideKey and api.gearHideKey() or "",
		tostring(api.levelPicksOn and api.levelPicksOn()), tostring(api.selfFound and api.selfFound()) }, "|")
	local now = GetTime and GetTime() or 0
	if sheetCache.key == ck and now - sheetCache.at < 60 then return sheetCache.res end
	-- 3.3.3: below level 60: the gear you can get now (LevelPicks.lua)
	if api.levelPicksOn and api.levelPicksOn() then
		local all = {}
		for _, l in ipairs({ SHEET_LEFT, SHEET_RIGHT, { SHEET_RANGED } }) do for _, sl in ipairs(l) do all[#all + 1] = sl end end
		return keepSheet(ck, now, G.applyPicks(api.levelSheet(all)))
	end
	local res = { slots = {}, dungeons = {}, waiting = 0 }
	local top, perInst, done = (view or at60) and 60 or myLevel() + 5, {}, {}
	-- (3.3.4: and not from the auction house for a Self-Found character, Hardcore.lua)
	local function forMe(id)
		return (not api.lootItemForMe or api.lootItemForMe(id)) and (view or not api.selfFoundCan or api.selfFoundCan(id))
	end
	local wearing = (not view and api.gearWearing) or function() return false end
	-- 3.2.10 (user: "If an item is unique, only suggest it once. For example persuader on fury warriors. The off-hand
	-- suggested should be an ironfoe for example."): a unique item shown or worn in one slot is skipped in the next
	-- (3.3.4: nor is an item you picked for a place: G.applyPicks puts it there)
	local usedUnique = api.gearPickIDs and api.gearPickIDs() or {}
	local hand = api.gearPickHand and api.gearPickHand()
	local isUnique = api.lootItemUnique or function() return false end
	for _, slot in ipairs({ SHEET_LEFT, SHEET_RIGHT, { SHEET_RANGED } }) do
		for _, sl in ipairs(slot) do
			local sk, inv = sl[1], sl[2]
			-- 3.2.8 (user: "add an X similar to the checkmark over slots that arent used. An off-hand cant be suggested if
			-- a 2 handed weapon is being suggested/worn for example."): the main hand shows a two-hand weapon, or shows
			-- nothing and you wear one: the off hand is not used
			if sk == "offhand" and not done[sk] then
				local mh = res.slots.mainhand and res.slots.mainhand[1]
				local two = mh and instant(mh.id) == "INVTYPE_2HWEAPON"
				if not mh and not view and GetInventoryItemID then
					local okW, w = pcall(GetInventoryItemID, "player", 16)
					two = okW and type(w) == "number" and not isSecret(w) and instant(w) == "INVTYPE_2HWEAPON"
				end
				if hand then two = hand == "two" end
				if two then done[sk] = true; res.unused = res.unused or {}; res.unused.offhand = true end
			end
			if not done[sk] then
				done[sk] = true
				local pairsSlot = sk == "finger" or sk == "trinket"
				local list, from = api.gearListFor(inv)
				res.from = res.from or from
				if list.reading then res.waiting = res.waiting + 1 end
				-- 3.2.6 (user: "with my spec set to Feral Both, it struggles to populate items"): a spec made of two lists
				-- counts what you own per list (api.gearSpecGroup): owning the Feral DPS head no longer hides the Feral
				-- Tank one
				local out, worn, limit = {}, {}, pairsSlot and 2 or 1
				local got = {} -- (3.2.8: best in slot items you wear or have)
				-- 3.2.8 (user: ""Defiler's Leather Shoulders" should say BIS, as the alliance BIS is not available to
				-- me."): a best in slot item the game cannot show you (not seen in WoW Forever yet, or not for your side):
				-- the next item you can get stands in as best in slot
				local lost = {}
				local outN = {} -- (items shown, per list)
				local groupOf = api.gearSpecGroup or function() return 1 end
				-- (user: "Remember weapon rules; Ironfoe is a mainhand only weapon. It has to be equiped in the main hand,
				-- which would put Persuader in the off-hand."): a unique one-hand weapon the off hand list has too goes to
				-- the off hand (where it is best in slot) when a main-hand-only weapon of the main hand list can take the main hand
				-- 3.2.10 (user: "Instead of listing nothing is better for a feral tank's second trinket, signify multiple
				-- utility options as BiS instead of one hard BiS."): a ring or trinket list with fewer best in slot items
				-- than places: its alternatives are best in slot options for the other place
				local bisN = {}
				if pairsSlot then for _, y in ipairs(list) do if y.tier == "bis" then local gg = groupOf(y.id); bisN[gg] = (bisN[gg] or 0) + 1 end end end
				local function optAlt(gg) return pairsSlot and (bisN[gg] or 0) < limit end
				local giveOH = {}
				if sk == "mainhand" then
					local ohList = api.gearListFor(17) or {}
					local ohHas = {}
					for _, y in ipairs(ohList) do if y.tier == "bis" then ohHas[y.id] = true end end
					local mainOnly = false
					for _, y in ipairs(list) do
						if y.tier ~= "skip" and instant(y.id) == "INVTYPE_WEAPONMAINHAND" and not wearing(y.id)
							and not (not view and api.lootOwned and api.lootOwned(y.id))
							and (view or not api.lootUsableIn or api.lootUsableIn(y.id, 16))
							and forMe(y.id) then mainOnly = y; break end
					end
					if mainOnly then
						local any = false
						for _, y in ipairs(list) do
							if ohHas[y.id] and instant(y.id) == "INVTYPE_WEAPON" and isUnique(y.id)
								and (view or not api.lootUsableIn or api.lootUsableIn(y.id, 17)) then giveOH[y.id], any = true, true end
						end
						-- (then the main-hand-only weapon is the main hand's pick)
						if any then
							local re = { mainOnly }
							for _, y in ipairs(list) do if y ~= mainOnly then re[#re + 1] = y end end
							list = re
						end
					end
				end
				for _, x in ipairs(list) do
					local g = groupOf(x.id)
					local loc = instant(x.id)
					-- (user: "The gear finder shouldn't recommend items you own"): one in your bags or the bank counts as
					-- worn: never suggested, and nothing below it either
					-- (3.2.8 user: "I have 1 of 2 bis rings for feral dps, don julio's band equipped, so it should mark one
					-- slot in sheet to complete, and not offer me an alternative. This should work the same for trinkets."):
					-- the items shown and the ones you have together fill the slot's places
					if (worn[g] or 0) + (outN[g] or 0) >= limit then
						-- (this list is done)
					elseif usedUnique[x.id] or giveOH[x.id] or (hand == "one" and sk == "mainhand" and loc == "INVTYPE_2HWEAPON") then
						-- (a unique item another slot already has, or one the off hand gets)
					elseif wearing(x.id) or (not view and api.lootOwned and api.lootOwned(x.id)) then
						worn[g] = (worn[g] or 0) + 1
						if isUnique(x.id) then usedUnique[x.id] = true end
						if x.tier == "bis" then got[#got + 1] = x
						elseif x.tier == "alt" and optAlt(g) then got[#got + 1] = { id = x.id, tier = "bis", g = g, option = true } end
					-- (a one-hand weapon in the off hand: when you can wear one there, LootExtras.lua api.lootUsableIn)
					elseif x.tier == "bis" and (not forMe(x.id)
						or (api.lootItemMissing and not api.lootItemInfo(x.id) and api.lootItemMissing(x.id))) then
						lost[g] = (lost[g] or 0) + 1
					elseif (not loc or SHEET_OF_LOC[loc] == sk or (sk == "offhand" and loc == "INVTYPE_WEAPON"))
						and (view or not api.lootUsableIn or api.lootUsableIn(x.id, inv))
						and forMe(x.id) then
						local info = api.lootItemInfo(x.id)
						if not info then
							if not (api.lootItemMissing and api.lootItemMissing(x.id)) then res.waiting = res.waiting + 1
							elseif x.tier == "bis" then lost[g] = (lost[g] or 0) + 1 end
						elseif (info.minLevel or 0) <= top then
							local tier, standIn = x.tier, nil
							if tier ~= "bis" and (lost[g] or 0) > 0 then tier, standIn, lost[g] = "bis", true, lost[g] - 1 end
							local src = api.lootSources and api.lootSources(x.id)
							src = src and src[1]
							local key = src and src.key
							out[#out + 1] = { id = x.id, tier = tier, standIn = standIn, inst = key, boss = src and src.boss, npc = src and src.npc, g = g,
								instName = src and (src.inst or (src.reals and "Pix Xizzix: Tarnished Undermine Reals"))
									or (api.gearWhere and api.gearWhere(x.id)) or "",
								where = api.gearWhereShort and api.gearWhereShort(x.id), sfx = api.ourBisSuffix and api.ourBisSuffix(x.id),
								option = tier == "alt" and optAlt(g) or nil }
							outN[g] = (outN[g] or 0) + 1
							if isUnique(x.id) then usedUnique[x.id] = true end
						end
					end
				end
				-- the dungeons: the items each slot shows (two for rings and trinkets; per list for a spec of two lists)
				local taken = {}
				for _, x in ipairs(out) do
				  if (taken[x.g] or 0) < limit then
					taken[x.g] = (taken[x.g] or 0) + 1
					local inst, item, need, npc = x.inst, x.id, nil, x.npc
					-- (a Tier 0.5 piece: the dungeon of the Tier 0 piece it is made from)
					local t0 = api.t05Needs(x.id)
					local src = t0 and api.lootSources and api.lootSources(t0)
					src = src and src[1]
					if src and src.key then inst, item, need, npc = src.key, t0, x.id, src.npc end
					local e = inst and d.instances[inst]
					if e then
						local p = perInst[inst] or { key = inst, name = e.name, count = 0, score = 0, list = {} }
						perInst[inst] = p
						p.count = p.count + 1
						p.score = p.score + (x.tier == "bis" and 2 or 1)
						-- 3.2.6 (user: "Put a drop % on the bottom right of box for items in suggested dungeon")
						p.list[#p.list + 1] = { sl[3], x.tier, item, need, npc and api.lootDropChance(npc, item) or nil,
							sk, src and src.key == inst and src.boss or x.inst == inst and x.boss or nil }
					end
				  end
				end
				-- 3.2.8 (user: "For slots with "Nothing better on our lists", instead show the BIS item, with a green
				-- checkmark on the item picture, and replace "BiS" with "BiS Collected" in green."): a slot (or a ring or
				-- trinket place) with nothing to get shows the best in slot item you have
				for _, x in ipairs(got) do
					if #out >= limit then break end
					out[#out + 1] = { id = x.id, tier = "bis", collected = true, g = x.g, sfx = api.ourBisSuffix and api.ourBisSuffix(x.id),
						instName = api.gearWhere and api.gearWhere(x.id) or "",
						where = api.gearWhereShort and api.gearWhereShort(x.id) }
				end
				if #out > 0 then res.slots[sk] = out end
			end
		end
	end
	for _, p in pairs(perInst) do
		table.sort(p.list, function(a, b) if a[2] ~= b[2] then return a[2] == "bis" end return a[1] < b[1] end)
		res.dungeons[#res.dungeons + 1] = p
	end
	table.sort(res.dungeons, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if a.score ~= b.score then return a.score > b.score end
		return a.name < b.name
	end)
	return keepSheet(ck, now, G.applyPicks(res))
end
api.lootGearSheet = gearSheet -- (tests)
-- 3.2.8 (user: "2(after "Click a tile to open it.")"): what the items the sheet shows still cost, together: Reals (and
-- how many you have), honor, marks and other tokens, and gold (the vendor's price, else the auction price). "" if none.
function api.lootShopText()
	local res = gearSheet()
	local reals, gold, toks, order = 0, 0, {}, {}
	-- (user: "Add to that line if you need a certain reputation level and if you need a certain pvp rank still"):
	-- the highest standing each reputation still needs, and the highest PvP rank still needed
	local needRep, repOrder, needRank = {}, {}, 0
	local okF, fac = pcall(UnitFactionGroup or function() end, "player")
	local myRank = 0
	local okR, rid = pcall(rawget(_G, "UnitPVPRank") or function() end, "player")
	if okR and type(rid) == "number" and not isSecret(rid) then
		local okI, _, num = pcall(rawget(_G, "GetPVPRankInfo") or function() end, rid)
		myRank = (okI and type(num) == "number" and not isSecret(num)) and num or math.max(0, rid - 4)
	end
	local function needs(vc)
		if type(vc.r) == "number" and vc.r > myRank and vc.r > needRank then needRank = vc.r end
		if type(vc.st) == "number" and vc.rep then
			local rep = tostring(vc.rep)
			if rep:find(" / ", 1, true) then
				for part in (rep .. " / "):gmatch("(.-) / ") do
					if okF and api.lootRepSideByName and api.lootRepSideByName(part) == fac then rep = part end
				end
			end
			local have = api.lootFactionStanding and api.lootFactionStanding(0, rep)
			if not (type(have) == "number" and have >= vc.st) then
				if not needRep[rep] then repOrder[#repOrder + 1] = rep end
				if (needRep[rep] or 0) < vc.st then needRep[rep] = vc.st end
			end
		end
	end
	local function count(x)
		-- 3.2.10 (user: "I have the Amulet of the Darkmoon, but it still says I still have 1200 darkmoon faire tickets
		-- to acquire"): a best in slot item you have shows on the sheet (collected) but costs nothing more
		if not x or x.collected then return end
		local src = api.lootSources and api.lootSources(x.id)
		src = src and src[1]
		if src and type(src.reals) == "number" then reals = reals + src.reals; return end
		local vc = api.vendorCost and api.vendorCost(x.id)
		if vc then needs(vc) end
		if vc and (vc.m or vc.c) then
			gold = gold + (tonumber(vc.m) or 0)
			for _, t in ipairs(vc.c or {}) do
				local k = t.id or t.name or "?"
				if not toks[k] then toks[k] = { n = 0, t = t }; order[#order + 1] = k end
				toks[k].n = toks[k].n + (tonumber(t.n) or 0)
			end
			return
		end
		local ah = api.auctionPrice and api.auctionPrice(x.id)
		if type(ah) == "number" then gold = gold + ah end
	end
	for _, list in ipairs({ SHEET_LEFT, SHEET_RIGHT, { SHEET_RANGED } }) do
		for _, sl in ipairs(list) do
			local items = res.slots[sl[1]]
			count(items and items[sl[4] or 1])
		end
	end
	local parts = {}
	if reals > 0 then
		local ic = currencyIcon()
		parts[#parts + 1] = ("%d %s"):format(reals, ic and ("|T%s:14|t"):format(ic) or "Reals")
	end
	-- (user: "Still to buy: N/reals ICON  N/honor ICON MARK N/gold"): Reals, then honor, then marks and other tokens, then gold
	local sorted = {}
	for _, k in ipairs(order) do if toks[k].t.name == "Honor" then sorted[#sorted + 1] = k end end
	for _, k in ipairs(order) do if toks[k].t.name ~= "Honor" then sorted[#sorted + 1] = k end end
	for _, k in ipairs(sorted) do
		local e = toks[k]
		local ic = e.t.icon
		if not ic and e.t.id and C_Item and C_Item.GetItemIconByID then
			local ok, v = pcall(C_Item.GetItemIconByID, e.t.id)
			if ok and not isSecret(v) then ic = v end
		end
		-- (user: "for pvp marks and handins N/10"): an item cost (marks, hand-in items) shows "have/need"
		local num = tostring(e.n)
		local fn = e.t.id and ((C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount"))
		if fn then
			local ok, have = pcall(fn, e.t.id, true)
			if ok and type(have) == "number" and not isSecret(have) then num = ("%d/%d"):format(have, e.n) end
		end
		parts[#parts + 1] = ic and ("%s |T%s:14|t"):format(num, tostring(ic)) or ("%s %s"):format(num, tostring(e.t.name or "tokens"))
	end
	-- (user: "gold icon after N/gold"): whole gold, rounded up, then the gold coin
	if gold > 0 then parts[#parts + 1] = ("%d |TInterface\\MoneyFrame\\UI-GoldIcon:14|t"):format(math.ceil(gold / 10000)) end
	if needRank > 0 then parts[#parts + 1] = ("Rank %d"):format(needRank) end
	for _, r in ipairs(repOrder) do
		local STAND = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" }
		parts[#parts + 1] = ("|T%s:16|t %s with %s"):format(G.ICON .. (okF and fac == "Horde" and "BannerRed" or "BannerBlue"), api.vendorStanding and api.vendorStanding(needRep[r]) or STAND[needRep[r]] or tostring(needRep[r]), r)
	end
	if #parts == 0 then return "" end
	-- (user: "Change line to "Still to do:"" / ""Still to do & buy:"")
	return "  |cfff0c060Still to do & buy:|r   |cfff2e6c8" .. table.concat(parts, "      ") .. "|r"
end
-- 3.2.10 (user: "Instead of our gear finder looking like the first picture, and clicking an item opens a new page with
-- list. Make it look more like the second picture, where clicking an item opens a list beside seamlessly."): a slot
-- click opens its Gear finder list on the right of the sheet (the sheet stays); a second click on it closes the list
-- (the suggested dungeon shows again). sheetPick: { cell, sub = the GEAR_SLOTS index, ench = the enchants only }
-- 3.2.10 (user: "the new buttons to select the enchant on that item slot"): ench: the slot's enchant button
local function openSheetSlot(sk, id, cell, ench)
	ench = ench and true or false
	if sheetPick and cell and sheetPick.cell == cell and sheetPick.ench == ench then
		sheetPick = nil
	else
		local want = SHEET_LIST[sk] or sk
		if sk == "mainhand" and id and instant(id) == "INVTYPE_2HWEAPON" then want = "twohand" end
		local sub = 1
		for i, sl in ipairs(GEAR_SLOTS) do if sl.key == want then sub = i end end
		sheetPick = { cell = cell, sub = sub, key = sk, ench = ench }
		itemOffset = 0
	end
	sel.tab, sel.home = "gear", true
	refresh()
	if sheetPick and sheetFrame and api.animSheetList then
		api.animSheetList(sheetFrame.placeList, { sheetFrame.listHead, sheetFrame.hero, sheetFrame.enchLine, win.items })
	end
end
api.lootSheetPick = function() return sheetPick end -- (tests)
-- 3.3.4 (user: the "Trail" look, from the concept picture): a slot of the sheet: a round picture with its quality's ring,
-- its name and where it is from beside it. side: "left" (text on its right), "right", or "strip" (the row at the bottom).
-- An item you have steps back (dim, the orange check); a slot not used has the X; G.light lights the slots of a boss
local function sheetCell(parent, side, level)
	local c = CreateFrame("Button", nil, parent)
	c:SetFrameLevel(level)
	c.side, c.right = side, side == "right"
	c.unused, c.lit, c.item, c.inv, c.lay, c.ench = false, false, false, false, false, false
	c.pic = T.icon(c, 50)
	c.icon = c.pic.pic
	-- (the picked slot, or one the boss under the mouse can fill: a gold ring and a soft glow; it does not move)
	c.glow = CreateFrame("Frame", nil, c)
	c.glow:SetFrameLevel(level)
	c.glow.soft = G.tex(c.glow, "BACKGROUND", "TrailGlow", -2)
	c.glow.soft:SetPoint("CENTER")
	c.glow.soft:SetVertexColor(0.957, 0.776, 0.329, 1)
	c.glow.ring = G.tex(c.glow, "BACKGROUND", "TrailRing", -1)
	c.glow.ring:SetAllPoints()
	c.glow.ring:SetVertexColor(0.957, 0.776, 0.329, 1)
	c.glow:Hide()
	c.over = CreateFrame("Frame", nil, c)
	c.over:SetFrameLevel(level + 3)
	c.over:SetAllPoints(c.pic)
	c.check = G.tex(c.over, "OVERLAY", "TrailCheck")
	c.check:Hide()
	c.cross = c.over:CreateTexture(nil, "OVERLAY")
	c.cross:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
	c.cross:Hide()
	c.name = makeText(c, "GameFontNormal", 14)
	c.sub = makeText(c, "GameFontHighlightSmall", 12, T.C.label)
	c.pct = makeText(c, "GameFontNormal", 16, T.C.big)
	for _, t in ipairs({ c.name, c.sub }) do
		t:SetJustifyH(c.right and "RIGHT" or "LEFT")
		t:SetWordWrap(true)
	end
	if c.sub.SetMaxLines then pcall(c.sub.SetMaxLines, c.sub, 2) end
	c.hl = G.tex(c, "HIGHLIGHT", "TrailGlow")
	c.hl:SetPoint("CENTER", c.pic, "CENTER")
	c.hl:SetVertexColor(1, 0.9, 0.6, 0.6)
	c:RegisterForClicks("LeftButtonUp")
	c:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		if self.item then
			pcall(GameTooltip.SetHyperlink, GameTooltip, api.lootSuffixLink(self.item.id, self.item.sfx))
			GameTooltip:AddLine(" ")
			if self.item.collected then
				GameTooltip:AddLine(self.item.picked and "You have it" or "Best in slot: you have it", 0.37, 0.82, 0.41)
				local at = api.lootOwnedWhere(self.item.id)
				if at == "bank" then GameTooltip:AddLine("It is in your bank", 1, 0.38, 0.31)
				elseif at == "bags" then GameTooltip:AddLine("It is in your bags", 0.37, 0.82, 0.41) end
			else
				GameTooltip:AddLine(self.item.boss and ("%s, %s"):format(tostring(self.item.boss), tostring(self.item.instName))
					or tostring(self.item.instName), 0.85, 0.85, 0.85)
			end
			if self.item.where or self.item.instName then
				local p = not self.item.collected and api.lootPriceShort and api.lootPriceShort(self.item.id)
				if p then GameTooltip:AddLine(p) end
			end
			GameTooltip:AddLine(sheetTag(self.item))
			local eo = G.enchPick(self.key, self.item.id)
			if eo then GameTooltip:AddLine("Enchant, your pick: |cff5fd0ff" .. tostring(eo.n) .. "|r", 0.85, 0.85, 0.85, true) end
			GameTooltip:AddLine(sheetPick and sheetPick.cell == self and "Click: close the list"
				or ("Click: every upgrade for your %s, and pick another one"):format(self.slotName:lower()), 0.56, 0.75, 0.94)
			GameTooltip:AddLine("Shift-click: link it", 0.56, 0.75, 0.94)
		else
			GameTooltip:SetText(self.slotName, 1, 0.82, 0)
			GameTooltip:AddLine(self.unused and "Not used: the main hand is a two-hand weapon."
				or "No drop for your level is better than what you wear.", 0.85, 0.85, 0.85, true)
			GameTooltip:AddLine("Click: this slot's list, on the right", 0.56, 0.75, 0.94)
		end
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", function() GameTooltip:Hide() end)
	c:SetScript("OnClick", function(self)
		local info = self.item and api.lootItemInfo(self.item.id)
		if info and info.link and IsShiftKeyDown and IsShiftKeyDown() and HandleModifiedItemClick
			and HandleModifiedItemClick(info.link) then return end
		openSheetSlot(self.key, self.item and self.item.id, self)
	end)
	return c
end
-- a slot's size: w x h, its picture's size; bare: the picture only (the sheet folded beside a list)
function G.layCell(c, w, h, size, bare)
	c.bare = bare
	c.small = c.side == "strip" and size < 46
	local key = w .. "/" .. h .. "/" .. size .. "/" .. tostring(bare)
	if c.lay == key then return end
	c.lay = key
	c:SetSize(w, h)
	c.pic:SetSize(size, size)
	c.pic:ClearAllPoints()
	if bare then c.pic:SetPoint("CENTER") else c.pic:SetPoint(c.right and "RIGHT" or "LEFT") end
	c.glow:SetSize(size + 6, size + 6)
	c.glow:ClearAllPoints()
	c.glow:SetPoint("CENTER", c.pic, "CENTER")
	c.glow.soft:SetSize((size + 6) * 1.5, (size + 6) * 1.5)
	c.hl:SetSize(size * 1.5, size * 1.5)
	local badge = math.max(math.floor(size * 0.36), 14)
	for _, t in ipairs({ c.check, c.cross }) do
		t:SetSize(badge, badge)
		t:ClearAllPoints()
		if c.right then t:SetPoint("BOTTOMLEFT", c.pic, "BOTTOMLEFT", -2, -1) else t:SetPoint("BOTTOMRIGHT", c.pic, "BOTTOMRIGHT", 2, -1) end
	end
	local pad = c.side == "strip" and 8 or 12
	c.textX, c.textW = size + pad, math.max(w - size - pad - 2, 20)
	local f, _, fl = c.name:GetFont()
	if f then c.name:SetFont(f, c.small and 12 or 14, fl) end
	f, _, fl = c.sub:GetFont()
	if f then c.sub:SetFont(f, c.small and 11 or 12, fl) end
	c.name:SetWidth(c.textW)
end
-- the words beside a slot: the name over the line under it (line, its drop chance), or the name alone in the middle
function G.cellText(c, name, line, pct)
	local shown = not c.bare
	c.name:SetShown(shown); c.sub:SetShown(shown); c.pct:SetShown(shown and pct ~= nil and not c.small)
	c.name:SetText(name)
	local ptext = pct and G.pct(pct) or ""
	-- (a narrow slot: the chance first, in the wrapped line)
	c.sub:SetText(c.small and pct and ("|cfff4c654%s|r %s"):format(ptext, line) or line)
	c.pct:SetText(ptext)
	if not shown then return end
	local edge, sign = c.right and "RIGHT" or "LEFT", c.right and -1 or 1
	c.name:ClearAllPoints()
	c.sub:ClearAllPoints()
	c.pct:ClearAllPoints()
	if line == "" then
		c.name:SetPoint(edge, c, edge, sign * c.textX, 0)
		return
	end
	-- (name and line together in the slot's middle; a long name in a narrow slot leaves one line: the chance alone)
	local nh = math.max(math.ceil(tonumber((c.name:GetStringHeight())) or 14), 13)
	local tight = c.small and nh > 32
	if tight and pct then c.sub:SetText(("|cfff4c654%s|r"):format(ptext)) end
	if c.small and nh > 46 then
		c.sub:SetText("")
		c.name:SetPoint(edge, c, edge, sign * c.textX, 0)
		return
	end
	c.sub:SetWidth(c.textW)
	c.sub:SetWordWrap(not tight and not (pct and not c.small))
	local sh = pct and not c.small and 14 or math.max(math.ceil(tonumber((c.sub:GetStringHeight())) or 12), 11)
	local up = math.floor((nh - sh) / 2)
	c.name:SetPoint("BOTTOM" .. edge, c, edge, sign * c.textX, 1 - up)
	if pct and not c.small then
		local pw = math.ceil(tonumber((c.pct:GetStringWidth())) or 30) + 2
		G.fit(c.sub, c.textW - pw - 6)
		if c.right then
			c.pct:SetPoint("TOPRIGHT", c, "RIGHT", -c.textX, -up)
			c.sub:SetPoint("RIGHT", c.pct, "LEFT", -6, 0)
		else
			c.sub:SetPoint("TOPLEFT", c, "LEFT", c.textX, -3 - up)
			c.pct:SetPoint("LEFT", c.sub, "RIGHT", 6, 0)
		end
	else
		c.sub:SetPoint("TOP" .. edge, c, edge, sign * c.textX, -1 - up)
	end
end
-- where a sheet item is from, in short words, and a boss drop's chance
function G.source(x)
	if x.collected then
		local at = api.lootOwnedWhere and api.lootOwnedWhere(x.id)
		return at == "bank" and "|cffff615cIn your bank|r" or at == "bags" and "In your bags" or "You wear it"
	end
	if x.tier == "level" and api.levelLine then return api.levelLine(x) end
	if x.boss and not (ns.t05Prereq and ns.t05Prereq[x.id]) then
		return tostring(x.boss), x.npc and api.lootDropChance(x.npc, x.id) or nil
	end
	-- (a reputation's item with a gold price: "Exalted, 12 gold"; the reputation is in the tooltip and the line below)
	local vc = api.vendorCost and api.vendorCost(x.id)
	if vc and vc.st and not vc.c and not vc.r and (tonumber(vc.m) or 0) > 0 and api.vendorStanding then
		return ("%s, %s"):format(api.vendorStanding(vc.st), G.gold(vc.m))
	end
	return (tostring(x.where or x.instName or ""):gsub("^Pix Xizzix: ", ""))
end
function G.paintGlow(c)
	c.glow:SetShown(c.lit or (sheetPick ~= nil and sheetPick.cell == c and not sheetPick.ench))
end
local function paintCell(c, slot, x)
	c.key, c.slotName, c.item, c.inv, c.place = slot[1], slot[3], x or false, slot[2], slot[4] or 1
	local mine = x and x.collected and true or false
	c.check:SetShown(mine)
	if mine then api.lootPaintOwned(c.check, x.id) end
	c.cross:SetShown(c.unused and true or false)
	G.paintGlow(c)
	c.pic:SetAlpha(mine and 0.62 or c.unused and 0.5 or 1)
	for _, t in ipairs({ c.name, c.sub, c.pct }) do t:SetAlpha(mine and 0.8 or 1) end
	if x then
		local info, icon = api.lootItemInfo(x.id)
		local q = info and info.quality or 1
		c.pic:Set(info and info.icon or icon or itemIcon(x.id) or G.ICON .. "Question", G.ring(q))
		c.icon:SetDesaturated(false)
		c.icon:SetAlpha(1)
		local line, pct = G.source(x)
		if not mine then
			-- (the guide's word where it is not plain best in slot; level gear has its level or place in the line)
			if (x.picked or x.tier ~= "level") and (x.tier ~= "bis" or x.option or x.picked) and not c.small then line = sheetTag(x) .. "  " .. line end
			-- 3.2.9 (user: "I still dont see AH Value/Craft Cost on the gearfinder char sheet"): an item still to get shows
			-- its auction price and its craft cost, in whole gold
			local p = api.lootPriceShort and api.lootPriceShort(x.id)
			if p then line = line .. "  " .. p end
		end
		G.cellText(c, info and ("|cff%s%s%s|r"):format(Q[q] or "ffffff", info.name, x.sfx and (" " .. x.sfx) or "") or ("|cff9d9d9dItem %d|r"):format(x.id),
			c.side == "strip" and mine and "" or mine and ("|cffa39a89%s|r"):format(line) or line, pct)
	else
		-- (the game's own empty slot picture, round)
		c.pic:Set("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (SLOT_ART[slot[1]] or "Chest"), T.C.todo)
		local s = (c.pic:GetWidth() or 40) * 0.94
		c.icon:SetSize(s, s)
		c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		c.icon:SetDesaturated(true)
		c.icon:SetAlpha(0.6)
		G.cellText(c, ("|cffa39a89%s|r"):format(slot[3]), c.unused and "Not used"
			or api.levelPicksOn and api.levelPicksOn() and (c.small and "Nothing better" or "Nothing better at your level")
			or c.small and "Nothing better" or "Nothing better on our lists")
	end
end
-- the slots a boss's items go in light up (list: the suggested dungeon's entries); nil: none. No animation (user)
function G.light(list)
	local s = win and rawget(win, "sheet")
	if not s then return end
	local all = {}
	for _, c in ipairs(s.cells) do all[#all + 1] = c; c.lit = false end
	all[#all + 1] = s.ranged; s.ranged.lit = false
	for _, x in ipairs(list or {}) do
		local hit = false
		for _, c in ipairs(all) do
			if c.item and (c.item.id == x[3] or c.item.id == x[4]) and not c.item.collected then c.lit, hit = true, true end
		end
		if not hit then for _, c in ipairs(all) do if c.key == x[6] then c.lit = true end end end
	end
	for _, c in ipairs(all) do G.paintGlow(c) end
end
-- a suggested dungeon's bosses that drop its list items, in the dungeon's own order (what is no boss, as the trash, last):
-- { { name, npc, d, other, gap = bosses between it and the one before, items = { entries } } }
function api.lootBossTrail(key, list)
	local e = data() and data().instances[key]
	local place, n = {}, 0
	for _, other in ipairs({ false, true }) do
		for _, b in ipairs(e and e.bosses or {}) do
			if notBoss(b) == other and not place[b.name] then n = n + 1; place[b.name] = { n, b, other } end
		end
	end
	local out, by = {}, {}
	for _, x in ipairs(list or {}) do
		local p = x[7] and place[x[7]]
		local nm = p and x[7] or "Boss not known"
		local r = by[nm]
		if not r then
			r = { name = nm, at = p and p[1] or 999, npc = p and p[2].npc, d = p and p[2].d, other = not p or p[3], gap = 0, items = {} }
			by[nm] = r
			out[#out + 1] = r
		end
		r.items[#r.items + 1] = x
	end
	table.sort(out, function(a, b) return a.at < b.at end)
	for i = 2, #out do if not out[i].other then out[i].gap = out[i].at - out[i - 1].at - 1 end end
	return out
end
-- a boss's round picture (the game's flat portrait of its look; a skull, or a bag for what is no boss)
function G.face(node, b, o)
	local fn = rawget(_G, "SetPortraitTextureFromCreatureDisplayID")
	local d = fn and not b.other and type(b.d) == "number" and b.d or false
	if node.ftpFace ~= d or node.ftpFaceSize ~= o.size then node.ftpFile = nil end -- (drawn again)
	local new = node.ftpFile == nil or type(node.ftpFile) == "function"
	o.icon = b.other and G.TEX .. "LootBag" or G.TEX .. "Skull"
	node:Set(o)
	node.pic:SetAlpha(1)
	if d and new then
		node.pic:SetSize(o.size * 0.94, o.size * 0.94)
		node.pic:SetTexCoord(0, 1, 0, 1)
		pcall(fn, node.pic, d)
	end
	node.ftpFace, node.ftpFaceSize = d, o.size
end
-- a round arrow button of the suggested dungeon (dir: -1 back, 1 next)
function G.pageButton(parent, dir)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(24, 24)
	b.disc = G.tex(b, "BACKGROUND", "CircleHD")
	b.disc:SetAllPoints()
	b.disc:SetVertexColor(0.059, 0.047, 0.039, 0.9)
	b.ring = G.tex(b, "BORDER", "TrailRing")
	b.ring:SetAllPoints()
	b.arrow = G.tex(b, "ARTWORK", "TrailPlay")
	b.arrow:SetSize(12, 12)
	b.arrow:SetPoint("CENTER", dir, 0)
	if dir < 0 then b.arrow:SetTexCoord(1, 0, 0, 1) end
	b.hl = G.tex(b, "HIGHLIGHT", "CircleHD")
	b.hl:SetAllPoints()
	b.hl:SetVertexColor(1, 0.9, 0.6, 0.15)
	function b.Mark(self, on)
		if self.SetEnabled then self:SetEnabled(on) end
		self.ring:SetVertexColor(on and 0.541 or 0.3, on and 0.416 or 0.28, on and 0.184 or 0.25, 1)
		self.arrow:SetVertexColor(on and 0.941 or 0.42, on and 0.753 or 0.4, on and 0.376 or 0.36, 1)
	end
	return b
end
-- the suggested dungeon's page: dir pages on (the panel slides, as before)
function G.turnPage(dir)
	local sd = sheetFrame.side
	sheetPage, G.bossOffset = sheetPage + dir, 0
	if api.lootWindowRefresh then api.lootWindowRefresh() end
	if api.animSheetSlide then
		local parts = { sd.tile }
		for _, r in ipairs(sd.rows) do parts[#parts + 1] = r end
		api.animSheetSlide(sd.place, parts, dir)
	end
end
-- one boss of the trail: his round picture, his name, and a line per list item with its chance
function G.bossRow(sd, i)
	local r = sd.rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, sd)
	r.entry = false
	r.bg = r:CreateTexture(nil, "BACKGROUND", nil, -1)
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(0.941, 0.753, 0.376, 0.12)
	r.edge = {}
	for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
		local t = r:CreateTexture(nil, "BORDER")
		t:SetPoint(e[1]); t:SetPoint(e[2])
		if e[3] then t:SetWidth(1) else t:SetHeight(1) end
		t:SetColorTexture(0.941, 0.753, 0.376, 0.45)
		r.edge[#r.edge + 1] = t
	end
	r.node = T.node(r, 38)
	r.node:SetPoint("LEFT", r, "LEFT", 8, 0)
	-- the trail's piece up to the boss before, and a dot for each boss between them that has nothing for you
	r.rail = r:CreateTexture(nil, "BACKGROUND", nil, -2)
	r.rail:SetWidth(2)
	r.dots = {}
	for k = 1, 3 do
		r.dots[k] = G.tex(r, "BORDER", "CircleHD")
		r.dots[k]:SetSize(6, 6)
	end
	r.name = makeText(r, "GameFontHighlightSmall", 12, T.C.label)
	r.name:SetPoint("TOPLEFT", 56, -5)
	r.name:SetPoint("TOPRIGHT", -8, -5)
	r.items = {}
	function r.Lit(self, on)
		self.bg:SetShown(on)
		for _, t in ipairs(self.edge) do t:SetShown(on) end
		self.name:SetTextColor(on and 0.949 or 0.86, on and 0.902 or 0.83, on and 0.784 or 0.77)
		if self.entry then G.face(self.node, self.entry, { state = self.entry.dead and "done" or on and "next" or "todo", size = 38,
			color = self.entry.dead and T.C.done or on and T.C.big or { 0.54, 0.56, 0.6 } }) end
		G.light(on and self.entry and self.entry.items or nil)
	end
	r:SetScript("OnEnter", function(self) self:Lit(true) end)
	r:SetScript("OnLeave", function(self) self:Lit(false) end)
	sd.rows[i] = r
	return r
end
function G.bossItem(r, j)
	local b = r.items[j]
	if b then return b end
	b = CreateFrame("Button", nil, r)
	b.id, b.entry = false, false
	b.l = makeText(b, "GameFontHighlight", 13)
	b.l:SetPoint("TOPLEFT")
	b.l:SetWordWrap(true)
	b.need = makeText(b, "GameFontHighlightSmall", 11, T.C.quiet)
	b.need:SetPoint("TOPLEFT", b.l, "BOTTOMLEFT", 0, -1)
	b.need:SetWordWrap(true)
	b.pct = makeText(b, "GameFontNormal", 15, T.C.big)
	b.pct:SetPoint("RIGHT", 0, 0)
	b.pct:SetJustifyH("RIGHT")
	b:SetScript("OnEnter", function(self)
		r:Lit(true)
		if not self.id then return end
		self.ftpTip = true; api.lootTipOwner(self)
		pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.id)
		GameTooltip:AddLine(("%s: %s"):format(tostring(self.entry[1]), sheetTag({ tier = self.entry[2], id = self.id, kind = "i" })), 0.86, 0.83, 0.77)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() r:Lit(false); GameTooltip:Hide() end)
	b:SetScript("OnClick", function(self)
		local info = self.id and api.lootItemInfo(self.id)
		if info and info.link and IsShiftKeyDown and IsShiftKeyDown() and HandleModifiedItemClick then HandleModifiedItemClick(info.link) end
	end)
	r.items[j] = b
	return b
end
-- the picked slot's list: the big card of the best item above it, the enchant line under it
function G.makeList(s)
	local C = kit.C
	s.listHead = CreateFrame("Frame", nil, s.right)
	-- (x: the slide-in's offset; the card and the item column hang under the head, their bottom right moves too)
	function s.placeList(x)
		s.listHead:SetPoint("TOPLEFT", s.right, "TOPLEFT", 1 + x, -1)
		s.listHead:SetPoint("TOPRIGHT", s.right, "TOPRIGHT", -1 + x, -1)
		s.enchLine:SetPoint("BOTTOMLEFT", s.right, "BOTTOMLEFT", 1 + x, 1)
		s.enchLine:SetPoint("BOTTOMRIGHT", s.right, "BOTTOMRIGHT", -1 + x, 1)
		if win.items:GetParent() == s.right then G.dockPoints(x) end
	end
	s.listHead:SetHeight(32)
	s.listHead.text = makeText(s.listHead, "GameFontNormalLarge", 18, C.gold)
	s.listHead.sub = makeText(s.listHead, "GameFontHighlightSmall", 12, T.C.quiet)
	s.listHead.sub:SetPoint("LEFT", s.listHead.text, "RIGHT", 10, -1)
	-- 3.3.6 (user: "Add a way to back out of this screen, back to the full view"): a Back button before the slot's name
	-- (it was the link "Suggested dungeon >" at the right, which did not say so)
	local back = CreateFrame("Button", nil, s.listHead)
	s.listHead.close = back
	back:SetHeight(22)
	back.text = makeText(back, "GameFontHighlight", 13, C.gold)
	back.text:SetPoint("CENTER")
	back.text:SetText("< Back")
	back:SetWidth((tonumber((back.text:GetStringWidth())) or 44) + 20)
	back:SetPoint("LEFT", 8, 0)
	kit.solid(back, "BACKGROUND", C.edge, 0.25):SetAllPoints()
	kit.border(back, C.edge, 1, "BORDER")
	local hl = back:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.12)
	back:SetScript("OnClick", function() sheetPick = nil; GameTooltip:Hide(); refresh() end)
	back:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Back", 1, 0.82, 0)
		GameTooltip:AddLine("Closes this list and shows the whole sheet.", 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	back:SetScript("OnLeave", function() GameTooltip:Hide() end)
	s.listHead.text:SetPoint("LEFT", back, "RIGHT", 12, 0)
	-- 3.3.4: back to the automatic choice (shown while this slot has a pick of yours); one- or two-hand weapons
	local function link(text, onClick)
		local b = CreateFrame("Button", nil, s.listHead)
		b:SetHeight(22)
		b.text = makeText(b, "GameFontHighlightSmall", 12, C.gold)
		b.text:SetPoint("RIGHT", 0, 0)
		function b.Say(self, t) self.text:SetText(t); self:SetWidth((tonumber((self.text:GetStringWidth())) or 90) + 4) end
		b:Say(text)
		b:SetScript("OnClick", onClick)
		b:Hide()
		return b
	end
	s.listHead.auto = link("Back to automatic", function()
		if not (sheetPick and sheetPick.cell) then return end
		if IsShiftKeyDown and IsShiftKeyDown() then api.gearPickClear()
		elseif sheetPick.ench then api.gearEnchPickSet(sheetPick.key, nil)
		else api.gearPickSet(sheetPick.cell.key, sheetPick.cell.place, nil) end
		GameTooltip:Hide()
		refresh()
	end)
	s.listHead.auto:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Back to automatic", 1, 0.82, 0)
		GameTooltip:AddLine("This slot shows our choice again. Shift-click: all slots and enchants.", 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	s.listHead.auto:SetScript("OnLeave", function() GameTooltip:Hide() end)
	s.listHead.hands = link("Two-hand weapons", function()
		if not (sheetPick and GEAR_SLOTS[sheetPick.sub]) then return end
		local want = GEAR_SLOTS[sheetPick.sub].key == "twohand" and "onehand" or "twohand"
		for i, sl in ipairs(GEAR_SLOTS) do if sl.key == want then sheetPick.sub = i end end
		itemOffset = 0
		refresh()
	end)
	function s.listHead.links()
		local last
		for _, b in ipairs({ s.listHead.auto, s.listHead.hands }) do
			if b:IsShown() then
				b:ClearAllPoints()
				if last then b:SetPoint("RIGHT", last, "LEFT", -16, 0) else b:SetPoint("RIGHT", -12, 0) end
				last = b
			end
		end
		if last then s.listHead.sub:SetPoint("RIGHT", last, "LEFT", -10, 0) else s.listHead.sub:SetPoint("RIGHT", s.listHead, "RIGHT", -12, 0) end
	end
	s.listHead.links()
	s.listHead:Hide()
	-- the best item: over its dungeon's picture, with its stats and its chance or price
	local h = CreateFrame("Button", nil, s.right)
	s.hero = h
	h:SetHeight(96)
	h:SetPoint("TOPLEFT", s.listHead, "BOTTOMLEFT", 0, 0)
	h:SetPoint("TOPRIGHT", s.listHead, "BOTTOMRIGHT", 0, 0)
	h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	h.art = h:CreateTexture(nil, "BACKGROUND", nil, -6)
	h.art:SetAllPoints()
	h.shade = h:CreateTexture(nil, "BACKGROUND", nil, -5)
	h.shade:SetAllPoints()
	G.across(h.shade, C.panel, 1, 0.4)
	h.hl = h:CreateTexture(nil, "HIGHLIGHT")
	h.hl:SetAllPoints()
	h.hl:SetColorTexture(1, 0.9, 0.6, 0.05)
	h.pic = T.icon(h, 62)
	h.pic:SetPoint("LEFT", 14, 0)
	h.over = CreateFrame("Frame", nil, h)
	h.over:SetFrameLevel((h:GetFrameLevel() or 1) + 4)
	h.over:SetAllPoints(h.pic)
	h.owned = G.tex(h.over, "OVERLAY", "TrailCheck")
	h.owned:SetSize(20, 20)
	h.owned:SetPoint("BOTTOMRIGHT", 3, -2)
	h.tagBg = h:CreateTexture(nil, "ARTWORK")
	h.tagBg:SetHeight(17)
	h.tagBg:SetPoint("TOPLEFT", 90, -10)
	kit.gradient(h.tagBg, { 0.878, 0.737, 0.384 }, { 0.69, 0.541, 0.208 })
	h.tag = makeText(h, "GameFontNormalSmall", 12, { 0.102, 0.071, 0.035 })
	if h.tag.SetShadowOffset then h.tag:SetShadowOffset(0, 0) end
	h.tag:SetPoint("LEFT", h.tagBg, "LEFT", 7, 0)
	h.name = makeText(h, "GameFontNormalLarge", 18)
	h.name:SetPoint("TOPLEFT", 90, -29)
	h.stats = makeText(h, "GameFontHighlightSmall", 12, T.C.head)
	h.stats:SetPoint("TOPLEFT", h.name, "BOTTOMLEFT", 0, -3)
	h.line = makeText(h, "GameFontHighlightSmall", 12, T.C.label)
	h.line:SetPoint("TOPLEFT", h.stats, "BOTTOMLEFT", 0, -3)
	h.star = G.makeStar(h, 20)
	h.star:SetPoint("RIGHT", -12, 0)
	h.big = makeText(h, "GameFontNormalLarge", 30, T.C.big)
	h.big:SetPoint("BOTTOMRIGHT", h, "RIGHT", -48, -8)
	h.big:SetJustifyH("RIGHT")
	h.bigSub = makeText(h, "GameFontHighlightSmall", 12, T.C.head)
	h.bigSub:SetPoint("TOPRIGHT", h, "RIGHT", -48, -10)
	h.bigSub:SetJustifyH("RIGHT")
	G.wireRow(h)
	h:Hide()
	-- the slot's best enchant; a click lists all that fit
	local e = CreateFrame("Button", nil, s.right)
	s.enchLine = e
	e:SetHeight(46)
	kit.solid(e, "BACKGROUND", C.window, 1):SetAllPoints()
	e.top = kit.solid(e, "BORDER", C.titleLine, 1)
	e.top:SetPoint("TOPLEFT"); e.top:SetPoint("TOPRIGHT"); e.top:SetHeight(1)
	e.hl = e:CreateTexture(nil, "HIGHLIGHT")
	e.hl:SetAllPoints()
	e.hl:SetColorTexture(1, 0.9, 0.6, 0.06)
	e.gem = G.gem(e, 26)
	e.gem:SetPoint("LEFT", 18, 0)
	e.name = makeText(e, "GameFontHighlight", 14, T.C.head)
	e.name:SetPoint("BOTTOMLEFT", e, "LEFT", 58, 1)
	e.from = makeText(e, "GameFontHighlightSmall", 12, T.C.label)
	e.from:SetPoint("TOPLEFT", e, "LEFT", 58, -2)
	e.val = makeText(e, "GameFontHighlight", 14, T.C.good)
	e.val:SetPoint("BOTTOMRIGHT", e, "RIGHT", -12, 1)
	e.val:SetJustifyH("RIGHT")
	e.state = makeText(e, "GameFontHighlightSmall", 12, T.C.label)
	e.state:SetPoint("TOPRIGHT", e, "RIGHT", -12, -2)
	e.state:SetJustifyH("RIGHT")
	G.wireRow(e)
	e:SetScript("OnClick", function()
		if sheetPick and sheetPick.cell then openSheetSlot(sheetPick.key, sheetPick.cell.item and sheetPick.cell.item.id, sheetPick.cell, true) end
	end)
	e:Hide()
	s.placeList(0)
end
-- an enchant's gem: :Mark("best" | "other" | "none"): a green gem, a gold one, or an open diamond with a plus
function G.gem(parent, size)
	local g = CreateFrame("Frame", nil, parent)
	g:SetSize(size, size)
	g.gem = G.tex(g, "ARTWORK", "MarkerGem")
	g.gem:SetAllPoints()
	g.open = G.tex(g, "ARTWORK", "MarkerDiamond")
	g.open:SetAllPoints()
	-- 3.2.10 (user: "The + inside the enchant box looks ugly and not centered."): a drawn plus (two bars), not the font's
	g.plus = CreateFrame("Frame", nil, g)
	g.plus:SetAllPoints()
	local long = math.max(math.floor(size * 0.36 / 2) * 2, 6)
	for _, sz in ipairs({ { long, 2 }, { 2, long } }) do
		local bar = g.plus:CreateTexture(nil, "OVERLAY")
		bar:SetSize(sz[1], sz[2])
		bar:SetPoint("CENTER", g.plus, "CENTER", 0, 0)
		bar:SetColorTexture(0.941, 0.753, 0.376, 1)
	end
	function g.Mark(self, how)
		-- ("picked": none on it yet, but you picked one: a blue gem)
		self.gem:SetShown(how ~= "none")
		self.open:SetShown(how == "none")
		self.plus:SetShown(how == "none")
		if self.gem.SetDesaturated then self.gem:SetDesaturated(how == "best" or how == "picked") end
		if how == "best" then self.gem:SetVertexColor(0.3, 0.95, 0.68, 1) elseif how == "picked" then self.gem:SetVertexColor(0.5, 0.75, 1, 1) else self.gem:SetVertexColor(1, 1, 1, 1) end
	end
	return g
end
local function makeSheet()
	local C = kit.C
	local s = CreateFrame("Frame", nil, win.page)
	-- 3.2.10 (user: "use the space better now that I've made empty space below the gear finder header"): the sheet starts
	-- right under the switches row (the path row's place)
	s:SetPoint("TOPLEFT", win.page, "TOPLEFT", 12, -(TOP - 2))
	s:SetPoint("BOTTOMRIGHT", win.page, "BOTTOMRIGHT", -10, 38)
	-- 3.2.10: the sheet on the left (slots round your character, weapons under it), the picked slot's list or the
	-- suggested dungeon on the right
	local function panel(f)
		local bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		bg:SetAllPoints()
		bg:SetColorTexture(C.panel[1], C.panel[2], C.panel[3], 1)
		local edge = { { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 },
			{ "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }
		for _, e in ipairs(edge) do
			local t = f:CreateTexture(nil, "BORDER")
			t:SetPoint(e[1]); t:SetPoint(e[2])
			if e[3] == 1 then t:SetWidth(1) else t:SetHeight(1) end
			t:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
		end
	end
	s.main = CreateFrame("Frame", nil, s)
	-- 3.2.10 (user: "Remove the two \"Gear Finder\" below the main header", "Remove \"Lists for: SPEC\" line"): no title
	-- and no lines above the sheet
	s.main:SetPoint("TOPLEFT", 0, 0); s.main:SetPoint("BOTTOMLEFT", 0, 0)
	s.main:SetWidth(DOLL_W)
	panel(s.main)
	s.right = CreateFrame("Frame", nil, s)
	s.right:SetPoint("TOPLEFT", s.main, "TOPRIGHT", 10, 0); s.right:SetPoint("BOTTOMRIGHT", 0, 0)
	panel(s.right)
	s.side = CreateFrame("Frame", nil, s.right)
	s.side:SetAllPoints()
	-- a warm light behind your character, and the ring under the feet
	s.warm = G.tex(s.main, "BACKGROUND", "MarkerGlow", -7)
	s.warm:SetVertexColor(0.45, 0.33, 0.17, 0.55)
	-- 3.3.4 (user: "The character model in the gear finder section looks out of place"): a warm pool of light on the
	-- floor and your shadow in it, under the feet (Doll.lua sets the feet there); no ring
	s.stand = G.tex(s.main, "BACKGROUND", "MarkerGlow", -6)
	s.stand:SetVertexColor(0.78, 0.56, 0.28, 0.5)
	s.shadow = G.tex(s.main, "BACKGROUND", "MarkerGlow", -5)
	s.shadow:SetVertexColor(0, 0, 0, 0.85)
	-- your character in the middle (drag to turn it)
	s.model = api.makeDoll and api.makeDoll(s.main, function(m)
		m:SetFrameLevel(s.model:GetFrameLevel())
		s.model = m
		if s.placeDoll then s.placeDoll() end
	end) or false
	-- 3.2.10 (user: "only the idol is clickable to view more BIS"): your character covered every slot but the idol (it
	-- takes the mouse to turn): the slots sit above it; you turn it in the room between the two columns
	local base = (s.model and s.model:GetFrameLevel() or s.main:GetFrameLevel() or 1) + 3
	-- the strip under your character: trinkets, weapons and the ranged slot
	s.strip = CreateFrame("Frame", nil, s.main)
	s.strip:SetPoint("BOTTOMLEFT", 1, 1); s.strip:SetPoint("BOTTOMRIGHT", -1, 1)
	s.strip:SetHeight(G.stripH)
	local sb = s.strip:CreateTexture(nil, "BACKGROUND")
	sb:SetAllPoints()
	kit.gradient(sb, { 0.114, 0.09, 0.071 }, { 0.071, 0.055, 0.043 })
	local sl = kit.solid(s.strip, "BORDER", C.titleLine, 1)
	sl:SetPoint("TOPLEFT"); sl:SetPoint("TOPRIGHT"); sl:SetHeight(1)
	s.split = kit.solid(s.strip, "BORDER", C.titleLine, 0.8)
	s.split:SetWidth(1)
	-- the score: a big number, what it counts, and a mark for each place (orange: you have it)
	s.score = CreateFrame("Frame", nil, s.main)
	s.score:SetPoint("TOP", 0, -8)
	s.score:SetSize(DOLL_GAP, 80)
	s.score:SetFrameLevel(base)
	s.score.big = makeText(s.score, "GameFontNormalLarge", 38, T.C.big)
	s.score.of = makeText(s.score, "GameFontNormalLarge", 20, T.C.label)
	s.score.sub = makeText(s.score, "GameFontHighlight", 13, T.C.head)
	s.score.sub:SetJustifyH("CENTER")
	s.score.sub:SetWordWrap(true)
	s.score.marks = {}
	s.cells = {}
	for i, slot in ipairs(SHEET_LEFT) do s.cells[i] = sheetCell(s.main, i > 6 and "strip" or "left", base) end
	for i, slot in ipairs(SHEET_RIGHT) do s.cells[#SHEET_LEFT + i] = sheetCell(s.main, i > 6 and "strip" or "right", base) end
	s.ranged = sheetCell(s.main, "strip", base)
	G.makeList(s)
	-- the side panel: the suggested dungeon, its picture with the name and the chance on it
	local sd = s.side
	sd.tile = CreateFrame("Button", nil, sd)
	-- (x: the slide animation's offset; the rows hang under the tile, so they move with it)
	function sd.place(x)
		sd.tile:ClearAllPoints()
		sd.tile:SetPoint("TOPLEFT", 1 + x, -1); sd.tile:SetPoint("TOPRIGHT", -1 + x, -1)
	end
	sd.place(0)
	sd.tile:SetHeight(146)
	sd.tile.key = false
	sd.tile.pic = T.picture(sd.tile)
	sd.tile.pic:SetPoint("TOPLEFT"); sd.tile.pic:SetPoint("BOTTOMRIGHT", 0, 22)
	local over = CreateFrame("Frame", nil, sd.tile)
	over:SetAllPoints()
	over:SetFrameLevel((sd.tile:GetFrameLevel() or 1) + 3)
	sd.chance = makeText(over, "GameFontNormalLarge", 38, T.C.big)
	sd.chance:SetPoint("BOTTOMLEFT", 12, 2)
	sd.count = makeText(over, "GameFontHighlight", 13, T.C.head)
	sd.count:SetPoint("LEFT", sd.chance, "RIGHT", 10, 0)
	sd.count:SetWordWrap(true)
	sd.tile.name = makeText(over, "GameFontNormalLarge", 22, C.gold)
	sd.tile.name:SetPoint("BOTTOMLEFT", 12, 44); sd.tile.name:SetPoint("BOTTOMRIGHT", -8, 44)
	sd.tile.name:SetWordWrap(true)
	sd.tile.hl = sd.tile:CreateTexture(nil, "HIGHLIGHT")
	sd.tile.hl:SetAllPoints()
	sd.tile.hl:SetColorTexture(1, 1, 1, 0.04)
	sd.tile:SetScript("OnEnter", function(self)
		if not self.key then return end
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText(self.name:GetText() or "", 1, 0.82, 0)
		if rawget(_G, "ForeverDungeonJournal_NS") then
			GameTooltip:AddLine("Click: open it in DungeonJournal", 0.56, 0.75, 0.94)
		end
		GameTooltip:Show()
	end)
	sd.tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
	sd.tile:SetScript("OnClick", function(self)
		if self.key then api.lootOpenInJournal(self.dname or "", self.firstItem) end
	end)
	-- the head and the arrows, over the picture (they stay when the page slides)
	sd.top = CreateFrame("Frame", nil, sd)
	sd.top:SetPoint("TOPLEFT"); sd.top:SetPoint("TOPRIGHT")
	sd.top:SetHeight(40)
	sd.top:SetFrameLevel((sd.tile:GetFrameLevel() or 1) + 6)
	sd.head = makeText(sd.top, "GameFontHighlight", 13, T.C.head)
	sd.head:SetPoint("TOPLEFT", 12, -9)
	sd.head:SetText("Suggested dungeon")
	sd.tile.lvl = makeText(sd.top, "GameFontHighlightSmall", 12, T.C.label)
	sd.tile.lvl:SetPoint("TOPLEFT", sd.head, "BOTTOMLEFT", 0, -2)
	sd.prev, sd.next = G.pageButton(sd.top, -1), G.pageButton(sd.top, 1)
	sd.page = makeText(sd.top, "GameFontHighlight", 13, T.C.head)
	sd.next:SetPoint("TOPRIGHT", -8, -6)
	sd.page:SetPoint("RIGHT", sd.next, "LEFT", -7, 0)
	sd.prev:SetPoint("RIGHT", sd.page, "LEFT", -7, 0)
	sd.prev:SetScript("OnClick", function() G.turnPage(-1) end)
	sd.next:SetScript("OnClick", function() G.turnPage(1) end)
	-- 3.2.6 (user: "List what specific items under the suggested dungeon ... Wordwrap them."), 3.3.4: under the boss that
	-- drops them, the bosses in the dungeon's order. A boss under the mouse lights up his slots
	sd.rows = {}
	sd.more = makeText(sd, "GameFontHighlightSmall", 12, T.C.quiet)
	sd:EnableMouseWheel(true)
	sd:SetScript("OnMouseWheel", function(_, d)
		local want = math.max(math.min(G.bossOffset - d, G.bossMost or 0), 0)
		if want ~= G.bossOffset then G.bossOffset = want; refresh() end
	end)
	-- the next suggestion, small, at the bottom
	local nb = CreateFrame("Button", nil, sd)
	sd.nextBest = nb
	nb:SetPoint("BOTTOMLEFT", 1, 1); nb:SetPoint("BOTTOMRIGHT", -1, 1)
	nb:SetHeight(48)
	kit.solid(nb, "BACKGROUND", C.window, 1, -3):SetAllPoints()
	local nl = kit.solid(nb, "BORDER", C.titleLine, 1)
	nl:SetPoint("TOPLEFT"); nl:SetPoint("TOPRIGHT"); nl:SetHeight(1)
	nb.art = nb:CreateTexture(nil, "BACKGROUND", nil, -2)
	nb.art:SetPoint("TOPLEFT", 0, -1); nb.art:SetPoint("BOTTOMLEFT")
	nb.art:SetWidth(88)
	nb.shade = nb:CreateTexture(nil, "BACKGROUND", nil, -1)
	nb.shade:SetAllPoints(nb.art)
	G.across(nb.shade, C.window, 0.15, 1)
	nb.head = makeText(nb, "GameFontHighlightSmall", 12, T.C.quiet)
	nb.head:SetPoint("BOTTOMLEFT", nb, "LEFT", 98, 2)
	nb.head:SetText("Next best")
	nb.name = makeText(nb, "GameFontNormal", 14, C.gold)
	nb.name:SetPoint("TOPLEFT", nb, "LEFT", 98, -1)
	nb.count = makeText(nb, "GameFontHighlightSmall", 12, T.C.label)
	nb.count:SetPoint("BOTTOMRIGHT", nb, "RIGHT", -10, 2)
	nb.pct = makeText(nb, "GameFontNormal", 16, T.C.big)
	nb.pct:SetPoint("TOPRIGHT", nb, "RIGHT", -10, 0)
	nb.hl = nb:CreateTexture(nil, "HIGHLIGHT")
	nb.hl:SetAllPoints()
	nb.hl:SetColorTexture(1, 0.9, 0.6, 0.06)
	nb:SetScript("OnClick", function() G.turnPage(1) end)
	-- 3.2.10 (user: "the new buttons to select the enchant on that item slot"): a gem on each slot whose worn item can take
	-- an enchant (green: the recommended one is on it; gold: another one; a "+": nothing); a click lists what fits
	local function enchButton(c)
		local e = CreateFrame("Button", nil, s.main)
		e:SetSize(22, 22)
		e:SetFrameLevel(base + 5)
		e:SetPoint("CENTER", c.pic, c.right and "TOPLEFT" or "TOPRIGHT", c.right and 5 or -5, -5)
		e.gem = G.gem(e, 20)
		e.gem:SetPoint("CENTER")
		e.plus = e.gem.plus
		e.sel = G.tex(e, "BACKGROUND", "MarkerGlow")
		e.sel:SetPoint("CENTER")
		e.sel:SetSize(44, 44)
		e.sel:SetVertexColor(1, 0.82, 0.25, 1)
		e.sel:Hide()
		e:SetScript("OnEnter", function(self)
			self.ftpTip = true; api.lootTipOwner(self)
			GameTooltip:SetText(self.curName or "Not enchanted", 1, 0.82, 0)
			if self.pickName then
				if self.onPick then GameTooltip:AddLine(self.own and "This is the enchant you picked." or "This is the best in slot enchant.", 0.37, 0.82, 0.41, true)
				else GameTooltip:AddLine((self.own and "Your pick: " or "Best in slot: ") .. self.pickName, 0.91, 0.78, 0.38, true) end
			end
			GameTooltip:AddLine("Click: pick what goes on this item (enchants, armor kits and the like).", 0.56, 0.75, 0.94, true)
			GameTooltip:Show()
		end)
		e:SetScript("OnLeave", function() GameTooltip:Hide() end)
		e:SetScript("OnClick", function() openSheetSlot(c.key, c.item and c.item.id, c, true) end)
		e:Hide()
		c.ench = e
	end
	for _, c in ipairs(s.cells) do enchButton(c) end
	enchButton(s.ranged)
	sd.empty = makeText(sd, "GameFontDisable", 13)
	sd.empty:SetPoint("TOPLEFT", 14, -60); sd.empty:SetPoint("TOPRIGHT", -14, -60)
	sd.empty:SetWordWrap(true)
	sd.empty:SetJustifyH("CENTER")
	win.sheet, sheetFrame = s, s
	return s
end

-- 3.3.3 (user: "Add 1, 2 and 3": "Export to WoWSims"): the gear sheet's set (an empty place: what you wear there), with
-- the chosen guide's enchants, for the WowSimsExporter addon: { [character slot] = { id, enchant, link } }
local function exportEnchant(key, id)
	local d = data()
	local loc, classID, subID = instant(id)
	local num = INVTYPE_NUM[loc or ""]
	if loc == "INVTYPE_HOLDABLE" or not num then return nil end
	local function fits(o) return enchantFits(o, classID, subID, num) end
	local names = key == "mainhand" and { "weapon" } or key == "offhand" and { "offhand", "weapon" } or { key }
	for _, nm in ipairs(names) do
		for _, x in ipairs(api.bisGuideEnchants and api.bisGuideEnchants(nm) or {}) do
			local ref, o = x[1], nil
			for _, e in ipairs(d and d.enchants or {}) do
				if (ref > 0 and e.i == ref) or (ref < 0 and e.s == -ref) then o = e; break end
			end
			local e = o and o.e or ns.simEnchants and ns.simEnchants[ref]
			if e and (not o or fits(o)) then return e end
		end
		local p = api.enchantPick and api.enchantPick(nm)
		local o = p and api.lootEnchantByPick(p)
		if o and o.e and (not o.c or fits(o)) then return o.e end
	end
	return nil
end
function api.sheetExportItems()
	local res, out, n = gearSheet(), {}, 0
	for _, side in ipairs({ SHEET_LEFT, SHEET_RIGHT, { SHEET_RANGED } }) do
		for _, sl in ipairs(side) do
			local key, inv = sl[1], sl[2]
			local x = res.slots[key] and res.slots[key][sl[4] or 1]
			if res.unused and res.unused[key] then x = nil
			elseif x then
				-- (below level 60: no guide enchants)
				local own = G.enchPick(key, x.id)
				local e = own and own.e or not res.level and exportEnchant(key, x.id) or nil
				local b = x.sfx and ns.bisSuffixBonus and ns.bisSuffixBonus[x.sfx]
				out[inv] = { id = x.id, enchant = e, link = b and ("item:%d:%s:::::%d"):format(x.id, e or "", b) -- (the exporter reads the suffix there)
					or ("item:%d:%s"):format(x.id, e or "") }
				n = n + 1
			elseif GetInventoryItemLink then
				local ok, link = pcall(GetInventoryItemLink, "player", inv)
				local id = ok and type(link) == "string" and not isSecret(link) and tonumber(link:match("item:(%d+)"))
				if id then out[inv] = { id = id, link = link }; n = n + 1 end
			end
		end
	end
	return out, n, res.waiting
end
-- is the exporter there? (your own character only, not another class's view)
function api.sheetExportReady()
	local W = rawget(_G, "WowSimsExporter")
	return type(W) == "table" and type(W.ExportGear) == "function" and not (api.gearViewClass and api.gearViewClass())
end
function api.sheetExport()
	if not api.sheetExportReady() then return false end
	local items, n, waiting = api.sheetExportItems()
	if waiting > 0 then if ns.say then ns.say("The Gear Finder still reads some items. Click again in a moment.") end; return false end
	if n == 0 then return false end
	local W = rawget(_G, "WowSimsExporter")
	local ok, done = pcall(W.ExportGear, W, items)
	if not ok or done == false then if ns.say then ns.say("WowSimsExporter could not export this set.") end; return false end
	return true
end
-- the score over your character: the big number, "of N", what it counts, and the marks (total: nil: no marks)
function G.drawScore(s, big, of, sub, have, total, fold)
	local f = s.score
	local w = fold and 200 or DOLL_GAP + 10
	f:SetWidth(w)
	f.big:SetText(big); f.of:SetText(of)
	local bw = big ~= "" and G.fit(f.big, w) or 0
	local ow = of ~= "" and G.fit(f.of, w) or 0
	f.big:ClearAllPoints(); f.of:ClearAllPoints()
	f.big:SetPoint("TOPLEFT", f, "TOP", -(bw + (ow > 0 and ow + 6 or 0)) / 2, 0)
	f.of:SetPoint("BOTTOMLEFT", f.big, "BOTTOMRIGHT", 6, 3)
	f.sub:SetText(sub)
	f.sub:SetWidth(w)
	f.sub:ClearAllPoints()
	f.sub:SetPoint("TOP", f, "TOP", 0, big ~= "" and -40 or -10)
	local n = not fold and total or 0
	local bw2 = n > 0 and math.min(math.floor((w - (n - 1) * 2) / n), 10) or 0
	local all = n * bw2 + (n - 1) * 2
	for i = 1, math.max(n, #f.marks) do
		local m = f.marks[i]
		if not m then m = f:CreateTexture(nil, "ARTWORK"); f.marks[i] = m end
		m:SetShown(i <= n)
		if i <= n then
			local on = i <= have
			m:SetSize(bw2, 7)
			m:ClearAllPoints()
			m:SetPoint("TOPLEFT", f, "TOP", -all / 2 + (i - 1) * (bw2 + 2), -60)
			if on then m:SetColorTexture(T.C.done[1], T.C.done[2], T.C.done[3], 1) else m:SetColorTexture(0.227, 0.188, 0.153, 1) end
		end
	end
end
-- the slots' places. fold: a list is open, the sheet is a narrow strip of pictures
function G.layout(s, dollW, mainH, fold)
	local key = dollW .. "/" .. math.floor(mainH) .. "/" .. tostring(fold)
	if s.ftpLay == key then return end
	s.ftpLay = key
	s.main:SetWidth(dollW)
	local room = mainH - G.stripH
	local top = fold and 78 or 10
	local step = math.max(math.floor((room - top - 8) / 6), 40)
	local h = math.min(step - 4, 60)
	local size = math.min(fold and 42 or 52, h)
	local colW = fold and size + 4 or math.max(180, math.floor((dollW - 28 - DOLL_GAP) / 2))
	for i = 1, 6 do
		for side = 1, 2 do
			local c = s.cells[side == 1 and i or #SHEET_LEFT + i]
			G.layCell(c, colW, h, size, fold)
			c:ClearAllPoints()
			local at = side == 1 and "TOPLEFT" or "TOPRIGHT"
			c:SetPoint(at, s.main, at, side == 1 and 14 or -14, -(top + (i - 1) * step))
		end
	end
	-- the strip: the two trinkets, then the main hand (bigger), the off hand and the ranged slot
	local strip = { { s.cells[#SHEET_LEFT + 7], 1.3 }, { s.cells[#SHEET_LEFT + 8], 1.3 }, { s.cells[7], 1.7 }, { s.cells[8], 1.25 }, { s.ranged, 1.3 } }
	local gap, edge = fold and 6 or 10, fold and 10 or 14
	local x, free = edge, dollW - 2 * edge - 4 * gap
	s.split:SetShown(not fold)
	for i, p in ipairs(strip) do
		local main = i == 3
		local psize = fold and (main and 44 or 34) or main and 54 or 42
		local w = fold and math.floor((free - 44) / 4) or math.floor(free * p[2] / 6.85)
		if fold and main then w = 44 end
		G.layCell(p[1], w, G.stripH - 12, psize, fold)
		p[1]:ClearAllPoints()
		p[1]:SetPoint("LEFT", s.strip, "LEFT", x, 0)
		x = x + w + gap
		if i == 2 then
			s.split:ClearAllPoints()
			s.split:SetPoint("TOPLEFT", s.strip, "TOPLEFT", x - gap / 2 - 1, -8)
			s.split:SetPoint("BOTTOMLEFT", s.strip, "BOTTOMLEFT", x - gap / 2 - 1, 8)
		end
	end
	local mw = fold and dollW - 40 or DOLL_GAP + 40
	function s.placeDoll()
		local m = s.model
		local floor = m and not m.old and true or false
		s.stand:SetShown(floor); s.shadow:SetShown(floor)
		if not m then return end
		m:ClearAllPoints()
		m:SetPoint("TOP", s.main, "TOP", 0, fold and -76 or -80)
		m:SetPoint("BOTTOM", s.main, "BOTTOM", 0, G.stripH + 2)
		-- (wider than the gap: a weapon at the side is not cut off; the slots are above it)
		m:SetWidth(fold and mw or mw + 90)
	end
	s.placeDoll()
	s.warm:SetSize(mw * 1.5, room * 0.95)
	s.warm:ClearAllPoints()
	s.warm:SetPoint("CENTER", s.main, "BOTTOM", 0, G.stripH + room * 0.46)
	local feet = G.stripH + 2 + (api.dollFeet or 26)
	s.stand:SetSize(fold and 170 or 270, fold and 38 or 52)
	s.stand:ClearAllPoints()
	s.stand:SetPoint("CENTER", s.main, "BOTTOM", 0, feet)
	s.shadow:SetSize(fold and 84 or 130, fold and 20 or 28)
	s.shadow:ClearAllPoints()
	s.shadow:SetPoint("CENTER", s.main, "BOTTOM", 0, feet)
end
-- the suggested dungeon (res: the sheet)
function G.drawSide(s, res)
	local sd = s.side
	local n = #res.dungeons
	sheetPage = math.max(math.min(sheetPage, n), 1)
	local p = res.dungeons[sheetPage]
	sd.tile:SetShown(p ~= nil)
	sd.tile.lvl:SetShown(p ~= nil)
	sd.prev:SetShown(n > 1); sd.next:SetShown(n > 1); sd.page:SetShown(n > 1)
	sd.empty:SetShown(p == nil)
	sd.empty:SetText(res.waiting > 0 and "Reading items ..." or "No dungeon drops an item from our lists for you.")
	local after = res.dungeons[sheetPage + 1]
	sd.nextBest:SetShown(after ~= nil)
	if after then
		local nb = sd.nextBest
		local ok = api.placeArt(nb.art, after.key, 88, 47)
		nb.art:SetShown(ok); nb.shade:SetShown(ok)
		local c = api.lootRunChance(after.list)
		nb.count:SetText((after.count == 1 and "1 " or after.count .. " ") .. (res.level and "upgrade" or "list item") .. (after.count == 1 and "" or "s"))
		nb.pct:SetText(c and c .. "%" or "?")
		local right = math.max(tonumber((nb.count:GetStringWidth())) or 60, tonumber((nb.pct:GetStringWidth())) or 30)
		nb.name:SetText(after.name)
		G.fit(nb.name, math.max((sd:GetWidth() or 310) - 98 - right - 24, 60))
	end
	local sideH = sd:GetHeight() or 440
	if sideH < 200 then sideH = 440 end
	local rowW = (sd:GetWidth() or 310) - 16
	if rowW < 150 then rowW = 294 end
	local list = p and api.lootBossTrail(p.key, p.list) or {}
	if p then
		local inst = data().instances[p.key]
		sd.tile.key = p.key
		sd.tile.dname, sd.tile.firstItem = p.name, p.list[1] and p.list[1][3]
		sd.tile.name:SetText(p.name)
		local lock = api.hardcoreLock and api.hardcoreLock(p.name, inst and inst.inst) -- (3.3.4: Hardcore.lua)
		sd.tile.lvl:SetText((inst and inst.lvl and ("Level %d-%d"):format(inst.lvl[2], inst.lvl[3]) or "")
			.. (lock and "  |cffff8a7cLocked, " .. api.hardcoreLockText(lock) .. "|r" or ""))
		sd.tile.pic:SetSize(rowW + 14, 124)
		sd.tile.pic:SetPlace(p.key)
		local c = api.lootRunChance(p.list)
		sd.chance:SetText(c and c .. "%" or "?")
		local what = res.level and (p.count == 1 and "1 upgrade" or ("%d upgrades"):format(p.count)) or p.count == 1 and "1 list item" or ("%d list items"):format(p.count)
		sd.count:SetText(not c and ("drop chance not known\n%s here"):format(what)
			or p.count == 1 and ("chance per run for\n%s"):format(what) or ("chance per run for one\nor more of %s"):format(what))
		sd.count:SetWidth(math.max(rowW + 14 - 12 - math.ceil(tonumber((sd.chance:GetStringWidth())) or 70) - 10 - 8, 80))
		sd.page:SetText(("%d of %d"):format(sheetPage, n))
		sd.prev:Mark(sheetPage > 1); sd.next:Mark(sheetPage < n)
		-- (in the dungeon now: the bosses you killed are behind you)
		if api.lootHere and api.lootHere() == p.key and api.dungeonRunKilled then
			for _, b in ipairs(list) do b.dead = not b.other and api.dungeonRunKilled(b.name, b.npc) and true or false end
		end
	end
	local bottom = sideH - (after and 50 or 4)
	G.bossOffset = math.max(math.min(G.bossOffset, #list - 1), 0)
	local y, shown = 150, 0
	for i = 1 + G.bossOffset, #list do
		local b = list[i]
		local r = G.bossRow(sd, shown + 1)
		local gap = shown == 0 and 0 or 4 + math.min(b.gap, 3) * 10
		r.name:SetText(b.name)
		local h = 5 + math.max(math.ceil(tonumber((r.name:GetStringHeight())) or 12), 12) + 2
		for j, x in ipairs(b.items) do
			local it = G.bossItem(r, j)
			local info = api.lootItemInfo(x[3])
			it.id, it.entry = x[3], x
			local w = rowW - 56 - 8 - 44
			it.l:SetWidth(w)
			it.l:SetText(info and ("|cff%s%s|r"):format(Q[info.quality or 1] or "ffffff", info.name) or ("|cff9d9d9dItem %d|r"):format(x[3]))
			local made = x[4] and api.lootItemInfo(x[4])
			it.need:SetWidth(w)
			it.need:SetText(x[4] and ("for " .. (made and made.name or ("item " .. x[4]))) or "")
			it.pct:SetText(x[5] and G.pct(x[5]) or "?")
			if x[5] then it.pct:SetTextColor(T.C.big[1], T.C.big[2], T.C.big[3]) else it.pct:SetTextColor(T.C.quiet[1], T.C.quiet[2], T.C.quiet[3]) end
			local ih = math.max(math.ceil(tonumber((it.l:GetStringHeight())) or 13), 13) + (x[4] and math.ceil(tonumber((it.need:GetStringHeight())) or 11) + 1 or 0) + 2
			it:ClearAllPoints()
			it:SetPoint("TOPLEFT", r, "TOPLEFT", 56, -h)
			it:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -h)
			it:SetHeight(ih)
			it:Show()
			h = h + ih
		end
		for j = #b.items + 1, #r.items do r.items[j]:Hide() end
		h = math.max(h + 4, 44)
		-- (room for "more" under it, unless it is the last)
		if shown > 0 and y + gap + h > bottom - (i < #list and 18 or 0) then r:Hide() break end
		y = y + gap
		shown = shown + 1
		r.entry = b
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", sd.tile, "TOPLEFT", 7, -(y - 1))
		r:SetSize(rowW, h)
		local prev = shown > 1 and sd.rows[shown - 1]
		r.rail:SetShown(prev and true or false)
		if prev then
			r.rail:ClearAllPoints()
			r.rail:SetPoint("TOP", prev.node, "BOTTOM", 0, 0)
			r.rail:SetPoint("BOTTOM", r.node, "TOP", 0, 0)
			local c = prev.entry.dead and T.C.done or T.C.line
			r.rail:SetColorTexture(c[1], c[2], c[3], 1)
		end
		for k, dot in ipairs(r.dots) do
			dot:SetShown(prev and k <= b.gap and true or false)
			dot:ClearAllPoints()
			dot:SetPoint("CENTER", r, "TOPLEFT", 27, gap - 2 - (k - 0.5) * 10)
			dot:SetVertexColor(T.C.todo[1], T.C.todo[2], T.C.todo[3], 1)
		end
		r:Show()
		-- (a redraw under the mouse keeps the boss lit)
		local over = r.IsMouseOver and r:IsVisible() and r:IsMouseOver()
		if over == true then G.overRow = r else r:Lit(false) end
		y = y + h
	end
	if G.overRow then G.overRow:Lit(true); G.overRow = nil end
	for i = shown + 1, #sd.rows do sd.rows[i]:Hide(); sd.rows[i].entry = false end
	local left = #list - G.bossOffset - shown
	G.bossMost = left > 0 and G.bossOffset + left or G.bossOffset
	sd.more:SetShown(left > 0 or G.bossOffset > 0)
	sd.more:SetText(left > 0 and ("+ %d more %s (mouse wheel)"):format(left, left == 1 and "boss" or "bosses") or "Mouse wheel: back up")
	sd.more:ClearAllPoints()
	sd.more:SetPoint("BOTTOMLEFT", sd, "BOTTOMLEFT", 63, (after and 50 or 4) + 2)
end
local function drawSheet()
	local s = sheetFrame or makeSheet()
	local res = gearSheet()
	local mainH = s.main:GetHeight() or 460
	if mainH < 200 then mainH = 460 end
	-- 3.2.10: the sheet is 70% of the room, the right panel the rest; 3.3.4: with a list open it folds to its pictures, so
	-- names, bosses and prices fit the list
	local room = tonumber(s:GetWidth()) or 0
	if room < 300 then room = (win and tonumber(win:GetWidth()) or W) - 22 end
	local fold = sheetPick ~= nil
	G.layout(s, fold and 250 or math.max(460, math.floor((room - 10) * DOLL_SHARE)), mainH, fold)
	for i, slot in ipairs(SHEET_LEFT) do
		local c = s.cells[i]
		c.unused = res.unused and res.unused[slot[1]] or false
		paintCell(c, slot, res.slots[slot[1]] and res.slots[slot[1]][1])
	end
	for i, slot in ipairs(SHEET_RIGHT) do
		local c = s.cells[#SHEET_LEFT + i]
		c.unused = res.unused and res.unused[slot[1]] or false
		paintCell(c, slot, res.slots[slot[1]] and res.slots[slot[1]][slot[4] or 1])
	end
	paintCell(s.ranged, SHEET_RANGED, res.slots.ranged and res.slots.ranged[1])
	local all = {}
	for _, c in ipairs(s.cells) do all[#all + 1] = c end
	all[#all + 1] = s.ranged
	-- 3.3.3: after a level up: the slots with a newly opened better item glow (LevelPicks.lua)
	if res.level and api.levelGlow and (not s.IsVisible or s:IsVisible()) then api.levelGlow(res, all) end
	-- 3.2.10: the enchant buttons (your own gear only, not another class's view)
	local d = data()
	local view = api.gearViewClass and api.gearViewClass()
	local PICK_SLOT = { mainhand = "weapon" }
	for _, c in ipairs(all) do
		local e = c.ench
		local can = not view and c.inv and (api.lootSlotEnchantable(c.inv) or c.item and G.takesEnchant(c.item.id))
		e:SetShown(can and true or false)
		if can then
			local cur = api.lootWornEnchant(c.inv)
			local pick = api.enchantPick and api.enchantPick(PICK_SLOT[c.key] or c.key)
			local po = pick and api.lootEnchantByPick(pick)
			local own = G.enchPick(c.key, c.item and c.item.id)
			po = own or po
			e.own = own ~= nil
			local co
			if cur and d and d.enchants then for _, o in ipairs(d.enchants) do if o.e == cur then co = o; break end end end
			local st = cur and d and d.enchantStats and d.enchantStats[cur]
			e.curName = cur and (st and st[1] or co and co.n or "Enchanted") or nil
			e.pickName = po and po.n or nil
			e.onPick = po ~= nil and cur ~= nil and cur == po.e
			e.gem:Mark(cur == nil and (own and "picked" or "none") or e.onPick and "best" or "other")
			e.sel:SetShown(sheetPick and sheetPick.ench and sheetPick.cell == c and true or false)
		end
	end
	-- the score. 3.2.8 (user: "1" - BiS progress): how many places have a best in slot item (yours only, not another
	-- class's view)
	local spec = view and api.gearViewSpec(view) or (api.ourBisSpec and select(2, api.ourBisSpec()))
	local have, total = 0, 0
	if not view and not res.level and api.gearSheetBisOwned then have, total = api.gearSheetBisOwned() end
	if view then G.drawScore(s, "", api.lootClassName(view), ("best in slot for\n%s"):format(tostring(spec or "this class")), 0, nil, fold)
	elseif res.level then G.drawScore(s, tostring(res.level), "your level", "the best gear you can get now", 0, nil, fold)
	elseif total > 0 then G.drawScore(s, tostring(have), "of " .. total, fold and "best in slot" or "best in slot items you have", have, total, fold)
	else G.drawScore(s, "", "", spec and "" or "|cffff7060Pick a spec (top right): the lists are per spec|r", 0, nil, fold) end
	-- 3.2.10 (user: "Move this line to after the Still to do & buy text."): in the footer. 3.3.4: the count is the score
	sheetLine = res.waiting > 0 and ("Reading %d items ..."):format(res.waiting) or "Click a slot to see its list."
	-- 3.2.10: the picked slot's list, or the suggested dungeon
	s.side:SetShown(sheetPick == nil)
	s.listHead:SetShown(sheetPick ~= nil)
	if sheetPick and sheetPick.cell then
		local c = sheetPick.cell
		local sl = GEAR_SLOTS[sheetPick.sub]
		s.listHead.text:SetText(sheetPick.ench and "Enchants: " .. (c.slotName or "") or (c.slotName or ""))
		G.listSub = not sheetPick.ench and sl and c.slotName ~= sl.name and sl.name or ""
		s.listHead.sub:SetText(G.listSub)
		local mine = api.gearPick and (sheetPick.ench and api.gearEnchPick(c.key) or not sheetPick.ench and api.gearPick(c.key, c.place))
		s.listHead.auto:SetShown(mine and true or false)
		s.listHead.hands:SetShown(c.key == "mainhand" and not sheetPick.ench and not res.level)
		s.listHead.hands:Say(sl and sl.key == "twohand" and "One-hand weapons" or "Two-hand weapons")
		s.listHead.links()
		sheetLine = res.waiting > 0 and sheetLine or sheetPick.ench and "Click an enchant to use it for this slot." or "Click an item to show it on your sheet."
	else
		s.hero:Hide(); s.enchLine:Hide()
		G.drawSide(s, res)
	end
end
api.lootDrawSheet = drawSheet -- (tests)

-- the path bar: tab > dungeon or list > boss or group; click a part to go back
local function drawCrumbs()
	local parts = {}
	local t = tabDef(sel.tab)
	local n = navEntry()
	local home = isHome()
	parts[#parts + 1] = { t.text, function() if t.grid then sel.home = true end end }
	if t.key == "instances" and not home then
		parts[#parts + 1] = { sel.raids and "Raids" or "Dungeons", function() sel.home = true end }
	end
	if not home and n then
		parts[#parts + 1] = { n.text, function() sel.sub, itemOffset = 1, 0 end }
		local g = groups()[sel.sub]
		-- 3.2.6 (user: "PVP > Honor sets > Druid > Lieutenant Commander's Sanctuary (Melee)"): the group's heading too
		if g and g.parent then parts[#parts + 1] = { g.parent } end
		if g and g.name and n.kind ~= "stats" then parts[#parts + 1] = { g.name } end
	end
	-- 3.2.6 (user: "The text from "Instances > Dungeon > Boss > Loot" overlaps with dropdowns"): the path gets the room
	-- left of the dropdowns and the search box; too long, its widest parts are cut short (hover: in full)
	-- (3.2.6, user: "Top bar": the dropdowns moved up; only the search box shares the path's row)
	local room = (win:GetWidth() or 900) - 14 - 12 - 12
	-- 3.2.10 (user: "Remove the two \"Gear Finder\" below the main header."): a path of one part (the sheet) is not shown
	if #parts == 1 then parts = {} end
	-- (whose lists sits right on this row)
	if win.phase:IsShown() then room = room - G.barWidth() - 20 end
	local SEP, MIN = 14, 50
	local function fit(list)
		local need, n = {}, math.min(#list, #win.crumbs)
		for i = 1, n do
			win.crumbs[i].text:SetText(list[i][1])
			need[i] = math.min((win.crumbs[i].text:GetStringWidth() or 60) + 6, list[i].fold and 22 or 220)
		end
		for _ = 1, 10 do
			local total = (n - 1) * SEP
			for i = 1, n do total = total + need[i] end
			if total <= room then return need, true end
			local wide
			for i = 1, n do if not list[i].fold and need[i] > MIN and (not wide or need[i] > need[wide]) then wide = i end end
			if not wide then break end
			need[wide] = math.max(MIN, need[wide] - (total - room))
		end
		return need, false
	end
	-- still too long: the first parts fold into one "..." (hover: their names; click: the last of them)
	local need, ok = fit(parts)
	local orig = parts
	for k = 1, #orig - 1 do
		if ok then break end
		local names = {}
		for i = 1, k do names[#names + 1] = orig[i][1] end
		local list = { { "...", orig[k][2], fold = true, full = table.concat(names, " > ") } }
		for i = k + 1, #orig do list[#list + 1] = orig[i] end
		local need2, ok2 = fit(list)
		parts, need, ok = list, need2, ok2
	end
	for i, c in ipairs(win.crumbs) do
		local p = parts[i]
		if p then
			c.full = p.full or p[1]
			c.text:SetText((i == #parts and "|cffe8dcc0" or "|cfff0c060") .. p[1] .. "|r")
			c:SetWidth(need[i])
			c.fold = p.fold
			c.go = i < #parts and p[2] or nil
			c:EnableMouse(true)
			if c.hl then c.hl:SetAlpha(c.go and 1 or 0) end
			c:Show()
			if c.sep then c.sep:SetShown(i > 1) end
		else
			c:Hide()
			if c.sep then c.sep:Hide() end
		end
	end
end

local function drawTabs()
	for _, b in ipairs(win.tabs) do
		local on = b.key == sel.tab
		if b.FtpSelect then b:FtpSelect(on) end
		-- 3.2.6 (user: "Tabs not selected should be 35% grey, so it still has some color.")
		if type(b.ftpIcon) == "table" then
			if b.ftpIcon.SetDesaturation then b.ftpIcon:SetDesaturation(on and 0 or 0.35)
			else b.ftpIcon:SetDesaturated(false); b.ftpIcon:SetVertexColor(on and 1 or 0.8, on and 1 or 0.8, on and 1 or 0.8) end
			b.ftpIcon:SetAlpha(1)
		end
	end
end

-- which parts show: the home page, a dungeon (bosses, abilities, loot) or a list (list, groups, items)
local function layout(home, inst)
	-- 3.2.6: the Gear Finder tab's home page is the character sheet (drawSheet), not tiles
	local sheet = home and sel.tab == "gear"
	-- 3.3.4: "Find items by stats" uses the whole page: the stats are buttons over the items
	local n = navEntry()
	local stats = not home and n ~= nil and n.kind == "stats"
	if G.chips then G.chips:SetShown(stats) end
	win.grid:SetShown(home and not sheet)
	-- (user: "Fix the deadspace above the tile"): the grid starts under the Dungeons and Raids headers only where they show
	win.grid:ClearAllPoints()
	win.grid:SetPoint("TOPLEFT", win.page, "TOPLEFT", 12, -(TOP + (sel.tab == "instances" and 36 or 8)))
	win.grid:SetPoint("BOTTOMRIGHT", win.page, "BOTTOMRIGHT", -10, 38)
	if sheetFrame then sheetFrame:SetShown(sheet) end
	-- (3.2.10: the PvP and reputation dials: with the gear sheet only)
	for _, t in ipairs({ win.showPvp, win.showRep, win.showT05 }) do
		if t then t:SetShown(sheet and true or false); if sheet then t.redraw() end end
	end
	-- (the Dungeons and Raids headers: the Instances tab only)
	local heads = home and sel.tab == "instances"
	win.heads[1]:SetShown(heads); win.heads[2]:SetShown(heads)
	win.headLine:SetShown(heads)
	win.nav:SetShown(not home and not stats)
	win.sub:SetShown(not home and not inst and not stats)
	win.abilCol:SetShown(not home and inst)
	win.items:SetShown(not home)
	for _, v in ipairs(win.vlines) do v:SetShown(not home and not stats) end
	if home then win.empty:Hide(); win.abilEmpty:Hide() end
	if not inst then win.abilEmpty:Hide() end
end

-- 3.2.10: the item column sits in the sheet's right panel while a sheet slot is picked, else in its own place
local itemsDocked = false
local function dockItems(on)
	local col = win.items
	if on == itemsDocked then return end
	itemsDocked = on
	col:ClearAllPoints()
	-- ("slot": G.dockPoints, "stats": G.drawStats give it its place)
	if on == "slot" then
		col:SetParent(sheetFrame.right)
	elseif on == "stats" then
		col:SetParent(win.page)
	else
		col:SetParent(win.page)
		local x = 10 + NAV_W + SUB_W + 20
		col:SetPoint("TOPLEFT", win.page, "TOPLEFT", x, -TOP)
		col:SetPoint("BOTTOMLEFT", win.page, "BOTTOMLEFT", x, 34)
		col:SetPoint("TOPRIGHT", win.page, "TOPRIGHT", -10, -TOP)
		col:SetPoint("BOTTOMRIGHT", win.page, "BOTTOMRIGHT", -10, 34)
	end
end
refresh = function()
	if not (win and win:IsShown()) then return end
	navList = navList or buildNav()
	-- a heading is never the picked group: the first group under it
	if not isHome() then
		local list = groups()
		while list[sel.sub] and list[sel.sub].head do sel.sub = sel.sub + 1 end
	end
	local home = isHome()
	local n = navEntry()
	layout(home, false)
	if home then
		local pick = sel.tab == "gear" and sheetPick
		if pick then sel.nav, sel.sub = "gearfinder", pick.sub end
		drawSheet()
		sheetFrame:Show()
		dockItems(pick and "slot" or false)
		win.items:SetShown(pick and true or false)
		if pick then G.drawSlot() end
	elseif n and n.kind == "stats" then
		dockItems("stats")
		G.drawStats()
	else
		dockItems(false)
		drawNav()
		drawSub()
		drawItems()
	end
	drawTitle()
	drawCrumbs()
	drawTabs()
	win.source.redraw()
	if win.phase then win.phase.redraw() end
end
-- a tab picked: its home page, or its first entry (or the last one picked there)
local function pickTab(key)
	local t = tabDef(key)
	sel.tab = t.key
	abilitiesMode = false
	itemOffset, subOffset, navOffset = 0, 0, 0
	if t.grid then
		sel.home = true
	else
		sel.home = false
		local list = tabList()
		local keep
		for _, e in ipairs(list) do if e.key == sel.nav then keep = true end end
		if not keep then
			for _, e in ipairs(list) do if e.kind ~= "head" then sel.nav, sel.sub = e.key, 1; break end end
		end
	end
	if ns.db then ns.db.lootWindowTab = sel.tab end
end
api.lootPickTab = function(key) pickTab(key); refresh() end -- (tests)
api.lootWindowState = function() return { tab = sel.tab, home = isHome(), raids = sel.raids, nav = sel.nav, sub = sel.sub } end -- (tests)
api.lootWindowRefresh = refresh

-- 3.2.6 (user: "Change the red buttons to our dials, and dropdown."): an on/off dial of the settings (Config.lua
-- makeSwitch) with its name on the left; .redraw() after a change; tip: { title, text }
local function toggle(label, get, set, tip)
	local holder = CreateFrame("Frame", nil, win)
	holder:SetHeight(22)
	local sw
	if kit.makeSwitch then
		sw = kit.makeSwitch(holder, 18, get, function(v) set(v) end)
	else -- (no dial: a button)
		sw = kit.makeButton(holder, "", 40, function() set(not get()) end)
	end
	sw:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
	holder.label = makeText(holder, "GameFontHighlightSmall", 12, T.C.label)
	holder.label:SetPoint("RIGHT", sw, "LEFT", -6, 0)
	holder.label:SetText(label)
	holder:SetWidth((holder.label:GetStringWidth() or 60) + 6 + (sw:GetWidth() or 34))
	holder.switch = sw
	function holder.redraw()
		if sw.redraw then sw.redraw() elseif sw.SetText then sw:SetText(get() and "on" or "off") end
	end
	if tip then
		for _, x in ipairs({ holder, sw }) do
			x:EnableMouse(true)
			pcall(x.HookScript, x, "OnEnter", function(self)
				self.ftpTip = true; api.lootTipOwner(self)
				GameTooltip:SetText(tip[1], 1, 0.82, 0)
				GameTooltip:AddLine(type(tip[2]) == "function" and tip[2]() or tip[2], 0.85, 0.85, 0.85, true)
				GameTooltip:Show()
			end)
			pcall(x.HookScript, x, "OnLeave", function() GameTooltip:Hide() end)
		end
	end
	return holder
end
-- 3.3.4: a control's back: the settings window's (Config.lua), else our dark one
function G.control(b)
	if kit.controlBg then kit.controlBg(b) return end
	kit.solid(b, "BACKGROUND", { 0.05, 0.04, 0.03 }, 1):SetAllPoints()
	kit.border(b, kit.C.titleLine, 1, "BORDER")
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.08)
end
-- the guides side by side, the picked one gold (user: "add a dropdown in gearfinder to choose where you source BIS
-- from"; 3.3.4: all in view); .redraw() after a change
function G.segments(options, get, set)
	local f = CreateFrame("Frame", nil, win)
	f:SetHeight(22)
	G.control(f)
	f.list = {}
	function f.redraw()
		local x, now = 1, get()
		local all = options()
		for i, o in ipairs(all) do
			local b = f.list[i]
			if not b then
				b = CreateFrame("Button", nil, f)
				b:SetHeight(20)
				b.fill = b:CreateTexture(nil, "BACKGROUND", nil, 2)
				b.fill:SetAllPoints()
				kit.gradient(b.fill, { 0.851, 0.714, 0.365 }, { 0.659, 0.518, 0.2 })
				b.split = b:CreateTexture(nil, "BORDER")
				b.split:SetWidth(1)
				b.split:SetPoint("TOPLEFT"); b.split:SetPoint("BOTTOMLEFT")
				b.split:SetColorTexture(0.353, 0.298, 0.227, 1)
				b.hl = b:CreateTexture(nil, "HIGHLIGHT")
				b.hl:SetAllPoints()
				b.hl:SetColorTexture(1, 0.9, 0.6, 0.08)
				b.text = makeText(b, "GameFontHighlightSmall", 12)
				b.text:SetPoint("CENTER")
				b:SetScript("OnClick", function(self) if self.value ~= get() then set(self.value) end end)
				b:SetScript("OnEnter", function() local fn = f:GetScript("OnEnter"); if fn then fn(f) end end)
				b:SetScript("OnLeave", function() GameTooltip:Hide() end)
				f.list[i] = b
			end
			b.value = o[1]
			b.text:SetText(o[2])
			local w = math.ceil(tonumber((b.text:GetStringWidth())) or 60) + 18
			b:SetWidth(w)
			b:ClearAllPoints()
			b:SetPoint("LEFT", x, 0)
			x = x + w
			local on = o[1] == now
			b.on = on
			b.fill:SetShown(on)
			b.split:SetShown(i > 1)
			local c = on and { 0.102, 0.071, 0.035 } or T.C.label
			b.text:SetTextColor(c[1], c[2], c[3])
			if b.text.SetShadowOffset then b.text:SetShadowOffset(on and 0 or 1, on and 0 or -1) end
			b:Show()
		end
		for i = #all + 1, #f.list do f.list[i]:Hide() end
		f:SetWidth(x + 1)
	end
	return f
end
-- a dropdown in our style: options() = { { value, text } }; get() -> value; set(value)
-- 3.2.6 (user: "Change the 3D Model red button to be a button in our Forever artstyle"): a dark button with a gold
-- edge and gold text, like our dropdowns
local function goldButton(parent, label, w, onClick)
	local C = kit.C
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, 20)
	kit.solid(b, "BACKGROUND", { 0.05, 0.04, 0.03 }, 1):SetAllPoints()
	kit.border(b, C.titleLine, 1, "BORDER")
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 0.9, 0.6, 0.1)
	local t = makeText(b, "GameFontNormalSmall", 12, C.gold)
	t:SetPoint("CENTER")
	if b.SetFontString then b:SetFontString(t) end
	b.label = t
	function b.SetText(self, txt) self.label:SetText(txt) end
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end
api.lootGoldButton = goldButton -- (tests)
local openMenu
-- (3.2.8, user: "in the spec dropdown you can select more than one at a time"): multi = { checked(value),
-- toggle(value), label(value) }: rows get a tick box, a click ticks or unticks and the menu stays open; the value ""
-- still picks and closes; label names a value that is not one of the rows (more than one ticked)
local CHECK_ON = "|TInterface\\Buttons\\UI-CheckBox-Check:14:14:0:0|t"
local CHECK_OFF = "|TInterface\\Buttons\\UI-CheckBox-Up:14:14:0:0|t"
local function dropdown(w, options, get, set, multi)
	local C = kit.C
	local b = CreateFrame("Button", nil, win)
	b:SetSize(w, 22)
	G.control(b)
	b.text = makeText(b, "GameFontHighlightSmall", 12)
	b.text:SetPoint("LEFT", 8, 0)
	b.text:SetPoint("RIGHT", -20, 0)
	b.text:SetJustifyH("LEFT")
	b.arrow = b:CreateTexture(nil, "OVERLAY")
	b.arrow:SetSize(12, 12)
	b.arrow:SetPoint("RIGHT", -6, 0)
	-- (the game's right arrow, turned down)
	b.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
	b.arrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
	b.arrow:SetVertexColor(0.784, 0.69, 0.478)
	local menu
	local function close() if menu then menu:Hide() end; if openMenu == menu then openMenu = nil end end
	local function open()
		local list = options()
		if not menu then
			menu = CreateFrame("Frame", nil, win)
			menu:SetFrameStrata("FULLSCREEN_DIALOG") -- (above /qt, where the Gear Finder sits)
			kit.solid(menu, "BACKGROUND", C.window, 1):SetAllPoints()
			kit.border(menu, C.titleLine, 1, "BORDER")
			menu:EnableMouse(true)
			menu.rows = {}
		end
		for i, o in ipairs(list) do
			local r = menu.rows[i]
			if not r then
				r = CreateFrame("Button", nil, menu)
				r:SetHeight(18)
				r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 18)
				r:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 18)
				local rh = r:CreateTexture(nil, "HIGHLIGHT")
				rh:SetAllPoints()
				rh:SetColorTexture(1, 0.9, 0.6, 0.12)
				r.text = makeText(r, "GameFontHighlightSmall", 12)
				r.text:SetPoint("LEFT", 6, 0)
				r:SetScript("OnClick", function(self)
					if multi and self.value ~= "" then
						multi.toggle(self.value)
						open() -- (stays open: the ticks drawn again)
						return
					end
					close(); set(self.value)
				end)
				menu.rows[i] = r
			end
			r.value = o[1]
			if multi and o[1] ~= "" then
				local on = multi.checked(o[1])
				r.text:SetText((on and CHECK_ON or CHECK_OFF) .. " " .. (on and ("|cffffd100" .. o[2] .. "|r") or o[2]))
			else
				r.text:SetText(o[1] == get() and ("|cffffd100" .. o[2] .. "|r") or o[2])
			end
			r:Show()
		end
		for i = #list + 1, #menu.rows do menu.rows[i]:Hide() end
		-- (3.3.3: wide enough for the longest name, "Complete Pre-Raid (Mitigation)")
		local wide = math.max(w, 120)
		for i = 1, #list do
			local tw = menu.rows[i].text.GetStringWidth and menu.rows[i].text:GetStringWidth()
			if type(tw) == "number" then wide = math.max(wide, tw + 24) end
		end
		menu:SetSize(wide, #list * 18 + 8)
		menu:ClearAllPoints()
		menu:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2)
		if openMenu and openMenu ~= menu then openMenu:Hide() end
		openMenu = menu
		menu:Show()
	end
	b:SetScript("OnClick", function() if menu and menu:IsShown() then close() else open() end end)
	b:SetScript("OnHide", close)
	function b.redraw()
		local v, found = get(), false
		for _, o in ipairs(options()) do if o[1] == v then b.text:SetText(o[2]); found = true end end
		if not found and multi and multi.label then b.text:SetText(multi.label(v)) end
		-- (closed: b.closed(value) can say it shorter, or nil)
		local short = b.closed and b.closed(v)
		if short then b.text:SetText(short) end
	end
	b.open, b.closed = open, false -- (open: tests)
	return b
end
local embedded = false -- 3.2.6: the window sits on its /qt page (embed, below)
local function build()
	kit = api.themeKit
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusLootWindow", UIParent)
	win = f
	f:SetSize(W, H)
	f:SetPoint("CENTER", 0, 30)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint(1)
		ns.db.lootWindowPos = { p, rp, x, y }
	end)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusLootWindow") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 1, "BORDER")
	local bar = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	bar:SetPoint("TOPLEFT", 4, -4)
	bar:SetPoint("TOPRIGHT", -4, -4)
	bar:SetHeight(34)
	kit.gradient(bar, C.titleTop, C.titleBottom)
	local line = f:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOPLEFT", 4, -38)
	line:SetPoint("TOPRIGHT", -4, -38)
	line:SetHeight(1)
	line:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
	local book = f:CreateTexture(nil, "OVERLAY")
	book:SetSize(22, 22)
	book:SetPoint("TOPLEFT", 12, -10)
	book:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\Book")
	f.book = book
	-- 3.2.8 (user: "Add an arrow when searching item list that will bring you back to the character pane of the
	-- gearfinder."): in a slot's list or a search, an arrow in the book's place goes back to the gear sheet
	f.back = CreateFrame("Button", nil, f)
	f.back:SetSize(24, 24)
	f.back:SetPoint("TOPLEFT", 11, -9)
	f.back.t = f.back:CreateTexture(nil, "ARTWORK")
	f.back.t:SetAllPoints()
	f.back.t:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
	f.back.hl = f.back:CreateTexture(nil, "HIGHLIGHT")
	f.back.hl:SetAllPoints()
	f.back.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	f.back.hl:SetBlendMode("ADD")
	f.back:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Back to your gear", 1, 0.82, 0)
		GameTooltip:Show()
	end)
	f.back:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.back:SetScript("OnClick", function()
		sel.home = true
		if api.animLootTab then api.animLootTab(nil, win.page) end
		refresh()
	end)
	f.back:Hide()
	f.title = makeText(f, "GameFontNormalLarge", 15, C.gold)
	f.title:SetPoint("TOPLEFT", 40, -13)
	f.title:SetPoint("RIGHT", f, "RIGHT", -460, 0) -- (moved left of the dropdowns once they exist)
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -4)
	close:SetScript("OnClick", function() f:Hide() end)
	f.closeButton = close
	-- 3.2.6 (user: "Remove Only my wants button."; "Change the red buttons to our dials, and dropdown."; "Move the
	-- search bar"): the title bar: the "Class only" and "Future content" dials on the right, and (user: "Top bar") the
	-- level, slot and sort dropdowns left of them; the second bar: the path on the left, the search box on the right
	-- 3.2.6 (user: "Remove class only dial."): only what your class can use, always
	allClasses = false
	if ns.db then ns.db.lootAllClasses = nil end
	-- 3.2.8 (user: "add a dropdown in gearfinder to choose where you source BIS from; wowhead or icyveins"; "Replace the
	-- future content dial with that new dropdown."): the guide whose lists are used (LootCore.lua api.bisGuide; 3.2.8:
	-- no future content setting at all)
	local function listChanged()
		api.lootGearForget()
		if api.gearSourcesForget then api.gearSourcesForget() end
		refresh()
		if api.applyLayout and not (InCombatLockdown and InCombatLockdown()) then pcall(api.applyLayout) end
	end
	f.source = G.segments(function()
		local out = {}
		for _, k in ipairs(api.bisGuideOrder or {}) do out[#out + 1] = { k, api.bisGuideNames[k] .. (api.bisGuideMissing(k) and " <NYI>" or "") } end
		return out
	end, function() return api.bisGuideSource and api.bisGuideSource() or "wowhead" end,
	function(v)
		if ns.db then ns.db.gearBisSource = v ~= "wowhead" and v or nil end
		listChanged()
	end)
	-- 3.2.10 (user: "Add a dropdown beside the source dropdown, which will choose which phase/level/bislist is shown. The
	-- dropdown options should reflect the source's data accordingly"): the source's lists ("Current BiS", "Pre Raid",
	-- "T1" ...), right of the source; db.gearBisList[source]
	f.phase = dropdown(140, function() return api.bisGuideLists(api.bisGuideSource()) end,
	function() return api.bisGuide() end,
	function(v)
		if ns.db then
			ns.db.gearBisList = type(ns.db.gearBisList) == "table" and ns.db.gearBisList or {}
			ns.db.gearBisList[api.bisGuideSource()] = v
		end
		listChanged()
	end)
	f.phase:HookScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Which list", 1, 0.82, 0)
		GameTooltip:AddLine("Which of the guide's lists is used: what it has now (with raid gear) or before the raids. All are for level 60. Below them: each set the guide shows for your spec, such as \"True BiS\" and \"Alternative BiS\".", 0.85, 0.85, 0.85, true)
		GameTooltip:AddLine("Now: " .. api.bisGuideListName(), 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.phase:HookScript("OnLeave", function() GameTooltip:Hide() end)
	f.listsFrom = makeText(f, "GameFontHighlightSmall", 12, T.C.head)
	f.listsFrom:SetText("Lists from")
	-- what the gems on the sheet mean
	f.legend = CreateFrame("Frame", nil, f)
	f.legend:SetHeight(20)
	do
		local x = 0
		for _, g in ipairs({ { "best", "best enchant" }, { "none", "no enchant" } }) do
			local gem = G.gem(f.legend, 16)
			gem:Mark(g[1])
			gem:SetPoint("LEFT", x, 0)
			local t = makeText(f.legend, "GameFontHighlightSmall", 12, T.C.label)
			t:SetPoint("LEFT", x + 20, 0)
			t:SetText(g[2])
			x = x + 20 + math.ceil(tonumber((t:GetStringWidth())) or 70) + 14
		end
		f.legend:SetWidth(x - 14)
	end
	f.source:HookScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Best in slot lists from", 1, 0.82, 0)
		GameTooltip:AddLine("The guide whose best in slot and other good items the Gear Finder, the gear tooltips and \"Loot you want\" use. A spec the guide has no list for keeps our own list. <NYI>: not yet implemented, WoWSims has no gear set for your spec.", 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	f.source:HookScript("OnLeave", function() GameTooltip:Hide() end)
	-- the search box: items by stat (3.2.8; it ticks the stats of "Find items by stats" and opens that page)
	local box = CreateFrame("EditBox", nil, f)
	box:SetSize(190, 22)
	box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -42)
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlightSmall")
	box:SetTextInsets(22, 6, 0, 0)
	local boxBg = box:CreateTexture(nil, "BACKGROUND")
	boxBg:SetAllPoints()
	boxBg:SetColorTexture(0.05, 0.04, 0.03, 1)
	kit.border(box, C.titleLine, 1, "BORDER")
	local glass = box:CreateTexture(nil, "OVERLAY")
	glass:SetSize(14, 14)
	glass:SetPoint("LEFT", 5, 0)
	glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
	box.hint = makeText(box, "GameFontDisableSmall")
	box.hint:SetPoint("LEFT", 22, 0)
	box.hint:SetText("Search by stat: stamina, hit ...")
	box:SetScript("OnTextChanged", function(self, user)
		local text = self:GetText() or ""
		self.hint:SetShown(text == "")
		if text == "" then return end
		local keys = api.lootParseStats(text)
		if #keys == 0 then return end
		if ns.db then
			ns.db.lootStats = {}
			for _, k in ipairs(keys) do ns.db.lootStats[k] = true end
		end
		itemOffset = 0
		if sel.nav ~= "statsearch" then goTo("statsearch"); abilitiesMode = false end
		refresh()
	end)
	box:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText("Search by stat", 1, 0.82, 0)
		GameTooltip:AddLine("Type one or more stats, for example \"stamina, hit\" or \"agi crit\". Items with all of them show, under the boss that drops them. Short names work: str, agi, sta, int, spi, ap, sp, heal, crit, hit, mp5, def, fire res.", 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	box:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.search = box
	-- 3.2.10 (user: "Replace the Search by stat searchbar with the \"Find items by stats >\""): the box is hidden (the
	-- page "Find items by stats" has the stat ticks); a link in its place opens that page
	box:Hide()
	f.statsLink = CreateFrame("Button", nil, f)
	f.statsLink:SetHeight(20)
	f.statsLink.text = makeText(f.statsLink, "GameFontHighlightSmall", 12, C.hint)
	f.statsLink.text:SetPoint("RIGHT", 0, 0)
	f.statsLink.text:SetText("Find items by stats >")
	f.statsLink:SetWidth((f.statsLink.text:GetStringWidth() or 120) + 4)
	f.statsLink:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -22, 6)
	f.statsLink:SetScript("OnClick", function()
		goTo("statsearch")
		abilitiesMode, itemOffset = false, 0
		if api.animLootTab then api.animLootTab(nil, f.page) end
		refresh()
	end)
	-- 3.3.3: the gear sheet's set to the WowSimsExporter addon (shown when it is loaded)
	f.simLink = CreateFrame("Button", nil, f)
	f.simLink:SetHeight(20)
	f.simLink.text = makeText(f.simLink, "GameFontHighlightSmall", 12, C.hint)
	f.simLink.text:SetPoint("RIGHT", 0, 0)
	f.simLink.text:SetText("Export to WoWSims >")
	f.simLink:SetWidth((f.simLink.text:GetStringWidth() or 120) + 4)
	f.simLink:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -160, 6)
	f.simLink:SetScript("OnClick", function() api.sheetExport() end)
	f.simLink:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Export to WoWSims", 1, 0.82, 0)
		GameTooltip:AddLine("Opens WowSimsExporter with this gear on your character. Nothing is equipped. Copy its text and import it on wowsims.com to see your damage with this set.", 0.85, 0.85, 0.85, true)
		GameTooltip:AddLine("A place with no suggestion uses the item you wear.", 0.56, 0.75, 0.94, true)
		GameTooltip:Show()
	end)
	f.simLink:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.simLink:Hide()
	f.crumbs = {}
	local prev
	for i = 1, 5 do
		local c = CreateFrame("Button", nil, f)
		c:SetHeight(22)
		if prev then
			c.sep = makeText(f, "GameFontHighlightSmall", 12, { 0.54, 0.49, 0.39 })
			c.sep:SetPoint("LEFT", prev, "RIGHT", 2, 0)
			c.sep:SetText(">")
			c:SetPoint("LEFT", c.sep, "RIGHT", 4, 0)
		else
			c.sep = false
			c:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -42)
		end
		c.text = makeText(c, "GameFontNormal", 13)
		c.text:SetPoint("LEFT", 0, 0)
		c.text:SetPoint("RIGHT", 0, 0)
		local hl = c:CreateTexture(nil, "HIGHLIGHT")
		hl:SetPoint("BOTTOMLEFT", 0, 2); hl:SetPoint("BOTTOMRIGHT", 0, 2)
		hl:SetHeight(1)
		hl:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.8)
		c.hl = hl
		-- 3.2.6 (user: the path "overlaps with dropdowns"): a part cut short shows in full on hover
		c:SetScript("OnEnter", function(self)
			if not (self.full and (self.fold or (self.text.IsTruncated and self.text:IsTruncated()))) then return end
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(self.full, 1, 0.82, 0)
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		c:SetScript("OnClick", function(self)
			if not self.go then return end
			self.go()
			abilitiesMode, itemOffset = false, 0
			if api.animLootTab then api.animLootTab(nil, f.page) end
			refresh()
		end)
		f.crumbs[i] = c
		prev = c
	end
	-- 3.2.10 (user: "Add a checkbox to show/hide pvp items, and items that require a reputation. If theyre BIS, show the
	-- next option as BIS now."): two of our dials in the row under the title bar, on the gear sheet (GearSources.lua
	-- api.gearListFor leaves the hidden kinds out); on by default
	local function hideSet(key)
		return function(v)
			if ns.db then ns.db[key] = (not v) or nil end
			api.lootGearForget()
			if api.gearSourcesForget then api.gearSourcesForget() end
			if api.gearBisOwnedForget then api.gearBisOwnedForget() end
			refresh()
		end
	end
	f.showPvp = toggle("PvP items", function() return not (ns.db and ns.db.gearHidePvp) end, hideSet("gearHidePvp"),
		{ "PvP items", "Off: honor gear and battleground rewards leave the lists. A best in slot one that leaves is replaced by the next item, as best in slot. One you wear or have stays." })
	f.showRep = toggle("Reputation items", function() return not (ns.db and ns.db.gearHideRep) end, hideSet("gearHideRep"),
		{ "Reputation items", "Off: items that need a reputation leave the lists. A best in slot one that leaves is replaced by the next item, as best in slot. One you wear or have stays." })
	-- 3.2.10 (user: "Add an on/off to show 0.5 Dungeon Items as BIS, similar to our on/off for reputation/pvp gear.")
	f.showT05 = toggle("Tier 0.5 items", function() return not (ns.db and ns.db.gearHideT05) end, hideSet("gearHideT05"),
		{ "Tier 0.5 items", "Off: the Tier 0.5 dungeon set items leave the lists. A best in slot one that leaves is replaced by the next item, as best in slot. One you wear or have stays." })
	f.showT05:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -42)
	f.showRep:SetPoint("RIGHT", f.showT05, "LEFT", -14, 0)
	f.showPvp:SetPoint("RIGHT", f.showRep, "LEFT", -14, 0)
	f.legend:SetPoint("RIGHT", f.showPvp, "LEFT", -18, 0)
	-- 3.2.8 (user: "I want the level dropdown to show Current Level or Level 60"): the Gear Finder's lists and "Find items
	-- by stats" for your level, or for level 60 (db.lootLevel60; LootCore.lua api.gearWithView)
	f.level = dropdown(110, function() return { { false, "Current level" }, { true, "Level 60" } } end,
		function() return db().lootLevel60 == true end,
		function(v)
			if ns.db then ns.db.lootLevel60 = v or nil end
			api.lootGearForget()
			if api.gearSourcesForget then api.gearSourcesForget() end
			refresh()
		end)
	f.level.closed = function(v) return ("Level %d"):format(v and 60 or myLevel()) end
	f.level:HookScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Lists for which level", 1, 0.82, 0)
		GameTooltip:AddLine("Current level: below level 60, the best gear you can get now: quest rewards, dungeon drops, the auction house and vendors, by your spec's stat weights. The BIS source menus are for level 60. Level 60: the level-60 best in slot lists and dungeons. Your tooltips stay at your level.", 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	f.level:HookScript("OnLeave", function() GameTooltip:Hide() end)
	-- the slot dropdown
	local slotChoices = { { "", "All slots" } }
	for _, sl in ipairs(SLOTS) do slotChoices[#slotChoices + 1] = { sl.key, sl.name } end
	f.slot = dropdown(120, function() return slotChoices end,
		function() return db().lootSlot or "" end,
		function(v)
			if ns.db then ns.db.lootSlot = v ~= "" and v or nil end
			itemOffset = 0
			refresh()
		end)
	f.sort = dropdown(110, function() return SORTS end,
		function() return db().lootSort or "" end,
		function(v)
			if ns.db then ns.db.lootSort = v ~= "" and v or nil end
			itemOffset = 0
			refresh()
		end)
	-- 3.2.6 (user: "Add a dropdown in the gear finder tab for you to choose a spec."): the spec whose lists the Gear Finder
	-- and "Loot you want" use (db.lootSpec; "From talents": your talent tree with the most points)
	-- 3.2.8 (user: "you can select more than one at a time. Replace the "Feral Both" with this feature"): tick more
	-- than one spec; their lists are used together (LootCore.lua, "A + B")
	local function specValue()
		local view = api.gearViewClass and api.gearViewClass()
		if view then return api.gearViewSpec(view) or "" end
		return api.ourBisSpecPicked and api.ourBisSpecPicked() or ""
	end
	local setSpec
	f.spec = dropdown(150, function()
		local view = api.gearViewClass and api.gearViewClass()
		if view then
			local out = {}
			for _, name in ipairs(api.ourBisSpecsOf(view)) do out[#out + 1] = { name, name } end
			return out
		end
		local out = { { "", "From talents" } }
		for _, name in ipairs(api.ourBisSpecs and api.ourBisSpecs() or {}) do out[#out + 1] = { name, name } end
		return out
	end, specValue,
	function(v) setSpec(v) end, {
		checked = function(name)
			for _, p in ipairs(api.ourBisSpecParts(specValue()) or {}) do if p == name then return true end end
			return false
		end,
		toggle = function(name)
			local view = api.gearViewClass and api.gearViewClass()
			local class = view or select(2, UnitClass("player"))
			local cur = specValue()
			local nextV = api.ourBisSpecToggle(class, cur ~= "" and cur or nil, name)
			-- (a viewed class always has a spec: the last one stays ticked)
			if view and not nextV then return end
			setSpec(nextV or "")
			f.spec.redraw()
		end,
		label = function(v)
			local parts = api.ourBisSpecParts(v) or {}
			return table.concat(parts, " + ")
		end,
	})
	-- (closed: the spec your talents give, by name)
	f.spec.closed = function(v)
		if v ~= "" then return nil end
		return api.ourBisSpec and select(2, api.ourBisSpec()) or "Pick a spec"
	end
	setSpec = function(v)
		local view = api.gearViewClass and api.gearViewClass()
		if view then
			if ns.db then
				ns.db.lootViewSpec = type(ns.db.lootViewSpec) == "table" and ns.db.lootViewSpec or {}
				ns.db.lootViewSpec[view] = v ~= "" and v or nil
			end
			api.lootGearForget()
			refresh()
			return
		end
		if ns.db then ns.db.lootSpec = v ~= "" and v or nil end
		api.lootGearForget()
		if api.gearSourcesForget then api.gearSourcesForget() end
		refresh()
		if api.applyLayout and not (InCombatLockdown and InCombatLockdown()) then pcall(api.applyLayout) end
	end
	f.spec:HookScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Spec for the lists", 1, 0.82, 0)
		GameTooltip:AddLine("The Gear Finder and the dungeon card's \"Loot you want\" use the best in slot and alternative lists of this spec.", 0.85, 0.85, 0.85, true)
		GameTooltip:AddLine("Tick more than one spec to use their lists together.", 0.85, 0.85, 0.85, true)
		local parts = api.ourBisSpecParts(specValue())
		if parts and #parts > 1 then GameTooltip:AddLine("Now: " .. table.concat(parts, ", "), 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	f.spec:HookScript("OnLeave", function() GameTooltip:Hide() end)
	-- 3.2.8 (user: "Add a dropdown in the gear finder of other classes, to view their BIS list, and alternatives")
	f.class = dropdown(130, function()
		local _, own = UnitClass("player")
		local out = { { "", ("%s (yours)"):format(own and api.lootClassName(own) or "Class") } }
		for _, c in ipairs(api.lootClassOrder) do if c ~= own then out[#out + 1] = { c, api.lootClassName(c) } end end
		return out
	end, function() return api.gearViewClass and api.gearViewClass() or "" end,
	function(v)
		if ns.db then ns.db.lootClass = v ~= "" and v or nil end
		api.lootGearForget()
		refresh()
	end)
	f.class:HookScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Class for the lists", 1, 0.82, 0)
		GameTooltip:AddLine("Look at another class's best in slot and alternatives (level-60 lists). Your tooltips and \"Loot you want\" stay yours.", 0.85, 0.85, 0.85, true)
		GameTooltip:Show()
	end)
	f.class:HookScript("OnLeave", function() GameTooltip:Hide() end)
	-- the reverse order button (3.2.6, user: "Top bar": a small arrow; down: list order, up: reversed)
	local rv = CreateFrame("Button", nil, f)
	rv:SetSize(22, 22)
	G.control(rv)
	rv.arrow = rv:CreateTexture(nil, "OVERLAY")
	rv.arrow:SetSize(16, 16)
	rv.arrow:SetPoint("CENTER", 0, 0)
	rv.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up")
	function rv.redraw()
		local on = db().lootSortRev == true
		-- up when reversed (the texture's rows swapped), gold when on
		if on then rv.arrow:SetTexCoord(0.2, 0.8, 0.75, 0.25) else rv.arrow:SetTexCoord(0.2, 0.8, 0.25, 0.75) end
		rv.arrow:SetVertexColor(on and 1 or 0.8, on and 0.82 or 0.8, on and 0.2 or 0.8)
	end
	rv:SetScript("OnClick", function()
		if ns.db then ns.db.lootSortRev = not ns.db.lootSortRev or nil end
		rv.redraw()
		refresh()
	end)
	rv:SetScript("OnEnter", function(self)
		self.ftpTip = true; api.lootTipOwner(self)
		GameTooltip:SetText("Reverse order", 1, 0.82, 0)
		GameTooltip:AddLine("Sort the other way round. Gold arrow up: on.", 0.85, 0.85, 0.85)
		GameTooltip:Show()
	end)
	rv:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.reverse = rv
	f.title:SetPoint("RIGHT", f.class, "LEFT", -8, 0)
	-- the page (3.2.6: it fades in when you change tabs): the columns, or the home page's tiles
	f.page = CreateFrame("Frame", nil, f)
	f.page:SetAllPoints(f)
	local page = f.page
	-- the three columns and the lines between them
	f.nav = column(page, 10, NAV_W, ROW_H)
	f.sub = column(page, 10 + NAV_W + 10, SUB_W, ROW_H)
	-- 3.2.6 (user: "In boss list old place, show the abilities"): a dungeon's middle column
	f.abilCol = column(page, 10 + NAV_W + 10, SUB_W, ITEM_H)
	f.abilEmpty = makeText(f.abilCol, "GameFontDisable", 12)
	f.abilEmpty:SetPoint("TOP", 0, -20)
	f.abilEmpty:SetPoint("LEFT", 8, 0); f.abilEmpty:SetPoint("RIGHT", -8, 0)
	f.abilEmpty:SetWordWrap(true)
	f.abilEmpty:SetJustifyH("CENTER")
	f.items = column(page, 10 + NAV_W + SUB_W + 20, W - NAV_W - SUB_W - 30, ITEM_H)
	-- 3.2.6 (user picked: a window you can resize): the items take the width left
	f.items:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -TOP)
	f.items:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -10, 34)
	f.vlines = {}
	for _, x in ipairs({ 10 + NAV_W + 4, 10 + NAV_W + SUB_W + 14 }) do
		local v = page:CreateTexture(nil, "ARTWORK")
		v:SetPoint("TOPLEFT", x, -(TOP - 2))
		v:SetPoint("BOTTOMLEFT", x, 34)
		v:SetWidth(1)
		v:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
		f.vlines[#f.vlines + 1] = v
	end
	-- 3.2.6: the home page: the Dungeons and Raids headers, then the tiles
	f.heads = {}
	for i, h in ipairs({ { "Dungeons", false }, { "Raids", true } }) do
		local b = CreateFrame("Button", nil, page)
		b:SetHeight(24)
		b.raids = h[2]
		b.text = makeText(b, "GameFontNormalLarge", 16)
		b.text:SetPoint("LEFT", 2, 2)
		b.text:SetText(h[1])
		b:SetWidth((b.text:GetStringWidth() or 80) + 8)
		b.line = b:CreateTexture(nil, "ARTWORK")
		b.line:SetPoint("BOTTOMLEFT", 0, 0); b.line:SetPoint("BOTTOMRIGHT", 0, 0)
		b.line:SetHeight(2)
		b.line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
		function b:SetSelected(on)
			self.text:SetTextColor(on and C.gold[1] or 0.49, on and C.gold[2] or 0.44, on and C.gold[3] or 0.35)
			self.line:SetShown(on)
		end
		b:SetScript("OnClick", function(self)
			if sel.raids == self.raids then return end
			sel.raids, gridOffset = self.raids, 0
			if ns.db then ns.db.lootWindowRaids = sel.raids or nil end
			if api.animLootTab then api.animLootTab(nil, f.page) end
			refresh()
		end)
		if i == 1 then b:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(TOP + 2)) else b:SetPoint("LEFT", f.heads[1], "RIGHT", 18, 0) end
		f.heads[i] = b
	end
	f.headLine = page:CreateTexture(nil, "ARTWORK")
	f.headLine:SetPoint("TOPLEFT", page, "TOPLEFT", 10, -(TOP + 26))
	f.headLine:SetPoint("TOPRIGHT", page, "TOPRIGHT", -10, -(TOP + 26))
	f.headLine:SetHeight(1)
	f.headLine:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
	f.grid = CreateFrame("Frame", nil, page)
	f.grid:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -(TOP + 36))
	f.grid:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -10, 38)
	f.grid.tiles = {}
	f.grid:EnableMouseWheel(true)
	f.grid.bar = f.grid:CreateTexture(nil, "OVERLAY")
	f.grid.bar:SetWidth(3)
	f.grid.bar:SetColorTexture(0.541, 0.416, 0.184, 0.8)
	f.grid.rowH = 1
	f.grid.empty = makeText(f.grid, "GameFontDisable", 13)
	f.grid.empty:SetPoint("TOP", 0, -40)
	f.grid.empty:SetText("Nothing here for your level. Click \"My level\" to see all.")
	-- (the grid clips its tiles, so a row cut by its edge shows in part; a wheel step: half a row)
	if f.grid.SetClipsChildren then pcall(f.grid.SetClipsChildren, f.grid, true) end
	f.grid:SetScript("OnMouseWheel", function(self, d)
		gridOffset = gridOffset - d * math.max(math.floor((self.rowH or 2) / 2), 20)
		refresh()
	end)
	-- 3.2.6: the tabs on the right, as the world map's (its side tab art, an icon each, the name on hover)
	f.tabs = {}
	for i, t in ipairs(TABS) do
		-- 3.2.6 (user: "Make the tabs border and artstyle fit the loot journal window better."): our own tab in the
		-- window's look (its dark colour, the title bar's gradient, its thin edge), not the world map's tab art; the
		-- picked tab: a gold edge, a soft gold light, and no edge on the window's side (it joins the window)
		local b = CreateFrame("Button", "ForeverTrackerPlusLootTab" .. i, f)
		b:SetSize(42, 48)
		kit.solid(b, "BACKGROUND", C.window, 0.98):SetAllPoints()
		local grad = b:CreateTexture(nil, "BACKGROUND", nil, 1)
		grad:SetPoint("TOPLEFT", 1, -1); grad:SetPoint("BOTTOMRIGHT", -1, 1)
		kit.gradient(grad, C.titleTop, C.titleBottom)
		local function edgeSet(col, a, layer)
			local out = {}
			for _, s in ipairs({ "top", "bottom", "right", "left" }) do
				local e = b:CreateTexture(nil, layer)
				e:SetColorTexture(col[1], col[2], col[3], a)
				if s == "top" then e:SetPoint("TOPLEFT"); e:SetPoint("TOPRIGHT"); e:SetHeight(1)
				elseif s == "bottom" then e:SetPoint("BOTTOMLEFT"); e:SetPoint("BOTTOMRIGHT"); e:SetHeight(1)
				elseif s == "right" then e:SetPoint("TOPRIGHT"); e:SetPoint("BOTTOMRIGHT"); e:SetWidth(1)
				else e:SetPoint("TOPLEFT"); e:SetPoint("BOTTOMLEFT"); e:SetWidth(1) end
				out[s] = e
			end
			return out
		end
		b.ftpEdge = edgeSet(C.edge, 1, "BORDER")
		b.ftpGold = edgeSet(C.gold, 1, "ARTWORK")
		b.ftpGold.left:Hide()
		b.ftpSel = b:CreateTexture(nil, "ARTWORK", nil, -1)
		b.ftpSel:SetPoint("TOPLEFT", 1, -1); b.ftpSel:SetPoint("BOTTOMRIGHT", -1, 1)
		b.ftpSel:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1)
		hl:SetColorTexture(1, 0.9, 0.6, 0.08)
		function b:FtpSelect(on)
			self.ftpSel:SetShown(on)
			for k, e in pairs(self.ftpGold) do if k ~= "left" then e:SetShown(on) end end
			self.ftpEdge.left:SetShown(not on)
		end
		b:FtpSelect(false)
		b.key = t.key
		b.tooltipText = t.text
		local size = 28
		local function dress(self)
			local ic = type(self.Icon) == "table" and self.Icon or (type(self.ftpIcon) == "table" and self.ftpIcon) or nil
			if not ic then
				ic = self:CreateTexture(nil, "OVERLAY", nil, 7)
				ic:SetPoint("CENTER", self, "CENTER", -1, 0)
			end
			ic:SetTexture(t.icon)
			if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
			ic:SetSize(size, size)
			self.ftpIcon = ic
		end
		dress(b)
		b:SetPoint("TOPLEFT", f, "TOPRIGHT", -1, -40 - (i - 1) * 52)
		b:SetScript("OnClick", function(self)
			pickTab(self.key)
			if api.animLootTab then api.animLootTab(self, f.page) end
			refresh()
		end)
		b:SetScript("OnEnter", function(self)
			self.ftpTip = true; api.lootTipOwner(self)
			GameTooltip:SetText(t.text, 1, 0.82, 0)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.tabs[i] = b
	end
	-- (one tab left, the Gear Finder: no tab strip)
	if #TABS < 2 then for _, b in ipairs(f.tabs) do b:Hide() end end
	f.empty = makeText(f.items, "GameFontDisable", 13)
	f.empty:SetPoint("TOP", 0, -30)
	f.empty:SetWordWrap(true)
	f.empty:SetPoint("LEFT", 15, 0)
	f.empty:SetPoint("RIGHT", -15, 0)
	f.empty:SetJustifyH("CENTER")
	-- the footer
	local fl = f:CreateTexture(nil, "ARTWORK")
	fl:SetPoint("BOTTOMLEFT", 4, 30)
	fl:SetPoint("BOTTOMRIGHT", -4, 30)
	fl:SetHeight(1)
	fl:SetColorTexture(C.titleLine[1], C.titleLine[2], C.titleLine[3], 1)
	f.footer = makeText(f, "GameFontHighlightSmall", 12, { 0.72, 0.66, 0.53 })
	f.footer:SetPoint("BOTTOMLEFT", 12, 10)
	f.footer:SetPoint("RIGHT", f, "RIGHT", -170, 0)
	-- 3.2.6 (user: "Polish up the loot journal"): a footer too long for its line shows in full on hover
	local fh = CreateFrame("Frame", nil, f)
	fh:SetAllPoints(f.footer)
	fh:EnableMouse(true)
	fh:SetScript("OnEnter", function(self)
		local fs = f.footer
		if not (fs.IsTruncated and fs:IsTruncated()) then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(fs:GetText() or "", 0.85, 0.8, 0.65, 1, true)
		GameTooltip:Show()
	end)
	fh:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.footerHover = fh
	f.way = goldButton(f, "Waypoint", 90, function()
		local v = wayTarget or REAL_VENDOR
		if api.guideWaypoint then api.guideWaypoint(v.map, v.x, v.y, v.name)
		elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint then
			pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(v.map, v.x, v.y))
		end
	end)
	f.way:SetPoint("BOTTOMRIGHT", -22, 5)
	f.way:SetHeight(20)
	f.model = goldButton(f, "3D model", 90, function()
		local g = groups()[sel.sub]
		if g and api.dungeonShowBossModel then api.dungeonShowBossModel(g) end
	end)
	f.model:SetPoint("BOTTOMRIGHT", -22, 5)
	f.model:SetHeight(20)
	f.abil = goldButton(f, "Abilities", 80, function()
		abilitiesMode = not abilitiesMode
		itemOffset = 0
		refresh()
	end)
	f.abil:SetPoint("RIGHT", f.model, "LEFT", -6, 0)
	-- 3.2.6: a waypoint to the dungeon's way in (DungeonInfo.lua), where the Abilities button was
	f.wayIn = goldButton(f, "Way in", 70, function(self)
		local v = self.target
		if not v then return end
		if api.guideWaypoint then api.guideWaypoint(v.map, v.x, v.y, v.name)
		elseif C_Map and C_Map.SetUserWaypoint and UiMapPoint then
			pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(v.map, v.x, v.y))
		end
	end)
	f.wayIn:SetPoint("RIGHT", f.model, "LEFT", -6, 0)
	f.wayIn:SetHeight(20)
	f.wayIn:Hide()
	f.wayIn:HookScript("OnEnter", function(self)
		local n = navEntry()
		local info = n and n.kind == "inst" and ns.dungeonInfo and ns.dungeonInfo[n.key]
		if not info then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(n.text or "Dungeon", 1, 0.82, 0)
		if info.where then GameTooltip:AddLine(info.where, 1, 1, 1, true) end
		if info.desc then GameTooltip:AddLine(info.desc, 0.8, 0.8, 0.8, true) end
		GameTooltip:AddLine("Click: a waypoint to its way in", 0.56, 0.75, 0.94)
		GameTooltip:Show()
	end)
	f.wayIn:HookScript("OnLeave", function() GameTooltip:Hide() end)
	f.abil:SetHeight(20)
	-- clicks and the mouse wheel
	f.nav:SetScript("OnMouseWheel", function(_, d)
		local n = navEntry()
		if n and n.kind == "inst" then subOffset = subOffset - d * 3 else navOffset = navOffset - d * 3 end
		refresh()
	end)
	f.abilCol:SetScript("OnMouseWheel", function(_, d) abilOffset = abilOffset - d * 3; refresh() end)
	f.sub:SetScript("OnMouseWheel", function(_, d) subOffset = subOffset - d * 3; refresh() end)
	f.items:SetScript("OnMouseWheel", function(_, d) itemOffset = itemOffset - d * 3; refresh() end)
	-- 3.2.6: in a dungeon the left column is its boss list
	f.nav.pick = function(e)
		if e.kind == "sub" then f.sub.pick(e); abilOffset = 0; return end
		goTo(e.key)
		abilitiesMode = false
	end
	f.sub.pick = function(e)
		local nav = navEntry()
		if nav and nav.kind == "stats" then
			local st = STATS[e.index]
			if st then statPicks()[st.key] = not statPicks()[st.key] or nil end
			itemOffset = 0
			return
		end
		sel.sub, itemOffset = e.index, 0
	end
	-- 3.2.6 (user: "My loot journal got resized in a previous build that exceeds the screen, and I can't resize it back
	-- now."): never bigger than the screen (20 px spare each way), so the resize corner is always on screen; a size kept
	-- from before that is too big is made smaller when the journal opens (and the smaller size is kept)
	local function fitScreen()
		if embedded then return end -- (on its /qt page: /qt sets its size)
		local sw = UIParent and UIParent.GetWidth and UIParent:GetWidth()
		local sh = UIParent and UIParent.GetHeight and UIParent:GetHeight()
		if type(sw) ~= "number" or type(sh) ~= "number" or sw <= 0 or sh <= 0 then return end
		local maxW, maxH = math.max(W, math.min(1800, math.floor(sw - 20))), math.max(H, math.min(1300, math.floor(sh - 20)))
		if f.SetResizeBounds then pcall(f.SetResizeBounds, f, W, H, maxW, maxH)
		elseif f.SetMaxResize then pcall(f.SetMaxResize, f, maxW, maxH) end
		local w, h = f:GetSize()
		if type(w) ~= "number" or type(h) ~= "number" then return end
		if w > maxW or h > maxH then
			f:SetSize(math.min(w, maxW), math.min(h, maxH))
			if ns.db then ns.db.lootWindowSize = { math.floor(math.min(w, maxW) + 0.5), math.floor(math.min(h, maxH) + 0.5) } end
			-- back in the middle of the screen, where all of it shows
			f:ClearAllPoints()
			f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
			if ns.db then ns.db.lootWindowPos = nil end
		end
	end
	f.fitScreen = fitScreen -- (tests)
	f:SetScript("OnShow", function() fitScreen(); refresh() end)
	-- 3.2.6 (user: "Resizing the loot journal is jumpy and glitchy."): a size change redrew the whole journal, many
	-- times a frame. Now: one redraw a frame at most; while you drag the corner, the tile page redraws the tiles only
	-- and the other pages at most 10 times a second; the full redraw comes when you let go
	local queued, lastFull = false, 0
	local function redraw()
		queued = false
		if not f:IsShown() then return end
		if f.sizing then
			local now = GetTime and GetTime() or 0
			if now - lastFull < 0.1 then
				if C_Timer and C_Timer.After and not queued then queued = true; C_Timer.After(0.1, redraw) end
				return
			end
			lastFull = now
		end
		refresh()
	end
	f:SetScript("OnSizeChanged", function()
		if queued then return end
		if C_Timer and C_Timer.After then queued = true; C_Timer.After(0, redraw) else redraw() end
	end)
	f.redrawForTests = redraw
	local pos = ns.db and ns.db.lootWindowPos
	if type(pos) == "table" and pos[1] then
		f:ClearAllPoints()
		f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	end
	-- 3.2.6 (user picked, an idea from the journal addons): drag the corner to resize; the size is kept
	-- (db.lootWindowSize); never smaller than the first size, so the top bars fit
	f:SetResizable(true)
	if f.SetResizeBounds then pcall(f.SetResizeBounds, f, W, H, 1800, 1300)
	elseif f.SetMinResize then pcall(f.SetMinResize, f, W, H); if f.SetMaxResize then pcall(f.SetMaxResize, f, 1800, 1300) end end
	local size = ns.db and ns.db.lootWindowSize
	if type(size) == "table" and tonumber(size[1]) and tonumber(size[2]) then
		f:SetSize(math.max(tonumber(size[1]), W), math.max(tonumber(size[2]), H))
	end
	fitScreen()
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	-- (user: "When resizing window, it jumps to big instantly on click."): the window was held by its centre, so a
	-- resize grew it both ways at once; it is first pinned by its top-left corner where it is now
	grip:SetScript("OnMouseDown", function()
		local l, t = f:GetLeft(), f:GetTop()
		if type(l) == "number" and type(t) == "number" then
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
		end
		f.sizing = true
		f:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		f.sizing = false
		refresh()
		local w, h = f:GetSize()
		if ns.db and w and h then ns.db.lootWindowSize = { math.floor(w + 0.5), math.floor(h + 0.5) } end
		local p, _, rp, x, y = f:GetPoint(1)
		if ns.db and p then ns.db.lootWindowPos = { p, rp, x, y } end
	end)
	grip:SetScript("OnEnter", function(self)
		api.lootTipOwner(self); GameTooltip:SetText("Drag: resize the Gear Finder"); GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.grip = grip
	f:Hide()
	return f
end

-- 3.2.6 (user: "Move the gear finder into /qt under COLLECTIONS, above the Challenges section."): the Gear Finder is a
-- /qt page (Config.lua: COLLECTIONS > Gear Finder). The window sits in the page and fills it: no dragging, close
-- button or resize corner there; /qt grows while the page shows when it is smaller than the Gear Finder (W x H).
local function prepare(key)
	if not data() then return false end
	if not win and not build() then return false end
	navList = navList or buildNav()
	if not sel.opened then sel.opened = true; pickTab("gear") end
	if key ~= nil then
		local known = false
		for _, n in ipairs(navList) do if n.key == key then known = true end end
		if known then goTo(key) else pickTab("gear") end
	end
	return true
end
local function embed(holder, width, height)
	if not prepare() then return 1 end
	if not embedded then
		embedded = true
		win:SetToplevel(false)
		win:SetMovable(false)
		win:SetClampedToScreen(false)
		win:SetScript("OnDragStart", nil)
		win:SetScript("OnDragStop", nil)
		if win.closeButton then win.closeButton:Hide() end
		if win.grip then win.grip:Hide() end
	end
	if win:GetParent() ~= holder then win:SetParent(holder) end
	win:SetFrameStrata(holder:GetFrameStrata() or "DIALOG")
	win:SetFrameLevel((holder:GetFrameLevel() or 1) + 1)
	win:ClearAllPoints()
	win:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
	local w, h = math.floor(width + 0.5), math.floor(height + 0.5)
	local cw, ch = win:GetSize()
	if cw ~= w or ch ~= h then win:SetSize(w, h) end
	if not win:IsShown() then win:Show() else refresh() end
	return h
end
api.lootEmbed = embed -- (tests)
api.lootEmbedded = function() return embedded end -- (tests)
-- the /qt page: the window fills the room under the page's card title; /qt grows when that is smaller than W x H
api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	k.page("gearfinder", "collections", "Gear Finder")
	k.pageByKey.gearfinder.grows = true
	k.pageByKey.gearfinder.cardTitle = "Gear Finder"
	k.custom("Gear Finder upgrades best in slot gear search stats slot enchants honor costs", function(holder)
		return { draw = function(width)
			local scrollFrame = holder:GetParent() and holder:GetParent():GetParent()
			local sh = scrollFrame and scrollFrame.GetHeight and tonumber(scrollFrame:GetHeight()) or H
			local _, _, _, _, y = holder:GetPoint(1)
			local room = math.floor(sh - math.abs(tonumber(y) or 0) - 24)
			if (W - width > 0.5 or H - room > 0.5) and api.configGrow then
				api.configGrow(W - width, H - room)
			end
			return embed(holder, math.max(width, W), math.max(room, H))
		end }
	end)
end

-- open: the Gear Finder (its character sheet page), or one of its pages by key ("gearfinder", "statsearch"); an
-- instance key of the old loot journal opens the character sheet. With /qt: its Gear Finder page.
function api.openLootWindow(key)
	if not prepare(key or false) then return end
	if api.openConfigTab then
		api.openConfigTab("gearfinder")
		if win:IsVisible() then refresh() end
		return
	end
	win:Show()
	refresh()
end
function api.toggleLootWindow()
	if api.openConfigTab and api.configShownPage then
		if api.configShownPage() == "gearfinder" and api.toggleConfig then api.toggleConfig() else api.openLootWindow() end
		return
	end
	if win and win:IsShown() then win:Hide() else api.openLootWindow() end
end
-- 3.2.6 (user picked, an idea from the journal addons' open key): a key binding (Key Bindings > AddOns): a hidden
-- button the binding clicks
local lootKey = CreateFrame("Button", "ForeverTrackerPlusLootKey", UIParent)
lootKey:Hide()
lootKey:SetScript("OnClick", function() api.toggleLootWindow() end)
_G["BINDING_NAME_CLICK ForeverTrackerPlusLootKey:LeftButton"] = "Open the Gear Finder"
-- 3.2.6 (user: "shift-j should not be a keybind to open /gear anymore, that was for loot journal."): the loot journal
-- took Shift-J for this key; that binding is taken off once (a key you set yourself in Key Bindings stays)
local SHIFTJ_ACTION = "CLICK ForeverTrackerPlusLootKey:LeftButton"
function api.lootDropShiftJ()
	if not ns.db or ns.db.lootShiftJGone then return false end
	if InCombatLockdown and InCombatLockdown() then return false end
	ns.db.lootShiftJGone = true
	local get, set = rawget(_G, "GetBindingAction"), rawget(_G, "SetBinding")
	if not (get and set) then return false end
	local ok, action = pcall(get, "SHIFT-J")
	if not ok or action ~= SHIFTJ_ACTION then return false end
	pcall(set, "SHIFT-J")
	local save, cur = rawget(_G, "SaveBindings"), rawget(_G, "GetCurrentBindingSet")
	if save then pcall(save, cur and cur() or 1) end
	return true
end
ns.onLogin[#ns.onLogin + 1] = function() api.lootDropShiftJ() end

if api.onLootChanged then api.onLootChanged(function() if win and win:IsShown() then refresh() end end) end
if api.addSlash then
	api.addSlash("gear", "open the Gear Finder: the best items for your spec, slot by slot (Key Bindings > AddOns: a key for it); also /gf", function()
		api.toggleLootWindow()
	end)
end
-- 3.2.6 (user: "Add /gf as a command to open gearfinder"): /gf, like /db (Database.lua): only when no other addon has
-- /gf; then theirs stays, and /ftp gear still works
-- 3.3.3 (user: "/gf doesn't open the gearfinder, it opens my guild panel?"): the game has /gf too, as a short form of
-- /guildfinder (SLASH_GUILDFINDER3 and 4). That one is not another addon: we take /gf, and /guildfinder stays the
-- game's. Its strings are changed, not only ours added: the chat box reads both lists in no fixed order
local function isGameGf(k) return k:find("^SLASH_GUILDFINDER%d+$") ~= nil end
local function gfTaken()
	for k, v in pairs(_G) do
		if type(k) == "string" and k:sub(1, 6) == "SLASH_" and k ~= "SLASH_FTPGEARFINDER1" and type(v) == "string"
			and v:lower() == "/gf" and not isGameGf(k) then
			return k
		end
	end
	return nil
end
function api.gfAddCommand()
	if gfTaken() or type(SlashCmdList) ~= "table" then return false end
	for i = 1, 9 do
		local k = "SLASH_GUILDFINDER" .. i
		local v = rawget(_G, k)
		if type(v) == "string" and v:lower() == "/gf" then _G[k] = "/guildfinder" end
	end
	_G.SLASH_FTPGEARFINDER1 = "/gf"
	SlashCmdList.FTPGEARFINDER = function() api.toggleLootWindow() end
	return true
end
ns.onLogin[#ns.onLogin + 1] = function() api.gfAddCommand() end

-- 3.2.10 (user added it, then: "Yes, fix and add"): a "BiS" button on the character window (bottom left).
-- 3.3.3 (user: "add the "BIS" button on character pane for characters below level 60"): at every level.
-- Click: open or close the Gear Finder. Right-click: lock or unlock it. Drag (unlocked, not in combat or a
-- battleground): move it; let go and it snaps inside the character window. Its place (db.bisButtonPos, offsets from the window's bottom
-- left) and lock (db.bisButtonLocked) are saved; db.bisButton = false hides it (/qt > Main).
-- 3.2.10 (user: "I don't see the BIS button in my character pane"): a window skin (EllesmereUI's) rebuilds the character
-- window over the paper doll, which hid the button. It sits on the whole character window now (CharacterFrame), one
-- strata above it, and shows only while the paper doll (the Character tab) shows
do
	local btn
	local DEF_X, DEF_Y = 18, 16
	-- the frame the button sits on: the whole character window, else the paper doll
	local function host() return rawget(_G, "CharacterFrame") or rawget(_G, "PaperDollFrame") end
	local function dollShown()
		local pdf = rawget(_G, "PaperDollFrame")
		return not pdf or not pdf.IsVisible or pdf:IsVisible() and true or false
	end
	local STRATA_UP = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN" }
	local function canDrag()
		if ns.db and ns.db.bisButtonLocked then return false end
		if InCombatLockdown and InCombatLockdown() then return false end
		local okI, inInst, kind = pcall(IsInInstance or function() end)
		return not (okI and inInst and kind == "pvp")
	end
	-- the offsets from the character window's bottom left, kept inside it
	local function clamp(x, y)
		local pdf = host()
		local pw, ph = pdf and pdf:GetWidth() or 0, pdf and pdf:GetHeight() or 0
		local bw, bh = btn:GetWidth(), btn:GetHeight()
		if pw > bw then x = math.max(0, math.min(x, pw - bw)) end
		if ph > bh then y = math.max(0, math.min(y, ph - bh)) end
		return x, y
	end
	local function place()
		local pos = ns.db and type(ns.db.bisButtonPos) == "table" and ns.db.bisButtonPos
		local x, y = clamp(pos and tonumber(pos[1]) or DEF_X, pos and tonumber(pos[2]) or DEF_Y)
		btn:ClearAllPoints()
		btn:SetPoint("BOTTOMLEFT", host(), "BOTTOMLEFT", x, y)
	end
	-- where the button is now, as offsets (both frames share one scale: the button is the window's child)
	local function offsets()
		local pdf = host()
		local l, b, pl, pb = btn:GetLeft(), btn:GetBottom(), pdf:GetLeft(), pdf:GetBottom()
		if not (l and b and pl and pb) then return DEF_X, DEF_Y end
		return clamp(l - pl, b - pb)
	end
	local function stopDrag()
		if not btn or not btn.dragging then return end
		btn:StopMovingOrSizing()
		btn.dragging, btn.dragged = false, true
		local x, y = offsets()
		if ns.db then ns.db.bisButtonPos = { math.floor(x + 0.5), math.floor(y + 0.5) } end
		place()
	end
	local function tip(self)
		api.lootTipOwner(self)
		GameTooltip:SetText("Gear Finder")
		if api.levelPicksOn and api.levelPicksOn() then
			GameTooltip:AddLine("The best gear you can get at your level.", 1, 0.82, 0, true)
		end
		GameTooltip:AddLine("Click: open or close the Gear Finder.", 1, 1, 1, true)
		if ns.db and ns.db.bisButtonLocked then
			GameTooltip:AddLine("Locked. Right-click: unlock, then drag it.", 1, 0.4, 0.4, true)
		else
			GameTooltip:AddLine("Drag: move it inside the character window. Right-click: lock it.", 0.4, 1, 0.4, true)
		end
		GameTooltip:Show()
	end
	local function make()
		local pdf = host()
		if btn or not pdf then return btn end
		btn = CreateFrame("Button", "ForeverTrackerPlusBiSButton", pdf, "UIPanelButtonTemplate")
		btn:SetSize(44, 22)
		btn:SetText("BiS")
		btn.dragging, btn.dragged = false, false
		local okS, strata = pcall(pdf.GetFrameStrata, pdf)
		pcall(btn.SetFrameStrata, btn, STRATA_UP[okS and strata or "MEDIUM"] or "HIGH")
		btn:SetFrameLevel((pdf:GetFrameLevel() or 1) + 20)
		btn:SetMovable(true)
		btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		btn:RegisterForDrag("LeftButton")
		btn:SetScript("OnDragStart", function(self)
			if not canDrag() then return end
			self.dragging = true
			self:StartMoving()
		end)
		btn:SetScript("OnDragStop", stopDrag)
		btn:SetScript("OnClick", function(self, button)
			-- (the release that ends a drag is no click)
			if self.dragged then self.dragged = false; return end
			if button == "RightButton" then
				if ns.db then ns.db.bisButtonLocked = not ns.db.bisButtonLocked or nil end
				if GameTooltip:IsOwned(self) then tip(self) end
				return
			end
			api.toggleLootWindow()
		end)
		btn:SetScript("OnEnter", tip)
		btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
		place()
		return btn
	end
	function api.bisButtonUpdate()
		if ns.db and ns.db.bisButton ~= false then
			if make() then btn:SetShown(dollShown()); place() end
		elseif btn then
			stopDrag(); btn:Hide()
		end
	end
	api.bisButtonFrame = function() return btn end -- (tests)
	ns.onLogin[#ns.onLogin + 1] = function()
		local pdf = rawget(_G, "PaperDollFrame")
		if pdf and pdf.HookScript then
			pdf:HookScript("OnShow", function() api.bisButtonUpdate() end)
			-- (another tab of the character window: the button goes with the paper doll)
			pdf:HookScript("OnHide", function() if btn then stopDrag(); btn:Hide() end end)
		end
		local ev = CreateFrame("Frame")
		pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_DISABLED")
		ev:SetScript("OnEvent", stopDrag)
		api.bisButtonUpdate()
	end
end
