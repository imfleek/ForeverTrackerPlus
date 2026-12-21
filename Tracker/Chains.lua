-- 3.2 Guide pages (Settings > Guides) and the zone's exploration on its header:
--   Attunements: the raid attunement chains (our own list of quest IDs, each a fact of the game), step by step.
--   Class quests: every quest for your class (Questie's requiredClasses), grouped into chains (nextQuestInChain).
--   Profession quests: quests that need a profession rank (Questie's requiredSkill), by profession, with your rank.
--   Zone header (db.zoneExplored, Quest list > Zone headers): "Explored 7/12" after your zone's name (the zone's
--     "Explore" achievement; 3.2: LegacyForever is no longer read, user); hover it for the areas not found yet (user). The Unexplored areas page is gone (user).
-- Click a step: a waypoint to where it starts (Questie). Questie is needed for the class and profession pages.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ftpTimedCall = (type((select(2, ...))) == "table" and (select(2, ...)).timedCall) or function(_, f, ...) return f(...) end
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local ICON_DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"
local ICON_OPEN = "Interface\\GossipFrame\\AvailableQuestIcon"
local ICON_LOG = "Interface\\GossipFrame\\ActiveQuestIcon"
local ICON_MAP = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Map"
local GREEN = { 0.45, 0.9, 0.45 }
local GREY = { 0.6, 0.6, 0.6 }

local refreshPage = function() end
local function done(id) return api.guideQuestDone and api.guideQuestDone(id) or false end
local function inLog(id) return api.guideQuestInLog and api.guideQuestInLog(id) or false end
local function qget(id, field)
	if not api.questieGet then return nil end
	local ok, v = pcall(api.questieGet, "Quest", id, field)
	return ok and v or nil
end
-- 3.2.6 (user: "Update + 1, 2, 3"): ForeverDungeonJournal's dungeon quests (DungeonQuestData.lua, used with permission)
local function fq(id)
	local d = ns.dungeonQuestData
	return d and type(d.q) == "table" and d.q[id] or nil
end
local T05_NAMES -- (the 0.5 chain's names, below)
local function questName(id)
	local n = qget(id, "name")
	if type(n) == "string" then return n end
	if fq(id) and fq(id).n then return fq(id).n end
	if T05_NAMES and T05_NAMES[id] then return T05_NAMES[id] end
	local t = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
	if type(t) == "string" and not isSecret(t) and t ~= "" then return t end
	return "Quest " .. tostring(id)
end
local function questLevel(id)
	return tonumber(qget(id, "questLevel")) or tonumber(qget(id, "requiredLevel")) or (fq(id) and fq(id).l) or 0
end
local function questieReady() return api.questieOn and api.questieOn() end
-- one quest as a row: done / in your log / open; click: waypoint to its giver
local function stepRow(id, extraRight, isNext)
	local d, l = done(id), inLog(id)
	local map, x, y, zone, giver
	if api.guideGiverSpot and questieReady() then map, x, y, zone, giver = api.guideGiverSpot(id) end
	local level = questLevel(id)
	local right = d and "done" or l and "in your log" or (zone or "")
	if isNext and not d and not l then right = "next: " .. right end
	if extraRight then right = extraRight .. (right ~= "" and ("  " .. right) or "") end
	-- 3.2.6 (user: the data compare, "6"): a quest that closes once another one is done
	local tip = giver and { "Starts at: " .. giver .. (zone and (", " .. zone) or "") } or nil
	local closers = not d and ns.lootData and type(ns.lootData.missable) == "table" and ns.lootData.missable[id]
	if closers then
		local missed, names = false, {}
		for _, c in ipairs(closers) do
			if done(c) then missed = true end
			names[#names + 1] = questName(c)
		end
		right = (missed and "|cff9d9d9dmissed|r" or "|cffff8040missable|r") .. (right ~= "" and ("  " .. right) or "")
		tip = tip or {}
		tip[#tip + 1] = (missed and "You can no longer take it: you did " or "Do it first: it closes when you do ")
			.. table.concat(names, " or ")
	end
	return { d and ICON_DONE or l and ICON_LOG or ICON_OPEN, (level > 0 and ("[%d] "):format(level) or "") .. questName(id),
		right, d and GREEN or nil,
		onClick = not d and map and function() api.guideWaypoint(map, x, y, giver or questName(id)) end or nil,
		tip = tip }
end
local function folded(key) return db and type(db.chainsClosed) == "table" and db.chainsClosed[key] == true end
local function toggleFold(key)
	db.chainsClosed = type(db.chainsClosed) == "table" and db.chainsClosed or {}
	db.chainsClosed[key] = not db.chainsClosed[key] or nil
	refreshPage()
end
-- a chain: a header that folds, then its steps (the first open step marked "next")
local function addChain(rows, key, title, ids, showDone)
	local n = 0
	for _, id in ipairs(ids) do if done(id) then n = n + 1 end end
	if n == #ids and not showDone then return end
	local closed = folded(key)
	rows[#rows + 1] = { nil, title, ("%d of %d done"):format(n, #ids), n == #ids and GREEN or nil, header = true,
		fold = closed, onClick = function() toggleFold(key) end, clickHint = "Click: open or close" }
	if closed then return end
	local nextShown = false
	for _, id in ipairs(ids) do
		local isNext = not nextShown and not done(id) and not inLog(id)
		if isNext then nextShown = true end
		rows[#rows + 1] = stepRow(id, nil, isNext)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Attunements
---------------------------------------------------------------------------------------------------------------------
local ATTUNEMENTS = {
	{ key = "mc", phase = "MoltenCore", name = "Molten Core", quests = { 7848 } },
	{ key = "onyh", name = "Onyxia's Lair", faction = "Horde",
		quests = { 4903, 4941, 4974, 6566, 6567, 6568, 6569, 6570, 6584, 6582, 6583, 6585, 6601, 6602 } },
	{ key = "onya", name = "Onyxia's Lair", faction = "Alliance",
		quests = { 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502 } },
	{ key = "bwl", phase = "BlackwingLair", name = "Blackwing Lair", quests = { 7761 } },
	{ key = "naxx", phase = "Naxxramas", name = "Naxxramas", any = { 9121, 9122, 9123 } },
}
api.chainsAttunements = ATTUNEMENTS -- (tests)
local function attunementRows()
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local rows = { { nil, "The raids that need an attunement. Click a step for a waypoint to its giver (Questie).", note = true } }
	local hidden = 0
	for _, a in ipairs(ATTUNEMENTS) do
		-- 3.2.6: a raid not in WoW Forever yet: hidden (Onyxia's attunement is out now)
		local live = not a.phase or not api.contentLive or api.contentLive(a.phase)
		if not live then hidden = hidden + 1 end
		if live and (not a.faction or a.faction == faction) then
			if a.any then
				local d = false
				for _, id in ipairs(a.any) do if done(id) then d = true end end
				rows[#rows + 1] = { nil, a.name, d and "attuned" or "one of these, by your Argent Dawn standing",
					d and GREEN or nil, header = true }
				if not d then for _, id in ipairs(a.any) do rows[#rows + 1] = stepRow(id) end end
			else
				addChain(rows, "att:" .. a.key, a.name, a.quests, true)
			end
		end
	end
	if hidden > 0 then
		rows[#rows + 1] = { nil, ("%d raid(s) not in WoW Forever yet are hidden."):format(hidden), note = true }
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- Class quests
---------------------------------------------------------------------------------------------------------------------
local function classBit()
	local _, _, id = UnitClass("player")
	return tonumber(id)
end
local function chainsOf(list)
	local set, isNext = {}, {}
	for _, id in ipairs(list) do set[id] = true end
	for _, id in ipairs(list) do
		local n = tonumber(qget(id, "nextQuestInChain"))
		if n and set[n] then isNext[n] = true end
	end
	local chains, used = {}, {}
	for _, id in ipairs(list) do
		if not isNext[id] and not used[id] then
			local chain, cursor, guard = {}, id, 0
			while cursor and set[cursor] and not used[cursor] and guard < 40 do
				guard = guard + 1
				used[cursor] = true
				chain[#chain + 1] = cursor
				cursor = tonumber(qget(cursor, "nextQuestInChain"))
			end
			chains[#chains + 1] = chain
		end
	end
	for _, id in ipairs(list) do if not used[id] then chains[#chains + 1] = { id } end end -- loops
	local function minLevel(c)
		local m = 999
		for _, id in ipairs(c) do local l = questLevel(id); if l > 0 and l < m then m = l end end
		return m
	end
	table.sort(chains, function(a, b)
		local la, lb = minLevel(a), minLevel(b)
		if la ~= lb then return la < lb end
		return a[1] < b[1]
	end)
	return chains
end
api.chainsOf = chainsOf -- (tests)
local classChains
local function classRows()
	if not questieReady() then return { { nil, "Needs Questie." } } end
	local bit = _G.bit and _G.bit.band
	local me = classBit()
	local list = api.questieScan and api.questieScan("class", function(id, get)
		local classes = tonumber(get("Quest", id, "requiredClasses"))
		if not (classes and classes > 0 and me and bit) or bit(classes, 2 ^ (me - 1)) == 0 then return false end
		return not api.questieForPlayerQuest or api.questieForPlayerQuest(id)
	end, function() classChains = nil; refreshPage() end)
	if not list then return { { nil, "Reading Questie's quests ..." } } end
	classChains = classChains or chainsOf(list)
	local rows = {}
	local showDone = db.chainsShowDone == true
	for _, c in ipairs(classChains) do
		local first = c[1]
		addChain(rows, "class:" .. first, questName(c[#c]) .. (#c > 1 and (" (%d steps)"):format(#c) or ""), c, showDone)
	end
	if #rows == 0 then rows[1] = { nil, "Every class quest is done." } end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- 3.2.6 (user: "0.5 chain", then "Our tier 0.5 questchain is missing a bunch."): the whole tier 0.5 questline for your
-- class and faction, in order, in four parts. Quest IDs and names are facts of the game. A step that is one of four
-- (Bodley gives one relic and one summon) is one row: the quest you have, or "one of four". The old quest IDs of the
-- class steps (8905-9022) count as done too.
---------------------------------------------------------------------------------------------------------------------
local T05_CLASS = { -- [step] = { Alliance = { CLASS = Forever ID }, Horde = {...} }, old IDs in T05_OLD
	{ Alliance = { DRUID = 84147, HUNTER = 84148, MAGE = 84149, PALADIN = 84150, PRIEST = 84151, ROGUE = 84152, WARLOCK = 84153, WARRIOR = 84154, SHAMAN = 97447 },
	  Horde = { DRUID = 84155, HUNTER = 84156, MAGE = 84157, PRIEST = 84158, ROGUE = 84159, SHAMAN = 84160, WARLOCK = 84161, WARRIOR = 84162, PALADIN = 97411 } },
	{ Alliance = { DRUID = 84163, HUNTER = 84164, MAGE = 84165, PALADIN = 84166, PRIEST = 84167, ROGUE = 84168, WARLOCK = 84169, WARRIOR = 84170, SHAMAN = 97448 },
	  Horde = { DRUID = 84171, HUNTER = 84172, MAGE = 84173, PRIEST = 84174, ROGUE = 84175, SHAMAN = 84176, WARLOCK = 84177, WARRIOR = 84178, PALADIN = 97412 } },
	{ Alliance = { DRUID = 84179, HUNTER = 84180, MAGE = 84181, PALADIN = 84182, PRIEST = 84183, ROGUE = 84184, WARLOCK = 84185, WARRIOR = 84186, SHAMAN = 97449 },
	  Horde = { DRUID = 84187, HUNTER = 84188, MAGE = 84189, PRIEST = 84190, ROGUE = 84191, SHAMAN = 84192, WARLOCK = 84193, WARRIOR = 84194, PALADIN = 97413 } },
	{ Alliance = { DRUID = 84195, HUNTER = 84196, MAGE = 84197, PALADIN = 84198, PRIEST = 84199, ROGUE = 84200, WARLOCK = 84201, WARRIOR = 84202, SHAMAN = 97450 },
	  Horde = { DRUID = 84203, HUNTER = 84204, MAGE = 84205, PRIEST = 84206, ROGUE = 84207, SHAMAN = 84208, WARLOCK = 84209, WARRIOR = 84210, PALADIN = 97414 } },
}
local T05_OLD = {
	{ Alliance = { DRUID = 8905, HUNTER = 8906, MAGE = 8907, PALADIN = 8908, PRIEST = 8909, ROGUE = 8910, WARLOCK = 8911, WARRIOR = 8912 },
	  Horde = { DRUID = 8913, HUNTER = 8914, MAGE = 8915, PRIEST = 8916, ROGUE = 8917, SHAMAN = 8918, WARLOCK = 8919, WARRIOR = 8920 } },
	{ Alliance = { DRUID = 8926, HUNTER = 8931, MAGE = 8932, PALADIN = 8933, PRIEST = 8934, ROGUE = 8935, WARLOCK = 8936, WARRIOR = 8937 },
	  Horde = { DRUID = 8927, HUNTER = 8938, MAGE = 8939, PRIEST = 8940, ROGUE = 8941, SHAMAN = 8942, WARLOCK = 8943, WARRIOR = 8944 } },
	{ Alliance = { DRUID = 8951, HUNTER = 8952, MAGE = 8953, PALADIN = 8954, PRIEST = 8955, ROGUE = 8956, WARLOCK = 8958, WARRIOR = 8959 },
	  Horde = { SHAMAN = 8957, DRUID = 9016, HUNTER = 9017, MAGE = 9018, PRIEST = 9019, ROGUE = 9020, WARLOCK = 9021, WARRIOR = 9022 } },
	{ Alliance = { DRUID = 8999, HUNTER = 9000, MAGE = 9001, PALADIN = 9002, PRIEST = 9003, ROGUE = 9004, WARLOCK = 9005, WARRIOR = 9006 },
	  Horde = { DRUID = 9007, HUNTER = 9008, PRIEST = 9009, ROGUE = 9010, SHAMAN = 9011, WARLOCK = 9012, WARRIOR = 9013, MAGE = 9014 } },
}
local T05_SIDE = { -- [faction] quests: A Supernatural Device, Return to ..., In Search of Anthion, Bodley's Unfortunate Fate, Back to the Beginning
	Alliance = { dev = 8922, ret = 8977, search = 8929, bodley = 8960, back = 8997 },
	Horde = { dev = 8923, ret = 8978, search = 8930, bodley = 9032, back = 8998 },
}
T05_NAMES = { -- (when neither Questie nor the game knows the name yet)
	[8921] = "The Ectoplasmic Distiller", [8922] = "A Supernatural Device", [8923] = "A Supernatural Device",
	[8924] = "Hunting for Ectoplasm", [8925] = "A Portable Power Source", [8928] = "A Shifty Merchant",
	[8977] = "Return to Deliana", [8978] = "Return to Mokvar", [8929] = "In Search of Anthion", [8930] = "In Search of Anthion",
	[8945] = "Dead Man's Plea", [8946] = "Proof of Life", [8947] = "Anthion's Strange Request", [8948] = "Anthion's Old Friend",
	[8949] = "Falrin's Vendetta", [8950] = "The Instigator's Enchantment", [9015] = "The Challenge",
	[8960] = "Bodley's Unfortunate Fate", [9032] = "Bodley's Unfortunate Fate", [8961] = "Three Kings of Flame",
	[8962] = "Components of Importance", [8963] = "Components of Importance", [8964] = "Components of Importance", [8965] = "Components of Importance",
	[8966] = "The Left Piece of Lord Valthalak's Amulet", [8967] = "The Left Piece of Lord Valthalak's Amulet",
	[8968] = "The Left Piece of Lord Valthalak's Amulet", [8969] = "The Left Piece of Lord Valthalak's Amulet",
	[8970] = "I See Alcaz Island In Your Future...",
	[8985] = "More Components of Importance", [8986] = "More Components of Importance", [8987] = "More Components of Importance", [8988] = "More Components of Importance",
	[8989] = "The Right Piece of Lord Valthalak's Amulet", [8990] = "The Right Piece of Lord Valthalak's Amulet",
	[8991] = "The Right Piece of Lord Valthalak's Amulet", [8992] = "The Right Piece of Lord Valthalak's Amulet",
	[8994] = "Final Preparations", [8995] = "Mea Culpa, Lord Valthalak", [8996] = "Return to Bodley",
	[8997] = "Back to the Beginning", [8998] = "Back to the Beginning",
}
local T05_STEP_NAMES = { "An Earnest Proposition", "Just Compensation", "Anthion's Parting Words", "Saving the Best for Last" }
-- the steps of your chain in four parts: each step is a list of quest IDs (any one done = done)
local function t05Parts(faction, class)
	local side = T05_SIDE[faction]
	if not side then return nil end
	local function cls(i)
		local ids = {}
		local new, old = T05_CLASS[i][faction][class], T05_OLD[i][faction][class]
		if new then ids[#ids + 1] = new; T05_NAMES[new] = T05_NAMES[new] or T05_STEP_NAMES[i] end
		if old then ids[#ids + 1] = old; T05_NAMES[old] = T05_NAMES[old] or T05_STEP_NAMES[i] end
		return #ids > 0 and ids or nil
	end
	if not cls(1) then return nil end
	return {
		{ key = "mux", title = "Mux's ectoplasm and your bracers, belt and gloves",
			steps = { cls(1), { side.dev }, { 8921 }, { 8924 }, { 8925 }, { 8928 }, { side.ret }, cls(2) } },
		{ key = "anthion", title = "Anthion and The Challenge: your boots, legs and shoulders",
			steps = { { side.search }, { 8945 }, { 8946 }, { 8947 }, { 8948 }, { 8949 }, { 8950 }, { 9015 }, cls(3) } },
		{ key = "valthalak", title = "Bodley and Lord Valthalak",
			steps = { { side.bodley }, { 8961 }, { 8962, 8963, 8964, 8965 }, { 8966, 8967, 8968, 8969 }, { 8970 },
				{ 8985, 8986, 8987, 8988 }, { 8989, 8990, 8991, 8992 }, { 8994 }, { 8995 }, { 8996 }, { side.back } } },
		{ key = "best", title = "Saving the Best for Last: your helm and chest", steps = { cls(4) } },
	}
end
api.chainsT05Parts = t05Parts -- (tests)
local function t05Done(ids) for _, id in ipairs(ids) do if done(id) then return id end end end
local function t05InLog(ids) for _, id in ipairs(ids) do if inLog(id) then return id end end end
local function t05Rows()
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local _, class = UnitClass("player")
	if isSecret(faction) or isSecret(class) then return { { nil, "Not known right now." } } end
	local parts = t05Parts(faction, class)
	if not parts then return { { nil, "Your class has no tier 0.5 set." } } end
	local rows = { { nil, "The dungeon set upgrade (tier 0.5): the whole questline for your class, in order. Click a step for a waypoint to its giver (needs Questie).", note = true } }
	local showDone = db.chainsShowDone == true
	local nextShown = false
	for _, part in ipairs(parts) do
		local n = 0
		for _, ids in ipairs(part.steps) do if t05Done(ids) then n = n + 1 end end
		local all = n == #part.steps
		if not all or showDone then
			local key = "t05:" .. part.key
			local closed = folded(key)
			rows[#rows + 1] = { nil, part.title .. (#part.steps == 1 and " (1 step)" or (" (%d steps)"):format(#part.steps)), ("%d of %d done"):format(n, #part.steps),
				all and GREEN or nil, header = true, fold = closed, onClick = function() toggleFold(key) end, clickHint = "Click: open or close" }
			for _, ids in ipairs(part.steps) do
				local d, l = t05Done(ids), t05InLog(ids)
				local isNext = not nextShown and not d and not l
				if isNext or l then nextShown = true end
				if not closed then
					rows[#rows + 1] = stepRow(d or l or ids[1], (#ids == 4 and not d and not l) and "one of four, Bodley picks" or nil, isNext)
				end
			end
		end
	end
	if #rows == 1 then rows[2] = { nil, "Every tier 0.5 quest is done." } end
	return rows
end
api.chainsT05Rows = t05Rows -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- 3.2.6 (user: "Dungeon quests"): each dungeon's and raid's quests (Questie: zoneOrSort is its area), in chains
---------------------------------------------------------------------------------------------------------------------
-- the dungeons: our loot data's instances by area (the wings of one place share it)
local function dungeonAreas()
	local d = ns.lootData
	if not d then return {} end
	local by, out = {}, {}
	for key, e in pairs(d.instances) do
		-- 3.2.6: only what is in WoW Forever now (Phases.lua)
		if type(e.area) == "number" and e.area > 0 and (not api.contentLive or api.contentLive(key)) then
			local x = by[e.area]
			if not x then
				x = { area = e.area, name = (e.name:gsub("%s+%-%s+.*$", "")), min = 99, top = 0, raid = not e.lvl }
				by[e.area] = x
				out[#out + 1] = x
			end
			if e.lvl then
				x.raid = false
				x.min = math.min(x.min, e.lvl[1] or 99)
				x.top = math.max(x.top, e.lvl[3] or 0)
				x.from = math.min(x.from or 99, e.lvl[2] or 99)
			end
		end
	end
	table.sort(out, function(a, b)
		if a.raid ~= b.raid then return not a.raid end
		local la, lb = a.from or 99, b.from or 99
		if la ~= lb then return la < lb end
		return a.name < b.name
	end)
	return out
end
api.chainsDungeonAreas = dungeonAreas -- (tests)
local function dungeonOpen(area) return type(db.dungeonQuestsOpen) == "table" and db.dungeonQuestsOpen[area] == true end
local dqChains
local function dungeonQuestRows()
	if not questieReady() then return { { nil, "Needs Questie." } } end
	local areas = dungeonAreas()
	local want = {}
	for _, a in ipairs(areas) do want[a.area] = true end
	local list = api.questieScan and api.questieScan("dungeonquests", function(id, get)
		local z = tonumber(get("Quest", id, "zoneOrSort"))
		if not (z and want[z]) then return false end
		return not api.questieForPlayerQuest or api.questieForPlayerQuest(id)
	end, function() dqChains = nil; refreshPage(); if api.lootWindowRefresh then pcall(api.lootWindowRefresh) end end)
	if not list then return { { nil, "Reading Questie's quests ..." } } end
	if not dqChains then
		local byArea = {}
		for _, id in ipairs(list) do
			local z = tonumber(qget(id, "zoneOrSort"))
			if z then byArea[z] = byArea[z] or {}; table.insert(byArea[z], id) end
		end
		dqChains = {}
		for z, ids in pairs(byArea) do dqChains[z] = chainsOf(ids) end
	end
	local L = UnitLevel and UnitLevel("player") or 60
	if type(L) ~= "number" or isSecret(L) then L = 60 end
	local mine = db.dungeonQuestsMine == true
	local showDone = db.chainsShowDone == true
	local rows = {}
	for _, a in ipairs(areas) do
		local chains = dqChains[a.area]
		local fits = not mine or (a.raid and L >= 60) or (not a.raid and L >= a.min and L <= a.top)
		if chains and #chains > 0 and fits then
			local n, all = 0, 0
			for _, c in ipairs(chains) do for _, id in ipairs(c) do all = all + 1; if done(id) then n = n + 1 end end end
			if showDone or n < all then
				local open = dungeonOpen(a.area)
				rows[#rows + 1] = { nil, a.name .. (a.from and ("  |cffb8a888%d-%d|r"):format(a.from, a.top) or ""),
					("%d of %d done"):format(n, all), n == all and GREEN or nil, header = true, fold = not open,
					clickHint = "Click: open or close",
					onClick = function()
						db.dungeonQuestsOpen = type(db.dungeonQuestsOpen) == "table" and db.dungeonQuestsOpen or {}
						db.dungeonQuestsOpen[a.area] = not open or nil
						refreshPage()
					end }
				if open then
					for _, c in ipairs(chains) do
						if #c == 1 then
							if showDone or not done(c[1]) then rows[#rows + 1] = stepRow(c[1], nil, false) end
						else
							addChain(rows, "dq:" .. c[1], questName(c[#c]) .. (" (%d steps)"):format(#c), c, showDone)
						end
					end
				end
			end
		end
	end
	if #rows == 0 then rows[1] = { nil, mine and "No open dungeon quest for your level." or "Every dungeon quest is done." } end
	return rows
end
api.chainsDungeonQuestRows = dungeonQuestRows -- (tests)
api.chainsAttunementRows = attunementRows -- (tests)
-- 3.2.6 (user: "Dungeon quests in the loot journal"): a dungeon's quests for the loot journal (LootWindow.lua):
-- its chains { { id, ... }, ... } (every quest of yours for that area, not only your level's); nil, why: "questie"
-- (no Questie) or "reading" (Questie's quests are still being read)
-- 3.2.6: our copied quests of a dungeon (key: our instance key) as chains (the steps before it, then it); for your
-- faction; a quest that is a step of another chain is not a chain of its own
local function ourChains(key)
	local d = ns.dungeonQuestData
	local ids = d and type(d.byInst) == "table" and d.byInst[key]
	if type(ids) ~= "table" then return nil end
	local okF, fac = pcall(UnitFactionGroup or function() end, "player")
	fac = okF and type(fac) == "string" and not isSecret(fac) and fac or nil
	local step = {}
	for _, id in ipairs(ids) do for _, s in ipairs(d.chains[id] or {}) do step[s] = true end end
	local out = {}
	for _, id in ipairs(ids) do
		local e = d.q[id]
		if id > 0 and not step[id] and not (e and e.f and fac and e.f ~= fac) then
			local c = {}
			for _, s in ipairs(d.chains[id] or {}) do c[#c + 1] = s end
			c[#c + 1] = id
			out[#out + 1] = c
		end
	end
	return out
end
api.dungeonOurQuestChains = ourChains -- (tests)
-- area: the dungeon's zone ID (Questie's); key: our instance key. Questie's quests first, then ours that Questie lacks
function api.dungeonQuestChains(area, key)
	local mine = key and ourChains(key)
	if not questieReady() or not area then
		if mine then return mine end
		return nil, "questie"
	end
	dungeonQuestRows() -- (fills dqChains; reads Questie the first time)
	if not dqChains then
		if mine then return mine end
		return nil, "reading"
	end
	local list = dqChains[area] or {}
	if not mine then return list end
	local out, have = {}, {}
	for _, c in ipairs(list) do out[#out + 1] = c; for _, id in ipairs(c) do have[id] = true end end
	for _, c in ipairs(mine) do if not have[c[#c]] then out[#out + 1] = c end end
	return out
end
-- one quest for the loot journal: { id, name, level, done, inLog, giver, zone, map, x, y, needs = { names } }
function api.dungeonQuestInfo(id)
	local q = { id = id, name = questName(id), level = questLevel(id), done = done(id), inLog = inLog(id), needs = {} }
	if api.guideGiverSpot and questieReady() then q.map, q.x, q.y, q.zone, q.giver = api.guideGiverSpot(id) end
	local pre = {}
	local single, group = qget(id, "preQuestSingle"), qget(id, "preQuestGroup")
	if type(single) == "table" then
		-- one of them is enough
		local any = false
		for _, p in ipairs(single) do if done(p) then any = true end end
		if not any and single[1] then pre[#pre + 1] = questName(single[1]) .. (#single > 1 and " (or another)" or "") end
	end
	if type(group) == "table" then
		for _, p in ipairs(group) do if not done(p) then pre[#pre + 1] = questName(p) end end
	end
	q.needs = pre
	-- 3.2.6: what our copied quest data knows (where it starts, its goal, XP, a warning)
	local e = fq(id)
	if e then
		q.giver = q.giver or e.p
		q.objective, q.turnin, q.xp, q.warning, q.inside = e.o, e.t, e.x, e.w, e.s
	end
	return q
end

---------------------------------------------------------------------------------------------------------------------
-- Profession quests
---------------------------------------------------------------------------------------------------------------------
local function skillRanks()
	local out = {}
	local names = api.guideProfessions or {}
	local function add(name, rank)
		if type(name) ~= "string" or isSecret(name) then return end
		for id, n in pairs(names) do if n:lower() == name:lower() then out[id] = tonumber(rank) or 0 end end
	end
	-- 3.3.4: Forever's own skill list (the old functions below are gone there: the page knew no profession)
	local si = C_SkillInfo
	if si and type(si.GetSkillLineInfoByID) == "function" then
		for id in pairs(names) do
			local ok, info = pcall(si.GetSkillLineInfoByID, id)
			local rank = ok and type(info) == "table" and not isSecret(info.rank) and tonumber(info.rank)
			if rank and rank > 0 then out[id] = rank end
		end
	end
	if type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
		local ok, n = pcall(GetNumSkillLines)
		for i = 1, ok and tonumber(n) or 0 do
			local okI, name, header, _, rank = pcall(GetSkillLineInfo, i)
			if okI and not header then add(name, rank) end
		end
	end
	return out
end
local profList
local function profRows()
	if not questieReady() then return { { nil, "Needs Questie." } } end
	local list = api.questieScan and api.questieScan("profession", function(id, get)
		local skill = get("Quest", id, "requiredSkill")
		if not (type(skill) == "table" and tonumber(skill[1])) then return false end
		return not api.questieForPlayerQuest or api.questieForPlayerQuest(id)
	end, function() profList = nil; refreshPage() end)
	if not list then return { { nil, "Reading Questie's quests ..." } } end
	if not profList then
		profList = {}
		for _, id in ipairs(list) do
			local skill = qget(id, "requiredSkill")
			local sid, value = tonumber(skill[1]), tonumber(skill[2]) or 0
			profList[sid] = profList[sid] or {}
			table.insert(profList[sid], { id = id, value = value })
		end
		for _, l in pairs(profList) do table.sort(l, function(a, b) if a.value ~= b.value then return a.value < b.value end return a.id < b.id end) end
	end
	local ranks = skillRanks()
	local names = api.guideProfessions or {}
	local ids = {}
	for sid in pairs(profList) do if names[sid] and (ranks[sid] or db.profShowAll) then ids[#ids + 1] = sid end end
	table.sort(ids, function(a, b) return names[a] < names[b] end)
	local rows = {}
	local showDone = db.chainsShowDone == true
	for _, sid in ipairs(ids) do
		local rank = ranks[sid]
		local key = "prof:" .. sid
		local closed = folded(key)
		local open = 0
		for _, q in ipairs(profList[sid]) do if not done(q.id) then open = open + 1 end end
		rows[#rows + 1] = { nil, names[sid], (rank and ("your rank %d  "):format(rank) or "not learned  ") .. open .. " open",
			nil, header = true, fold = closed, onClick = function() toggleFold(key) end, clickHint = "Click: open or close" }
		if not closed then
			for _, q in ipairs(profList[sid]) do
				if showDone or not done(q.id) then
					local r = stepRow(q.id, ("needs %d"):format(q.value))
					if rank and rank < q.value and not done(q.id) then r[4] = GREY end
					rows[#rows + 1] = r
				end
			end
		end
	end
	if #rows == 0 then rows[1] = { nil, "No profession quests for the professions you know." } end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- Exploration
---------------------------------------------------------------------------------------------------------------------
local exploreIndex -- [zone name lower] = achievement ID
local function try(fn, ...)
	if type(fn) ~= "function" then return false end
	return pcall(fn, ...)
end
local function buildExploreIndex()
	if exploreIndex then return exploreIndex end
	exploreIndex = {}
	local ok, cats = try(GetCategoryList)
	if not ok or type(cats) ~= "table" then return exploreIndex end
	for _, cid in ipairs(cats) do
		local okN, count = try(GetCategoryNumAchievements, cid, true)
		for i = 1, okN and tonumber(count) or 0 do
			local okI, id, name = try(GetAchievementInfo, cid, i)
			if okI and id and type(name) == "string" and not isSecret(name) then
				local zone = name:match("^Explore (.+)$")
				if zone then exploreIndex[zone:lower()] = id end
			end
		end
	end
	return exploreIndex
end
local function playerMap()
	local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	if type(map) ~= "number" or isSecret(map) then return nil end
	-- the zone, not a city or cave inside it
	local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
	local guard = 0
	while info and info.mapType and Enum and Enum.UIMapType and info.mapType > Enum.UIMapType.Zone and info.parentMapID
		and info.parentMapID > 0 and guard < 5 do
		guard = guard + 1
		map = info.parentMapID
		info = C_Map.GetMapInfo(map)
	end
	return map, info and info.name
end
-- this zone's areas: done, total, { { name, done, criteriaID } }, achievement ID
function api.zoneExploration()
	local map, zone = playerMap()
	if not map then return nil end
	local ach = zone and buildExploreIndex()[zone:lower()]
	local list, d, t = {}, 0, 0
	if ach then
		local okK, n = try(GetAchievementNumCriteria, ach)
		for k = 1, okK and tonumber(n) or 0 do
			local okR, cname, _, cdone, _, _, _, _, _, _, cid = try(GetAchievementCriteriaInfo, ach, k)
			if okR and type(cname) == "string" and not isSecret(cname) then
				t = t + 1
				if cdone then d = d + 1 end
				list[#list + 1] = { cname, cdone and true or false, cid }
			end
		end
	end
	if t == 0 then return nil end
	return d, t, list, ach, map, zone
end
-- the areas of this zone not found yet: the zone's "Explore" achievement
local function unexploredNames()
	local d, t, list, _, map, zone = api.zoneExploration()
	local names, seen = {}, {}
	for _, a in ipairs(list or {}) do
		if not a[2] and not seen[a[1]] then seen[a[1]] = true; names[#names + 1] = a[1] end
	end
	return names, d, t, zone
end
api.unexploredNames = unexploredNames -- for tests

-- the tag after your zone's name on its header; hover it: the areas still to find (user)
local tag, hover
local placeHover -- below
local function hideTag()
	if tag then tag:Hide() end
	if hover then hover:Hide() end
end
local function showTip(self)
	local ok, names, d, t, zone = pcall(unexploredNames)
	if not ok then return end
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(tostring(zone or "This zone"), 1, 0.82, 0)
	if d and t then GameTooltip:AddLine(("%d of %d areas explored"):format(d, t), 0.85, 0.85, 0.85) end
	if #names > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Not found yet:", 1, 1, 1)
		for _, n in ipairs(names) do GameTooltip:AddLine("- " .. n, 0.8, 0.8, 0.8) end
	elseif d and t and d < t then
		GameTooltip:AddLine("Walk around: the names show once the game lists them.", 0.6, 0.6, 0.6, true)
	else
		GameTooltip:AddLine("Every area found.", 0.2, 1, 0.2)
	end
	GameTooltip:Show()
end
api.exploredTipForTests = showTip
-- placed by screen position, never anchored to the tag: the tracker can be protected in combat (our own tracker with
-- the guide's buttons), and a frame anchored into it would be too; in combat it stays where it is
function placeHover()
	if not (hover and tag) or (InCombatLockdown and InCombatLockdown()) then return end
	local l, t, r, b = tag:GetLeft(), tag:GetTop(), tag:GetRight(), tag:GetBottom()
	if not (l and t and r and b) or not tag:IsVisible() then hover:Hide() return end
	local parent = tag:GetParent()
	local k = (tag:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	hover:SetFrameStrata(parent and parent.GetFrameStrata and parent:GetFrameStrata() or "MEDIUM")
	hover:SetFrameLevel((parent and parent.GetFrameLevel and parent:GetFrameLevel() or 0) + 10)
	hover:ClearAllPoints()
	hover:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * k - 2, t * k + 2)
	hover:SetSize((r - l) * k + 4, (t - b) * k + 4)
	hover:Show()
end
local function refreshTag()
	if not (db and db.zoneExplored ~= false) then hideTag() return end
	local ok, d, t, _, _, _, zone = pcall(api.zoneExploration)
	local label = ok and d and zone and api.zoneLabelFor and api.zoneLabelFor(zone)
	if not label then
		local realName = GetRealZoneText and GetRealZoneText()
		label = ok and d and api.zoneLabelFor and type(realName) == "string" and api.zoneLabelFor(realName) or nil
	end
	if not label then hideTag() return end
	if not tag then
		tag = UIParent:CreateFontString(nil, "OVERLAY")
		tag:SetShadowOffset(1, -1)
		tag:SetShadowColor(0, 0, 0, 1)
	end
	-- 3.2.2 (stutter report, speed): this runs every 3 s; the font, text and place are set only when they changed
	local file, size, flags = label:GetFont()
	local text = ("|cffaaaaaaExplored %d/%d|r"):format(d, t)
	local x = (label:GetStringWidth() or 0) + 8
	local parent = label:GetParent()
	local key = tostring(file) .. "|" .. tostring(size) .. "|" .. tostring(flags) .. "|" .. text .. "|" .. x
	if key ~= tag.ftpKey or tag.ftpLabel ~= label or tag:GetParent() ~= parent or not tag:IsShown() then
		tag.ftpKey, tag.ftpLabel = key, label
		if file then tag:SetFont(file, math.max((size or 12) - 1, 8), flags) end
		tag:SetParent(parent)
		tag:SetDrawLayer("OVERLAY", 7)
		tag:SetText(text)
		tag:ClearAllPoints()
		tag:SetPoint("BOTTOMLEFT", label, "BOTTOMLEFT", x, 0)
		tag:Show()
	end
	-- a small frame of our own over the tag for the tooltip (on UIParent: nothing is added to Blizzard's frames)
	if not hover then
		hover = CreateFrame("Frame", nil, UIParent)
		hover:EnableMouse(true)
		hover:SetScript("OnEnter", showTip)
		hover:SetScript("OnLeave", function(self) if GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
		-- follows the tag while the list scrolls or moves
		local acc = 0
		hover:SetScript("OnUpdate", function(_, elapsed)
			acc = acc + (elapsed or 0)
			if acc < 0.2 then return end
			acc = 0
			placeHover()
		end)
	end
	placeHover()
end
api.refreshExploredTag = refreshTag

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	local tagWaits
	for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "CRITERIA_UPDATE", "ACHIEVEMENT_EARNED", "QUEST_TURNED_IN" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", ftpTimed("Tracker/Chains", function(_, event)
		if event == "QUEST_TURNED_IN" then classChains = nil end
		if tagWaits then return end -- (3.3.4: a burst of updates is one look)
		tagWaits = true
		C_Timer.After(0.5, function() tagWaits = nil; pcall(refreshTag) end)
	end))
	if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(3, function() ftpTimedCall("Tracker/Chains Explored tag", pcall, refreshTag) end) end
end

---------------------------------------------------------------------------------------------------------------------
-- Settings: Guides
---------------------------------------------------------------------------------------------------------------------
api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	refreshPage = function() if k.refresh then pcall(k.refresh) end end
	local rowList = api.guideRowList
	if not rowList then return end
	k.page("attunements", "quests", "Attunements")
	k.pageByKey.attunements.cardTitle = "Raid attunement chains"
	k.custom("Attunements molten core onyxia blackwing lair naxxramas", rowList(attunementRows, nil, 60), true)

	k.page("classquests", "quests", "Class quests")
	k.pageByKey.classquests.cardTitle = "Quests for your class"
	k.note("Every quest only your class can do, in chains, lowest level first. Click a chain to open or close it. Needs Questie.")
	k.check("Show finished chains", function() return db.chainsShowDone == true end,
		function(v) db.chainsShowDone = v and true or false; refreshPage() end)
	k.custom("Class quests chains", rowList(classRows, nil, 200), true)

	k.page("profquests", "quests", "Profession quests")
	k.pageByKey.profquests.cardTitle = "Quests that need a profession rank"
	k.note("Grey: your rank is too low for it yet. Needs Questie.")
	k.check("Also professions you have not learned", function() return db.profShowAll == true end,
		function(v) db.profShowAll = v and true or false; refreshPage() end)
	k.custom("Profession quests blacksmithing tailoring alchemy engineering cooking fishing first aid", rowList(profRows, nil, 200), true)

	-- 3.2.6 (user): "0.5 chain" and "Dungeon quests"
	k.page("t05chain", "quests", "0.5 chain")
	k.pageByKey.t05chain.cardTitle = "Tier 0.5: the dungeon set upgrade"
	k.note("The quests that turn your dungeon set (tier 0) into tier 0.5, every step for your class and faction, in order. Waypoints need Questie.")
	k.check("Show finished chains", function() return db.chainsShowDone == true end,
		function(v) db.chainsShowDone = v and true or false; refreshPage() end)
	k.custom("0.5 chain tier 0.5 dungeon set upgrade earnest proposition just compensation anthion saving the best",
		rowList(t05Rows, nil, 200), true)

	k.page("dungeonquests", "quests", "Dungeon quests")
	k.pageByKey.dungeonquests.cardTitle = "Quests of each dungeon and raid"
	k.note("Each dungeon's quests, lowest level first. Click a dungeon to open it. Click a step for a waypoint to its giver. Needs Questie.")
	k.check("Only dungeons for my level", function() return db.dungeonQuestsMine == true end,
		function(v) db.dungeonQuestsMine = v and true or false; refreshPage() end)
	k.check("Show finished quests", function() return db.chainsShowDone == true end,
		function(v) db.chainsShowDone = v and true or false; refreshPage() end)
	k.custom("Dungeon quests deadmines wailing caverns scarlet monastery stratholme scholomance blackrock",
		rowList(dungeonQuestRows, nil, 400), true)

end
