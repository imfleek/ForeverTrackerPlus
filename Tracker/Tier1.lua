-- 3.3.9 (user: "Take all"): the Tier 1 set. A raid boss drops a Corrupted token; Loren Ravenlock on Mount Hyjal takes it
-- with items from a dungeon and gives the piece for your class. Quest and item IDs are facts of the game (the hand-in
-- items checked on Wowhead).
--   Guides > Quest chains > Tier 1 set: each slot with its token, the dungeon items, and Loren.
--   api.tier1Source(itemID): "Quest: The Eyes of the Spire" for a Tier 1 piece; with long = true also the token's boss (GearSources.lua).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db
ns.onLogin[#ns.onLogin + 1] = function() db = ns.db end

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local ICON_DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"
local ICON_OPEN = "Interface\\GossipFrame\\AvailableQuestIcon"
local ICON_LOG = "Interface\\GossipFrame\\ActiveQuestIcon"
local ICON_BAG = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Bag"
local GREEN = { 0.45, 0.9, 0.45 }
local LOREN = { 2482, 0.686, 0.478, "Loren Ravenlock" }

-- a token's word: the classes that share it
local WORD = {
	HUNTER = "Warden", MAGE = "Warden", DRUID = "Warden", PALADIN = "Sentinel", ROGUE = "Sentinel", PRIEST = "Sentinel",
	WARRIOR = "Harbinger", SHAMAN = "Harbinger", WARLOCK = "Harbinger",
}
-- word = { quest, token }; asks = { item, name, where }; pieces[class] = the pieces to choose from
local SLOTS = {
	{ key = "head", slot = "Helm", name = "The Eyes of the Spire", token = "Corrupted Helm", boss = "Onyxia", raid = "Onyxia's Lair",
		Warden = { 98970, 279031 }, Sentinel = { 98974, 279032 }, Harbinger = { 98969, 279033 },
		asks = { { 285808, "Eye of Blackhand", "Warchief Rend Blackhand, Upper Blackrock Spire" },
			{ 285868, "Eye of Drakkisath", "General Drakkisath, Upper Blackrock Spire" } },
		pieces = { WARRIOR = { 280904, 280910 }, PALADIN = { 280930, 280936, 280937 }, HUNTER = { 280898 }, ROGUE = { 280877 },
			PRIEST = { 280918, 280924 }, SHAMAN = { 280951, 280957, 280963 }, MAGE = { 280455 }, WARLOCK = { 280887 },
			DRUID = { 280977, 280986, 280998, 280992 } } },
	{ key = "shoulder", slot = "Shoulders", name = "The Weight of the World", token = "Corrupted Pauldrons", boss = "Kathris the Haunted", raid = "Hyjal Summit",
		Warden = { 99004, 279028 }, Sentinel = { 98979, 279029 }, Harbinger = { 98981, 279030 },
		asks = { { 285872, "Mantle of the Grand Crusader", "Balnazzar, Stratholme" },
			{ 285873, "Shattered Pauldron of Rivendare", "Baron Rivendare, Stratholme" } },
		pieces = { WARRIOR = { 280903, 280909 }, PALADIN = { 280929, 280935, 280942 }, HUNTER = { 280897 }, ROGUE = { 280876 },
			PRIEST = { 280917, 280923 }, SHAMAN = { 280944, 280956, 280962 }, MAGE = { 280454 }, WARLOCK = { 280882 },
			DRUID = { 280976, 280987, 280999, 280993 } } },
	{ key = "chest", slot = "Chest", name = "Heart of Flesh, Heart of Stone", token = "Corrupted Chestguard", boss = "The Wild King", raid = "Hyjal Summit",
		Warden = { 99020, 279024 }, Sentinel = { 99025, 279025 }, Harbinger = { 99019, 279026 },
		asks = { { 285951, "Direhorn Matriarch's Heart", "Direhorn Matriarch, Shaper's Terrace" },
			{ 285952, "Stone Heart of the Watcher", "Nanaya, Shaper's Terrace" } },
		pieces = { WARRIOR = { 280902, 280908 }, PALADIN = { 280928, 280934, 280941 }, HUNTER = { 280896 }, ROGUE = { 280879 },
			PRIEST = { 280912, 280919 }, SHAMAN = { 280950, 280955, 280961 }, MAGE = { 280450 }, WARLOCK = { 280883 },
			DRUID = { 280974, 280988, 281000, 280994 } } },
	{ key = "hands", slot = "Gloves", name = "Blood Pact", token = "Corrupted Gloves", boss = "Ravus and Darlissa", raid = "The Barrow Deeps",
		Warden = { 99008, 279034 }, Sentinel = { 99010, 279035 }, Harbinger = { 99015, 279036 },
		asks = { { 285949, "Blood of Immol'thar", "Immol'thar, Dire Maul West" } },
		pieces = { WARRIOR = { 280899, 280905 }, PALADIN = { 280925, 280931, 280938 }, HUNTER = { 280893 }, ROGUE = { 280875 },
			PRIEST = { 280913, 280920 }, SHAMAN = { 280949, 280952, 280958 }, MAGE = { 280451 }, WARLOCK = { 280888 },
			DRUID = { 280965, 280991, 281003, 280997 } } },
	{ key = "legs", slot = "Legs", name = "A Kingly Tribute", token = "Corrupted Leggings", boss = "Sonya Darkhallow", raid = "The Barrow Deeps",
		Warden = { 99033, 279037 }, Sentinel = { 99030, 279038 }, Harbinger = { 99027, 279039 },
		asks = { { 285953, "Crown Jewels of Eldre'Thalas", "the tribute chest after King Gordok, Dire Maul North" } },
		pieces = { WARRIOR = { 280901, 280907 }, PALADIN = { 280927, 280933, 280940 }, HUNTER = { 280895 }, ROGUE = { 280872 },
			PRIEST = { 280915, 280922 }, SHAMAN = { 280947, 280954, 280960 }, MAGE = { 280453 }, WARLOCK = { 280886 },
			DRUID = { 280971, 280989, 281001, 280995 } } },
	{ key = "feet", slot = "Boots", name = "The Path of Frost", token = "Corrupted Boots", boss = "Tracker Stillwind", raid = "Hyjal Summit",
		Warden = { 99042, 279040 }, Sentinel = { 99039, 279041 }, Harbinger = { 99036, 279042 },
		asks = { { 285960, "Everfrost Sample", "Ras Frostwhisper, Scholomance" },
			{ 285962, "Gandling's Signet Ring", "Darkmaster Gandling, Scholomance" } },
		pieces = { WARRIOR = { 280900, 280906 }, PALADIN = { 280926, 280932, 280939 }, HUNTER = { 280894 }, ROGUE = { 280878 },
			PRIEST = { 280914, 280921 }, SHAMAN = { 280945, 280953, 280959 }, MAGE = { 280452 }, WARLOCK = { 280889 },
			DRUID = { 280967, 280990, 281002, 280996 } } },
}
api.tier1Slots = SLOTS -- (tests)

local bySlot -- [piece] = { slot, class }
function api.tier1Source(id, long)
	if not bySlot then
		bySlot = {}
		for _, s in ipairs(SLOTS) do
			for class, ids in pairs(s.pieces) do for _, i in ipairs(ids) do bySlot[i] = { s, class } end end
		end
	end
	local e = bySlot[id]
	if not e then return nil end
	local s = e[1]
	if not long then return "Quest: " .. s.name end
	return ("Quest: %s (%s of the %s: %s, %s)"):format(s.name, s.token, WORD[e[2]], s.boss, s.raid)
end

local function done(id) return api.guideQuestDone and api.guideQuestDone(id) or false end
local function inLog(id) return api.guideQuestInLog and api.guideQuestInLog(id) or false end
local function have(id) return ((api.guideItemCount and api.guideItemCount(id)) or 0) > 0 end
local function pieceName(id)
	local info = api.lootItemInfo and api.lootItemInfo(id)
	return info and info.link or nil
end
local refreshPage = function() end
local function goLoren() api.guideWaypoint(LOREN[1], LOREN[2], LOREN[3], LOREN[4]) end

local function rowsFor()
	local class = UnitClass and select(2, UnitClass("player"))
	if type(class) ~= "string" or isSecret(class) or not WORD[class] then return { { nil, "Not known right now." } } end
	local word, nDone = WORD[class], 0
	local rows = { { nil, "A raid boss drops a Corrupted token. Bring it to Loren Ravenlock on Mount Hyjal with the dungeon items. "
		.. "He offers the quest only while the token is in your bags. Talk with him to the end.", note = true } }
	local closed = type(db.tier1Closed) == "table" and db.tier1Closed or {}
	for _, s in ipairs(SLOTS) do
		local quest, token = s[word][1], s[word][2]
		local d = done(quest)
		if d then nDone = nDone + 1 end
		if not d or db.chainsShowDone == true then
			local need, got = { { token, ("%s of the %s"):format(s.token, word), s.boss .. ", " .. s.raid } }, 0
			for _, a in ipairs(s.asks) do need[#need + 1] = a end
			for _, a in ipairs(need) do if have(a[1]) then got = got + 1 end end
			local tip = { "You get" .. (#s.pieces[class] > 1 and " one of these:" or ":") }
			for _, id in ipairs(s.pieces[class]) do tip[#tip + 1] = pieceName(id) or "Loading the item's name..." end
			local shut = closed[s.key] == true
			rows[#rows + 1] = { nil, ("%s: %s"):format(s.slot, s.name), d and "done" or ("%d of %d items"):format(got, #need),
				(d or got == #need) and GREEN or nil, header = true, fold = shut, tip = tip, clickHint = "Click: open or close",
				onClick = function()
					db.tier1Closed = type(db.tier1Closed) == "table" and db.tier1Closed or {}
					db.tier1Closed[s.key] = not shut or nil
					refreshPage()
				end }
			if not shut then
				for _, a in ipairs(need) do
					local h = d or have(a[1])
					rows[#rows + 1] = { d and ICON_DONE or h and ICON_BAG or ICON_OPEN, a[2], d and "done" or h and "you have it" or a[3],
						h and GREEN or nil, tip = { "From: " .. a[3] } }
				end
				rows[#rows + 1] = { d and ICON_DONE or inLog(quest) and ICON_LOG or ICON_OPEN, "Bring them to Loren Ravenlock",
					d and "done" or inLog(quest) and "in your log" or "Mount Hyjal", d and GREEN or nil, onClick = not d and goLoren or nil, tip = tip }
			end
		end
	end
	if nDone == #SLOTS then
		local d = done(92545)
		rows[#rows + 1] = { d and ICON_DONE or ICON_OPEN, "Ravenlock's Quest", d and "done" or "Mount Hyjal", d and GREEN or nil,
			onClick = not d and goLoren or nil, tip = { "Loren offers it once you have the full Tier 1 set." } }
	end
	return rows
end
api.tier1Rows = rowsFor -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- (user: "Add the flash"): a token or hand-in item you still need comes in: the screen's edges flash gold once
-- (Animations.lua "tier1got"), after the fight. The counts include the bank, so moving an item does not flash; what you
-- have at login or find in the bank when it opens is only written down.
---------------------------------------------------------------------------------------------------------------------
local counts, waiting -- counts[item]; nil: not looked at yet
local function look(quiet)
	local class = UnitClass and select(2, UnitClass("player"))
	if type(class) ~= "string" or isSecret(class) or not WORD[class] then return end
	local first, got = counts == nil, false
	counts = counts or {}
	local function item(id, need)
		local n = api.guideItemCount and api.guideItemCount(id) or 0
		if need and (counts[id] or 0) == 0 and n > 0 then got = true end
		counts[id] = n
	end
	for _, s in ipairs(SLOTS) do
		local need = not done(s[WORD[class]][1])
		item(s[WORD[class]][2], need)
		for _, a in ipairs(s.asks) do item(a[1], need) end
	end
	if got and not first and not quiet then waiting = true end
	if waiting and not (InCombatLockdown and InCombatLockdown()) then
		waiting = nil
		if api.animTier1Flash then api.animTier1Flash() end
	end
end
api.tier1Look = look -- (tests)
ns.onLogin[#ns.onLogin + 1] = function()
	if not (CreateFrame and C_Timer and C_Timer.After) then return end
	local f = CreateFrame("Frame")
	f:SetScript("OnEvent", ftpTimed("Tracker/Tier1 bags", function(_, event)
		if counts then pcall(look, event == "BANKFRAME_OPENED") end
	end))
	C_Timer.After(5, function() -- (the bags are known by then)
		pcall(look, true)
		for _, e in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYER_REGEN_ENABLED" }) do pcall(f.RegisterEvent, f, e) end
	end)
end

api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	refreshPage = function() if k.refresh then pcall(k.refresh) end end
	local rowList = api.guideRowList
	if not rowList then return end
	k.page("tier1", "quests", "Tier 1 set")
	k.pageByKey.tier1.cardTitle = "Tier 1: raid tokens into set pieces"
	k.check("Show finished chains", function() return db.chainsShowDone == true end,
		function(v) db.chainsShowDone = v and true or false; refreshPage() end)
	k.custom("Tier 1 set loren ravenlock corrupted token warden sentinel harbinger mount hyjal onyxia barrow deeps",
		rowList(rowsFor, nil, 60), true)
end
