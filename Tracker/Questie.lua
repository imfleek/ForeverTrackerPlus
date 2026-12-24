-- Questie integration: only while Questie is installed, enabled and ready, and its option is on.
--
-- Reads Questie's database (the QuestieDB addon's global LibQuestieDB, Quest/Npc/Object/Item .Get(id, field): the
-- composed view with Questie's corrections; field names from QuestieDB/Types) for:
--   tooltips  quest giver and turn-in (name, zone, coordinates), where each objective is found, the quest's chain
--   sorting   the zone where the quest is done: its objectives, the turn-in NPC once complete, else Questie's zone
-- Every lookup is cached per quest and wrapped, so missing data or a changed field leaves the line out.
--
-- Future-proof (no quest, NPC, item or zone list of our own): everything is read live from whatever Questie's database
-- holds, so quests, zones and NPCs added in a Questie update (a new zone's quests, say) show up without a change here.
--   database  LibQuestieDB (the QuestieDB addon), else Questie's own QuestieDB module (Query*Single)
--   zones     the game's area names (C_Map.GetAreaInfo), else Questie's own zone names (TrackerUtils)
--   ready     Questie.API.isReady, else (an older or newer Questie without that API) as soon as its data answers
--   caches    cleared when Questie reports ready and on Questie data reloads; nothing is remembered from before then
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local MAX_ZONES, MAX_CHAIN = 3, 40

local function module(name)
	local loader = _G.QuestieLoader
	if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then return nil end
	local ok, m = pcall(loader.ImportModule, loader, name)
	return ok and type(m) == "table" and m or nil
end

-- the database lookup for "Quest", "Npc", "Object" or "Item": LibQuestieDB, else Questie's QuestieDB module
local QUERY = { Quest = "QueryQuestSingle", Npc = "QueryNPCSingle", Object = "QueryObjectSingle", Item = "QueryItemSingle" }
local getters = {}
local function getter(kind)
	local fn = getters[kind]
	if fn then return fn end
	local lib = root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")
	if type(lib) == "table" and type(lib[kind]) == "table" and type(lib[kind].Get) == "function" then
		fn = lib[kind].Get
	else
		local qdb = module("QuestieDB")
		fn = qdb and type(qdb[QUERY[kind]]) == "function" and qdb[QUERY[kind]] or nil
	end
	getters[kind] = fn -- found once; while Questie is still loading nothing is remembered (see ready)
	return fn
end

local function questieAddOn() return C_AddOns.IsAddOnLoaded("Questie") end

local readySeen = false
local function ready()
	if readySeen then return true end
	if not questieAddOn() then return false end
	local questie = _G.Questie
	local apiTable = type(questie) == "table" and questie.API
	if type(apiTable) == "table" and apiTable.isReady ~= nil then
		if not apiTable.isReady then return false end
	elseif not getter("Quest") then
		return false
	end
	if not getter("Quest") then wipe(getters) return false end
	readySeen = true
	return true
end

-- Questie is installed and enabled (its options are listed only then)
function api.questieLoaded()
	return questieAddOn() and ((root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")) ~= nil or type(_G.QuestieLoader) == "table")
end

-- Questie data is used: installed, ready, and the option on
function api.questieOn()
	return ns.db and ns.db.questie ~= false and ready()
end

-- 3.3.4 (user: "I feel like some of these nodes are missing"): Questie has many of Felwood's plants (one object ID per
-- place) at another plant's place, so places were missing and others had two pins. Their real places (x, y in %), checked
-- against a second and a third source; used in place of Questie's "spawns".
local FELWOOD = 361
local PLANT_SPOTS = {
	-- Corrupted Night Dragon
	[164885] = { 40.7, 78.3 }, [173324] = { 50.6, 30.4 },
	-- Cleansed Night Dragon
	[164881] = { 40.7, 78.3 }, [173325] = { 50.6, 30.4 }, [174609] = { 42.5, 13.9 }, [174685] = { 35.1, 58.9 },
	-- Corrupted Songflower
	[164886] = { 52.9, 87.8 }, [171942] = { 48.3, 75.7 }, [174594] = { 63.3, 22.6 }, [174597] = { 50.6, 13.9 }, [174598] = { 34.3, 52.2 }, [174712] = { 40.1, 56.5 }, [174713] = { 40.1, 44.3 },
	-- Cleansed Songflower
	[164882] = { 52.9, 87.8 }, [171943] = { 48.3, 75.7 }, [174610] = { 63.3, 22.6 }, [174614] = { 50.6, 13.9 }, [174615] = { 34.3, 52.2 }, [174714] = { 40.1, 56.5 }, [174715] = { 40.1, 44.3 },
	-- Corrupted Whipper Root
	[164888] = { 40.1, 85.2 }, [174606] = { 40.7, 19.1 }, [174607] = { 43, 47 }, [174686] = { 34.1, 60.2 },
	-- Cleansed Whipper Root
	[164883] = { 40.1, 85.2 }, [174624] = { 40.7, 19.1 }, [174625] = { 43, 47 }, [174687] = { 34.1, 60.2 },
	-- Corrupted Windblossom
	[173327] = { 55.2, 23.5 }, [174599] = { 55.8, 7 }, [174600] = { 57.5, 20 }, [174602] = { 38.8, 21.9 }, [174604] = { 39, 59.1 }, [174708] = { 36.6, 62 }, [174709] = { 44.8, 41.7 },
	-- Cleansed Windblossom
	[174616] = { 55.8, 7 }, [174617] = { 57.5, 20 }, [174618] = { 45.4, 18.3 }, [174620] = { 34.3, 48.7 }, [174621] = { 39, 59.1 }, [174710] = { 36.6, 62 },
}
local plantSpawns = {}
for id, p in pairs(PLANT_SPOTS) do plantSpawns[id] = { [FELWOOD] = { p } } end

local function get(kind, id, field)
	if not id then return nil end
	local fn = getter(kind)
	if not fn then return nil end
	local ok, value = pcall(fn, id, field)
	if ok and value and kind == "Object" and field == "spawns" and plantSpawns[id] then return plantSpawns[id] end
	return ok and value or nil
end

local zoneNames = {}
local function zoneName(areaID)
	if type(areaID) ~= "number" or areaID <= 0 then return nil end
	local cached = zoneNames[areaID]
	if cached ~= nil then return cached or nil end
	local name
	if C_Map and C_Map.GetAreaInfo then
		local ok, n = pcall(C_Map.GetAreaInfo, areaID)
		if ok and type(n) == "string" and n ~= "" then name = n end
	end
	if not name then -- an area the game does not name (yet): Questie's own name for it
		local utils = module("TrackerUtils")
		if utils and type(utils.GetZoneNameByID) == "function" then
			local ok, n = pcall(utils.GetZoneNameByID, utils, areaID)
			if ok and type(n) == "string" and n ~= "" then name = n end
		end
	end
	zoneNames[areaID] = name or false
	return name
end

-- The zone with the most spawns, its first coordinate
local function mainSpawn(spawns)
	if type(spawns) ~= "table" then return nil end
	local bestZone, bestList
	for zone, list in pairs(spawns) do
		if type(list) == "table" and (not bestList or #list > #bestList) then bestZone, bestList = zone, list end
	end
	local point = bestList and bestList[1]
	return bestZone, type(point) == "table" and point[1] or nil, type(point) == "table" and point[2] or nil
end

local function zonesOf(spawns, into, seen)
	for zone in pairs(type(spawns) == "table" and spawns or {}) do
		local name = zoneName(zone)
		if name and not seen[name] then seen[name] = true; into[#into + 1] = name end
	end
end

-- "Name (Zone 45.2, 60.1)" for an NPC or object
local function where(kind, id)
	local name = get(kind, id, "name")
	if not name then return nil end
	local zone, x, y = mainSpawn(get(kind, id, "spawns"))
	zone = zone or get(kind, id, "zoneID")
	local zname = zoneName(zone)
	if zname and x and y then return ("%s (%s %.1f, %.1f)"):format(name, zname, x, y) end
	if zname then return ("%s (%s)"):format(name, zname) end
	return name
end

local function firstOf(list) return type(list) == "table" and list[1] or nil end

local function starterText(id)
	local by = get("Quest", id, "startedBy")
	if type(by) ~= "table" then return nil end
	local npc, object, item = firstOf(by[1]), firstOf(by[2]), firstOf(by[3])
	if npc then return where("Npc", npc) end
	if object then return where("Object", object) end
	if item then
		local name = get("Item", item, "name")
		return name and ("item: " .. name) or nil
	end
end

local function finisherText(id)
	local by = get("Quest", id, "finishedBy")
	if type(by) ~= "table" then return nil end
	local npc, object = firstOf(by[1]), firstOf(by[2])
	if npc then return where("Npc", npc) end
	if object then return where("Object", object) end
end
-- 3.2 (user idea 34): who takes the quest in and in which zone: kind ("Npc"/"Object"), id, name, zone name
-- api.turnInBundles(groups): zone name -> number of finished quests taken in there (2 or more only)
local finisherZone = {} -- quest id -> zone name
function api.turnInBundles(groups)
	local out = {}
	local db = ns.db
	if not db or db.turnInBundle == false or type(groups) ~= "table" then return out end
	for _, g in ipairs(groups) do
		for _, q in ipairs(type(g.quests) == "table" and g.quests or {}) do
			if q.complete and q.id then
				if not finisherZone[q.id] then
					local ok, _, _, _, zone = pcall(api.questieFinisher, q.id)
					if ok and zone then finisherZone[q.id] = zone end -- not kept when unknown: Questie may load later
				end
				local z = finisherZone[q.id]
				if z then out[z] = (out[z] or 0) + 1 end
			end
		end
	end
	for z, n in pairs(out) do if n < 2 then out[z] = nil end end
	return out
end
function api.questieFinisher(id)
	local by = get("Quest", id, "finishedBy")
	if type(by) ~= "table" then return nil end
	local kind, who = "Npc", firstOf(by[1])
	if not who then kind, who = "Object", firstOf(by[2]) end
	if not who then return nil end
	local zone = mainSpawn(get(kind, who, "spawns")) or get(kind, who, "zoneID")
	return kind, who, get(kind, who, "name"), zoneName(zone)
end

-- 3.3.4: who takes a finished quest in, for its line in the tracker: name, zone name (nil: not known). Kept once found
local turnInPlace = {}
function api.turnInPlace(id)
	local t = turnInPlace[id]
	if not t then
		local ok, _, _, name, zone = pcall(api.questieFinisher, id)
		if not ok or type(name) ~= "string" or name == "" then return nil end
		t = { name, zone }
		turnInPlace[id] = t
	end
	return t[1], t[2]
end

-- Where each objective is found: creatures and objects by their spawn zones, items by what drops them.
-- The entries of one kind of a quest's Questie objectives (1 creatures, 2 objects, 3 items, 5 kill credit): only
-- table entries, so an unexpected shape (reputation is a single {faction, value} pair) is skipped, not an error.
local function objectiveEntries(objectives, i)
	local out = {}
	local kind = type(objectives) == "table" and objectives[i]
	for _, o in ipairs(type(kind) == "table" and kind or {}) do
		if type(o) == "table" then out[#out + 1] = o end
	end
	return out
end
local function firstId(objectives, i)
	local first = objectiveEntries(objectives, i)[1]
	return first and first[1]
end

local function objectiveLines(id)
	local objectives = get("Quest", id, "objectives")
	if type(objectives) ~= "table" then return {} end
	local lines = {}
	local function add(label, zones)
		if label and #zones > 0 then
			local shown = {}
			for i = 1, math.min(#zones, MAX_ZONES) do shown[i] = zones[i] end
			lines[#lines + 1] = label .. ": " .. table.concat(shown, ", ") .. (#zones > MAX_ZONES and ", ..." or "")
		end
	end
	for _, o in ipairs(objectiveEntries(objectives, 1)) do
		local zones, seen = {}, {}
		zonesOf(get("Npc", o[1], "spawns"), zones, seen)
		add(o[2] or get("Npc", o[1], "name"), zones)
	end
	for _, o in ipairs(objectiveEntries(objectives, 2)) do
		local zones, seen = {}, {}
		zonesOf(get("Object", o[1], "spawns"), zones, seen)
		add(o[2] or get("Object", o[1], "name"), zones)
	end
	for _, o in ipairs(objectiveEntries(objectives, 3)) do
		local zones, seen = {}, {}
		for _, npc in ipairs(get("Item", o[1], "npcDrops") or {}) do
			zonesOf(get("Npc", npc, "spawns"), zones, seen)
			if #zones > MAX_ZONES then break end
		end
		for _, object in ipairs(get("Item", o[1], "objectDrops") or {}) do
			zonesOf(get("Object", object, "spawns"), zones, seen)
			if #zones > MAX_ZONES then break end
		end
		add(o[2] or get("Item", o[1], "name"), zones)
	end
	return lines
end

local function previousOf(id)
	return firstOf(get("Quest", id, "preQuestSingle")) or firstOf(get("Quest", id, "preQuestGroup"))
end

local function questName(id)
	return (C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)) or get("Quest", id, "name") or ("#" .. id)
end
-- a quest's name from Questie (nil without it); the guide's later steps use it (Objectives/tracker/Rows.lua)
function api.questieQuestTitle(id)
	if not (id and api.questieOn and api.questieOn()) then return nil end
	local n = get("Quest", id, "name")
	return type(n) == "string" and n or nil
end

-- The whole chain in order: back through the prerequisites, this quest, forward through nextQuestInChain
-- (cycle-safe, MAX_CHAIN each way). Returns the list and this quest's position, or nil when it is not in a chain.
local function chainList(id)
	local back, seen, cursor = {}, { [id] = true }, id
	while #back < MAX_CHAIN do
		local prev = previousOf(cursor)
		if not prev or seen[prev] then break end
		seen[prev] = true
		back[#back + 1], cursor = prev, prev
	end
	local list = {}
	for i = #back, 1, -1 do list[#list + 1] = back[i] end
	list[#list + 1] = id
	local position = #list
	cursor = id
	while #list - position < MAX_CHAIN do
		local nxt = get("Quest", cursor, "nextQuestInChain")
		if type(nxt) ~= "number" or nxt == 0 or seen[nxt] then break end
		seen[nxt] = true
		list[#list + 1], cursor = nxt, nxt
	end
	if #list == 1 then return nil end
	return list, position
end

-- Quest -> reward items, from Questie's item data (Item.questRewards is item -> quests): built once, a slice of items
-- per frame (a single pass over every item would risk the client's script time limit). nil while building.
local rewardIndex, building
-- 3.3.4 (stutter): Questie's data is read a slice a frame: at most PER_FRAME entries and SLICE_MS milliseconds (it was
-- 1,500 entries whatever they took), and nothing in a fight. slice(i, count, each) -> the next entry to read
local PER_FRAME, SLICE_MS = 1500, 3
local function slice(i, count, each)
	if InCombatLockdown and InCombatLockdown() then return i end
	local clock = type(debugprofilestop) == "function" and debugprofilestop or nil
	local start = clock and clock()
	local stop = math.min(i + PER_FRAME - 1, count)
	for n = i, stop do
		each(n)
		if start and n % 20 == 0 and clock() - start > SLICE_MS then return n + 1 end
	end
	return stop + 1
end
local function buildRewardIndex()
	if rewardIndex or building then return end
	-- every item Questie knows: LibQuestieDB's list, else the QuestieDB module's item pointers (keys)
	local ok, ids
	local lib = root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")
	if type(lib) == "table" and type(lib.Item) == "table" and type(lib.Item.GetAllIds) == "function" then
		ok, ids = pcall(lib.Item.GetAllIds)
	else
		local qdb = module("QuestieDB")
		if qdb and type(qdb.ItemPointers) == "table" then
			ids = {}
			for id in pairs(qdb.ItemPointers) do ids[#ids + 1] = id end
			ok = true
		end
	end
	if not ok or type(ids) ~= "table" then rewardIndex = {} return end
	building = true
	local index, i = {}, 1
	local ticker
	ticker = C_Timer.NewTicker(0, ftpTimed("Tracker/Questie timer", function()
		i = slice(i, #ids, function(n)
			local item = ids[n]
			local quests = get("Item", item, "questRewards")
			if type(quests) == "table" then
				for _, quest in ipairs(quests) do
					index[quest] = index[quest] or {}
					table.insert(index[quest], item)
				end
			end
		end)
		if i > #ids then
			ticker:Cancel()
			rewardIndex, building = index, false
			if api.refreshQuestTooltip then api.refreshQuestTooltip() end
			if api.refreshPrereqs then api.refreshPrereqs() end -- the journal's reward items
		end
	end))
end

local function rewardItems(quest)
	if not rewardIndex then buildRewardIndex() return nil end
	return rewardIndex[quest] or {}
end

-- R106-75: the item's name in its rarity's colour (user: the chain's reward items uncoloured): the quality from the
-- game's item data; not loaded yet, the item is asked for and the open tooltip is drawn again when it arrives
local waitingItems = {}
local function itemText(item)
	local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
	local name = getInfo and getInfo(item)
	name = name or get("Item", item, "name") or ("item " .. item)
	local quality = api.itemQuality and api.itemQuality(item, nil, nil)
	local hex = quality and api.qualityHex and api.qualityHex(quality)
	if hex then return hex .. name .. "|r" end
	if type(item) == "number" and C_Item and C_Item.RequestLoadItemDataByID then
		waitingItems[item] = true
		pcall(C_Item.RequestLoadItemDataByID, item)
	end
	return name
end

-- Experience as Questie computes it (its QuestXP module: level-adjusted, 0 at max level), gold from the game's
-- quest data (0 when the game has not seen that quest yet).
local function questXP(quest)
	local questXPModule = module("QuestXP")
	if not (questXPModule and questXPModule.GetQuestLogRewardXP and questXPModule.db) then return 0 end
	local ok, xp = pcall(questXPModule.GetQuestLogRewardXP, questXPModule, quest)
	return ok and tonumber(xp) or 0
end
local function questMoney(quest)
	if not GetQuestLogRewardMoney then return 0 end
	local ok, money = pcall(GetQuestLogRewardMoney, quest)
	return ok and tonumber(money) or 0
end

local function isDone(quest)
	if C_QuestLog.IsQuestFlaggedCompleted then
		local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, quest)
		return ok and done
	end
end

-- What finishing a quest unlocks: quest -> the quests that name it as a prerequisite (preQuestSingle: any one of them
-- opens the quest; preQuestGroup: all of them). Built once from every quest Questie knows, a slice per frame like the
-- reward index; nil while building.
local unlockIndex, unlockBuilding
local function buildUnlockIndex()
	if unlockIndex or unlockBuilding then return end
	local ok, ids
	local lib = root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")
	if type(lib) == "table" and type(lib.Quest) == "table" and type(lib.Quest.GetAllIds) == "function" then
		ok, ids = pcall(lib.Quest.GetAllIds)
	else
		local qdb = module("QuestieDB")
		if qdb and type(qdb.QuestPointers) == "table" then
			ids = {}
			for id in pairs(qdb.QuestPointers) do ids[#ids + 1] = id end
			ok = true
		end
	end
	if not ok or type(ids) ~= "table" then unlockIndex = {} return end
	unlockBuilding = true
	local index, i = {}, 1
	local ticker
	ticker = C_Timer.NewTicker(0, ftpTimed("Tracker/Questie timer", function()
		i = slice(i, #ids, function(n)
			local quest = ids[n]
			for _, field in ipairs({ "preQuestSingle", "preQuestGroup" }) do
				local pre = get("Quest", quest, field)
				if type(pre) == "table" then
					for _, required in ipairs(pre) do
						if type(required) == "number" then
							index[required] = index[required] or {}
							table.insert(index[required], { quest = quest, group = field == "preQuestGroup" and pre or nil })
						end
					end
				end
			end
		end)
		if i > #ids then
			ticker:Cancel()
			unlockIndex, unlockBuilding = index, false
			if api.refreshQuestTooltip then api.refreshQuestTooltip() end
		end
	end))
end

-- a quest this character can take: Questie's requiredRaces / requiredClasses masks (bit raceID-1 / classID-1; 0 or
-- none: everyone)
local function forPlayer(quest)
	local band = _G.bit and _G.bit.band
	if not band then return true end
	local races = tonumber(get("Quest", quest, "requiredRaces"))
	if races and races > 0 then
		local raceID = select(3, UnitRace("player"))
		if raceID and band(races, 2 ^ (raceID - 1)) == 0 then return false end
	end
	local classes = tonumber(get("Quest", quest, "requiredClasses"))
	if classes and classes > 0 then
		local classID = select(3, UnitClass("player"))
		if classID and band(classes, 2 ^ (classID - 1)) == 0 then return false end
	end
	return true
end

-- The quests finishing `id` opens for you (not done yet, for your race and class, not in `skip`), each
-- { quest, chainSize = quests in the new chain it starts (it leads on to others),
--   alsoNeeds = { names of the other prerequisites not done yet } }. nil while the index is building.
local function unlocksOf(id, skip)
	if not unlockIndex then buildUnlockIndex() return nil end
	local out, seen = {}, {}
	for _, entry in ipairs(unlockIndex[id] or {}) do
		local quest = entry.quest
		if not seen[quest] and not (skip and skip[quest]) and not isDone(quest) and forPlayer(quest) then
			seen[quest] = true
			local item = { quest = quest }
			-- a new chain: it leads on (nextQuestInChain); its length counted forward from it
			local size, cursor, walked = 1, quest, { [quest] = true }
			while size <= MAX_CHAIN do
				local nxt = get("Quest", cursor, "nextQuestInChain")
				if type(nxt) ~= "number" or nxt == 0 or walked[nxt] then break end
				walked[nxt] = true
				size, cursor = size + 1, nxt
			end
			if size > 1 then item.chainSize = size end
			if entry.group then
				for _, other in ipairs(entry.group) do
					if other ~= id and type(other) == "number" and not isDone(other) then
						item.alsoNeeds = item.alsoNeeds or {}
						item.alsoNeeds[#item.alsoNeeds + 1] = questName(other)
					end
				end
			end
			out[#out + 1] = item
		end
	end
	table.sort(out, function(a, b)
		local la, lb = tonumber(get("Quest", a.quest, "questLevel")) or 0, tonumber(get("Quest", b.quest, "questLevel")) or 0
		if la ~= lb then return la < lb end
		return a.quest < b.quest
	end)
	return out
end

-- Ctrl held, or the tooltip measuring its Ctrl width (Extras.lua api.setChainCtrl)
local forceCtrl = false
function api.setChainCtrl(on) forceCtrl = on and true or false end
local function ctrlDown() return forceCtrl or IsControlKeyDown() end

-- What finishing this quest and finishing its chain open (quests the chain shows are left out): now, later, and
-- whether the index is still building
local function unlockSets(id)
	if ns.db.questieUnlocks == false then return {}, {}, false end
	local list = ns.db.questieChain ~= false and chainList(id) or nil
	local skip = {}
	for _, quest in ipairs(list or {}) do skip[quest] = true end
	local nxt = get("Quest", id, "nextQuestInChain")
	if type(nxt) == "number" then skip[nxt] = true end
	local now = unlocksOf(id, skip)
	local final = list and list[#list] ~= id and list[#list] or nil
	local later = final and unlocksOf(final, skip) or {}
	if now == nil or later == nil then return {}, {}, true end
	return now, later, false, list
end

-- the tooltip may change with Ctrl (a chain, or what it unlocks, to show)
function api.chainTooltip(id)
	if not (id and api.questieOn()) then return false end
	if ns.db.questieChain ~= false and chainList(id) ~= nil then return true end
	local now, later = unlockSets(id)
	return #now > 0 or #later > 0
end

-- Follow-up, chain (whole chain while Ctrl is held), the chain's final reward and totals.
local function addChainLines(tip, id)
	local db = ns.db
	if db.questieChain == false then return end
	local list, position = chainList(id)
	local nxt = get("Quest", id, "nextQuestInChain")
	if type(nxt) ~= "number" or nxt == 0 then nxt = nil end
	if not (list or nxt) then return end
	tip:AddLine(" ")
	if nxt then tip:AddLine("Follow-up: |cffffffff" .. questName(nxt) .. "|r", 0.6, 0.8, 1, true) end
	if list then
		tip:AddLine(("Chain: quest %d of %d"):format(position, #list), 0.6, 0.8, 1)
		if ctrlDown() then
			for i, quest in ipairs(list) do
				local level = get("Quest", quest, "questLevel")
				local label = ("%d. %s%s"):format(i, questName(quest), level and (" [" .. level .. "]") or "")
				if i == position then tip:AddLine("> " .. label, 1, 0.82, 0, true)
				elseif isDone(quest) then tip:AddLine("  " .. label, 0.5, 0.5, 0.5, true)
				else tip:AddLine("  " .. label, 1, 1, 1, true) end
			end
		else
			local now, later = unlockSets(id)
			local unlocksToo = #now > 0 or #later > 0
			tip:AddLine((db.questieChainReward and "Hold Ctrl to see the whole chain, its final reward and total"
				or "Hold Ctrl to see the whole chain") .. (unlocksToo and ", and what it unlocks" or ""), 0.5, 0.5, 0.5, true)
			if db.questieChainReward then buildRewardIndex() end -- ready by the time Ctrl is pressed
		end
	end
	-- the final reward and the chain total only while Ctrl is held (with the whole chain)
	if db.questieChainReward and list and ctrlDown() then
		local final = list[#list]
		tip:AddLine("Chain ends with: |cffffffff" .. questName(final) .. "|r", 0.6, 0.8, 1, true)
		local items = rewardItems(final)
		if items == nil then
			tip:AddLine("  reward items: loading...", 0.5, 0.5, 0.5)
		else
			-- 3.3.4 (user: "Give the chain item rewards item pictures"): round pictures, as the quest's own rewards (Extras.lua)
			local decor = api.tipDecor and api.tipDecor(tip)
			local getIcon = C_Item and C_Item.GetItemIconByID or rawget(_G, "GetItemIcon")
			for _, item in ipairs(items) do
				local ok, icon = pcall(getIcon or function() end, item)
				icon = ok and not (issecretvalue and issecretvalue(icon)) and icon or nil
				if icon and decor then
					tip:AddLine(decor:room(28, 24) .. itemText(item), 1, 1, 1)
					local q = api.itemQuality and api.itemQuality(item, nil, nil)
					local c = type(q) == "number" and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
					decor:icon(icon, 22, c and c.r and { c.r, c.g, c.b } or nil, 0)
				else
					tip:AddLine((icon and "|T" .. icon .. ":16:16|t " or "  ") .. itemText(item), 1, 1, 1, true)
				end
			end
		end
		local finalMoney = questMoney(final)
		if finalMoney > 0 and api.tipGold then tip:AddLine("  " .. api.tipGold(finalMoney), 1, 1, 1) end
		local xp, money = 0, 0
		for i = position, #list do
			xp = xp + questXP(list[i])
			money = money + questMoney(list[i])
		end
		local parts = {}
		if xp > 0 then parts[#parts + 1] = ("|cffb087ff%d xp|r"):format(xp) end
		if money > 0 and api.tipGold then parts[#parts + 1] = api.tipGold(money) end
		if #parts > 0 then
			tip:AddLine(("Chain total (quests %d-%d): "):format(position, #list) .. table.concat(parts, "  "), 0.6, 0.8, 1, true)
		end
	end
end


-- What finishing this quest, and finishing its chain, opens: while Ctrl is held, the quests with their level, and
-- whether each starts a new chain; without Ctrl a hint (the chain's hint says it when there is a chain).
local function unlockLine(tip, item)
	local level = get("Quest", item.quest, "questLevel")
	local label = questName(item.quest) .. (level and (" [" .. level .. "]") or "")
	local note = ""
	if item.chainSize then note = (" |cff9ad0ffstarts a new chain of %d quests|r"):format(item.chainSize) end
	tip:AddLine("  " .. label .. note, 1, 1, 1, true)
	if item.alsoNeeds then
		tip:AddLine("    also needs: " .. table.concat(item.alsoNeeds, ", "), 0.6, 0.6, 0.6, true)
	end
end
local function addUnlockLines(tip, id)
	if ns.db.questieUnlocks == false then return end
	local now, later, loading, list = unlockSets(id)
	if loading then
		if ctrlDown() then tip:AddLine(" "); tip:AddLine("Unlocks: loading...", 0.5, 0.5, 0.5) end
		return
	end
	local hasNow, hasLater = #now > 0, #later > 0
	if not (hasNow or hasLater) then return end
	if not ctrlDown() then
		if not list then -- no chain hint: say it here
			tip:AddLine(" ")
			tip:AddLine("Hold Ctrl to see what this quest unlocks", 0.5, 0.5, 0.5)
		end
		return
	end
	tip:AddLine(" ")
	if hasNow then
		tip:AddLine("Finishing this quest unlocks:", 0.6, 0.8, 1)
		for _, item in ipairs(now) do unlockLine(tip, item) end
	end
	if hasLater then
		tip:AddLine("Finishing the chain unlocks:", 0.6, 0.8, 1)
		for _, item in ipairs(later) do unlockLine(tip, item) end
	end
end

-- Tooltip lines (Extras.lua questTooltip calls this after the objectives).
function api.addQuestieLines(tip, id)
	if not (id and api.questieOn()) then return end
	local giver, turnIn = starterText(id), finisherText(id)
	local objectives = objectiveLines(id)
	if giver or turnIn or #objectives > 0 then
		tip:AddLine(" ")
		tip:AddLine("Questie", 1, 0.82, 0)
		if giver then tip:AddLine("Quest giver: |cffffffff" .. giver .. "|r", 0.8, 0.8, 0.8, true) end
		if turnIn then tip:AddLine("Turn in: |cffffffff" .. turnIn .. "|r", 0.8, 0.8, 0.8, true) end
		if #objectives > 0 then
			tip:AddLine("Objectives found in:", 0.8, 0.8, 0.8)
			for _, line in ipairs(objectives) do tip:AddLine("  " .. line, 1, 1, 1, true) end
		end
	end
	addChainLines(tip, id)
	addUnlockLines(tip, id)
end

-- Raid attunement quests: Questie has no attunement flag, so the attunement chains are found from their final
-- quests (IDs as tagged in Questie's Database/Corrections/questTagInfoCorrections.lua, except the Naxxramas ones):
-- every quest that leads to one (back through preQuestSingle/preQuestGroup) or continues into one (forward through
-- nextQuestInChain) belongs to that attunement; a quest named "...Attunement..." does too.
local ATTUNEMENT_FINALS = {
	[6502] = true, [6602] = true,                   -- Onyxia: Drakefire Amulet / Blood of the Black Dragon Champion
	[7848] = true,                                  -- Molten Core: Attunement to the Core
	[7761] = true,                                  -- Blackwing Lair: Blackhand's Command
	[9121] = true, [9122] = true, [9123] = true,    -- Naxxramas: The Dread Citadel (not in Questie's tag file)
	[9836] = true,                                  -- Karazhan: The Master's Touch
	[10901] = true, [13431] = true,                 -- Serpentshrine Cavern: The Cudgel of Kar'desh
	[10888] = true, [13430] = true,                 -- Tempest Keep: Trial of the Naaru: Magtheridon
	[10445] = true, [13432] = true,                 -- Mount Hyjal: The Vials of Eternity
	[11052] = true,                                 -- Tempest Keep (Questie's "SSC + TK attunements")
}
local attunementSet -- the finals and every quest leading to them (built once, when first needed)
local function buildAttunementSet()
	attunementSet = {}
	local queue = {}
	for id in pairs(ATTUNEMENT_FINALS) do attunementSet[id] = true; queue[#queue + 1] = id end
	local steps = 0
	while #queue > 0 and steps < 2000 do
		steps = steps + 1
		local id = table.remove(queue)
		for _, field in ipairs({ "preQuestSingle", "preQuestGroup" }) do
			for _, prev in ipairs(type(get("Quest", id, field)) == "table" and get("Quest", id, field) or {}) do
				if type(prev) == "number" and not attunementSet[prev] then
					attunementSet[prev] = true
					queue[#queue + 1] = prev
				end
			end
		end
	end
end

-- Raids whose final quest is best known by name (English names; compared while walking a chain, so no name index of
-- the whole database is built).
local ATTUNEMENT_NAMES = { ["The Master's Key"] = true, ["The Dread Citadel - Naxxramas"] = true, ["The Vials of Eternity"] = true }
local function attunementName(quest)
	local name = get("Quest", quest, "name")
	return type(name) == "string" and (ATTUNEMENT_NAMES[name] or name:find("Attunement", 1, true)) and true or false
end
-- A quest counts when it is in that set, or it or a quest its chain leads to (nextQuestInChain and childQuests, at
-- most MAX_VISIT quests) is in the set or has an attunement name.
local MAX_VISIT = 300
local attuneCache = {}
function api.isAttunement(id)
	if not (id and api.questieOn()) then return false end
	if attuneCache[id] ~= nil then return attuneCache[id] end
	if not attunementSet then buildAttunementSet() end
	local found = attunementSet[id] or attunementName(id)
	local seen, queue, head = { [id] = true }, { id }, 1
	while not found and head <= #queue and #queue <= MAX_VISIT do
		local quest = queue[head]
		head = head + 1
		local nxt = get("Quest", quest, "nextQuestInChain")
		if type(nxt) == "number" and nxt ~= 0 and not seen[nxt] then
			if attunementSet[nxt] or attunementName(nxt) then found = true end
			seen[nxt] = true
			queue[#queue + 1] = nxt
		end
		local children = get("Quest", quest, "childQuests")
		for _, child in ipairs(type(children) == "table" and children or {}) do
			if attunementSet[child] or attunementName(child) then found = true end
			if not seen[child] then seen[child] = true; queue[#queue + 1] = child end
		end
	end
	attuneCache[id] = found
	return found
end

-- The zone where a quest is done, for sorting and zone headers: once complete the turn-in's zone; otherwise its
-- objectives' (first creature, object, then item source); else Questie's quest zone.
local zoneCache, zoneCacheComplete = {}, {}
local function computeZone(id, complete)
	if complete then
		local by = get("Quest", id, "finishedBy")
		local npc = type(by) == "table" and firstOf(by[1])
		local object = type(by) == "table" and firstOf(by[2])
		local zone = npc and (mainSpawn(get("Npc", npc, "spawns")) or get("Npc", npc, "zoneID"))
			or object and (mainSpawn(get("Object", object, "spawns")) or get("Object", object, "zoneID"))
		local name = zoneName(zone)
		if name then return name end
	else
		local objectives = get("Quest", id, "objectives")
		if type(objectives) == "table" then
			local npc = firstId(objectives, 1)
			local object = firstId(objectives, 2)
			local item = firstId(objectives, 3)
			local zone
			if npc then zone = mainSpawn(get("Npc", npc, "spawns")) or get("Npc", npc, "zoneID") end
			if not zone and object then zone = mainSpawn(get("Object", object, "spawns")) or get("Object", object, "zoneID") end
			if not zone and item then
				local dropper = firstOf(get("Item", item, "npcDrops"))
				if dropper then zone = mainSpawn(get("Npc", dropper, "spawns")) or get("Npc", dropper, "zoneID") end
			end
			local name = zoneName(zone)
			if name then return name end
		end
	end
	return zoneName(get("Quest", id, "zoneOrSort"))
end

function api.questieZone(id)
	if not (id and api.questieOn()) then return nil end
	local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) and true or false
	if zoneCache[id] == nil or zoneCacheComplete[id] ~= complete then
		zoneCache[id] = computeZone(id, complete) or false
		zoneCacheComplete[id] = complete
	end
	return zoneCache[id] or nil
end

-- Where a quest is done, as map points for the closest-quest sort (ZoneSort.lua): {areaID, x, y} with Questie's 0-100
-- coordinates. Incomplete: every spawn of its objectives (creatures, objects, the creatures/objects that drop its
-- items); none of those, or complete: its turn-in NPC/object. Capped, cached per quest and completion state.
local MAX_POINTS = 80
local pointCache, pointComplete = {}, {}
local function addSpawns(out, spawns)
	if type(spawns) ~= "table" then return end
	for area, list in pairs(spawns) do
		if type(area) == "number" and type(list) == "table" then
			for _, point in ipairs(list) do
				if #out >= MAX_POINTS then return end
				if type(point) == "table" and type(point[1]) == "number" and type(point[2]) == "number"
					and point[1] >= 0 and point[2] >= 0 then
					out[#out + 1] = { area, point[1], point[2] }
				end
			end
		end
	end
end
local function addThing(out, kind, id)
	-- (3.3.4: full: no need to read the other mobs, an item can have over 700)
	if id and #out < MAX_POINTS then addSpawns(out, get(kind, id, "spawns")) end
end
local function dropsOf(item, field)
	local t = get("Item", item, field)
	return type(t) == "table" and t or {}
end
local function computePoints(id, complete)
	local out = {}
	if not complete then
		local objectives = get("Quest", id, "objectives")
		if type(objectives) == "table" then
			for _, entry in ipairs(type(objectives[1]) == "table" and objectives[1] or {}) do
				addThing(out, "Npc", type(entry) == "table" and entry[1] or nil)
			end
			for _, entry in ipairs(type(objectives[2]) == "table" and objectives[2] or {}) do
				addThing(out, "Object", type(entry) == "table" and entry[1] or nil)
			end
			for _, entry in ipairs(type(objectives[3]) == "table" and objectives[3] or {}) do
				local item = type(entry) == "table" and entry[1] or nil
				if item then
					for _, npc in ipairs(dropsOf(item, "npcDrops")) do
						addThing(out, "Npc", npc)
					end
					for _, object in ipairs(dropsOf(item, "objectDrops")) do
						addThing(out, "Object", object)
					end
				end
			end
			-- kill credit objectives: {{npcIds...}, rootNpc, text}
			for _, entry in ipairs(type(objectives[5]) == "table" and objectives[5] or {}) do
				local ids = type(entry) == "table" and entry[1]
				for _, npc in ipairs(type(ids) == "table" and ids or {}) do addThing(out, "Npc", npc) end
			end
		end
	end
	if #out == 0 then
		local by = get("Quest", id, "finishedBy")
		for _, npc in ipairs(type(by) == "table" and type(by[1]) == "table" and by[1] or {}) do addThing(out, "Npc", npc) end
		for _, object in ipairs(type(by) == "table" and type(by[2]) == "table" and by[2] or {}) do addThing(out, "Object", object) end
	end
	return out
end

function api.questiePoints(id)
	if not (id and api.questieOn()) then return nil end
	local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id) and true or false
	if pointCache[id] == nil or pointComplete[id] ~= complete then
		local ok, points = pcall(computePoints, id, complete)
		pointCache[id] = ok and points or {}
		pointComplete[id] = complete
	end
	return pointCache[id]
end

-- 3.2.2 (user: the big quest item button showed at Flame Crest for "Egg Collection": "I'm not near this objective"):
-- the places for the big quest item button (QuestAction.lua). As questiePoints, but (1) an objective the game says is
-- finished is left out ("Collectronic Module 1/1": its place is the quest giver, where you stand), and (2) a place in
-- a dungeon or raid is left out (the eggs are inside Blackrock Spire; the item does not work outside). Not cached:
-- the finished objectives change; called only for tracked quests with an item.
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function isInstanceArea(area)
	-- (user: the marker still under the ground on The Molten Span) Questie's own list of dungeon areas first: Questie can
	-- tie a dungeon's area to the zone outside (a "Zone" map), so the map type alone missed Blackrock Depths
	local zoneDB = module("ZoneDB")
	if zoneDB and type(zoneDB.IsDungeonZone) == "function" then
		local ok, yes = pcall(zoneDB.IsDungeonZone, area)
		if ok and yes then return true end
	end
	local map = api.questieUiMap and api.questieUiMap(area)
	if not map then return true end -- no game map for it: Questie's instance areas have none
	local ok, info = pcall(C_Map.GetMapInfo, map)
	local t = ok and type(info) == "table" and info.mapType
	local enum = Enum and Enum.UIMapType
	return type(t) == "number" and enum and enum.Dungeon and t >= enum.Dungeon or false
end
api.questieIsInstanceArea = isInstanceArea -- (tests)
-- 3.2.2 (user's /ftp marker: quest 7201's only place was area 10074, the whole Eastern Kingdoms map): a place on a
-- continent, the world or the cosmic map is a rough placeholder, not a real spot, so it does not count
local function isRoughArea(area)
	local map = api.questieUiMap and api.questieUiMap(area)
	if not map then return false end
	local ok, info = pcall(C_Map.GetMapInfo, map)
	local t = ok and type(info) == "table" and info.mapType
	local enum = Enum and Enum.UIMapType
	return type(t) == "number" and enum and enum.Continent and t <= enum.Continent or false
end
api.questieIsRoughArea = isRoughArea -- (tests)
-- wanted: { [objective number] = true }, only these count as open (3.3.2, StepMarkers.lua); nil: all
local function finishedNames(id, wanted)
	local done, open = {}, {}
	local objs = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(id)
	for i, o in ipairs(type(objs) == "table" and objs or {}) do
		local text = o.text
		if type(text) == "string" and not isSecret(text) then
			if o.finished or wanted and not wanted[i] then done[#done + 1] = text:lower() else open[#open + 1] = text:lower() end
		end
	end
	-- a name is finished when a finished objective names it and no open one does
	return function(name)
		if type(name) ~= "string" or isSecret(name) or name == "" then return false end
		name = name:lower()
		for _, t in ipairs(open) do if t:find(name, 1, true) then return false end end
		for _, t in ipairs(done) do if t:find(name, 1, true) then return true end end
		return false
	end
end
-- nil: Questie knows no place for an open objective (the caller uses the quest's map marker then); an empty list:
-- the open objectives are only inside dungeons (no button outside). Kept ACTION_KEEP seconds per quest.
local ACTION_KEEP = 3
local actionCache = {}
local function computeActionPoints(id, wanted)
	local out = {}
	local objectives = get("Quest", id, "objectives")
	if type(objectives) ~= "table" then return nil end
	local finished = finishedNames(id, wanted)
	local known = false
	local skip = {} -- area -> a dungeon or a rough place (asked once per area, not once per unit)
	local function add(kind, thing)
		if not thing then return end
		if #out >= MAX_POINTS then return end -- full: the other units (some items have hundreds) are not read
		local spawns = get(kind, thing, "spawns")
		if type(spawns) ~= "table" or next(spawns) == nil then return end
		known = true
		local keep = {}
		for area, list in pairs(spawns) do
			if type(area) == "number" then
				if skip[area] == nil then skip[area] = isInstanceArea(area) or isRoughArea(area) end
				if not skip[area] then keep[area] = list end
			end
		end
		addSpawns(out, keep)
	end
	for _, entry in ipairs(type(objectives[1]) == "table" and objectives[1] or {}) do
		local npc = type(entry) == "table" and entry[1] or nil
		if npc and not finished(get("Npc", npc, "name")) then add("Npc", npc) end
	end
	for _, entry in ipairs(type(objectives[2]) == "table" and objectives[2] or {}) do
		local object = type(entry) == "table" and entry[1] or nil
		if object and not finished(get("Object", object, "name")) then add("Object", object) end
	end
	for _, entry in ipairs(type(objectives[3]) == "table" and objectives[3] or {}) do
		local item = type(entry) == "table" and entry[1] or nil
		if item and not finished(get("Item", item, "name")) then
			for _, npc in ipairs(dropsOf(item, "npcDrops")) do add("Npc", npc) end
			for _, object in ipairs(dropsOf(item, "objectDrops")) do add("Object", object) end
		end
	end
	for _, entry in ipairs(type(objectives[5]) == "table" and objectives[5] or {}) do
		local ids = type(entry) == "table" and entry[1]
		if not finished(type(entry) == "table" and entry[3] or nil) then
			for _, npc in ipairs(type(ids) == "table" and ids or {}) do add("Npc", npc) end
		end
	end
	if not known then return nil end
	return out
end
function api.questieActionPoints(id, wanted)
	if not (id and api.questieOn()) then return nil end
	local now = GetTime and GetTime() or 0
	local key = id
	if wanted then
		local list = {}
		for i in pairs(wanted) do list[#list + 1] = i end
		table.sort(list)
		key = id .. ":" .. table.concat(list, ",")
	end
	local c = actionCache[key]
	if c and now - c.at < ACTION_KEEP then return c.points or nil end
	local ok, points = pcall(computeActionPoints, id, wanted)
	if not ok then points = nil end
	actionCache[key] = { at = now, points = points or false }
	return points
end

-- 3.3.3 (StepMarkers.lua): where an item is: the units and objects that have it, out in the world. nil: not known
function api.questieItemPoints(item)
	if not (item and api.questieOn()) then return nil end
	local out, skip, known = {}, {}, false
	for _, from in ipairs({ { "Object", "objectDrops" }, { "Npc", "npcDrops" } }) do
		local ids = get("Item", item, from[2])
		for _, id in ipairs(type(ids) == "table" and ids or {}) do
			if #out >= MAX_POINTS then break end
			local spawns = get(from[1], id, "spawns")
			local keep = {}
			for area, list in pairs(type(spawns) == "table" and spawns or {}) do
				known = true
				if type(area) == "number" then
					if skip[area] == nil then skip[area] = isInstanceArea(area) or isRoughArea(area) end
					if not skip[area] then keep[area] = list end
				end
			end
			addSpawns(out, keep)
		end
	end
	return known and out or nil
end

-- the name of one of Questie's areas (the game's name for it, else Questie's)
function api.questieZoneName(areaID) return zoneName(areaID) end

-- Questie's map of its area IDs to the game's map IDs
function api.questieUiMap(areaID)
	local zoneDB = module("ZoneDB")
	if not (zoneDB and zoneDB.GetUiMapIdByAreaId) then return nil end
	local ok2, map = pcall(zoneDB.GetUiMapIdByAreaId, zoneDB, areaID)
	return ok2 and type(map) == "number" and map or nil
end

-- 3.1 breadcrumbs (the idea from Questline): a quest that only sends you on to another quest's giver
-- (Questie's breadcrumbForQuestId) is not worth showing once that quest is done or already in the log
local function doneOrInLog(id)
	if C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) then return true end
	local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
	return index ~= nil and index > 0
end
function api.questieBreadcrumbDone(id)
	if ns.db and ns.db.breadcrumbHide == false then return false end
	local target = get("Quest", id, "breadcrumbForQuestId")
	if type(target) == "table" then target = target[1] end
	return type(target) == "number" and target > 0 and doneOrInLog(target) or false
end

-- 3.1 guides (Guides.lua): every quest ID Questie knows, or nil
local function allQuestIds()
	local lib = root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")
	if type(lib) == "table" and type(lib.Quest) == "table" and type(lib.Quest.GetAllIds) == "function" then
		local ok, ids = pcall(lib.Quest.GetAllIds)
		if ok and type(ids) == "table" then return ids end
	end
	local qdb = module("QuestieDB")
	if qdb and type(qdb.QuestPointers) == "table" then
		local ids = {}
		for id in pairs(qdb.QuestPointers) do ids[#ids + 1] = id end
		return ids
	end
	return nil
end

-- The guides' data, worked out once from Questie's quests, a frame at a time; nil while building.
--   books:   the library book quests. Such a quest starts both at a librarian NPC and at the book (an object) and is
--            turned in at that same NPC; a librarian takes eight or more of them. { quest, name, object, item }
--   named:   [quest name] = { quest IDs } for the names in want (the sleeping bag chain's first quest)
local guideData, guideBuilding
local guideWaiters = {}
function api.questieGuideData(want, onReady)
	if guideData then return guideData end
	if onReady then
		local have = false
		for _, fn in ipairs(guideWaiters) do if fn == onReady then have = true end end
		if not have then guideWaiters[#guideWaiters + 1] = onReady end
	end
	if guideBuilding or not api.questieOn() then return nil end
	local ids = allQuestIds()
	if not ids then return nil end
	guideBuilding = true
	local byNpc, named, i = {}, {}, 1
	local wanted = {}
	for _, n in ipairs(want or {}) do wanted[n] = true end
	local ticker
	ticker = C_Timer.NewTicker(0, ftpTimed("Tracker/Questie timer", function()
		i = slice(i, #ids, function(n)
			local quest = ids[n]
			local by = get("Quest", quest, "startedBy")
			if type(by) == "table" and type(by[1]) == "table" and type(by[2]) == "table" and by[1][1] and by[2][1] then
				local fin = get("Quest", quest, "finishedBy")
				local npc = type(fin) == "table" and type(fin[1]) == "table" and fin[1][1]
				if npc and npc == by[1][1] then
					byNpc[npc] = byNpc[npc] or {}
					table.insert(byNpc[npc], { quest = quest, object = by[2][1] })
				end
			end
			if next(wanted) then
				local name = get("Quest", quest, "name")
				if type(name) == "string" and wanted[name] then
					named[name] = named[name] or {}
					table.insert(named[name], quest)
				end
			end
		end)
		if i > #ids then
			ticker:Cancel()
			local books = {}
			for _, list in pairs(byNpc) do
				if #list >= 8 then
					for _, e in ipairs(list) do
						if forPlayer(e.quest) then
							local name = get("Quest", e.quest, "name")
							local objectives = get("Quest", e.quest, "objectives")
							local items = type(objectives) == "table" and objectives[3]
							local item = type(items) == "table" and type(items[1]) == "table" and items[1][1] or nil
							books[#books + 1] = { quest = e.quest, name = type(name) == "string" and name or ("Quest " .. e.quest),
								object = e.object, item = item }
						end
					end
				end
			end
			table.sort(books, function(a, b) return a.name < b.name end)
			guideData, guideBuilding = { books = books, named = named }, false
			for _, fn in ipairs(guideWaiters) do pcall(fn) end
			wipe(guideWaiters)
		end
	end))
	return nil
end

-- the quests finishing `id` opens (Questie's preQuest links, from the unlock index); nil while it is building
function api.questieNextQuests(id)
	if not unlockIndex then buildUnlockIndex() return nil end
	local out = {}
	for _, entry in ipairs(unlockIndex[id] or {}) do
		if forPlayer(entry.quest) then out[#out + 1] = entry.quest end
	end
	return out
end
api.questieForPlayer = function(id) return forPlayer(id) end
api.questieUnlocks = function(id) return unlocksOf(id) end -- (3.3.4: WhatNext.lua)

-- the first spawn of an NPC or object: map, x, y (0-1), zone name
function api.questieSpot(kind, id)
	local zone, x, y = mainSpawn(get(kind, id, "spawns"))
	if not zone then return nil end
	local map = api.questieUiMap(zone)
	return map, x and x / 100, y and y / 100, zoneName(zone)
end
function api.questieGet(kind, id, field) return get(kind, id, field) end
-- 3.2 (Chains.lua): every Questie quest that keep(questID, get) accepts, read a frame at a time like the guides' data;
-- cached by name. nil while reading (onReady runs when done); a list of quest IDs after.
local scans = {}
function api.questieScan(name, keep, onReady)
	local s = scans[name]
	if s and s.done then return s.list end
	if s then
		if onReady then s.waiters[#s.waiters + 1] = onReady end
		return nil
	end
	if not api.questieOn() then return nil end
	local ids = allQuestIds()
	if not ids or not (C_Timer and C_Timer.NewTicker) then return nil end
	s = { list = {}, waiters = {}, done = false }
	if onReady then s.waiters[1] = onReady end
	scans[name] = s
	local i = 1
	local ticker
	ticker = C_Timer.NewTicker(0, ftpTimed("Tracker/Questie timer", function()
		i = slice(i, #ids, function(n)
			local q = ids[n]
			local ok, yes = pcall(keep, q, get)
			if ok and yes then s.list[#s.list + 1] = q end
		end)
		if i > #ids then
			ticker:Cancel()
			s.done = true
			for _, fn in ipairs(s.waiters) do pcall(fn) end
			s.waiters = {}
		end
	end))
	return nil
end
api.questieForPlayerQuest = forPlayer

-- 3.0 "a quest close by" (Helpers.lua): the nearest quest Questie lists as available (its AvailableQuests module's
-- __availableQuests) whose giver NPC stands within maxYards; skip: quest IDs already shown. Grey quests are left out.
-- The givers' world positions are worked out once per quest and kept until Questie's data reloads.
-- 3.1.1 speed: at most BUILD_PER_CALL quests get their places worked out per call (the first calls after login spread
-- the work over a few seconds), and the level and breadcrumb lookups run only for a giver that is close enough.
local giverPlaces = {}
local BUILD_PER_CALL = 40
function api.questieAvailableNear(me, maxYards, skip)
	if not (me and api.questieOn() and C_Map.GetWorldPosFromMapPos) then return nil end
	local aq = module("AvailableQuests")
	local list = aq and aq.__availableQuests
	if type(list) ~= "table" then return nil end
	local myLevel = UnitLevel("player") or 1
	local grey = myLevel - (api.greyRange and api.greyRange() or 8)
	local best
	local maxSq = maxYards * maxYards
	local built = 0
	for id in pairs(list) do
		if not (skip and skip[id]) then
			local places = giverPlaces[id]
			if places == nil and built < BUILD_PER_CALL then
				built = built + 1
				places = {}
				local by = get("Quest", id, "startedBy")
				local npcs = type(by) == "table" and by[1]
				for _, npc in ipairs(type(npcs) == "table" and npcs or {}) do
					local spawns = get("Npc", npc, "spawns")
					for area, points in pairs(type(spawns) == "table" and spawns or {}) do
						local map = api.questieUiMap(area)
						for _, pt in ipairs(map and type(points) == "table" and points or {}) do
							if type(pt) == "table" and tonumber(pt[1]) and tonumber(pt[2]) then
								local x, y = pt[1] / 100, pt[2] / 100
								local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
								if ok and pos then
									local px, py = pos.x, pos.y
									if pos.GetXY then px, py = pos:GetXY() end
									places[#places + 1] = { npc = npc, continent = continent, wx = px, wy = py, map = map, x = x, y = y }
								end
							end
						end
					end
				end
				giverPlaces[id] = places
			end
			local near, nearSq
			for _, p in ipairs(places or {}) do
				if p.continent == me.continent and p.wx and p.wy then
					local dSq = (p.wx - me.x) ^ 2 + (p.wy - me.y) ^ 2
					if dSq <= maxSq and (not best or dSq < best.d * best.d) and (not nearSq or dSq < nearSq) then
						near, nearSq = p, dSq
					end
				end
			end
			if near then
				local level = tonumber(get("Quest", id, "questLevel"))
				if not (level and level > 0 and level < grey) and not api.questieBreadcrumbDone(id) then
					best = { id = id, d = math.sqrt(nearSq), map = near.map, x = near.x, y = near.y, npc = near.npc, level = level }
				end
			end
		end
	end
	if best then
		local title = get("Quest", best.id, "name")
		best.title = type(title) == "string" and title or nil
		local giver = get("Npc", best.npc, "name")
		best.giver = type(giver) == "string" and giver or nil
	end
	return best
end

---------------------------------------------------------------------------------------------------------------------
-- Missing prerequisites (the Prerequisite Journal, Prereqs.lua). All from Questie's quest data: preQuestSingle (any
-- one of them must be done) and preQuestGroup (every one), startedBy/finishedBy for where to accept and turn in,
-- objectives for what to do; nothing of our own.
---------------------------------------------------------------------------------------------------------------------
local MAX_PREREQ_DEPTH, MAX_PREREQ_QUESTS = 12, 30

-- name, game map ID, x, y (0-1) for an NPC or object, from its main spawn
local function placeOf(kind, id)
	local name = get(kind, id, "name")
	if not name then return nil end
	local zone, x, y = mainSpawn(get(kind, id, "spawns"))
	zone = zone or get(kind, id, "zoneID")
	local map = zone and api.questieUiMap(zone)
	local label = name
	local zname = zoneName(zone)
	if zname and x and y then label = ("%s (%s %.1f, %.1f)"):format(name, zname, x, y)
	elseif zname then label = ("%s (%s)"):format(name, zname) end
	return label, map, x and x / 100, y and y / 100
end

local function inLog(id) return C_QuestLog.GetLogIndexForQuestID(id) ~= nil end

-- the prerequisites of a quest that are not done yet: one of preQuestSingle (one in the log first) and each of
-- preQuestGroup; also the other choices of preQuestSingle
local function missingOf(id)
	local out, alternatives = {}, nil
	local single = get("Quest", id, "preQuestSingle")
	if type(single) == "table" and #single > 0 then
		local anyDone, pick = false, nil
		for _, pre in ipairs(single) do
			if isDone(pre) then anyDone = true break end
			if not pick or (inLog(pre) and not inLog(pick)) then pick = pre end
		end
		if not anyDone and pick then
			out[#out + 1] = pick
			if #single > 1 then alternatives = #single - 1 end
		end
	end
	local group = get("Quest", id, "preQuestGroup")
	for _, pre in ipairs(type(group) == "table" and group or {}) do
		if not isDone(pre) then out[#out + 1] = pre end
	end
	return out, alternatives
end

-- zone names of a list of spawns tables, up to MAX_ZONES, "Tanaris, Feralas, ..."
local function zoneList(spawnLists)
	local zones, seen = {}, {}
	for _, spawns in ipairs(spawnLists) do
		zonesOf(spawns, zones, seen)
		if #zones > MAX_ZONES then break end
	end
	if #zones == 0 then return nil end
	local shown = {}
	for i = 1, math.min(#zones, MAX_ZONES) do shown[i] = zones[i] end
	return table.concat(shown, ", ") .. (#zones > MAX_ZONES and ", ..." or "")
end

local function withZones(text, zones) return zones and (text .. " (" .. zones .. ")") or text end

-- The objectives as things to do, from Questie's objectives (creatures, objects, items, reputation, kill credit):
-- Kill, Use, Collect (dropped or looted), Buy (sold and not dropped), Earn reputation. Each: kind, text, place.
local function objectiveSteps(id, add)
	local objectives = get("Quest", id, "objectives")
	if type(objectives) ~= "table" then return end
	-- each kind is a list of entries (tables); anything else in a list (a later Questie format) is skipped
	local function list(i) return objectiveEntries(objectives, i) end
	for _, o in ipairs(list(1)) do
		local name = o[2] or get("Npc", o[1], "name") or "?"
		add("kill", withZones("Kill " .. name, zoneList({ get("Npc", o[1], "spawns") })))
	end
	for _, o in ipairs(list(2)) do
		local name = o[2] or get("Object", o[1], "name") or "?"
		local _, map, x, y = placeOf("Object", o[1])
		add("use", withZones("Use " .. name, zoneList({ get("Object", o[1], "spawns") })), map, x, y)
	end
	for _, o in ipairs(list(3)) do
		local item = o[1]
		local name = o[2] or get("Item", item, "name") or ("item " .. tostring(item))
		local npcDrops, objectDrops = get("Item", item, "npcDrops"), get("Item", item, "objectDrops")
		local vendors = get("Item", item, "vendors")
		local dropped = (type(npcDrops) == "table" and #npcDrops > 0) or (type(objectDrops) == "table" and #objectDrops > 0)
		if not dropped and type(vendors) == "table" and vendors[1] then
			local label, map, x, y = placeOf("Npc", vendors[1])
			add("buy", "Buy " .. name .. (label and (" from " .. label) or ""), map, x, y)
		else
			local spawns = {}
			for _, npc in ipairs(type(npcDrops) == "table" and npcDrops or {}) do
				spawns[#spawns + 1] = get("Npc", npc, "spawns")
				if #spawns > 8 then break end
			end
			for _, object in ipairs(type(objectDrops) == "table" and objectDrops or {}) do
				spawns[#spawns + 1] = get("Object", object, "spawns")
				if #spawns > 16 then break end
			end
			add("collect", withZones("Collect " .. name, zoneList(spawns)))
		end
	end
	-- reputation is one {factionID, value} pair, not a list of them (quest 1368: objectives[4] = {92, 3000})
	local rep = objectives[4]
	local reps = type(rep) == "table" and (type(rep[1]) == "number" and { rep } or list(4)) or {}
	for _, o in ipairs(reps) do
		local faction = o[1]
		local factionName = faction and GetFactionInfoByID and select(1, GetFactionInfoByID(faction))
		add("reputation", "Earn reputation" .. (factionName and (" with " .. factionName) or ""))
	end
	for _, o in ipairs(list(5)) do
		local npcs = type(o[1]) == "table" and o[1] or {}
		local name = o[3] or (npcs[1] and get("Npc", npcs[1], "name")) or "?"
		local spawns = {}
		for _, npc in ipairs(npcs) do spawns[#spawns + 1] = get("Npc", npc, "spawns") end
		add("kill", withZones("Kill " .. name, zoneList(spawns)))
	end
end

-- What to do for one prerequisite: accept (unless in the log), the objectives, turn in.
-- Each step: kind (accept, kill, use, collect, buy, reputation, turnin), text, map, x, y.
local function stepsFor(id)
	local steps = {}
	local function add(kind, text, map, x, y)
		steps[#steps + 1] = { kind = kind, text = text, map = map, x = x, y = y }
	end
	local name = questName(id)
	local logged = inLog(id)
	if not logged then
		local level = tonumber(get("Quest", id, "requiredLevel"))
		local need = level and level > (UnitLevel("player") or 0) and (" (needs level " .. level .. ")") or ""
		local by = get("Quest", id, "startedBy")
		local npc, object, item = type(by) == "table" and firstOf(by[1]), type(by) == "table" and firstOf(by[2]),
			type(by) == "table" and firstOf(by[3])
		if npc then
			local label, map, x, y = placeOf("Npc", npc)
			add("accept", "Accept " .. name .. " from " .. (label or "?") .. need, map, x, y)
		elseif object then
			local label, map, x, y = placeOf("Object", object)
			add("accept", "Accept " .. name .. " at " .. (label or "?") .. need, map, x, y)
		elseif item then
			add("accept", "Accept " .. name .. " from the item " .. (get("Item", item, "name") or ("#" .. item)) .. need)
		else
			add("accept", "Accept " .. name .. need)
		end
	end
	local complete = logged and C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
	if not complete then
		objectiveSteps(id, add)
	end
	local by = get("Quest", id, "finishedBy")
	if type(by) == "table" and firstOf(by[1]) then
		local label, map, x, y = placeOf("Npc", firstOf(by[1]))
		add("turnin", "Turn in " .. name .. " to " .. (label or "?"), map, x, y)
	elseif type(by) == "table" and firstOf(by[2]) then
		local label, map, x, y = placeOf("Object", firstOf(by[2]))
		add("turnin", "Turn in " .. name .. " at " .. (label or "?"), map, x, y)
	else
		add("turnin", "Turn in " .. name)
	end
	return steps, logged
end

-- Questie data is usable (installed and ready; the window needs it whatever the tooltip option says)
function api.prereqDataReady()
	return ready() and getter("Quest") ~= nil
end

-- The prerequisites of a quest still to do, earliest first (each one's own prerequisites before it):
-- { { quest, name, inLog, alternatives, steps = { { text, map, x, y } } } }, and the direct ones as a set.
function api.prereqPlan(id)
	if not api.prereqDataReady() then return nil end
	local plan, seen, direct = {}, {}, {}
	local function visit(quest, depth)
		if seen[quest] or depth > MAX_PREREQ_DEPTH or #plan >= MAX_PREREQ_QUESTS then return end
		seen[quest] = true
		local missing, alternatives = missingOf(quest)
		for _, pre in ipairs(missing) do
			if depth == 0 then direct[pre] = true end
			if not seen[pre] then
				visit(pre, depth + 1)
				local steps, logged = stepsFor(pre)
				plan[#plan + 1] = { quest = pre, name = questName(pre), inLog = logged, steps = steps,
					alternatives = depth == 0 and alternatives or nil }
			end
		end
	end
	visit(id, 0)
	return plan, direct
end

api.prereqQuestName = function(id) return questName(id) end
-- R106-96: a quest's level (Questie's questLevel), for the journal's list and page
api.prereqQuestLevel = function(id)
	if not api.prereqDataReady() then return nil end
	local level = tonumber(get("Quest", id, "questLevel"))
	return level and level > 0 and level or nil
end

-- R106-99: an NPC's details for the model panel (NpcPanel.lua): name, title, level range, rank; nil without Questie
function api.questieNpc(id)
	if not (id and api.questieOn()) then return nil end
	local name = get("Npc", id, "name")
	if type(name) ~= "string" then return nil end
	local sub = get("Npc", id, "subName")
	return { name = name, subName = type(sub) == "string" and sub ~= "" and sub or nil,
		minLevel = tonumber(get("Npc", id, "minLevel")), maxLevel = tonumber(get("Npc", id, "maxLevel")),
		rank = tonumber(get("Npc", id, "rank")) }
end
-- R106-99: the NPCs and objects a quest's objectives name (creatures, kill credit: { id, name, text }; objects to use
-- or pick up: { objectId, name, text })
function api.questObjectiveNpcs(questId)
	if not (questId and api.questieOn()) then return {} end
	local objectives = get("Quest", questId, "objectives")
	local list = {}
	for _, o in ipairs(objectiveEntries(objectives, 1)) do
		local id = tonumber(o[1])
		if id then list[#list + 1] = { id = id, name = get("Npc", id, "name"), text = o[2] } end
	end
	for _, o in ipairs(objectiveEntries(objectives, 5)) do
		local id = tonumber(o[2])
		if id then list[#list + 1] = { id = id, name = get("Npc", id, "name"), text = o[3] } end
	end
	-- objects to use or pick up: shown with the object's model
	for _, o in ipairs(objectiveEntries(objectives, 2)) do
		local id = tonumber(o[1])
		if id then list[#list + 1] = { objectId = id, name = get("Object", id, "name"), text = o[2] } end
	end
	-- R106-108: items to collect that come from an object ("Un'Goro Soil" from an "Un'Goro Dirt Pile"): the first such
	-- object with a model, matched by the item's name
	local models = ns.objectModels or {}
	for _, o in ipairs(objectiveEntries(objectives, 3)) do
		local itemId = tonumber(o[1])
		local itemName = itemId and get("Item", itemId, "name")
		if type(itemName) == "string" then
			for _, source in ipairs(api.itemObjectSources(itemId)) do
				if models[source.objectId] then
					list[#list + 1] = { objectId = source.objectId, name = source.name, item = itemName, text = itemName }
					break
				end
			end
		end
	end
	return list
end

-- R106-108: the objects an item is picked up from (Questie's Item.objectDrops): { objectId, name }
function api.itemObjectSources(itemId)
	if not (itemId and api.questieOn()) then return {} end
	local drops = get("Item", itemId, "objectDrops")
	local list = {}
	for _, id in ipairs(type(drops) == "table" and drops or {}) do
		id = tonumber(id)
		if id then list[#list + 1] = { objectId = id, name = get("Object", id, "name") } end
	end
	return list
end

-- R106-111: every object a quest uses (objectives, the objects its items come from, the objects that start or end
-- it): { objectId, name }, for a guide's vague pick-up name ("Chest") on that quest's step
function api.questObjects(questId)
	if not (questId and api.questieOn()) then return {} end
	local list, seen = {}, {}
	local function add(id)
		id = tonumber(id)
		if id and not seen[id] then
			seen[id] = true
			local name = get("Object", id, "name")
			if type(name) == "string" then list[#list + 1] = { objectId = id, name = name } end
		end
	end
	local objectives = get("Quest", questId, "objectives")
	for _, o in ipairs(objectiveEntries(objectives, 2)) do add(o[1]) end
	for _, o in ipairs(objectiveEntries(objectives, 3)) do
		local drops = get("Item", tonumber(o[1]), "objectDrops")
		for _, id in ipairs(type(drops) == "table" and drops or {}) do add(id) end
	end
	for _, field in ipairs({ "startedBy", "finishedBy" }) do
		local by = get("Quest", questId, field)
		for _, id in ipairs(type(by) == "table" and type(by[2]) == "table" and by[2] or {}) do add(id) end
	end
	return list
end

-- R106-111: an object's name and the game maps it spawns on ({ [uiMapID] = true })
function api.questieObjectName(id) return get("Object", id, "name") end
function api.questieObjectMaps(id)
	local maps = {}
	local spawns = get("Object", id, "spawns")
	for zone in pairs(type(spawns) == "table" and spawns or {}) do
		local map = api.questieUiMap(zone)
		if map then maps[map] = true end
	end
	return maps
end

-- Experience (Questie's QuestXP, level-adjusted) and gold (the game's quest data) of a list of quests together
-- A quest's reward items from Questie's item data (Item.questRewards; Questie does not tell choices from fixed
-- rewards). nil while the index is still being built (the journal redraws when it is ready).
function api.questRewardItems(id)
	if not api.prereqDataReady() then return {} end
	return rewardItems(id)
end

function api.questRewardTotals(ids)
	local xp, money = 0, 0
	for _, id in ipairs(ids) do
		xp = xp + (questXP(id) or 0)
		money = money + (questMoney(id) or 0)
	end
	return xp, money
end

---------------------------------------------------------------------------------------------------------------------
-- Raid attunement quests (star on Elite+ quest titles)
---------------------------------------------------------------------------------------------------------------------
-- The star in front of attunement quest titles: Elite+ icons on, the star option on, Questie data used
-- (the star itself, at the Elite+ icon size, is api.attunementStar in Extras.lua)

-- Re-sort and redraw when the option changes or Questie becomes ready.
local clearCaches -- below: every per-quest answer, so nothing from before Questie was ready is kept
-- "Show them on the map" (/qt Tracking and sorting, under "List quests past the tracking limit"): Questie's own
-- "hide untracked quest icons" (Questie.db.profile.hideUntrackedQuestsMapIcons), shown and changed here the other way
-- round, for players who do not know Questie has it. This addon turns Questie's tracker off (Conflicts.lua), so Questie
-- counts a quest as tracked only while the game watches it (QuestieQuest:IsQuestTracked, Questie master); with that
-- option on, the quests "More quests" lists (past the game's watch limit) have no map or minimap markers.
local function questieProfile()
	local questie = _G.Questie
	local profile = type(questie) == "table" and type(questie.db) == "table" and questie.db.profile
	return type(profile) == "table" and profile or nil
end
function api.questieShowsUntracked()
	local profile = questieProfile()
	return profile ~= nil and not profile.hideUntrackedQuestsMapIcons
end
function api.setQuestieShowsUntracked(show)
	local profile = questieProfile()
	if not profile then return end
	local hide = not show
	if (profile.hideUntrackedQuestsMapIcons and true or false) == hide then return end
	profile.hideUntrackedQuestsMapIcons = hide
	-- Questie draws its markers again with the new setting; not while its quest icons are off (ToggleNotes(true)
	-- would turn them on)
	if profile.enabled == false then return end
	local qq = module("QuestieQuest")
	if qq and type(qq.ToggleNotes) == "function" then
		local ok, err = pcall(qq.ToggleNotes, qq, true)
		if not ok then geterrorhandler()(err) end
	end
end

function api.applyQuestie()
	if clearCaches then clearCaches() end
	if api.applyExtras then api.applyExtras() end
	if api.sortNow then api.sortNow() end
	if api.refreshQuests then api.refreshQuests() end
end

clearCaches = function()
	wipe(getters); wipe(zoneNames); wipe(zoneCache); wipe(zoneCacheComplete); wipe(pointCache); wipe(pointComplete); wipe(giverPlaces)
	wipe(attuneCache); wipe(actionCache)
	attunementSet = nil
end

ns.onLogin[#ns.onLogin + 1] = function()
	-- Ctrl shows the whole chain: redraw an open quest tooltip when Ctrl is pressed or released
	local keys = CreateFrame("Frame")
	keys:RegisterEvent("MODIFIER_STATE_CHANGED")
	pcall(keys.RegisterEvent, keys, "GET_ITEM_INFO_RECEIVED")
	keys:SetScript("OnEvent", ftpTimed("Tracker/Questie", function(_, event, key)
		if event == "GET_ITEM_INFO_RECEIVED" then
			-- a chain reward item the tooltip waited for: drawn again in its colour (R106-75)
			if waitingItems[key] then
				waitingItems[key] = nil
				if api.refreshQuestTooltip then C_Timer.After(0, api.refreshQuestTooltip) end
			end
			return
		end
		if (key == "LCTRL" or key == "RCTRL") and api.questieOn()
			and (ns.db.questieChain ~= false or ns.db.questieUnlocks ~= false) and api.refreshQuestTooltip then
			api.refreshQuestTooltip()
		end
	end))
	local questie = _G.Questie
	if C_AddOns.IsAddOnLoaded("Questie") and type(questie) == "table" and type(questie.API) == "table"
		and type(questie.API.RegisterOnReady) == "function" then
		pcall(questie.API.RegisterOnReady, function() api.applyQuestie() end)
	end
end
