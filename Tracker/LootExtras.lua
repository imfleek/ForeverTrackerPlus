-- ForeverTrackerPlus 3.2.6: more from our own loot data (user picked these; ideas from DungeonJournal, all rights
-- reserved, nothing of it is copied):
--   "Drops from" on item tooltips: the bosses (and dungeon) that drop an item, with the drop chance, or the Tarnished
--     Undermine Reals vendor and its cost (db.lootTooltip, on by default);
--   api.lootUsable(id): an item your class can use: your class's own armor type (plate and mail from level 40),
--     shields, librams, idols and totems for their classes, the weapons your class can learn; cloaks, rings, necks,
--     trinkets and anything not gear always (the loot window's "Only what I can use");
--   a favourite drop alert: a sound and a chat line when one of your starred items is in a loot window or a loot roll
--     (db.lootFavAlert, on by default).
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function data() return ns.lootData end
local function idOf(link)
	if type(link) ~= "string" or isSecret(link) then return nil end
	return tonumber(link:match("item:(%d+)"))
end

-- where an item comes from ---------------------------------------------------------------------------------------
local sources -- [itemID] = { { boss, inst, npc } or { reals = cost } }
local function buildSources()
	sources = {}
	local d = data()
	if not d then return end
	local function add(id, s)
		local list = sources[id]
		if not list then list = {}; sources[id] = list end
		list[#list + 1] = s
	end
	for key, e in pairs(d.instances) do
		for _, b in ipairs(e.bosses) do
			for _, it in ipairs(b.items or {}) do
				local id = type(it) == "number" and it or (type(it) == "table" and type(it[1]) == "number" and it[1]) or nil
				if id then add(id, { boss = b.name, inst = e.name, npc = b.npc, key = key }) end
			end
		end
	end
	local reals = d.collections and d.collections.reals
	for _, g in ipairs(reals and reals.groups or {}) do
		for _, it in ipairs(g.items or {}) do
			if type(it) == "table" and type(it[1]) == "number" then add(it[1], { reals = it[2] }) end
		end
	end
end
function api.lootSources(id)
	if not sources then buildSources() end
	return type(id) == "number" and sources[id] or nil
end

-- 3.2.6 (user: "Not a dungeon or raid drop" well state where it's from instead): where an item comes from, in a few
-- words, for an item that is no dungeon or raid drop: a reputation (with its standing), PvP, a set list, a quest
-- (Questie), a profession (VendorData.lua), a vendor you saw (VendorCosts.lua) or a mob (Questie). nil: not known.
local COLL_WHERE = { pvpForeverSets = "PvP honor gear", pvpForeverArmor = "PvP honor gear",
	pvpForeverWeapons = "PvP honor gear", pvpAV = "Alterac Valley", pvpWSG = "Warsong Gulch", pvpAB = "Arathi Basin",
	craftedSets = "Crafted set", worldSets = "World drop set" }
local origins
local function buildOrigins()
	origins = {}
	local d = ns.lootData
	if not d then return end
	for _, f in ipairs(d.factions or {}) do
		for _, g in ipairs(f.groups or {}) do
			local label = g.standing and rawget(_G, "FACTION_STANDING_LABEL" .. g.standing)
			for _, it in ipairs(g.items or {}) do
				local id = type(it) == "table" and it[1] or it
				if type(id) == "number" and not origins[id] then
					origins[id] = label and ("%s, %s"):format(f.name, label) or f.name
				end
			end
		end
	end
	for key, where in pairs(COLL_WHERE) do
		local c = d.collections and d.collections[key]
		for _, g in ipairs(c and c.groups or {}) do
			for _, it in ipairs(g.items or {}) do
				local id = type(it) == "table" and it[1] or it
				if type(id) == "number" and not origins[id] then origins[id] = where end
			end
			for _, sid in ipairs(g.sets or {}) do
				for _, id in ipairs((d.pvpSets and d.pvpSets[sid]) or d.sets[sid] or {}) do
					if not origins[id] then origins[id] = where end
				end
			end
		end
	end
end
-- 3.2.10 (user: "Add a checkbox to show/hide pvp items, and items that require a reputation."): which items are PvP
-- rewards (honor gear, battleground rewards) and which need a reputation (a faction's rewards, battleground
-- reputation rewards)
local kinds
local BG_STANDINGS = { Friendly = true, Honored = true, Revered = true, Exalted = true }
local function buildKinds()
	kinds = { pvp = {}, rep = {} }
	local d = ns.lootData
	local function add(t, it) local id = type(it) == "table" and it[1] or it; if type(id) == "number" then t[id] = true end end
	for _, f in ipairs(d and d.factions or {}) do
		for _, g in ipairs(f.groups or {}) do for _, it in ipairs(g.items or {}) do add(kinds.rep, it) end end
	end
	for key, c in pairs(d and d.collections or {}) do
		if type(key) == "string" and key:find("^pvp") then
			for _, g in ipairs(c.groups or {}) do
				for _, it in ipairs(g.items or {}) do
					add(kinds.pvp, it)
					if BG_STANDINGS[g.name] then add(kinds.rep, it) end
				end
				for _, sid in ipairs(g.sets or {}) do
					for _, id in ipairs((d.pvpSets and d.pvpSets[sid]) or (d.sets and d.sets[sid]) or {}) do add(kinds.pvp, id) end
				end
			end
		end
	end
	for id, p in pairs(ns.pvpCosts or {}) do
		if type(id) == "number" and type(p) == "table" then
			kinds.pvp[id] = true
			if p.st then kinds.rep[id] = true end
		end
	end
end
function api.lootItemPvp(id)
	if type(id) ~= "number" then return false end
	if not kinds then buildKinds() end
	if kinds.pvp[id] then return true end
	local vc = api.vendorCost and api.vendorCost(id)
	return vc and vc.r and true or false
end
function api.lootItemNeedsRep(id)
	if type(id) ~= "number" then return false end
	if not kinds then buildKinds() end
	if kinds.rep[id] then return true end
	local vc = api.vendorCost and api.vendorCost(id)
	return vc and vc.st and vc.rep and true or false
end
-- 3.2.10 (user: "Add an on/off to show 0.5 Dungeon Items as BIS, similar to our on/off for reputation/pvp gear."): an
-- item of a Tier 0.5 set (Dungeon Set 2: the classic sets in its collection group, and WoW Forever's own versions, which
-- carry the same set names)
local T05_NAMES = { ["Feralheart Raiment"] = true, ["Beastmaster's Garb"] = true, ["Sorcerer's Regalia"] = true,
	["Soulforge Armor"] = true, ["Vestments of the Virtuous"] = true, ["Darkmantle Armor"] = true,
	["The Five Thunders"] = true, ["Deathmist Raiment"] = true, ["Battlegear of Heroism"] = true }
local t05
function api.lootItemT05(id)
	if type(id) ~= "number" then return false end
	if not t05 then
		t05 = {}
		local d = ns.lootData
		local function addSet(sid) for _, i in ipairs(d.sets and d.sets[sid] or {}) do t05[i] = true end end
		for sid, name in pairs(d and d.setNames or {}) do
			if T05_NAMES[(tostring(name):gsub(" %(.*%)$", ""))] then addSet(sid) end
		end
		for _, c in pairs(d and d.collections or {}) do
			for _, g in ipairs(c.groups or {}) do
				if g.name == "Dungeon Set 2" then for _, sid in ipairs(g.sets or {}) do addSet(sid) end end
			end
		end
	end
	return t05[id] or false
end
api.lootKindsReset = function() kinds = nil; t05 = nil end -- (tests)
local function first(t) return type(t) == "table" and t[1] or nil end
-- 3.2.6 (user: "Update + 1, 2, 3, 6"): where a recipe scroll comes from (RecipeSources.lua, used with permission):
-- "Sold by Name", "Quest: Title", "Drop: Name", "World drop", "In chests", or nil. A vendor or quest of your side first.
function api.recipeSource(id)
	local R = ns.recipeSources
	local e = R and type(id) == "number" and R.items[id]
	if not e then return nil end
	local okF, fac = pcall(UnitFactionGroup or function() end, "player")
	local side = okF and fac == "Alliance" and "A" or okF and fac == "Horde" and "H" or nil
	local function pick(list, names)
		local any
		for _, x in ipairs(list or {}) do
			local n = names[x]
			if n then
				any = any or n
				if not side or n[2] == "X" or n[2] == side then return n end
			end
		end
		return any
	end
	local v = pick(e.v, R.npcs)
	if v then return ("Sold by %s%s"):format(v[1], e.lim and " (limited stock)" or ""), v end
	local q = pick(e.q, R.quests)
	if q then return ("Quest: %s"):format(q[1]) end
	local dr = pick(e.d, R.npcs)
	if dr then return ("Drop: %s"):format(dr[1]), dr end
	if e.w then return "World drop" end
	if e.o then return "In chests" end
	return nil
end
-- 3.2.6 (user: "In the gear finder, only show things available to the player's faction."): an item's side, from our
-- data (Alliance / Horde groups of the PvP lists and reputations, "(Horde)" factions, one side's PvP sets), else from
-- Questie: the quests that give it (none for your race: not yours) and the vendors that sell it (all of them friendly
-- to the other side only: not yours). true: you can get it (or we do not know); false: the other side's
-- 3.2.8 (user: "The gearfinder should show me "Raider Gloves" as BiS they're the horde equivalent to the BIS "Theramore
-- Gloves""): the Theramore Expeditionary Force (Alliance) items and their Darkspear Raiders (Horde) twins, paired by
-- the same price and standing at their vendors (PvpCosts.lua; all 43 pair one to one)
local REP_TWINS = {
	[271903] = 272061, [271904] = 272062, [271905] = 272059, [271906] = 272060, [271907] = 272076,
	[271908] = 272065, [271909] = 272066, [271910] = 272067, [271913] = 272069, [271914] = 272070,
	[271915] = 272071, [271917] = 272073, [271918] = 272074, [271919] = 272075, [271921] = 272077,
	[271922] = 272078, [271924] = 272080, [271925] = 272081, [271926] = 272082, [271928] = 272084,
	[271929] = 272085, [271930] = 272086, [271932] = 272088, [271933] = 272089, [271934] = 272090,
	[271936] = 272092, [271937] = 272093, [271938] = 272094, [271940] = 272095, [271941] = 272096,
	[271945] = 272097, [271946] = 272098, [271948] = 272099, [271949] = 272100, [271950] = 272101,
	[271951] = 272102, [271953] = 272103, [271954] = 272104, [271955] = 272105, [271956] = 272106,
	[271957] = 272107, [271959] = 272108, [272957] = 272958
}
-- 3.2.8 (user: "Apply this same concept for other classes, if a guide shows an alliance item, convert it to the horde
-- equivalent if theyre horde." / "and vice versa"): the PvP set pieces of each side and their twins: sets of one class
-- with the same honor, mark and rank costs, piece by piece (each piece's cost must match too). Two classes have more
-- than one set of the same costs that could not be told apart (priest, shaman): those are left out, not guessed.
local PVP_TWINS = {
	[272657] = 272630, [272671] = 272643, [272701] = 272453, [272703] = 272455, [272704] = 272608,
	[272708] = 272467, [272713] = 272496, [272715] = 272495, [272716] = 272477, [272717] = 272478,
	[272718] = 274226, [272719] = 274227, [272722] = 272459, [272723] = 272458, [272724] = 272680,
	[272725] = 272457, [272726] = 272473, [272727] = 272474, [272728] = 272476, [272729] = 272475,
	[272734] = 272490, [272735] = 272492, [272736] = 272640, [272737] = 272491, [272738] = 272480,
	[272739] = 272479, [272740] = 272481, [272741] = 272637, [272742] = 274230, [272743] = 274231,
	[272744] = 274232, [272745] = 274233, [272746] = 272504, [272749] = 272505, [272750] = 272498,
	[272751] = 272499, [272752] = 272500, [272753] = 272501, [272755] = 272523, [272757] = 272520,
	[272758] = 272516, [272759] = 272517, [272760] = 272515, [272761] = 272514, [272762] = 272528,
	[272763] = 272525, [272764] = 272526, [272765] = 272529, [272766] = 272527, [272768] = 272519,
	[272771] = 272534, [272772] = 272536, [272774] = 272531, [272775] = 272530, [272776] = 272532,
	[272777] = 272533, [272780] = 274236, [272781] = 274237, [272782] = 274238, [272783] = 274239,
	[272784] = 274240, [272785] = 274241, [272786] = 272506, [272787] = 272507, [272788] = 272508,
	[272789] = 272509, [272792] = 272510, [272793] = 272513, [272794] = 272552, [272796] = 272553,
	[272800] = 272548, [272801] = 272549, [272802] = 272559, [272803] = 272561, [272804] = 272558,
	[272805] = 272560, [272807] = 272554, [272808] = 272556, [272818] = 272575, [272819] = 272577,
	[272820] = 272574, [272821] = 272576, [272823] = 272570, [272824] = 272572, [272852] = 274244,
	[272853] = 274245, [272854] = 274246, [272855] = 274247, [273329] = 274250, [273330] = 274251,
	[273331] = 274252, [273332] = 274253, [273333] = 274254, [273334] = 274255, [273363] = 274256,
	[273365] = 274258, [273391] = 273411, [273392] = 273407, [273393] = 273408, [273394] = 273406,
	[273395] = 273405, [273396] = 273410, [273399] = 273419, [273400] = 273415, [273401] = 273416,
	[273402] = 273414, [273403] = 273413, [273404] = 273418, [273421] = 273434, [273422] = 273436,
	[273423] = 273433, [273424] = 273435, [273426] = 273429, [273427] = 273431, [274176] = 272484,
	[274177] = 272485, [274178] = 272486, [274179] = 272487, [274180] = 272488, [274181] = 272489,
	[274183] = 272538, [274184] = 272539, [274187] = 272542, [274188] = 272543, [274189] = 272544,
	[274190] = 272545, [274192] = 272609, [274193] = 272617, [274194] = 272625, [274195] = 272636,
	[274196] = 272647, [274197] = 272648, [274198] = 273336, [274199] = 273337, [274202] = 273340,
	[274203] = 273341, [274204] = 273342, [274205] = 273343, [274206] = 273344, [274207] = 273345,
	[274210] = 273348, [274211] = 273349, [274212] = 273350, [274213] = 273351, [274217] = 273355,
	[274218] = 273356, [274219] = 273357, [274220] = 273358, [274221] = 273359, [274222] = 273360
}
local sideOf, twinOf
local function buildSides()
	sideOf = {}
	local d = ns.lootData
	if not d then return end
	local function mark(id, side)
		if type(id) == "table" then id = id[1] end
		if type(id) == "number" and (side == "Alliance" or side == "Horde") then
			if sideOf[id] and sideOf[id] ~= side then sideOf[id] = "both" else sideOf[id] = sideOf[id] or side end
		end
	end
	for _, c in pairs(d.collections or {}) do
		for _, g in ipairs(c.groups or {}) do
			for _, it in ipairs(g.items or {}) do mark(it, g.side) end
		end
	end
	for _, f in ipairs(d.factions or {}) do
		local fside = tostring(f.name):match("%((%a+)%)$")
		for _, g in ipairs(f.groups or {}) do
			for _, it in ipairs(g.items or {}) do mark(it, g.side or fside) end
		end
	end
	for sid, side in pairs(d.setSides or {}) do
		for _, id in ipairs((d.pvpSets and d.pvpSets[sid]) or (d.sets and d.sets[sid]) or {}) do mark(id, side) end
	end
	-- (user: "I have the Defiler's Talisman, but it's saying to get Talisman of Arathor"): each side's twin item: the
	-- PvP lists give the Alliance and Horde groups of a name in the same order (Talisman of Arathor <-> Defiler's
	-- Talisman); only groups of the same length are paired
	twinOf = {}
	for _, c in pairs(d.collections or {}) do
		local byName = {}
		for _, g in ipairs(c.groups or {}) do
			if g.side == "Alliance" or g.side == "Horde" then
				byName[g.name] = byName[g.name] or {}
				byName[g.name][g.side] = g.items
			end
		end
		for _, two in pairs(byName) do
			local a, h = two.Alliance, two.Horde
			if a and h and #a == #h then
				for i = 1, #a do
					local x, y = a[i], h[i]
					if type(x) == "number" and type(y) == "number" and x ~= y then twinOf[x] = y; twinOf[y] = x end
				end
			end
		end
	end
	for x, y in pairs(PVP_TWINS) do
		if not twinOf[x] and not twinOf[y] then twinOf[x], twinOf[y] = y, x end
		sideOf[x], sideOf[y] = sideOf[x] or "Alliance", sideOf[y] or "Horde"
	end
	for x, y in pairs(REP_TWINS) do
		twinOf[x], twinOf[y] = y, x
		sideOf[x], sideOf[y] = "Alliance", "Horde"
	end
end
-- the other side's twin of an item, or nil
function api.lootFactionTwin(id)
	if not sideOf then buildSides() end
	return twinOf and twinOf[id] or nil
end
-- the item for your side: itself, else its twin when that one is yours, else nil (the other side's, no twin)
function api.lootForMySide(id)
	if api.lootItemForMe(id) then return id end
	local t = api.lootFactionTwin(id)
	if t and api.lootItemForMe(t) then return t end
	return nil
end
local mySide = {}
-- ItemSources.lua ns.itemSides as [itemID] = "Alliance" or "Horde" (made once)
local stored
local function storedSide(id)
	if not stored then
		stored = {}
		for side, list in pairs(ns.itemSides or {}) do for _, x in ipairs(list) do stored[x] = side end end
	end
	return stored[id]
end
api.lootStoredSide = storedSide -- (tests)
local function hasBit(mask, n) return math.floor(mask / 2 ^ (n - 1)) % 2 == 1 end
-- 3.2.6 (user: "Why is a fourth line missing from our bis tooltip that should show Blackhand Breadth as it is BIS for
-- feral druids, and I have it."): a quest's race mask is read as a faction, not as races: old masks (Horde = 178) leave
-- out the newer races of the same side, so a Blood Elf or Goblin lost the Horde quest's rewards
local ALLY_RACES, HORDE_RACES = { 1, 3, 4, 7, 11, 22, 25, 29, 30, 32, 34, 37 }, { 2, 5, 6, 8, 9, 10, 26, 27, 28, 31, 35, 36 }
local function maskSide(mask)
	local a, h = false, false
	for _, r in ipairs(ALLY_RACES) do if hasBit(mask, r) then a = true break end end
	for _, r in ipairs(HORDE_RACES) do if hasBit(mask, r) then h = true break end end
	if a and not h then return "Alliance" end
	if h and not a then return "Horde" end
	return "both"
end
api.lootMaskSide = maskSide -- (tests)
-- 3.2.8 (user: "Don't show items that aren't available to the users faction." Theramore Pauldrons, "Requires Theramore
-- Expeditionary Force - Exalted", showed for a Horde druid): reputations only one side can earn (game facts)
local REP_SIDE = {
	["Stormwind"] = "Alliance", ["Ironforge"] = "Alliance", ["Darnassus"] = "Alliance", ["Gnomeregan Exiles"] = "Alliance",
	["Gnomeregan"] = "Alliance", ["Silverwing Sentinels"] = "Alliance", ["Stormpike Guard"] = "Alliance",
	["The League of Arathor"] = "Alliance", ["Wildhammer Clan"] = "Alliance", ["Theramore Expeditionary Force"] = "Alliance",
	["Orgrimmar"] = "Horde", ["Thunder Bluff"] = "Horde", ["Undercity"] = "Horde", ["Darkspear Trolls"] = "Horde",
	["Darkspear Raiders"] = "Horde", ["Warsong Outriders"] = "Horde", ["Frostwolf Clan"] = "Horde", ["The Defilers"] = "Horde",
	["Revantusk Trolls"] = "Horde",
}
-- reputation gear of one side that no vendor cost of ours names (game facts: its quartermaster)
local REP_ITEMS = { [271956] = "Theramore Expeditionary Force", [272106] = "Darkspear Raiders" }
-- the side an item's reputation belongs to: the vendor's known cost, else REP_ITEMS
local function repSide(id)
	local vc = api.vendorCost and api.vendorCost(id)
	local side = vc and type(vc.rep) == "string" and REP_SIDE[vc.rep]
	if side then return side end
	return REP_ITEMS[id] and REP_SIDE[REP_ITEMS[id]] or nil
end
api.lootRepSide = repSide -- (tests)
-- the side of a reputation by its name ("Stormwind"), or nil (both sides can earn it)
function api.lootRepSideByName(name) return type(name) == "string" and REP_SIDE[name] or nil end
function api.lootItemForMe(id)
	if type(id) ~= "number" then return true end
	if not sideOf then buildSides() end
	local okF, fac = pcall(UnitFactionGroup or function() end, "player")
	if not okF or (fac ~= "Alliance" and fac ~= "Horde") then return true end
	local side = sideOf[id]
	if side == "Alliance" or side == "Horde" then return side == fac end
	if side == "both" then return true end
	-- (one you wear or have is yours)
	if api.lootOwned and api.lootOwned(id) then return true end
	local rs = repSide(id)
	if rs then return rs == fac end
	-- 3.3.3 (user: "a horde player shouldn't see anything that is alliance only. Such as their quest rewards where we
	-- don't have a horde equivalent; etc and vice versa"): our stored list of gear only one side can get
	-- (ItemSources.lua), so this works without the Questie database too
	local st = storedSide(id)
	if st then return st == fac end
	if mySide[id] ~= nil then return mySide[id] end
	local get = api.questieGet
	if not (get and api.questieOn and api.questieOn()) then return true end
	local yes = true
	local okQ, quests = pcall(get, "Item", id, "questRewards")
	if okQ and type(quests) == "table" and #quests > 0 then
		yes = false
		for _, q in ipairs(quests) do
			local okR, races = pcall(get, "Quest", q, "requiredRaces")
			races = okR and tonumber(races) or 0
			local side = races > 0 and maskSide(races) or "both"
			if side == "both" or side == fac then yes = true break end
		end
	else
		local okV, vendors = pcall(get, "Item", id, "vendors")
		if okV and type(vendors) == "table" and #vendors > 0 then
			local other = fac == "Alliance" and "H" or "A"
			yes = false
			for _, v in ipairs(vendors) do
				local okN, friend = pcall(get, "Npc", v, "friendlyToFaction")
				if not okN or friend ~= other then yes = true break end
			end
		end
	end
	mySide[id] = yes
	return yes
end
function api.itemOrigin(id)
	if type(id) ~= "number" then return nil end
	if not origins then buildOrigins() end
	if origins[id] then return origins[id] end
	local get = api.questieGet
	if get then
		local okQ, quests = pcall(get, "Item", id, "questRewards")
		local q = okQ and first(quests)
		if q then
			local title = api.questieQuestTitle and api.questieQuestTitle(q)
			return title and ("Quest: %s"):format(title) or "Quest reward"
		end
	end
	local d = ns.lootData
	if d and d.crafted and d.crafted[id] then return ("Crafted: %s"):format(d.crafted[id]) end
	local rs = api.recipeSource(id)
	if rs then return rs end
	local vc = api.vendorCost and api.vendorCost(id)
	if vc and vc.v then return ("Sold by %s"):format(vc.v) end
	if get then
		local okV, vendors = pcall(get, "Item", id, "vendors")
		local v = okV and first(vendors)
		if v then
			local okN, name = pcall(get, "Npc", v, "name")
			return okN and type(name) == "string" and ("Sold by %s"):format(name) or "Sold by a vendor"
		end
		local okD, drops = pcall(get, "Item", id, "npcDrops")
		local npc = okD and first(drops)
		if npc then
			local okN, name = pcall(get, "Npc", npc, "name")
			local more = #drops > 1 and (" and %d more"):format(#drops - 1) or ""
			return okN and type(name) == "string" and ("Drops from %s%s"):format(name, more) or "World drop"
		end
		local okO, objs = pcall(get, "Item", id, "objectDrops")
		local o = okO and first(objs)
		if o then
			local okN, name = pcall(get, "Object", o, "name")
			return okN and type(name) == "string" and ("From %s"):format(name) or "From an object"
		end
	end
	-- 3.3.3 (user: "remake that feature for ourselves"): our stored sources of the guides' items (ItemSources.lua)
	return ns.itemSources and ns.itemSources[id] or nil
end
api.lootOriginsReset = function() origins = nil end -- (tests)

local MAX_LINES = 3
-- 3.3.4: where an item drops for the best in slot card (GearSources.lua): the bosses of our loot data that are in the
-- game, best chance first: { { s = source, chance = } }; and what it costs, or nil
function api.lootSourceRows(id)
	local shown, cost = {}, nil
	if not ns.db or ns.db.lootTooltip == false or type(id) ~= "number" then return shown end
	if ns.pvpCosts and ns.pvpCosts[id] and api.vendorCostShort then
		local c = api.vendorCostShort(id)
		if c and c ~= "" then cost = c end
	end
	for _, s in ipairs(api.lootSources(id) or {}) do
		-- 3.2.6: not a drop of an instance that is not in WoW Forever yet (Phases.lua)
		if not (s.key and api.contentLive and not api.contentLive(s.key)) then
			shown[#shown + 1] = { s = s, chance = s.npc and api.lootDropChance(s.npc, id) or 0 }
		end
	end
	table.sort(shown, function(a, b) return a.chance > b.chance end)
	return shown, cost
end
-- 3.2.6 (user: "Put the Drops from line at the very bottom of the tooltip, with a divider above it."): a thin grey
-- line above the first source line (divider: true)
local DIVIDER = "|TInterface\\Buttons\\WHITE8X8:1:220:0:0:8:8:0:8:0:8:90:90:90|t"
local function addSourceLines(tip, id, divider)
	-- 3.2.6 (user: "Move the Costs: line to where the Drops from: is"): what the honor gear costs (VendorCosts.lua),
	-- in the same part, under the same divider
	local shown, cost = api.lootSourceRows(id)
	cost = cost and "|cfff0c060Costs:|r " .. cost
	if #shown == 0 and not cost then return end
	if divider then tip:AddLine(DIVIDER, 0.5, 0.5, 0.5) end
	for i = 1, math.min(#shown, MAX_LINES) do
		local s, chance = shown[i].s, shown[i].chance
		local text
		if s.reals then
			text = ("|cfff0c060Tarnished Undermine Reals:|r %d, Booty Bay"):format(s.reals)
		else
			text = ("|cfff0c060Drops from:|r %s (%s)%s"):format(s.boss, s.inst,
				chance > 0 and ("  %s%%"):format(chance >= 10 and math.floor(chance + 0.5) or chance) or "")
		end
		tip:AddLine(text, 0.85, 0.85, 0.85)
	end
	if #shown > MAX_LINES then tip:AddLine(("and %d more"):format(#shown - MAX_LINES), 0.6, 0.6, 0.6) end
	if cost then tip:AddLine(cost, 0.85, 0.85, 0.85) end
end
api.lootAddSourceLines = addSourceLines -- (tests)

local function onItemTooltip(tip, tipData)
	local id = type(tipData) == "table" and tonumber(tipData.id) or nil
	if not id and tip.GetItem then
		local ok, _, link = pcall(tip.GetItem, tip)
		id = ok and idOf(link) or nil
	end
	if id then
		-- 3.3.4: our own card docked at the tooltip; the lines in the tooltip only when the card cannot show
		if api.gearCardShow and api.gearCardShow(tip, id) then
			if api.faireTipLines then pcall(api.faireTipLines, tip, id) end
			if api.luckTipLines then pcall(api.luckTipLines, tip, id) end -- 3.3.4: GoldLuck.lua, Characters.lua
			if api.crafterTipLines then pcall(api.crafterTipLines, tip, id) end
			if tip.Show then tip:Show() end
			return
		end
		-- 3.2.6: the best in slot (or better drops) for the item's slot, as on the character pane (GearSources.lua)
		if api.gearItemTipLines then pcall(api.gearItemTipLines, tip, id) end
		if api.faireTipLines then pcall(api.faireTipLines, tip, id) end -- 3.3.3: Darkmoon Faire turn-ins (Faire.lua)
		if api.luckTipLines then pcall(api.luckTipLines, tip, id) end -- 3.3.4: GoldLuck.lua, Characters.lua
		if api.crafterTipLines then pcall(api.crafterTipLines, tip, id) end
		-- (the sources and costs last; on the character sheet's slots after its own best in slot lines: GearSources.lua)
		if not (api.gearIsSlotOwner and api.gearIsSlotOwner(tip)) then addSourceLines(tip, id, true) end
		if tip.Show then tip:Show() end -- (the tooltip grows to its new lines)
	end
end
local function hookTooltips()
	local proc = rawget(_G, "TooltipDataProcessor")
	local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
	if type(proc) == "table" and type(proc.AddTooltipPostCall) == "function" and kind then
		pcall(proc.AddTooltipPostCall, kind, function(tip, tipData)
			if tip == GameTooltip or tip == rawget(_G, "ItemRefTooltip") then pcall(onItemTooltip, tip, tipData) end
		end)
		return
	end
	for _, tip in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
		if tip and tip.HookScript then pcall(tip.HookScript, tip, "OnTooltipSetItem", function(t) pcall(onItemTooltip, t) end) end
	end
end

-- what your class can use ----------------------------------------------------------------------------------------
-- armor subclasses: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield, 7 libram, 8 idol, 9 totem (0: rings, necks, trinkets)
-- weapon subclasses: 0 1H axe, 1 2H axe, 2 bow, 3 gun, 4 1H mace, 5 2H mace, 6 polearm, 7 1H sword, 8 2H sword,
--   10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow, 19 wand, 20 fishing pole
local function set(list) local t = {} for _, v in ipairs(list) do t[v] = true end return t end
local CLASS = {
	[1] = { armor = 4, low = 3, extra = set({ 6 }), weapons = set({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }) }, -- Warrior
	[2] = { armor = 4, low = 3, extra = set({ 6, 7 }), weapons = set({ 0, 1, 4, 5, 6, 7, 8 }) }, -- Paladin
	[3] = { armor = 3, low = 2, extra = {}, weapons = set({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }) }, -- Hunter
	[4] = { armor = 2, extra = {}, weapons = set({ 2, 3, 4, 7, 13, 15, 16, 18 }) }, -- Rogue
	[5] = { armor = 1, extra = {}, weapons = set({ 4, 10, 15, 19 }) }, -- Priest
	[7] = { armor = 3, low = 2, extra = set({ 6, 9 }), weapons = set({ 0, 1, 4, 5, 10, 13, 15 }) }, -- Shaman
	[8] = { armor = 1, extra = {}, weapons = set({ 7, 10, 15, 19 }) }, -- Mage
	[9] = { armor = 1, extra = {}, weapons = set({ 7, 10, 15, 19 }) }, -- Warlock
	-- 3.2.10 (user: "is it known that druids can use polearms?"): druids use polearms on Forever
	[11] = { armor = 2, extra = set({ 8 }), weapons = set({ 4, 5, 6, 10, 13, 15 }) }, -- Druid
}
api.lootClassTable = CLASS -- (tests)
-- can you wear a weapon in each hand? (the game's CanDualWield; else warriors, rogues and hunters)
local DUAL = { [1] = true, [3] = true, [4] = true }
function api.lootDualWield()
	local fn = rawget(_G, "CanDualWield")
	if fn then
		local ok, v = pcall(fn)
		if ok and type(v) == "boolean" and not isSecret(v) then return v end
	end
	local _, _, myClass = UnitClass("player")
	return type(myClass) == "number" and not isSecret(myClass) and DUAL[myClass] == true
end
-- can you wear it in that character slot (16 main hand, 17 off hand; others: lootUsable)?
function api.lootUsableIn(id, slot)
	if not api.lootUsable(id) then return false end
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn or type(id) ~= "number" then return true end
	local ok, _, _, _, loc = pcall(fn, id)
	if not ok or type(loc) ~= "string" then return true end
	if slot == 17 then
		if loc == "INVTYPE_2HWEAPON" or loc == "INVTYPE_WEAPONMAINHAND" then return false end
		if loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" then return api.lootDualWield() end
	elseif slot == 16 then
		if loc == "INVTYPE_WEAPONOFFHAND" or loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then return false end
	end
	return true
end
function api.lootUsable(id)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn or type(id) ~= "number" then return true end
	local ok, _, _, _, equipLoc, _, classID, subID = pcall(fn, id)
	if not ok or type(classID) ~= "number" or type(subID) ~= "number" then return true end
	local _, _, myClass = UnitClass("player")
	local c = type(myClass) == "number" and not isSecret(myClass) and CLASS[myClass]
	if not c then return true end
	-- 3.2.6: an item for some classes only ("Classes: Rogue", like a set piece): yours or not
	if api.lootItemSetForMe and api.lootItemSetForMe(id) == false then return false end -- a piece of another class's set
	local only = api.lootItemClasses and api.lootItemClasses(id)
	if type(only) == "table" and not only[myClass] then return false end
	-- 3.2.6 (user: "The gear finder and dungeon card should only show items that your character can equip, for example
	-- druids can't use daggers in off-hand."): an off-hand-only weapon needs dual wield
	if equipLoc == "INVTYPE_WEAPONOFFHAND" and not api.lootDualWield() then return false end
	if classID == 2 then
		if subID == 20 or subID == 14 then return true end -- fishing poles, misc.
		return c.weapons[subID] == true
	end
	if classID ~= 4 then return true end
	if subID == 0 or equipLoc == "INVTYPE_CLOAK" then return true end
	if subID <= 4 then
		local level = UnitLevel and UnitLevel("player") or 60
		local mine = (c.low and type(level) == "number" and level < 40) and c.low or c.armor
		-- 3.2.9 (user: "Why is Belt of the Archmage not being suggested BIS here?" - a Balance druid): a lighter armor
		-- type you can wear counts when your spec's list has it (a guide's word, or our own best in slot pick)
		if subID < mine and c.armor >= subID and ((api.ourBisRank and api.ourBisRank(id)) or (api.ourBisPick and api.ourBisPick(id))) then
			return true
		end
		return subID == mine
	end
	return c.extra[subID] == true
end

-- a boss's abilities: its spell IDs from BossSpells.lua (generated spell lists); the
-- name, icon, cast time and description from the game.
local function spellInfo(id)
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, id)
		if ok and type(info) == "table" then return info.name, info.iconID, info.castTime end
		return nil
	end
	local fn = rawget(_G, "GetSpellInfo")
	if not fn then return nil end
	local ok, name, _, icon, castTime = pcall(fn, id)
	if ok then return name, icon, castTime end
end
local function spellDesc(id)
	local fn = (C_Spell and C_Spell.GetSpellDescription) or rawget(_G, "GetSpellDescription")
	if not fn then return nil end
	local ok, text = pcall(fn, id)
	return ok and type(text) == "string" and text ~= "" and not isSecret(text) and text or nil
end
function api.bossAbilitiesLoaded()
	return type(ns.bossSpells) == "table" or type(ns.bossTactics) == "table"
end
-- 3.2.6 (user: "Update + 1, 2"): a boss's tactics (BossTactics.lua, used with permission): { notes = { text }, fight =
-- how the fight starts, abil = { { id, name, text, flags } } }, or nil
function api.bossTactics(name)
	local t = type(name) == "string" and type(ns.bossTactics) == "table" and ns.bossTactics[name] or nil
	return type(t) == "table" and t or nil
end
-- the tactic lines of a boss in one text (how the fight starts, then the notes), or nil
function api.bossTacticsText(name)
	local t = api.bossTactics(name)
	if not t then return nil end
	local parts = {}
	if t.fight then parts[#parts + 1] = t.fight end
	for _, s in ipairs(t.notes or {}) do parts[#parts + 1] = s end
	return #parts > 0 and table.concat(parts, " ") or nil
end
-- npc: its NPC ID; name: its name, for the bosses our data has no NPC ID for (Forever's own dungeons)
function api.bossAbilities(npc, name) -- returns { { id, name, icon, desc, cast } } or nil
	if not api.bossAbilitiesLoaded() then return nil end
	local list = type(npc) == "number" and type(ns.bossSpells) == "table" and ns.bossSpells[npc] or nil
	if not list and type(name) == "string" and type(ns.bossSpellsByName) == "table" then list = ns.bossSpellsByName[name] end
	local tac = api.bossTactics(name)
	if type(list) ~= "table" and not tac then return nil end
	local out, seen = {}, {}
	local function add(id, text, flags, label)
		if id and seen[id] then return end
		local sname, icon, castTime
		if id then sname, icon, castTime = spellInfo(id) end
		if not (type(sname) == "string" and not isSecret(sname)) then sname = nil end
		sname = sname or label
		if not sname then return end
		local cast = type(castTime) == "number" and not isSecret(castTime)
			and (castTime > 0 and ("%.1f sec cast"):format(castTime / 1000) or "Instant") or nil
		if id then seen[id] = true end
		out[#out + 1] = { id = id, name = sname, icon = icon or (not id and "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Note") or nil,
			desc = text or (id and spellDesc(id)) or nil, cast = cast,
			tags = type(flags) == "table" and #flags > 0 and table.concat(flags, ", ") or nil }
	end
	-- 3.2.6: how the fight goes first, then the abilities with their text, then the other spells (the game's text)
	local how = api.bossTacticsText(name)
	if how then
		out[1] = { name = "How the fight goes", icon = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book", desc = how, tactic = true }
	end
	for _, a in ipairs(tac and tac.abil or {}) do add(a.id, a.text, a.flags, a.name) end
	for _, id in ipairs(type(list) == "table" and list or {}) do add(id) end
	return #out > 0 and out or nil
end

-- your standing with a faction: standingID (1-8), name, value in this standing, its top
-- 3.2.6 (user: "You have not met this faction yet." Yes I have...): the newer C_Reputation call first, then the old
-- one, then the reputation list by name (a faction you met is in it, also when the ID calls give nothing)
local function standingOf(name, standing, low, high, value)
	if type(standing) ~= "number" or isSecret(standing) or standing < 1 then return nil end
	return standing, name, (tonumber(value) or 0) - (tonumber(low) or 0), (tonumber(high) or 0) - (tonumber(low) or 0)
end
local function byData(dt)
	if type(dt) ~= "table" then return nil end
	return standingOf(dt.name, dt.reaction, dt.currentReactionThreshold, dt.nextReactionThreshold, dt.currentStanding)
end
function api.lootFactionStanding(id, wantName)
	if type(id) ~= "number" then return nil end
	local CR = rawget(_G, "C_Reputation")
	if type(CR) == "table" and type(CR.GetFactionDataByID) == "function" then
		local ok, dt = pcall(CR.GetFactionDataByID, id)
		local s, n, v, t = byData(ok and dt or nil)
		if s then return s, n, v, t end
	end
	local fn = rawget(_G, "GetFactionInfoByID")
	if type(fn) == "function" then
		local ok, name, _, standing, low, high, value = pcall(fn, id)
		if ok then
			local s, n, v, t = standingOf(name, standing, low, high, value)
			if s then return s, n, v, t end
			if type(name) == "string" and not isSecret(name) then wantName = wantName or name end
		end
	end
	-- the reputation list: by faction ID or by name (headers you closed hide their factions)
	local count = (type(CR) == "table" and type(CR.GetNumFactions) == "function" and CR.GetNumFactions)
		or rawget(_G, "GetNumFactions")
	if type(count) ~= "function" then return nil end
	local okN, n = pcall(count)
	if not okN or type(n) ~= "number" or isSecret(n) then return nil end
	for i = 1, n do
		if type(CR) == "table" and type(CR.GetFactionDataByIndex) == "function" then
			local ok, dt = pcall(CR.GetFactionDataByIndex, i)
			if ok and type(dt) == "table" and (dt.factionID == id or (wantName and dt.name == wantName)) then
				local s, nm, v, t = byData(dt)
				if s then return s, nm, v, t end
			end
		elseif rawget(_G, "GetFactionInfo") then
			local ok, name, _, standing, low, high, value, _, _, _, _, _, _, fid = pcall(GetFactionInfo, i)
			if ok and (fid == id or (wantName and name == wantName)) then
				local s, nm, v, t = standingOf(name, standing, low, high, value)
				if s then return s, nm, v, t end
			end
		end
	end
	return nil
end

-- the favourite drop alert ---------------------------------------------------------------------------------------
local told = {} -- [itemID] = GetTime() of the last alert
local function alert(link)
	local db = ns.db
	local id = idOf(link)
	if not (db and db.lootFavAlert ~= false and id and api.lootFav(id)) then return false end
	local now = GetTime and GetTime() or 0
	if told[id] and now - told[id] < 30 then return false end
	told[id] = now
	DEFAULT_CHAT_FRAME:AddMessage(("|cff33ff99ForeverTrackerPlus|r |cfff0c060Your favourite dropped:|r %s"):format(link))
	local play = root.playSound or function(f, ...) return pcall(f, ...) end
	if PlaySound then play(PlaySound, 8959) end -- (the raid warning sound)
	if api.animFavDrop then pcall(api.animFavDrop, link) end
	return true
end
api.lootFavAlert = alert -- (tests)

-- 3.3.3 (user: "What about if BIS drops that you don't have?", "only if you win the item"): a best in slot item you won
-- or looted, and had none of before. Best in slot: your spec's pick in the chosen guide; below level 60 also the
-- Gear Finder's first pick for the slot at your level, when it beats what you wear (LevelPicks.lua).
-- Option: Dungeons > "Alert when you win a best in slot item" (db.lootBisAlert).
local had = {} -- [itemID] = { owned, at }: did you have it when it dropped (your own loot line can come after it is in your bags)
local function noteDrop(link)
	local id = idOf(link)
	local now = GetTime and GetTime() or 0
	if id and not (had[id] and now - had[id][2] < 600) then had[id] = { api.lootOwned(id) == true, now } end
end
local LOC_SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CLOAK = { 15 }, INVTYPE_CHEST = { 5 },
	INVTYPE_ROBE = { 5 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
	INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
	INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 } }
-- is it the best item for your level in one of its slots?
local function bestForLevel(id)
	local ok, lv = pcall(UnitLevel, "player")
	if not ok or type(lv) ~= "number" or isSecret(lv) or lv >= 60 then return false end
	if not (api.levelGearFor and api.levelWornScore and ns.levelGear and ns.gearWeights and api.specWeightsFor) then return false end
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn then return false end
	local okI, _, _, _, loc = pcall(fn, id)
	for _, slot in ipairs(okI and LOC_SLOTS[loc] or {}) do
		local x = api.levelGearFor(slot)[1]
		if x and x.id == id and not x.soon and x.score > (api.levelWornScore(slot)) then return true end
	end
	return false
end
local wonTold = {}
local function bisWon(link)
	local db = ns.db
	local id = idOf(link)
	if not (db and db.lootBisAlert ~= false and id) then return false end
	local now = GetTime and GetTime() or 0
	if wonTold[id] and now - wonTold[id] < 120 then return false end -- ("You won" and "You receive loot": once)
	local h = had[id]
	if h and now - h[2] < 600 then
		if h[1] then return false end
	else
		-- (not seen dropping: it may be in your bags already, so only a second one counts as had)
		local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
		local ok, n = pcall(fn or function() end, id, true)
		if ok and type(n) == "number" and n > 1 then return false end
	end
	if api.lootUsable and not api.lootUsable(id) then return false end
	if api.lootItemForMe and not api.lootItemForMe(id) then return false end
	local pick = api.ourBisPick and api.ourBisPick(id) or false
	if not pick and not bestForLevel(id) then return false end
	wonTold[id], had[id] = now, nil
	DEFAULT_CHAT_FRAME:AddMessage(("|cff33ff99ForeverTrackerPlus|r |cfff0c060%s:|r %s"):format(
		pick and "You won a best in slot item" or "You won the best item for your level", link))
	local play = root.playSound or function(f, ...) return pcall(f, ...) end
	if PlaySound then play(PlaySound, 8959) end
	if api.animBisWon then pcall(api.animBisWon, link, not pick) end
	return true
end
-- your own loot lines, from the game's texts (any language): "You won: [x]", "You receive loot: [x]."
local wonPats
local function onLootChat(msg)
	if type(msg) ~= "string" or isSecret(msg) or not msg:find("item:", 1, true) then return false end
	if not wonPats then
		wonPats = {}
		for _, n in ipairs({ "LOOT_ROLL_YOU_WON", "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "LOOT_ITEM_SELF" }) do
			local f = rawget(_G, n)
			if type(f) == "string" then
				if api.lootLineFormat then f = api.lootLineFormat(f) end
				f = f:gsub("%%%d%$", "%%"):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", ".+"):gsub("%%d", "%%d+")
				wonPats[#wonPats + 1] = "^" .. f .. "$"
			end
		end
	end
	if api.lootLineText then msg = api.lootLineText(msg) end
	for _, p in ipairs(wonPats) do
		if msg:find(p) then
			return bisWon(msg:match("|c[^|]*|Hitem:.-|h.-|h|r") or msg:match("|Hitem:.-|h.-|h") or msg:match("item:%d+"))
		end
	end
	return false
end
api.lootBisNote, api.lootBisChat = noteDrop, onLootChat -- (tests)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "LOOT_OPENED", "START_LOOT_ROLL", "CHAT_MSG_LOOT" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, arg1)
	if event == "LOOT_OPENED" then
		local n = GetNumLootItems and GetNumLootItems() or 0
		for i = 1, n do
			local ok, link = pcall(GetLootSlotLink, i)
			if ok then noteDrop(link); alert(link) end
		end
	elseif event == "START_LOOT_ROLL" and GetLootRollItemLink then
		local ok, link = pcall(GetLootRollItemLink, arg1)
		if ok then noteDrop(link); alert(link) end
	elseif event == "CHAT_MSG_LOOT" then
		pcall(onLootChat, arg1)
	end
end)

ns.onLogin[#ns.onLogin + 1] = function() hookTooltips() end
