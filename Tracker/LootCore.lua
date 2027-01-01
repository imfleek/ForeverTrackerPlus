-- ForeverTrackerPlus 3.2.6: our own dungeon loot, without DungeonJournal (user: "No DJ, own loot window").
-- The data is LootData.lua (from AtlasLootClassic, GPL; tests/make_lootdata.lua). This file is what the loot window
-- (LootWindow.lua), the dungeon card's bosses (DungeonBosses.lua) and "Loot you want" (DungeonLoot.lua) share:
--   which instance of the data you are in (by the game's instance ID, else by its name; a dungeon with wings that share
--   one ID, like Scarlet Monastery, by a kill in the run, else the wing you picked, else the first),
--   your favourite items (db.lootFavourites[itemID] = true),
--   item names, links, quality and icons (asked for once; GET_ITEM_INFO_RECEIVED redraws what shows them).
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function data() return ns.lootData end

-- 3.2.6 (user: "Remove duplicate Onyxia's Lair raid."): one Onyxia's Lair, WoW Forever's (opens 9 December 2026,
-- Phases.lua). While its own loot is not known, it shows the old one's boss, loot and IDs.
do
	local d = data()
	local old, new = d and d.instances.Onyxia, d and d.instances.OnyxiasLairNew
	if old and new then
		local known = false
		for _, b in ipairs(new.bosses or {}) do
			for _, it in ipairs(b.items or {}) do if type(it) == "number" and it > 0 then known = true end end
		end
		if not known then new.bosses = old.bosses
		else
			-- 3.2.10 (AtlasLoot v1.6.5 lists its loot, but not its NPC, model or level): taken from the old one's boss
			local byName = {}
			for _, b in ipairs(old.bosses or {}) do if b.name then byName[b.name] = b end end
			for _, b in ipairs(new.bosses or {}) do
				local o = byName[b.name]
				if o then b.npc, b.d, b.lvl = b.npc or o.npc, b.d or o.d, b.lvl or o.lvl end
			end
		end
		new.map, new.inst, new.area = new.map or old.map, new.inst or old.inst, new.area or old.area
		d.instances.Onyxia = nil
	elseif new then
		-- 3.2.10 (AtlasLoot v1.6.6 has no old Onyxia entry): the same game facts, fixed here
		for _, b in ipairs(new.bosses or {}) do
			if b.name == "Onyxia" then
				b.npc, b.d, b.lvl = b.npc or 10184, b.d or 8570, b.lvl or 999
				-- Key to the Kingdom (Wowhead, 12 December 2026: dropped by Onyxia), a best in slot staff
				local has
				for _, i in ipairs(b.items or {}) do if i == 228166 then has = true end end
				if b.items and not has then b.items[#b.items + 1] = 228166 end
			end
		end
		new.map, new.inst = new.map or 2159, new.inst or 249
	end
end

-- 3.2.10 (user: "use this page for other ids"): AtlasLoot lists the new raids' loot without NPC or model IDs. Game facts,
-- used with permission (Barrow Deeps' four also checked in the game's creature cache): name = { NPC ID, display ID }
local FOREVER_RAID_BOSSES = {
	BarrowDeepsRaid = {
		["Chillhowl"] = { 259867, 141938 }, ["Elder Tangleclaw"] = { 259904, 145087 },
		["Khalith the Dreadspinner"] = { 259902, 144154 }, ["Amethrax"] = { 259907, 144670 },
		["Umbrinoth"] = { 259913 }, -- (3.3.14: his look is not known)
	},
	MountHyjal = {
		["Bandalar"] = { 249790, 136071 }, ["Old Gloomlurker"] = { 250070, 140148 },
		["Gharalis the Abyssal"] = { 250075, 138177 }, ["Kathris the Haunted"] = { 250077, 136184 },
		["Anara Chillwind"] = { 249787, 136065 }, ["Tracker Stillwind"] = { 250074, 136167 },
		["Time-Lost Battalion"] = { nil, 136165 }, -- (a group with no single NPC: its commander's look)
	},
}
-- the raids' instance (map) IDs, so the loot page opens inside them; their boss fights (encounter IDs) for kills.
-- Hyjal's fights are 3337-3349 and Barrow Deeps' 3483-3491; only those with a known boss are here.
local FOREVER_RAID_INST = { BarrowDeepsRaid = 3052, MountHyjal = 2981 }
local FOREVER_RAID_FIGHTS = {
	[3484] = { "Amethrax", npc = 259907 }, [3486] = { "Elder Tangleclaw", npc = 259904 },
	[3487] = { "Del'lynar Songwood", npc = 259911 }, [3489] = { "Khalith the Dreadspinner", npc = 259902 },
	[3490] = { "Sonya Darkhallow", npc = 259912 }, [3491] = { "Chillhowl", npc = 259867 },
	[3345] = { "Gharalis the Abyssal", npc = 250075 },
	-- 3.3.4: the rest of Hyjal, by the order of the game's own lock list (its 13 fights are 3337 to 3349 in that order)
	[3337] = { "Bandalar", npc = 249790 }, [3338] = { "Old Gloomlurker", npc = 250070 },
	[3341] = { "Anara Chillwind", npc = 249787 }, [3343] = { "Tracker Stillwind", npc = 250074 },
	[3344] = { "Ancient of Decay", npc = 250076 }, [3346] = { "Kathris the Haunted", npc = 250077 },
	[3349] = { "The Wild King" }, [3488] = { "Umbrinoth", npc = 259913 },
	-- 3.2.10: the other known fights (boss fights with no single NPC have only the name)
	[3483] = { "Well of Sorrow" }, [3485] = { "Ravus and Darlissa" },
	[3339] = { "Time-Lost Battalion" }, [3340] = { "Sylvestris Dusksong", npc = 257638 },
	[3342] = { "Elder Minderel", npc = 253861 }, [3347] = { "Council of Thorns" },
	[3348] = { "Nythus the Dreambound", npc = 250078 },
}
do
	local d = data()
	for key, ids in pairs(FOREVER_RAID_BOSSES) do
		local inst = d and d.instances[key]
		if inst then inst.inst = inst.inst or FOREVER_RAID_INST[key] end
		for _, b in ipairs(inst and inst.bosses or {}) do
			local id = b.name and ids[b.name]
			if id then b.npc, b.d, b.lvl = b.npc or id[1], b.d or id[2], b.lvl or 999 end
		end
	end
	if d then
		d.encounters = d.encounters or {}
		-- (3.3.16: ours win: the generated list now has these fights too, one with a wrong name and some with no NPC)
		for id, e in pairs(FOREVER_RAID_FIGHTS) do d.encounters[id] = e end
	end
end

-- 3.3.3 (user: "Take all data"): raid drops AtlasLoot does not have, or lists with no boss (game facts). The block below
-- then takes them off "Boss not known yet".
local FOREVER_RAID_DROPS = {
	BarrowDeepsRaid = {
		-- Ancient Verdict, Unsullied Owl Statuette, then the recipes
		["Trash"] = { 278991, 275985, 279295, 279297, 279298, 279300, 279301, 279302, 279303, 279304, 279305, 279307, 279308,
			279309, 279310, 279311, 279314, 279316, 279317, 279318, 279319, 279321, 279322,
			279296, 279299, 279306, 279312, 279313, 279315, 279320 },
		["Umbrinoth"] = { 278685, 278915 }, -- (Armplates of Dominion, Pauldrons of Shattered Summits)
	},
	MountHyjal = {
		["Elder Minderel"] = { 278544, 278321, 278322, 278323 },
		["Anara Chillwind"] = { 279487 },
		["Council of Thorns"] = { 278407, 278409, 278447, 278454, 278457,
			278269 }, -- (also listed for the Time-Lost Battalion)
		["Nythus the Dreambound"] = { 278408, 278441 }, -- (Chaps of Faded Reverie; 278441: also listed for Gharalis the Abyssal)
		["The Wild King"] = { 278481, 278427, 278487, 291869, 280603 },
		["Trash"] = { 279297, 279300, 279305, 279306, 279315, 279316, 279317, 279318,
			279295, 279296, 279298, 279299, 279301, 279302, 279304, 279307, 279308, 279309, 279312, 279313, 279319, 279320, 279321, 279322,
			279310, 279311, 279314 }, -- (3.3.9: three more plans)
	},
}
do
	local d = data()
	for key, list in pairs(FOREVER_RAID_DROPS) do
		local inst = d and d.instances[key]
		for _, b in ipairs(inst and inst.bosses or {}) do
			local add = b.name and list[b.name]
			if add then
				b.items = b.items or {}
				local has = {}
				for _, id in ipairs(b.items) do has[id] = true end
				for _, id in ipairs(add) do if not has[id] then b.items[#b.items + 1] = id end end
			end
		end
	end
end

-- 3.3.13 (user: "Anara comes before Elder Minderel", "Nythus comes before Wild King", the rest is right): AtlasLoot lists
-- these the other way round. The cards, the next boss and the loot page follow this list.
do
	local d = data()
	local list = d and d.instances.MountHyjal and d.instances.MountHyjal.bosses or {}
	local function before(first, second)
		local a, b
		for i, boss in ipairs(list) do
			if boss.name == first then a = i elseif boss.name == second then b = i end
		end
		if a and b and a > b then table.insert(list, b, table.remove(list, a)) end
	end
	before("Anara Chillwind", "Elder Minderel")
	before("Nythus the Dreambound", "The Wild King")
end

-- 3.2.10 (user: "Take all data"): AtlasLoot lists the new raids' drops with no known boss as one made-up boss. It is no
-- boss here, has a plain name, and leaves out what a real boss of that raid already lists.
do
	local d = data()
	for _, e in pairs(d and d.instances or {}) do
		for _, b in ipairs(e.bosses or {}) do
			if type(b.name) == "string" and b.name:find("^UNCONFIRMED") then
				b.name, b.notBoss = "Boss not known yet", true
				local placed, left = {}, {}
				for _, o in ipairs(e.bosses) do
					if o ~= b then for _, id in ipairs(o.items or {}) do if type(id) == "number" then placed[id] = true end end end
				end
				for _, id in ipairs(b.items or {}) do if not placed[id] then left[#left + 1] = id end end
				b.items = left
			end
		end
	end
	-- Legplates of Mourning drop from Kathris the Haunted (newer lists agree), not from Nythus; 3.3.9: the Chaps of
	-- Faded Reverie from Nythus, not from the Council of Thorns
	local NOT_HERE = { ["Nythus the Dreambound"] = 278474, ["Council of Thorns"] = 278408 }
	local hyjal = d and d.instances.MountHyjal
	for _, b in ipairs(hyjal and hyjal.bosses or {}) do
		if NOT_HERE[b.name] then
			for i = #(b.items or {}), 1, -1 do if b.items[i] == NOT_HERE[b.name] then table.remove(b.items, i) end end
		end
	end
	-- The Watchers sell the Shadowsong Prowler (a mount) at Exalted
	for _, f in ipairs(d and d.factions or {}) do
		for _, g in ipairs(f.key == "TheWatchers" and f.groups or {}) do
			if g.standing == 8 then
				local has
				for _, id in ipairs(g.items) do has = has or id == 280579 end
				if not has then g.items[#g.items + 1] = 280579 end
			end
		end
	end
	-- (Del'lynar Songwood, Ravus and Darlissa, Sonya Darkhallow: no loot known yet, so the raid's place line says it)
	local info = ns.dungeonInfo and ns.dungeonInfo.BarrowDeepsRaid
	if info and info.where then info.where = info.where .. ". Its last 3 bosses need Honored with The Watchers" end
	-- A Binding Contract needs a Sulfuron Ingot from Molten Core, which WoW Forever does not have
	local quests = ns.dungeonQuestData and ns.dungeonQuestData.byInst and ns.dungeonQuestData.byInst.BlackrockDepths
	for i = #(quests or {}), 1, -1 do if quests[i] == 7604 then table.remove(quests, i) end end
end

-- 3.2.6 (user: "Dungeons should only show keys related to that dungeon."): AtlasLoot gives every dungeon the same
-- list of keys; each one keeps the keys used or made there (game facts)
local KEY_HOME = {
	[16309] = { "OnyxiasLairNew", "UpperBlackrockSpire" }, -- Drakefire Amulet
	[12344] = { "UpperBlackrockSpire", "LowerBlackrockSpire" }, -- Seal of Ascension
	[17191] = { "Maraudon" }, -- Scepter of Celebras
	[7146] = { "ScarletMonasteryLibrary", "ScarletMonasteryArmory", "ScarletMonasteryCathedral" }, -- The Scarlet Key
	[12382] = { "Stratholme" }, -- Key to the City
	[6893] = { "Gnomeregan" }, -- Workshop Key
	[11000] = { "BlackrockDepths" }, [11140] = { "BlackrockDepths" }, [11197] = { "BlackrockDepths" },
	[18249] = { "DireMaulEast", "DireMaulWest", "DireMaulNorth" }, -- Crescent Key
	[13704] = { "Scholomance" }, [13873] = { "Scholomance" }, [13523] = { "Scholomance" }, -- Skeleton, Viewing Room, Blood
	[18746] = { "Scholomance" }, [18663] = { "Scholomance" }, -- Divination Scryer, J'eevee's Jar
	[18266] = { "DireMaulNorth" }, [18268] = { "DireMaulNorth" }, [18250] = { "DireMaulNorth" }, -- Gordok keys
	[19931] = { "Zul'Gurub" }, [19974] = { "Zul'Gurub" }, -- Gurubashi Mojo Madness, Mudskunk Lure
	[9240] = { "Zul'Farrak" }, -- Mallet of Zul'Farrak
	[17333] = { "MoltenCore" }, [22754] = { "MoltenCore" }, -- Aqual and Eternal Quintessence
	[7733] = { "Uldaman" }, -- Staff of Prehistoria
	[10818] = { "TheTempleOfAtal'Hakkar" }, -- Yeh'kinya's Scroll
	[22057] = { "Scholomance", "Stratholme", "LowerBlackrockSpire", "UpperBlackrockSpire", "DireMaulEast" }, -- Brazier
	[21986] = { "BlackrockDepths" }, -- Banner of Provocation
}
api.lootKeyHome = KEY_HOME -- (tests)
-- 3.2.6 (user: "Loot journal fills"): WoW Forever's own dungeon keys (game facts), in a Keys group of their dungeon
local FOREVER_KEYS = {
	TheCityOfDalaran = { 277507 }, -- Dalaran Sewer Key: needed (quest Heart of Disruption)
	TheKrolDokStronghold = { 267089 }, -- Krol'dok Compound Key: not needed to enter (made from the Krol'dok Mould)
}
api.lootForeverKeys = FOREVER_KEYS -- (tests)
do
	local d = data()
	for key, ids in pairs(FOREVER_KEYS) do
		local e = d and d.instances[key]
		if e then
			local keys
			for _, b in ipairs(e.bosses) do if b.name == "Keys" then keys = b end end
			if not keys then keys = { name = "Keys", notBoss = true, items = { { "h", "Key" } } }; e.bosses[#e.bosses + 1] = keys end
			for _, id in ipairs(ids) do
				KEY_HOME[id] = KEY_HOME[id] or { key }
				keys.items[#keys.items + 1] = id
			end
		end
	end
end
do
	local d = data()
	for key, e in pairs(d and d.instances or {}) do
		for i = #e.bosses, 1, -1 do
			local b = e.bosses[i]
			if b.name == "Keys" then
				local out, head = {}, nil
				for _, it in ipairs(b.items or {}) do
					if type(it) == "table" and it[1] == "h" then head = it
					elseif type(it) == "number" then
						local home, ok = KEY_HOME[it], false
						for _, k in ipairs(home or {}) do if k == key then ok = true end end
						if ok then
							if head then out[#out + 1] = head; head = nil end
							out[#out + 1] = it
						end
					end
				end
				if #out == 0 then table.remove(e.bosses, i) else b.items = out end
			end
		end
	end
	-- 3.2.6 (user: "Remove Atiesh as a boss."; "Remove Darkstone Tablet as a boss."): Atiesh (the greatsword's quest
	-- NPC in Stratholme) and the Darkstone Tablet (a quest item in Upper Blackrock Spire) are no bosses: kept for their
	-- items in the loot journal (with Trash, Keys ...), not on the dungeon card
	-- 3.3.14 (user: "Fix them all"): sets, quest rewards, chests with no NPC and a vendor counted as bosses you had to
	-- kill, so Molten Core, Naxxramas, Zul'Gurub, Deadmines, Shadowfang Keep ... could never be cleared
	local NOT_BOSS = { ["Atiesh"] = true, ["Darkstone Tablet"] = true,
		["All bosses"] = true, ["Tier 1 Sets"] = true, ["Tier 2 Sets"] = true, ["Tier 3 Sets"] = true,
		["Jordan's Smithing Hammer"] = true, ["The Book of Ur"] = true, ["Defias Gunpowder"] = true,
		["Tablet of Will"] = true, ["Shen'dralar Provisioner"] = true,
		["Ahn'Qiraj scarabs"] = true, ["AQ opening"] = true,
		["High Priest Shared loot"] = true, ["Muddy Churning Waters"] = true, ["Jinxed Hoodoo Pile"] = true }
	for _, e in pairs(d and d.instances or {}) do
		for _, b in ipairs(e.bosses) do
			local n = b.name or ""
			if NOT_BOSS[n] or n:find("Quest Rewards", 1, true) or n:find("Quest)", 1, true) then b.notBoss = true end
		end
	end
	-- 3.3.14: fights that are more than one entry of the card, or have another name there: all of them are dead with it
	local ALSO = {
		["Dreamscythe and Weaver"] = { "Dreamscythe", "Weaver" }, ["Morphaz and Hazzas"] = { "Morphaz", "Hazzas" },
		["Gasher"] = { "Balcony Minibosses" }, ["Jammal'an the Prophet"] = { "Ogom the Wretched", "Balcony Minibosses" },
		["The Seven"] = { "Chest of The Seven" }, ["The Lost Dwarves"] = { "Baelog", "Eric \"The Swift\"", "Olaf" },
		["Hurley Blackbreath"] = { "Guzzler" }, ["Ribbly Screwspigot"] = { "Guzzler" }, ["Plugger Spazzring"] = { "Guzzler" },
		["High Inquisitor Whitemane"] = { "Scarlet Commander Mograine" }, ["Sneed"] = { "Sneed's Shredder" },
		-- 3.3.16: the other summoned bosses of the Tier 0.5 quests
		["Theldren"] = { "Theldren - Tier 0.5 Sets" }, ["Isalien"] = { "Isalien - Tier 0.5 Sets" },
		["Mor Grayhoof"] = { "Mor Grayhoof - Tier 0.5 Sets" },
		["Jarien and Sothos"] = { "Sothos and Jarien's Heirlooms - Tier 0.5 Sets" },
		["Kormok"] = { "Kormok - Tier 0.5 Sets" }, ["Lord Valthalak"] = { "Lord Valthalak - Tier 0.5 Sets" },
	}
	-- (3.3.16: only names our lists have: a helper that is no entry of its own would count as one more kill)
	local known = {}
	for _, e in pairs(d and d.instances or {}) do for _, b in ipairs(e.bosses) do if b.name then known[b.name] = true end end end
	for _, f in pairs(d and d.encounters or {}) do
		local more = type(f) == "table" and (ALSO[f[1]] or f.also and {})
		if more then
			local all, have = {}, {}
			for _, n in ipairs(f.also or {}) do if known[n] and not have[n] then all[#all + 1] = n; have[n] = true end end
			for _, n in ipairs(more) do if not have[n] then all[#all + 1] = n end end
			f.also = all
		end
	end
	-- 3.2.6 (user: "Remove Honor sets, Honor armor, Honor weapons from PvP"): the old honor gear is not in WoW Forever
	-- (its own honor gear is: the Forever sets, armor and weapons)
	if d and d.collections then d.collections.pvpClassSets, d.collections.pvpArmor, d.collections.pvpWeapons = nil, nil, nil end
end

-- something changed (an item's info came, a favourite): the window and the card redraw, once per moment
local listeners = {}
function api.onLootChanged(fn) listeners[#listeners + 1] = fn end
-- (3.3.1: while items stream in, at most twice a second)
local queued, lastRun = false, -1
local function changed()
	if queued then return end
	queued = true
	local function run()
		queued = false
		lastRun = GetTime and GetTime() or 0
		for _, fn in ipairs(listeners) do pcall(fn) end
	end
	local wait = math.max(0.15, 0.5 - ((GetTime and GetTime() or 0) - lastRun))
	if C_Timer and C_Timer.After then C_Timer.After(wait, run) else run() end
end
api.lootChanged = changed

-- favourites -----------------------------------------------------------------------------------------------------
local function favs()
	local db = ns.db
	if not db then return {} end
	db.lootFavourites = type(db.lootFavourites) == "table" and db.lootFavourites or {}
	return db.lootFavourites
end
function api.lootFav(id) return type(id) == "number" and favs()[id] == true end
function api.lootSetFav(id, on)
	if type(id) ~= "number" then return end
	favs()[id] = on and true or nil
	changed()
end
function api.lootFavCount() local n = 0 for _ in pairs(favs()) do n = n + 1 end return n end

-- items ----------------------------------------------------------------------------------------------------------
local asked = {}
-- 3.2.6 (user: "Find items by stats is stuck at reading 23 items"): an item the game says it does not have (the event's
-- success false), or that did not come in 10 seconds, is missing (not in WoW Forever): lists stop waiting for it
local missing, waitSince = {}, {}
local function now() return GetTime and GetTime() or 0 end
function api.lootItemMissing(id)
	if missing[id] then return true end
	local t = waitSince[id]
	if t and now() - t >= 10 then missing[id] = true; return true end
	return false
end
local function itemInfo(id)
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if not fn then return nil end
	local ok, name, link, quality, ilvl, minLevel, itemType, subType, _, equipLoc, icon = pcall(fn, id)
	if ok and name and not isSecret(name) then
		waitSince[id], missing[id] = nil, nil
		return { name = name, link = link, quality = quality, ilvl = ilvl, minLevel = minLevel, type = itemType,
			sub = subType, slot = equipLoc, icon = icon }
	end
	if not asked[id] then
		asked[id] = true
		waitSince[id] = now()
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	end
	-- the icon is known at once (the name comes later)
	local iconFn = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
	local okI, ic = pcall(iconFn or function() end, id)
	return nil, okI and ic or nil
end
api.lootItemInfo = itemInfo
-- 3.2.8 (user: "also show crafted costs for profession items"): what a crafted item's reagents cost together
-- (CraftReagents.lua; each reagent's auction price, else its vendor price). Copper, and true when a reagent has no
-- price; nil when the item is not crafted or no reagent has a price.
function api.lootCraftCost(id)
	local r = ns.craftReagents and ns.craftReagents[id]
	if type(r) ~= "table" then return nil end
	local total, missing, any = 0, false, false
	for i = 2, #r - 1, 2 do
		local rid, n = r[i], r[i + 1]
		local p = api.auctionPrice and api.auctionPrice(rid)
		if not p then
			local vc = api.vendorCost and api.vendorCost(rid)
			p = vc and not vc.c and tonumber(vc.m) and vc.m / (tonumber(vc.q) or 1) or nil
		end
		if p then total, any = total + p * n, true else missing = true end
	end
	if not any then return nil end
	return math.floor(total + 0.5), missing
end
-- the slot and kind of an item, short: "Head, Plate", "Two-Hand, Sword", "Trinket"
function api.lootItemKind(info)
	if not info then return "" end
	local slot = info.slot and info.slot ~= "" and rawget(_G, info.slot) or nil
	-- 3.2.6 (user: "Remove the . before item type"): a slot with an empty name (INVTYPE_NON_EQUIP_IGNORE) is no slot
	if type(slot) ~= "string" or slot == "" then slot = nil end
	local sub = info.sub
	if type(sub) ~= "string" or sub == "" then sub = nil end
	if slot and sub and sub ~= "" and sub ~= _G.MISCELLANEOUS and sub ~= slot then return slot .. ", " .. sub end
	return slot or sub or info.type or ""
end
local function owned(id)
	local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
	if not fn then return false end
	local ok, n = pcall(fn, id, true)
	if ok and type(n) == "number" and n > 0 then return true end
	-- (worn: counted too, in case the count leaves out what you wear)
	local eq = (C_Item and C_Item.IsEquippedItem) or rawget(_G, "IsEquippedItem")
	local okE, worn = false, false
	if eq then okE, worn = pcall(eq, id) end
	return okE and worn == true
end
api.lootOwned = owned
-- 3.2.10 (user: "Add all three"): where an item you have is: "worn", "bags" or "bank"; nil when you do not have it. The
-- count without the bank has your bags and what you wear; only more with the bank: it is in the bank.
function api.lootOwnedWhere(id)
	if not api.lootOwned(id) then return nil end
	if api.gearWearing and api.gearWearing(id) then return "worn" end
	local fn = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
	if not fn then return "worn" end
	local ok, n = pcall(fn, id, false)
	if ok and type(n) == "number" and n > 0 then return "bags" end
	local okB, all = pcall(fn, id, true)
	if ok and okB and type(all) == "number" and all > 0 then return "bank" end
	return nil
end
-- the green check of an item you have; a red one: it is in your bank
function api.lootPaintOwned(tex, id)
	local bank = id and api.lootOwnedWhere(id) == "bank" or false
	tex:SetDesaturated(bank)
	if bank then tex:SetVertexColor(1, 0.25, 0.2) else tex:SetVertexColor(1, 1, 1) end
end

-- the instance you are in -----------------------------------------------------------------------------------------
-- 3.3.3 fix (user: "Dungeon card stopped working in shaper's terrace"): the game says "The Shaper's Terrace", the loot
-- data "Shaper's Terrace" (it was "The Shaper's Terrace" before): a "The" in front is left out
local function norm(s)
	if type(s) ~= "string" then return "" end
	return (s:lower():gsub("^the%s+", ""):gsub("[^%w]", ""))
end
-- every data instance that is this game instance (several: wings)
local function candidates(id, name)
	local d = data()
	if not d then return {} end
	local list = {}
	if type(id) == "number" then
		for key, e in pairs(d.instances) do if e.inst == id then list[#list + 1] = key end end
	end
	if #list == 0 and type(name) == "string" then
		local n = norm(name)
		for key, e in pairs(d.instances) do
			local en = norm(e.name)
			if en == n or norm(key) == n or (n ~= "" and en:find(n, 1, true) == 1) then list[#list + 1] = key end
		end
	end
	table.sort(list)
	return list
end
api.lootCandidates = candidates

local function killedIn(key)
	local e = data() and data().instances[key]
	if not e or not api.dungeonRunKilled then return 0 end
	local n = 0
	for _, b in ipairs(e.bosses) do if api.dungeonRunKilled(b.name, b.npc) then n = n + 1 end end
	return n
end
-- the data instance here (key, entry) or nil
function api.lootHere()
	local kind, name, id = (api.dungeonInstance or function() end)()
	if not kind then return nil end
	local list = candidates(id, name)
	if #list == 0 then return nil end
	local d = data()
	if #list == 1 then return list[1], d.instances[list[1]] end
	-- 3.2.6: the wing picked for this run (Blackrock Spire: LBRS or UBRS, DungeonPlus.lua)
	local runWing = api.dungeonRunWing and api.dungeonRunWing()
	if runWing then for _, key in ipairs(list) do if key == runWing then return key, d.instances[key], list end end end
	-- wings: a boss killed this run, else the wing picked on the card, else the first
	local best, most = nil, 0
	for _, key in ipairs(list) do
		local k = killedIn(key)
		if k > most then best, most = key, k end
	end
	local picked = ns.db and type(ns.db.lootWing) == "table" and ns.db.lootWing[tostring(id or name)]
	if not best and picked then for _, key in ipairs(list) do if key == picked then best = key end end end
	best = best or list[1]
	return best, d.instances[best], list
end
-- the card's name click: the next wing
function api.lootNextWing()
	local kind, name, id = (api.dungeonInstance or function() end)()
	if not kind then return end
	local key, _, list = api.lootHere()
	if not list then return end
	local nextKey = list[1]
	for i, k in ipairs(list) do if k == key then nextKey = list[i % #list + 1] end end
	ns.db.lootWing = type(ns.db.lootWing) == "table" and ns.db.lootWing or {}
	ns.db.lootWing[tostring(id or name)] = nextKey
	changed()
	if api.applyLayout then api.applyLayout() end
end
-- the boss in this instance with that NPC ID (for kills seen in the combat log)
-- 3.2.6 fix (user: Jed Runewatcher in UBRS not checked): wings share an instance ID (LBRS and UBRS), so the other wings
-- are searched too; a kill there turns the card to that wing
function api.lootBossByNpc(npc)
	local _, e, list = api.lootHere()
	if not (e and type(npc) == "number") then return nil end
	for _, b in ipairs(e.bosses) do if b.npc == npc then return b end end
	local d = data()
	for _, key in ipairs(list or {}) do
		local w = d.instances[key]
		if w and w ~= e then for _, b in ipairs(w.bosses) do if b.npc == npc then return b end end end
	end
	return nil
end
-- the drop chance of an item from a boss, in percent (AtlasLoot's numbers) or nil
-- 3.2.6 (user: "Loot journal fills"): drop, a boss's own chances when it has no NPC ID (Trash; LootForever.lua b.drop)
-- 3.3.3: drops counted on bosses our other data has too few kills of (2026-12-14): [NPC] = { kills, [item] = drops }
local COUNTED = {
	[255699] = { 187, [6641]=98, [6642]=80 }, -- Lordaeron Captain
	[249787] = { 32, [278221]=5,[278299]=4,[278300]=4,[278301]=1,[278302]=3,[278303]=6,[278304]=6,[278305]=4,[278306]=4,[278307]=3,
		[278309]=5,[278310]=4,[278311]=4,[278524]=2,[278538]=3,[279487]=3 }, -- Anara Chillwind
	[250070] = { 400, [278226]=41,[278227]=56,[278413]=44,[278414]=19,[278416]=35,[278417]=45,[278418]=53,[278419]=57,[278420]=46,
		[278421]=60,[278422]=25,[278424]=39,[278425]=66,[278426]=37,[278503]=16,[278508]=42,[278510]=56,[278514]=49 }, -- Old Gloomlurker
	[250075] = { 54, [278228]=5,[278428]=5,[278430]=6,[278431]=3,[278432]=3,[278433]=6,[278434]=5,[278435]=12,[278436]=1,[278438]=8,
		[278439]=6,[278440]=5,[278442]=8,[278504]=1,[278545]=4,[279491]=4,[279492]=12,[280206]=10 }, -- Gharalis the Abyssal
	[250076] = { 252, [278216]=35,[278217]=24,[278236]=29,[278237]=27,[278238]=25,[278239]=19,[278240]=35,[278247]=25,[278248]=17,
		[278250]=24,[278251]=17,[278253]=29,[278270]=24,[278271]=23,[278497]=13,[278511]=32,[279484]=28,[279485]=23,[279486]=38 }, -- Ancient of Decay
	[250077] = { 45, [278229]=9,[278445]=2,[278449]=11,[278450]=4,[278453]=8,[278474]=8,[278505]=1,[279028]=21,[279029]=23,[279030]=28 }, -- Kathris
	[257638] = { 50, [278219]=3,[278220]=4,[278272]=5,[278273]=4,[278274]=7,[278275]=6,[278277]=4,[278278]=7,[278280]=6,[278294]=4,
		[278295]=4,[278296]=7,[278297]=4,[278298]=6,[278537]=4,[278546]=9,[278547]=7 }, -- Sylvestris Dusksong
}
-- 3.3.3 (user: "Add drop % next to boss loot in tooltips."): an item our loot data has no chance for: counted from the
-- players' kills in GoldData.lua (drops / kills, 10 kills or more). Returns the chance or nil, and the kills
local seenMemo = {}
local function seenChance(npc, id)
	local own = type(npc) == "number" and COUNTED[npc]
	if own and own[id] then return math.floor(own[id] / own[1] * 1000 + 0.5) / 10, own[1] end
	local row = type(npc) == "number" and type(ns.goldMobs) == "table" and ns.goldMobs[npc]
	local kills = row and tonumber(row[7]) or 0
	if kills < 10 or type(row[8]) ~= "string" then return nil, kills end
	local t = seenMemo[npc]
	if not t then
		t = {}
		for i, n in row[8]:gmatch("(%d+):(%d+):%d+") do
			t[tonumber(i)] = math.min(100, math.floor(tonumber(n) / kills * 1000 + 0.5) / 10)
		end
		seenMemo[npc] = t
	end
	return t[id], kills
end
function api.lootDropChance(npc, id, drop)
	local d = data()
	local t = d and type(npc) == "number" and d.drop[npc]
	local c = t and t[id] or nil
	if c == nil and type(drop) == "table" then c = drop[id] end
	if c == nil then c = seenChance(npc, id) end
	return c
end
-- 3.3.3: the chance as text: "52%", "<1%" (never or almost never seen in 300 kills or more), "?" (not known)
function api.lootDropText(npc, id, drop)
	local c = api.lootDropChance(npc, id, drop)
	if type(c) == "number" and c > 0 then return ("%s%%"):format(c >= 10 and math.floor(c + 0.5) or c) end
	local _, kills = seenChance(npc, id)
	return (kills or 0) >= 300 and "<1%" or "?"
end

-- the classes that can wear a set (AtlasLoot's bit per class ID: 1 warrior, 2 paladin, 4 hunter, ...)
-- 3.2.6 (user: "Shadowcraft doesn't belong to druids."; "I see the Shadowcraft set with My class enabled as a druid."):
-- each item set's classes (class bits: 2 ^ (classID - 1)), facts used with permission; WoW Forever's client has no
-- "Classes:" line on the dungeon sets. Sets not listed are for any class.
local SET_CLASSES = {
	[181] = 128, [182] = 16, [183] = 256, [184] = 8, [185] = 1024, [186] = 4, [187] = 64, [188] = 2, [189] = 1,
	[201] = 128, [202] = 16, [203] = 256, [204] = 8, [205] = 1024, [206] = 4, [207] = 64, [208] = 2, [209] = 1,
	[210] = 128, [211] = 16, [212] = 256, [213] = 8, [214] = 1024, [215] = 4, [216] = 64, [217] = 2, [218] = 1,
	[281] = 1, [282] = 1, [301] = 64, [343] = 128, [344] = 16, [345] = 256, [346] = 256, [348] = 8, [361] = 4,
	[362] = 4, [381] = 1024, [382] = 1024, [383] = 1, [384] = 1, [386] = 64, [387] = 128, [388] = 128, [389] = 16,
	[390] = 16, [391] = 256, [392] = 256, [393] = 8, [394] = 8, [395] = 4, [396] = 4, [397] = 1024, [398] = 1024,
	[401] = 2, [402] = 2, [461] = 64, [474] = 1, [475] = 2, [476] = 64, [477] = 4, [478] = 8, [479] = 1024,
	[480] = 16, [481] = 256, [482] = 128, [493] = 1024, [494] = 1024, [495] = 1, [496] = 1, [497] = 8, [498] = 8,
	[499] = 256, [500] = 256, [501] = 64, [502] = 64, [503] = 128, [504] = 128, [505] = 2, [506] = 2, [507] = 16,
	[508] = 16, [509] = 4, [510] = 4, [511] = 1, [512] = 8, [513] = 1024, [514] = 16, [515] = 4, [516] = 2,
	[517] = 128, [518] = 256, [519] = 64, [521] = 1024, [522] = 8, [523] = 1, [524] = 8, [525] = 16, [526] = 128,
	[527] = 64, [528] = 2, [529] = 256, [530] = 4, [537] = 1, [538] = 64, [539] = 1024, [540] = 16, [541] = 256,
	[542] = 128, [543] = 4, [544] = 2, [545] = 1, [546] = 128, [547] = 256, [548] = 8, [549] = 16, [550] = 4,
	[551] = 1024, [2072] = 16, [2073] = 16, [2074] = 16, [2075] = 16, [2076] = 1024, [2077] = 1024, [2078] = 1024,
	[2079] = 1024, [2080] = 1024, [2081] = 1024, [2082] = 2, [2083] = 2, [2084] = 2, [2085] = 2, [2086] = 2,
	[2087] = 2, [2088] = 64, [2089] = 64, [2090] = 64, [2091] = 64, [2092] = 64, [2093] = 64, [2094] = 64,
	[2095] = 64, [2096] = 64, [2097] = 64,
}
-- 3.2.6 (user: "Add the sets"): the classes of the sets LootForever.lua adds (one-class sets only)
do
	local d = data()
	for sid, bits in pairs(d and d.setClasses or {}) do if not SET_CLASSES[sid] then SET_CLASSES[sid] = bits end end
end
api.lootSetClasses = SET_CLASSES -- (tests)

-- 3.2.6 (user: the data compare, "6"): our own pre-raid best-in-slot lists (LootForever.lua D.bis), for when
-- no guide list is there. Your spec: the talent tree with the most points (counted from GetTalentInfo's ranks,
-- so it works in every language); a druid's Feral tree is "Feral DPS".
local TREES = {
	WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
	HUNTER = { "Beast Mastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
	PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
	MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
	DRUID = { "Balance", "Feral DPS", "Restoration" },
}
local BIS_SLOT = { [1] = "head", [2] = "neck", [3] = "shoulder", [15] = "back", [5] = "chest", [9] = "wrist",
	[10] = "hands", [6] = "waist", [7] = "legs", [8] = "feet", [11] = "finger1", [12] = "finger2", [13] = "trinket1",
	[14] = "trinket2", [16] = "weapon", [17] = "offhand", [18] = "ranged" }
local function treePoints(tab)
	local n, total = 0, 0
	local okN, count = pcall(GetNumTalents, tab)
	if okN and type(count) == "number" and not isSecret(count) then n = count end
	for i = 1, n do
		local ok, _, _, _, _, rank = pcall(GetTalentInfo, tab, i)
		if ok and type(rank) == "number" and not isSecret(rank) then total = total + rank end
	end
	return total
end
-- 3.3.2 (user: "\"your talents\" didn't work for this warlock. It should know he is affli"): WoW Forever keeps talents in
-- the trait system, where GetTalentInfo has nothing: count the points of each talent (TalentBuilds.lua: the node IDs, and
-- where each tree ends). Returns the tree, and true when the talents could be read. Kept for 5 seconds, or until they
-- change: every list asks for the spec.
local traitMemo = {}
local function traitTree(class)
	local B = ns.talentBuilds and ns.talentBuilds[class]
	if not (B and B.trees and C_Traits and C_Traits.GetNodeInfo and C_ClassTalents and C_ClassTalents.GetActiveConfigID) then return nil, false end
	local now = GetTime and GetTime() or 0
	if traitMemo.class == class and now - traitMemo.at < 5 and now >= traitMemo.at then return traitMemo.tree, true end
	local ok, config = pcall(C_ClassTalents.GetActiveConfigID)
	if not ok or not config or isSecret(config) then return nil, false end
	local best, pick, from, read = 0, nil, 1, false
	for tree, last in ipairs(B.trees) do
		local total = 0
		for i = from, last do
			local okN, info = pcall(C_Traits.GetNodeInfo, config, B.talents[i][1])
			local n = okN and type(info) == "table" and info.ID ~= 0 and info.ranksPurchased
			if type(n) == "number" and not isSecret(n) then read, total = true, total + n end
		end
		if total > best then best, pick = total, tree end
		from = last + 1
	end
	if not read then return nil, false end
	traitMemo.class, traitMemo.at, traitMemo.tree = class, now, pick
	return pick, true
end
api.lootTalentsForget = function() traitMemo.class = nil end
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", api.lootTalentsForget)
end
-- your class ("DRUID") and the talent tree with the most points (1-3; nil: no talent points yet)
function api.ourTalentTree()
	local ok, _, class = pcall(UnitClass, "player")
	if not ok or type(class) ~= "string" or isSecret(class) then return nil end
	local tree, read = traitTree(class)
	if read then return class, tree end
	if not (GetNumTalents and GetTalentInfo) then return class, nil end
	local best, pick = 0, nil
	for tab = 1, 3 do
		local p = treePoints(tab)
		if p > best then best, pick = p, tab end
	end
	return class, pick
end
-- 3.2.6: the druid spec order (From Talents, Balance, Resto, Feral DPS, Feral Tank).
-- 3.2.8 (user: "Make it so in the spec dropdown you can select more than one at a time. Replace the "Feral Both" with
-- this feature"): a spec of more than one list is named "A + B" (the parts in dropdown order). Its lists are the
-- parts' lists together, made when first used: pre-raid: every part's picks first, then the rest; level 60: the
-- parts take turns (A 1, B 1, A 2, ...). The old "Feral Both" is "Feral DPS + Feral Tank".
local SPEC_ORDER = { DRUID = { "Balance", "Restoration", "Feral DPS", "Feral Tank" } }
local COMBO_SEP = " + "
local OLD_NAMES = { ["Feral Both"] = "Feral DPS + Feral Tank" }
local function comboParts(name)
	if type(name) ~= "string" or not name:find(COMBO_SEP, 1, true) then return nil end
	local out = {}
	for part in (name .. COMBO_SEP):gmatch("(.-)" .. COMBO_SEP:gsub("%+", "%%+")) do out[#out + 1] = part end
	return #out > 1 and out or nil
end
api.ourBisComboParts = comboParts
local function mergeLists(src, parts, pre)
	local lists = {}
	for i, nm in ipairs(parts) do
		if type(src[nm]) ~= "table" then return nil end
		lists[i] = src[nm]
	end
	local out, slots = {}, {}
	for _, L in ipairs(lists) do for k in pairs(L) do slots[k] = true end end
	for k in pairs(slots) do
		local ls = {}
		for i, L in ipairs(lists) do ls[i] = type(L[k]) == "table" and L[k] or {} end
		local list, seen = {}, {}
		local function add(x)
			local i = x < 0 and -x or x
			if seen[i] then return end
			seen[i] = true
			list[#list + 1] = x
		end
		if pre then
			for _, l in ipairs(ls) do for _, x in ipairs(l) do if x < 0 then add(x) end end end
			for _, l in ipairs(ls) do for _, x in ipairs(l) do if x > 0 then add(x) end end end
		else
			local most = 0
			for _, l in ipairs(ls) do if #l > most then most = #l end end
			for i = 1, most do for _, l in ipairs(ls) do if l[i] then add(l[i]) end end end
		end
		out[k] = list
	end
	return out
end
-- 3.2.8 (user: "add a dropdown in gearfinder to choose where you source BIS from; wowhead or icyveins"): the guide
-- whose lists the Gear Finder, the tooltips and "Loot you want" use (db.gearBisSource; BisGuides.lua). A spec the
-- guide has no list for (Shockadin on Wowhead) keeps our own lists.
-- 3.2.10 (user: "Include wowtbc.gg as a new source."; "Put wowtbc.gg above Icy Veins"): three sources. (User: "Add a
-- dropdown beside the source dropdown, which will choose which phase/level/bislist is shown. The dropdown options should
-- reflect the source's data"): each source has one or more lists (ns.bisGuideLists: "Current BiS", "Pre Raid",
-- "T1"; 3.3.3, user: "only include max level lists"); db.gearBisList[source] is the list picked, else its first. api.bisGuide() is the list's key, which
-- every lookup (ns.bisGuides, Ranks, Enchants, Suffixes) uses; api.bisGuideNames[list key] is its source's name.
-- 3.3.3 (user: "Yes, add all sets. For specs that have no wowsim list, state "<NYI>" next to it on the dropdown"; "Get
-- rid of the icy-veins source now entirely"): WoWSims has only sets: a spec's menu is its sets, the first one is used
-- when none is picked
api.bisGuideOrder = { "wowhead", "wowtbc", "wowsims" }
local SOURCE_NAMES = { wowhead = "Wowhead", wowtbc = "wowtbc.gg", wowsims = "WoWSims" }
local SETS_ONLY = { wowsims = true }
local sourceOfList = {}
api.bisGuideNames = setmetatable({}, { __index = function(_, k)
	return SOURCE_NAMES[k] or SOURCE_NAMES[sourceOfList[k]] or tostring(k)
end })
local function listsOf(src)
	local l = ns.bisGuideLists and ns.bisGuideLists[src]
	if type(l) ~= "table" or #l == 0 then l = { { src, "BiS" } } end -- (an older BisGuides.lua: one list per source)
	for _, e in ipairs(l) do sourceOfList[e[1]] = src end
	return l
end
-- 3.3.3 (user: "Make sure you add the different types of BIS list options, see picture for example of feral dps having
-- many options"): the sets a guide shows for your spec ("True BiS", "Alternative BiS"; ns.bisGuideSets) are lists too,
-- after the source's own. Key: "wowhead#DRUID#Feral DPS#True BiS". A spec of more than one has none.
local function setKey(src, class, spec, label) return src .. "#" .. class .. "#" .. spec .. "#" .. label end
local function setsOf(src, class, spec)
	local t = ns.bisGuideSets and ns.bisGuideSets[src]
	t = t and class and spec and t[class]
	return t and t[spec] or nil
end
local function plain(s) return (s:lower():gsub("%W", "")) end
-- has a source no list at all for your spec ("<NYI>" in the menu)?
function api.bisGuideMissing(src)
	if not (SETS_ONLY[src] and ns.bisGuides and api.ourBisSpec) then return false end
	local class, spec = api.ourBisSpec()
	if not (class and spec) then return false end
	local g = ns.bisGuides[listsOf(src)[1][1]]
	return not (g and g[class] and g[class][spec])
end
function api.bisGuideLists(src) -- { { list key, label } }, in menu order
	local own = listsOf(src)
	local class, spec
	if api.ourBisSpec then class, spec = api.ourBisSpec() end
	local sets = setsOf(src, class, spec)
	if api.bisGuideMissing(src) then return { { own[1][1], "<NYI>" } } end
	if not sets then return own end
	local out, names = {}, {}
	for _, e in ipairs(SETS_ONLY[src] and {} or own) do out[#out + 1] = e; names[plain(e[2])] = true end
	for _, s in ipairs(sets) do
		out[#out + 1] = { setKey(src, class, spec, s[1]), names[plain(s[1])] and s[1] .. " (set)" or s[1] }
	end
	return out
end
-- a set's list, made once: the set's items are the best in slot, the other items of the source's list (a set from before
-- the raids: of its pre-raid list) are the alternatives. All other specs keep the source's first list.
local function copied(t) local o = {}; for k, v in pairs(t or {}) do o[k] = v end; return o end
local function makeSet(key, src, class, spec, set)
	local G, K = ns.bisGuides, ns.bisGuideRanks
	if not G or G[key] then return end
	local first = listsOf(src)[1][1]
	local from = set[2] and G[src .. "_pre"] and src .. "_pre" or first
	if not (G[from] and G[from][class] and G[from][class][spec]) then from = first end
	local base = G[from] and G[from][class] and G[from][class][spec] or {}
	local words = K and K[from] and K[from][class] and K[from][class][spec] or {}
	local slots, ranks = {}, {}
	for slot, list in pairs(base) do
		slots[slot] = {}
		for _, x in ipairs(list) do slots[slot][#slots[slot] + 1] = math.abs(x) end
	end
	for _, list in pairs(slots) do
		for _, id in ipairs(list) do
			local w = words[id]
			ranks[id] = api.bisGuideBisWord(w) and "Option" or w
		end
	end
	for slot, picks in pairs(set) do
		if type(slot) == "string" then
			local list, seen = {}, {}
			-- (WoWSims: its own name for the set, as "Default" does not mean the best)
			for _, id in ipairs(picks) do list[#list + 1] = -id; seen[id] = true; ranks[id] = SETS_ONLY[src] and set[1] or "BiS" end
			for _, id in ipairs(slots[slot] or {}) do if not seen[id] then list[#list + 1] = id end end
			slots[slot] = list
		end
	end
	local g = copied(G[first])
	g[class] = copied(g[class])
	g[class][spec] = slots
	G[key] = g
	if K then
		local k = copied(K[first])
		k[class] = copied(k[class])
		k[class][spec] = ranks
		K[key] = k
	end
	for _, t in ipairs({ ns.bisGuideEnchants or false, ns.bisGuideSuffixes or false }) do
		if t then t[key] = t[first] end
	end
	if type(set[3]) == "table" and ns.bisGuideEnchants then -- (the set's own enchants)
		local e = {}
		for slot, refs in pairs(set[3]) do
			e[slot] = {}
			for i, r in ipairs(refs) do e[slot][i] = { r, set[1] } end
		end
		ns.bisGuideEnchants[key] = { [class] = { [spec] = e } }
	end
	sourceOfList[key] = src
end
function api.bisGuideSource()
	local s = ns.db and ns.db.gearBisSource
	if not SOURCE_NAMES[s] then s = "wowhead" end
	return s
end
function api.bisGuide()
	local src = api.bisGuideSource()
	local lists = listsOf(src)
	local want = ns.db and type(ns.db.gearBisList) == "table" and ns.db.gearBisList[src]
	if SETS_ONLY[src] then
		local class, spec
		if api.ourBisSpec then class, spec = api.ourBisSpec() end
		local sets = setsOf(src, class, spec)
		if not sets then return lists[1][1] end
		local pick = sets[1]
		for _, s in ipairs(sets) do if setKey(src, class, spec, s[1]) == want then pick = s end end
		local key = setKey(src, class, spec, pick[1])
		makeSet(key, src, class, spec, pick)
		return key
	end
	for _, e in ipairs(lists) do if e[1] == want then return want end end
	if type(want) == "string" and want:find("#", 1, true) and api.ourBisSpec then
		local class, spec = api.ourBisSpec()
		for _, s in ipairs(setsOf(src, class, spec) or {}) do
			if setKey(src, class, spec, s[1]) == want then
				makeSet(want, src, class, spec, s)
				return want
			end
		end
	end
	return lists[1][1]
end
-- the picked list's label ("Pre Raid")
function api.bisGuideListName()
	local key = api.bisGuide()
	for _, e in ipairs(api.bisGuideLists(api.bisGuideSource())) do if e[1] == key then return e[2] end end
	return ""
end
local function guideSpec(class, spec)
	local g = ns.bisGuides and ns.bisGuides[api.bisGuide()]
	local t = g and class and spec and g[class] and g[class][spec]
	return type(t) == "table" and t or nil
end
api.bisGuideSpec = guideSpec
-- 3.2.8 (user: "Instead of just "BIS", can you write "Offensive BIS" for example. Or "Good" instead of alternative. Match
-- how the guides do it."): the chosen guide's own word for an item of a spec ("Offensive BiS", "Good"), or nil. A spec
-- of more than one: the first part that has a word; the other faction's twin counts.
local function rankIn(guide, class, spec, id)
	local R = ns.bisGuideRanks and ns.bisGuideRanks[guide]
	R = R and class and R[class]
	if not (R and spec and type(id) == "number") then return nil end
	local twin = api.lootFactionTwin and api.lootFactionTwin(id)
	for _, p in ipairs(comboParts(spec) or { spec }) do
		local t = R[p]
		local w = t and (t[id] or (twin and t[twin]))
		if w then return w end
	end
	return nil
end
function api.bisGuideRank(class, spec, id) return rankIn(api.bisGuide(), class, spec, id) end
-- 3.2.8 (user: "fix the bis enchants too"; "Add the classifying text for each enchant, example "Defensive",
-- "Offensive", "Utility", "AoE""): the chosen guide's enchants for a slot of your spec: { { ref, label } }, ref > 0 an
-- item (an arcanum, a scroll), < 0 an enchanting spell; nil: none. Slot names: head ... feet, weapon, offhand, ranged.
function api.bisGuideEnchants(slotName)
	local E = ns.bisGuideEnchants and ns.bisGuideEnchants[api.bisGuide()]
	local class, spec = api.ourBisSpec()
	E = E and class and E[class]
	if not (E and spec and slotName) then return nil end
	local out, seen = {}, {}
	for _, p in ipairs(comboParts(spec) or { spec }) do
		for _, x in ipairs(E[p] and E[p][slotName] or {}) do
			if not seen[x[1]] then seen[x[1]] = true; out[#out + 1] = x end
		end
	end
	return #out > 0 and out or nil
end
-- 3.2.10 (user: "Use [the] enchant recommendations for our enchant list"): the recommended enchant of a slot for your
-- spec (or the class the Gear Finder views): { enchant ID, spell }, or nil. Slot names as bisGuideEnchants.
function api.enchantPick(slotName)
	local class, spec = api.ourBisSpec()
	local P = ns.enchantPicks and class and ns.enchantPicks[class]
	if not (P and spec and slotName) then return nil end
	for _, part in ipairs(comboParts(spec) or { spec }) do
		local p = P[part] and P[part][slotName]
		if p then return p end
	end
	return nil
end
-- 3.2.8 (user: "multiple items can be in the bis list portion if the guide has multiple BIS, for example "BIS vs
-- Undead""): is the guide's word a best in slot word? ("BiS vs Undead", "Offensive BiS": yes; "Near BiS",
-- "Alternative BiS", "Pre-Raid BiS": no)
local function bisWord(w)
	return type(w) == "string" and w:find("BiS", 1, true) ~= nil and not w:find("^Near") and not w:find("^Alternative")
		and not w:find("^Pre%-Raid")
end
api.bisGuideBisWord = bisWord
function api.bisGuideIsBis(class, spec, id) return bisWord(api.bisGuideRank(class, spec, id)) end
-- the word for your spec (or the class the Gear Finder views)
function api.ourBisRank(id)
	local class, spec = api.ourBisSpec()
	return api.bisGuideRank(class, spec, id)
end
-- 3.2.8 (user: "Our gearfinder should show gear suffixes"): the random suffix the chosen guide names for an item of your
-- spec ("of Shadow Wrath"), or nil; and the item's link with that suffix (its bonus ID), for the tooltip
function api.ourBisSuffix(id)
	local S = ns.bisGuideSuffixes and ns.bisGuideSuffixes[api.bisGuide()]
	local class, spec = api.ourBisSpec()
	S = S and class and S[class]
	if not (S and spec and type(id) == "number") then return nil end
	for _, p in ipairs(comboParts(spec) or { spec }) do
		local w = S[p] and S[p][id]
		if w then return w end
	end
	return nil
end
function api.lootSuffixLink(id, sfx)
	local b = sfx and ns.bisSuffixBonus and ns.bisSuffixBonus[sfx]
	if b then return ("item:%d::::::::::::1:%d"):format(id, b) end
	return "item:" .. tostring(id)
end
local function guideName(slot)
	if slot == 11 or slot == 12 then return "finger" end
	if slot == 13 or slot == 14 then return "trinket" end
	return BIS_SLOT[slot]
end
-- make the lists of spec "A + B" of class (once)
local function ensureCombo(class, name)
	local parts = comboParts(name)
	if not (class and parts) then return end
	local d = data()
	local srcs = { { d and type(d.bis) == "table" and d.bis[class], true } }
	for _, g in pairs(ns.bisGuides or {}) do srcs[#srcs + 1] = { g[class], true } end
	for _, src in ipairs(srcs) do
		local t = src[1]
		if type(t) == "table" and t[name] == nil then t[name] = mergeLists(t, parts, src[2]) or false end
	end
end
-- your class's list name and your spec's: "DRUID", "Balance" (nil spec: no talent points yet)
-- 3.2.6 (user: "Add a dropdown in the gear finder tab for you to choose a spec."): the specs our lists have for your
-- class (the talent trees first, then others such as Feral Tank)
function api.ourBisSpecs()
	local ok, _, class = pcall(UnitClass, "player")
	if not ok or type(class) ~= "string" or isSecret(class) then return {} end
	return api.ourBisSpecsOf(class)
end
-- the specs our lists have for any class ("PALADIN"), in the same order
function api.ourBisSpecsOf(class)
	local out, seen = {}, {}
	local function add(name) if name and not seen[name] then seen[name] = true; out[#out + 1] = name end end
	for _, name in ipairs(SPEC_ORDER[class] or TREES[class] or {}) do add(name) end
	local more = {}
	local d = data()
	for _, src in ipairs({ d and type(d.bis) == "table" and d.bis[class] }) do
		for name in pairs(src or {}) do
			if not seen[name] and not comboParts(name) and name ~= "Feral Both" then more[#more + 1] = name; seen[name] = true end
		end
	end
	table.sort(more)
	for _, name in ipairs(more) do out[#out + 1] = name end
	return out
end
-- a spec name for class, checked: one of its specs, or "A + B" of its specs (put in dropdown order); else nil
function api.ourBisSpecValid(class, want)
	if type(want) ~= "string" then return nil end
	want = OLD_NAMES[want] or want
	local order = {}
	for i, name in ipairs(api.ourBisSpecsOf(class)) do order[name] = i end
	local parts = comboParts(want)
	if not parts then return order[want] and want or nil end
	local picked, seen = {}, {}
	for _, p in ipairs(parts) do
		if not order[p] then return nil end
		if not seen[p] then seen[p] = true; picked[#picked + 1] = p end
	end
	table.sort(picked, function(x, y) return order[x] < order[y] end)
	if #picked == 1 then return picked[1] end
	return table.concat(picked, COMBO_SEP)
end
-- the spec you picked (db.lootSpec), when your class has it; nil: from your talents
function api.ourBisSpecPicked()
	local ok, _, class = pcall(UnitClass, "player")
	if not ok or type(class) ~= "string" or isSecret(class) then return nil end
	return api.ourBisSpecValid(class, ns.db and ns.db.lootSpec)
end
-- the specs of a picked name: { "Feral DPS", "Feral Tank" } (one spec: { name }; nil: none)
function api.ourBisSpecParts(name)
	if type(name) ~= "string" then return nil end
	return comboParts(name) or { name }
end
-- a spec name with one spec added or taken away (nil: none left)
function api.ourBisSpecToggle(class, current, name)
	local parts, out, had = api.ourBisSpecParts(current) or {}, {}, false
	for _, p in ipairs(parts) do if p == name then had = true else out[#out + 1] = p end end
	if not had then out[#out + 1] = name end
	if #out == 0 then return nil end
	return api.ourBisSpecValid(class, table.concat(out, COMBO_SEP))
end
-- 3.2.8 (user: "Add a dropdown in the gear finder of other classes, to view their BIS list, and alternatives"): the
-- class the Gear Finder shows (db.lootClass; nil: yours) and its spec (db.lootViewSpec[class]; first spec when none).
-- Only while the Gear Finder builds its lists (api.gearWithView): tooltips and "Loot you want" stay yours.
local CLASS_NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
api.lootClassOrder = { "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }
function api.lootClassName(class)
	local loc = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
	local n = type(loc) == "table" and loc[class]
	return type(n) == "string" and not isSecret(n) and n or CLASS_NAMES[class] or tostring(class)
end
function api.gearViewClass()
	local want = ns.db and ns.db.lootClass
	if type(want) ~= "string" or not TREES[want] then return nil end
	local ok, _, mine = pcall(UnitClass, "player")
	if ok and type(mine) == "string" and not isSecret(mine) and mine == want then return nil end
	return want
end
function api.gearViewSpec(class)
	local t = ns.db and type(ns.db.lootViewSpec) == "table" and ns.db.lootViewSpec[class]
	return api.ourBisSpecValid(class, t) or api.ourBisSpecsOf(class)[1]
end
local viewing -- the class viewed, while the Gear Finder builds its lists
-- 3.2.8 (user: "I want the level dropdown to show Current Level or Level 60"): db.lootLevel60: the Gear Finder's lists
-- are the level-60 ones (only while it builds them: tooltips and "Loot you want" stay at your level)
local forced60 = false
function api.gearViewing() return viewing end
function api.gearAt60() return forced60 or viewing ~= nil end
-- should the Gear Finder build its lists in a view (another class, or Level 60), and is it not in one yet?
function api.gearScopeWanted()
	if viewing or forced60 then return false end
	return api.gearViewClass() ~= nil or (ns.db and ns.db.lootLevel60 == true) or false
end
function api.gearWithView(fn, ...)
	if not api.gearScopeWanted() then return fn(...) end
	viewing, forced60 = api.gearViewClass(), ns.db and ns.db.lootLevel60 == true or false
	local res = (function(...) return { n = select("#", ...), ... } end)(pcall(fn, ...))
	viewing, forced60 = nil, false
	if not res[1] then error(res[2], 0) end
	return (unpack or table.unpack)(res, 2, res.n)
end
function api.ourBisSpec()
	if viewing then
		local v = api.gearViewSpec(viewing)
		ensureCombo(viewing, v)
		return viewing, v
	end
	local class, tab = api.ourTalentTree()
	if not class then return nil end
	local picked = api.ourBisSpecPicked()
	if picked then
		ensureCombo(class, picked)
		return class, picked
	end
	return class, tab and TREES[class] and TREES[class][tab] or nil
end
-- (3.3.3, user: "remove the specbistooltip integration": its level-60 lists, BisData.lua, are gone; the guides' lists
-- are used at every level)
local function atMax()
	if viewing or forced60 then return true end -- (another class, or Level 60 picked: the level-60 lists)
	local ok, lv = pcall(UnitLevel, "player")
	return ok and type(lv) == "number" and not isSecret(lv) and lv >= 60
end
-- your spec's list for an inventory slot: { item IDs, the best first }, or nil (no list); the second value says which
-- list ("level-60 list", "pre-raid list")
function api.ourBisFor(slot)
	do
		local class, spec = api.ourBisSpec()
		local g = guideSpec(class, spec)
		local list = g and g[guideName(slot)]
		if type(list) == "table" then
			local out = {}
			for _, id in ipairs(list) do if id < 0 then out[#out + 1] = -id end end
			for _, id in ipairs(list) do
				if id > 0 and api.bisGuideIsBis(class, spec, id) then out[#out + 1] = id end
			end
			if #out > 0 then return out, api.bisGuideNames[api.bisGuide()] .. " list" end
		end
	end
	local d = data()
	local name = BIS_SLOT[slot]
	if not (d and type(d.bis) == "table" and name) then return nil end
	local class, spec = api.ourBisSpec()
	local list = class and spec and d.bis[class] and d.bis[class][spec] and d.bis[class][spec][name]
	if type(list) ~= "table" then return nil end
	-- (the picks first: Feral Both has two)
	local out, picks = {}, {}
	for _, id in ipairs(list) do
		if id < 0 then picks[#picks + 1] = -id else out[#out + 1] = id end
	end
	for i = #picks, 1, -1 do table.insert(out, 1, picks[i]) end
	return out, "pre-raid list"
end
-- 3.2.6 (user: "Our gearfinder should show some preraid alternatives for each piece."): your spec's pre-raid list for a
-- slot at any level (both ring or trinket slots together): { item IDs, the pick first }, or nil
-- (also api.ourPreRaidTiers: the picks and the rest apart)
function api.ourPreRaidTiers(slot)
	local d = data()
	local class, spec = api.ourBisSpec()
	local s = d and type(d.bis) == "table" and class and spec and d.bis[class] and d.bis[class][spec]
	local g = guideSpec(class, spec)
	if not (s or g) then return nil end
	local names = { BIS_SLOT[slot] }
	if slot == 11 or slot == 12 then names = { "finger1", "finger2" } end
	if slot == 13 or slot == 14 then names = { "trinket1", "trinket2" } end
	local picks, rest, seen = {}, {}, {}
	-- (3.2.8: with a guide, its best in slot are the picks and its other items come first; then our own pre-raid list,
	-- all of it as alternatives)
	local gl = g and g[guideName(slot)]
	if type(gl) == "table" then
		-- (the guide's own picks first, then the other items it calls best in slot, "BiS vs Undead")
		for _, id in ipairs(gl) do
			if id < 0 and not seen[-id] then seen[-id] = true; picks[#picks + 1] = -id end
		end
		for _, id in ipairs(gl) do
			if id > 0 and not seen[id] then
				seen[id] = true
				if api.bisGuideIsBis(class, spec, id) then picks[#picks + 1] = id else rest[#rest + 1] = id end
			end
		end
		-- 3.2.10 (user: "remove our pre-raid list and our own enchant list suggestions. List our source's choices
		-- only."): with a guide's list, only its items (our own pre-raid list is not added)
		return picks, rest
	end
	if not s then return nil end
	for _, nm in ipairs(names) do
		for _, id in ipairs(type(s[nm]) == "table" and s[nm] or {}) do
			local x = id < 0 and -id or id
			if not seen[x] then
				seen[x] = true
				if id < 0 then picks[#picks + 1] = x else rest[#rest + 1] = x end
			end
		end
	end
	return picks, rest
end
function api.ourPreRaidFor(slot)
	local picks, rest = api.ourPreRaidTiers(slot)
	if not picks then return nil end
	local out = {}
	for _, x in ipairs(picks) do out[#out + 1] = x end
	for _, x in ipairs(rest) do out[#out + 1] = x end
	return #out > 0 and out or nil
end
-- (user: "The dungeon card Loot you want should only show BIS for your character's chosen specialization, bis
-- alternatives for that spec, or favorited items."): an item's place on your spec's lists: "bis" (level 60: the
-- level-60 list; else the pre-raid pick), "alt" (the rest of the pre-raid list; at 60 its pick too), or nil
local tierOf, tierKey = {}, nil
function api.ourListTier(id)
	local d = data()
	local class, spec = api.ourBisSpec()
	if not (class and spec) then return nil end
	local max = atMax()
	local key = class .. spec .. tostring(max) .. api.bisGuide()
	if key ~= tierKey then
		tierOf, tierKey = {}, key
		local g = guideSpec(class, spec)
		for _, list in pairs(g or {}) do
			for _, x in ipairs(list) do
				tierOf[x < 0 and -x or x] = (x < 0 or api.bisGuideIsBis(class, spec, x)) and "bis" or tierOf[x] or "alt"
			end
		end
		-- (3.2.10: a spec the guide has a list for: only the guide's items)
		local pre = not g and d and type(d.bis) == "table" and d.bis[class] and d.bis[class][spec]
		for _, list in pairs(pre or {}) do
			for _, x in ipairs(list) do
				local i = x < 0 and -x or x
				if not tierOf[i] then tierOf[i] = (x < 0 and not g) and "bis" or "alt" end
			end
		end
	end
	-- (an item of your side whose twin is on the list: the same place)
	if tierOf[id] then return tierOf[id] end
	local twin = api.lootFactionTwin and api.lootFactionTwin(id)
	return twin and tierOf[twin] or nil
end
-- is the item your spec's best-in-slot pick (any slot)?
local bisPicks, bisKey = {}, nil
function api.ourBisPick(id)
	local d = data()
	local class, spec = api.ourBisSpec()
	local g = guideSpec(class, spec)
	if not (class and spec and (g or (d and type(d.bis) == "table" and d.bis[class] and d.bis[class][spec]))) then return false end
	local max = atMax()
	local key = class .. spec .. tostring(max) .. api.bisGuide()
	if key ~= bisKey then
		bisPicks, bisKey = {}, key
		if g then
			for _, list in pairs(g) do
				for _, x in ipairs(list) do
					if x < 0 then bisPicks[-x] = true elseif api.bisGuideIsBis(class, spec, x) then bisPicks[x] = true end
				end
			end
		else
			for _, list in pairs(d.bis[class][spec]) do
				for _, x in ipairs(list) do if x < 0 then bisPicks[-x] = true end end
			end
		end
	end
	return bisPicks[id] == true
end
-- each set item's class bits
local itemSetBits = {}
do
	local d = data()
	for _, list in ipairs({ d and d.sets or {}, d and d.pvpSets or {} }) do
		for sid, items in pairs(list) do
			local bits = SET_CLASSES[sid]
			if bits then for _, id in ipairs(items) do if type(id) == "number" then itemSetBits[id] = bits end end end
		end
	end
end
local function hasBit(bits, classID) return math.floor(bits / 2 ^ (classID - 1)) % 2 == 1 end
-- 3.2.6 (user: "Shadowcraft doesn't belong to druids."): the classes an item is for, from its tooltip's "Classes:"
-- line (the game's ITEM_CLASSES_ALLOWED and class names, so other languages work): { [classID] = true }, false (any
-- class), or nil (its data is not here yet)
local itemClasses = {}
local function classesOf(id)
	if type(id) ~= "number" then return false end
	if itemClasses[id] ~= nil then return itemClasses[id] end
	-- 3.2.6 (user: "Yes, add both"): the game's item data first (ItemClasses.lua): right at once, also for an item the
	-- game has not loaded yet
	local bits = ns.itemClassBits and ns.itemClassBits[id]
	if type(bits) == "number" then
		local out = {}
		for cid = 1, 12 do if hasBit(bits, cid) then out[cid] = true end end
		itemClasses[id] = next(out) and out or false
		return itemClasses[id]
	end
	local fn = C_TooltipInfo and C_TooltipInfo.GetItemByID
	if not (fn and GetClassInfo) then itemClasses[id] = false; return false end
	local ok, tip = pcall(fn, id)
	if not ok or type(tip) ~= "table" or type(tip.lines) ~= "table" or #tip.lines < 2 then return nil end
	local fmt = type(rawget(_G, "ITEM_CLASSES_ALLOWED")) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
	local pat = "^" .. fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
	for _, l in ipairs(tip.lines) do
		local t = type(l) == "table" and l.leftText
		local list = type(t) == "string" and not isSecret(t) and t:match(pat)
		if list then
			local out = {}
			for i = 1, (GetNumClasses and GetNumClasses() or 12) do
				local okC, name, _, cid = pcall(GetClassInfo, i)
				if okC and type(name) == "string" and type(cid) == "number" and list:find(name, 1, true) then out[cid] = true end
			end
			itemClasses[id] = next(out) and out or false
			return itemClasses[id]
		end
	end
	itemClasses[id] = false
	return false
end
api.lootItemClasses = classesOf -- (tests)
-- 3.2.10 (user: "If an item is unique, only suggest it once. For example persuader on fury warriors."): is the item
-- "Unique" or "Unique-Equipped"? The game's item tooltip; false when it does not say so (or cannot be read yet)
local uniq = {}
function api.lootItemUnique(id)
	if type(id) ~= "number" then return false end
	if uniq[id] ~= nil then return uniq[id] end
	local fn = C_TooltipInfo and C_TooltipInfo.GetItemByID
	if not fn then uniq[id] = false; return false end
	local ok, tip = pcall(fn, id)
	if not ok or type(tip) ~= "table" or type(tip.lines) ~= "table" or #tip.lines < 2 then return false end
	local u = type(rawget(_G, "ITEM_UNIQUE")) == "string" and ITEM_UNIQUE or "Unique"
	local ue = type(rawget(_G, "ITEM_UNIQUE_EQUIPPABLE")) == "string" and ITEM_UNIQUE_EQUIPPABLE or "Unique-Equipped"
	for i = 2, math.min(#tip.lines, 6) do
		local t = type(tip.lines[i]) == "table" and tip.lines[i].leftText
		if type(t) == "string" and not isSecret(t) and (t == u or t:sub(1, #ue) == ue) then uniq[id] = true; return true end
	end
	uniq[id] = false
	return false
end
function api.lootSetForMe(set, sid)
	if type(set) ~= "table" then return true end
	local _, _, classID = UnitClass("player")
	if type(classID) ~= "number" or isSecret(classID) then return true end
	local c = tonumber(set.c)
	if c and c ~= 0 then
		local bit = 2 ^ (classID - 1)
		return math.floor(c / bit) % 2 == 1
	end
	-- no class bits in the data: the first item's "Classes:" line
	if sid and SET_CLASSES[sid] then return hasBit(SET_CLASSES[sid], classID) end
	local first = set[1]
	if itemSetBits[first] then return hasBit(itemSetBits[first], classID) end
	local cl = classesOf(first)
	if type(cl) == "table" then return cl[classID] == true end
	return true
end
-- an item of a set for some classes only: yours (true), not yours (false), or nil (no such set)
function api.lootItemSetForMe(id)
	local bits = itemSetBits[id]
	if not bits then return nil end
	local _, _, classID = UnitClass("player")
	if type(classID) ~= "number" or isSecret(classID) then return nil end
	return hasBit(bits, classID)
end

-- events: item info came in
local f = CreateFrame("Frame")
pcall(f.RegisterEvent, f, "GET_ITEM_INFO_RECEIVED")
f:SetScript("OnEvent", function(_, _, id, success)
	if type(id) == "number" and asked[id] then
		if success == false then missing[id] = true end
		changed()
	end
end)
