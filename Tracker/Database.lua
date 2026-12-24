-- 3.2.1 (user: "Build it on Questie now ... Only take their database features"): a searchable database window, /ftp db
-- (or the key binding). The idea and the layout come from other database windows (nothing
-- copied, our own code and the Forever look): one search box, tabs for Units, Objects, Items and Quests with their
-- counts, one result list, a star to keep a favourite (the empty search shows them), "Clean Map".
-- The data is Questie's (the QuestieDB addon: LibQuestieDB, read live; nothing is stored in our addon):
--   Units    NPCs: level, subname, friendly to, where they stand. Click: their spawns on the world map.
--   Objects  where they are. Click: on the map.
--   Items    quality colour, the item tooltip; icons for "Looted from", "Found in" (objects), "Sold by" (hover: who and
--            where; click: those on the map). Click the row: every source on the map. Shift-click: link in chat.
--   Quests   level colour, Alliance or Horde only, done ones grey; hover: start, end, objectives, levels. Click: start
--            (!), end (?) and where the objectives are, on the map.
-- 3.3.4: "All" shows the best of every kind in one list; each row has a round picture with its kind's ring colour, a
-- second line (level and zone, slot and type, who starts it) and a + that puts it on the map.
-- The names are read once, the first time the window opens, a part each frame (no freeze); search is then instant.
-- Map pins: our own layer on the world map (as the path's beads, Journal.lua), drawn again when the map changes.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
-- (Bootstrap.lua's root.centreIcon; tests load this file without it)
local centreIcon = root.centreIcon or function(t, p) t:SetTexture(p) end
local iconShift = root.iconShift or function() return 0, 0 end
if ns.disabled then return end
local api = ns.api
local db

local LIMIT = 500          -- results per tab
local PER_TICK = 2500      -- names read per frame while the index is built
local TICK_MS = 6          -- and at most this many milliseconds per frame
local MAX_PINS = 800
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r " .. text) end

local KINDS = {
	{ key = "units", q = "Npc", label = "Units" },
	{ key = "objects", q = "Object", label = "Objects" },
	{ key = "items", q = "Item", label = "Items" },
	{ key = "quests", q = "Quest", label = "Quests" },
}
local KIND = {}
for _, k in ipairs(KINDS) do KIND[k.key] = k end

local function get(q, id, field) return api.questieGet and api.questieGet(q, id, field) or nil end
local function has()
	return api.questieOn and api.questieOn() and true or false
end
local function allIds(q)
	local lib = root.questieLib and root.questieLib() or rawget(_G, "LibQuestieDB")
	if type(lib) == "table" and type(lib[q]) == "table" and type(lib[q].GetAllIds) == "function" then
		local ok, ids = pcall(lib[q].GetAllIds)
		if ok and type(ids) == "table" then return ids end
	end
	local loader = rawget(_G, "QuestieLoader")
	local qdb = type(loader) == "table" and type(loader.ImportModule) == "function" and select(2, pcall(loader.ImportModule, loader, "QuestieDB"))
	local ptr = type(qdb) == "table" and qdb[({ Npc = "NPCPointers", Object = "ObjectPointers", Item = "ItemPointers", Quest = "QuestPointers" })[q]]
	if type(ptr) == "table" then
		local ids = {}
		for id in pairs(ptr) do ids[#ids + 1] = id end
		table.sort(ids)
		return ids
	end
	return nil
end

---------------------------------------------------------------------------------------------------------------------
-- The name index: per kind { ids = {}, low = {} } (lower-case names), built a part each frame
---------------------------------------------------------------------------------------------------------------------
local index, building, progress = nil, false, 0
local waiters = {}
local function finished()
	building = false
	for _, fn in ipairs(waiters) do pcall(fn) end
	waiters = {}
end
local function buildIndex(onDone, now)
	if index and not building then if onDone then onDone() end return true end
	if onDone then waiters[#waiters + 1] = onDone end
	if building then return false end
	if not has() then return false end
	building, progress = true, 0
	index = {}
	local jobs, total = {}, 0
	for _, k in ipairs(KINDS) do
		local ids = allIds(k.q) or {}
		index[k.key] = { ids = {}, low = {} }
		jobs[#jobs + 1] = { kind = k, ids = ids, i = 1 }
		total = total + #ids
	end
	local doneCount = 0
	-- 3.2.2 (stutter report): also a time limit per frame (TICK_MS), checked every 100 names, so a slow PC never
	-- gets a long frame while the names are read
	local clock = type(debugprofilestop) == "function" and debugprofilestop or nil
	local function step()
		local budget = PER_TICK
		local start = clock and clock()
		for _, job in ipairs(jobs) do
			local into = index[job.kind.key]
			while job.i <= #job.ids and budget > 0 do
				if start and budget % 100 == 0 and budget < PER_TICK and clock() - start > TICK_MS then budget = 0 break end
				local id = job.ids[job.i]
				local name = get(job.kind.q, id, "name")
				if type(name) == "string" and name ~= "" and not isSecret(name) then
					into.ids[#into.ids + 1] = id
					into.low[#into.low + 1] = name:lower()
				end
				job.i = job.i + 1
				budget = budget - 1
				doneCount = doneCount + 1
			end
			if budget <= 0 then break end
		end
		progress = total > 0 and doneCount / total or 1
		return doneCount >= total
	end
	if now or not (C_Timer and C_Timer.NewTicker) then
		while not step() do end
		finished()
		return true
	end
	local ticker
	ticker = C_Timer.NewTicker(0, ftpTimed("Tracker/Database timer", function()
		local ok, over = pcall(step)
		if not ok or over then
			ticker:Cancel()
			finished()
		end
		if api.dbRefresh then pcall(api.dbRefresh) end
	end))
	return false
end
api.dbBuildIndex = buildIndex
function api.dbIndexProgress() return building, progress end
function api.dbForget() index, building, progress = nil, false, 0 end -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- Search: "" -> favourites; a number -> that ID (and IDs that start with it); 3+ letters -> names that have it
---------------------------------------------------------------------------------------------------------------------
local function favourites(key)
	db.dbFavorites = type(db.dbFavorites) == "table" and db.dbFavorites or {}
	db.dbFavorites[key] = type(db.dbFavorites[key]) == "table" and db.dbFavorites[key] or {}
	return db.dbFavorites[key]
end
api.dbFavourites = favourites
function api.dbToggleFavourite(key, id, name)
	local fav = favourites(key)
	if fav[id] then fav[id] = nil else fav[id] = name or true end
	return fav[id] ~= nil
end

-- out: { ids = { ... }, more = bool, mode = "fav"|"id"|"name"|"short" }
function api.dbSearch(key, text)
	local out = { ids = {}, more = false }
	text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", ""):lower() or ""
	if text == "" then
		out.mode = "fav"
		for id in pairs(db and favourites(key) or {}) do out.ids[#out.ids + 1] = id end
		table.sort(out.ids)
		return out
	end
	local exact = text:sub(1, 1) == "#"
	if exact then text = text:sub(2) end
	local list = index and index[key]
	if not list then out.mode = "wait" return out end
	local num = tonumber(text)
	if num then
		out.mode = "id"
		for _, id in ipairs(list.ids) do
			local s = tostring(id)
			if (exact and id == num) or (not exact and s:sub(1, #text) == text) then
				out.ids[#out.ids + 1] = id
				if #out.ids >= LIMIT then out.more = true break end
			end
		end
		return out
	end
	if #text < 3 and not exact then out.mode = "short" return out end
	out.mode = "name"
	local hits = {}
	for i, low in ipairs(list.low) do
		if (exact and low == text) or (not exact and low:find(text, 1, true)) then
			hits[#hits + 1] = i
			if #hits >= LIMIT then out.more = true break end
		end
	end
	-- names that start with the text first, then the rest; each A to Z
	table.sort(hits, function(a, b)
		local la, lb = list.low[a], list.low[b]
		local sa, sb = la:sub(1, #text) == text, lb:sub(1, #text) == text
		if sa ~= sb then return sa end
		if la ~= lb then return la < lb end
		return list.ids[a] < list.ids[b]
	end)
	for _, i in ipairs(hits) do out.ids[#out.ids + 1] = list.ids[i] end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Facts for the rows and their tooltips
---------------------------------------------------------------------------------------------------------------------
local function zoneName(area) return api.questieZoneName and api.questieZoneName(area) or nil end
local function spawnZones(spawns)
	local out = {}
	for area, list in pairs(type(spawns) == "table" and spawns or {}) do
		local n = 0
		for _, p in ipairs(type(list) == "table" and list or {}) do
			if type(p) == "table" and type(p[1]) == "number" and p[1] >= 0 then n = n + 1 end
		end
		out[#out + 1] = { area = area, name = zoneName(area) or ("Zone " .. tostring(area)), n = math.max(n, 1) }
	end
	table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
	return out
end
local function mainZone(q, id)
	local z = spawnZones(get(q, id, "spawns"))[1]
	if z then return z.name end
	local area = get(q, id, "zoneID")
	return area and zoneName(area) or nil
end
api.dbMainZone = mainZone

local function band(a, b)
	local lib = rawget(_G, "bit")
	if type(lib) == "table" and lib.band then return lib.band(a, b) end
	local r, p = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then r = r + p end
		a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
	end
	return r
end
local ALLIANCE, HORDE = 1 + 4 + 8 + 64, 2 + 16 + 32 + 128
-- "Alliance", "Horde" or nil (both)
function api.dbQuestSide(id)
	local races = get("Quest", id, "requiredRaces")
	if type(races) ~= "number" or races <= 0 then return nil end
	local a, h = band(races, ALLIANCE) ~= 0, band(races, HORDE) ~= 0
	if a and not h then return "Alliance" end
	if h and not a then return "Horde" end
	return nil
end

local function itemQuality(id)
	local q
	if C_Item and C_Item.GetItemQualityByID then
		local ok, v = pcall(C_Item.GetItemQualityByID, id)
		if ok then q = v end
	end
	if not q and GetItemInfo then q = select(3, GetItemInfo(id)) end
	if not q and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	return q
end
local function qualityHex(q)
	local c = type(ITEM_QUALITY_COLORS) == "table" and q and ITEM_QUALITY_COLORS[q]
	if c and c.hex then return c.hex end
	return "|cffffffff"
end

-- an item's sources: { npc = { ids }, object = { ids }, vendor = { ids } }
function api.dbItemSources(id)
	local function list(field)
		local v = get("Item", id, field)
		return type(v) == "table" and v or {}
	end
	return { npc = list("npcDrops"), object = list("objectDrops"), vendor = list("vendors") }
end

---------------------------------------------------------------------------------------------------------------------
-- Map pins
---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (the picture "Database and map tab"): one colour for each kind, the same on the pins, in the lists and in the bar
local TINT = { units = { 1, 0.616, 0.27 }, rare = { 0.79, 0.81, 0.84 }, objects = { 0.35, 0.7, 1 },
	vendor = { 0.35, 0.9, 0.45 }, quests = { 0.957, 0.776, 0.329 } }
api.dbTint = TINT
local function isRare(npc)
	local rank = npc and get("Npc", npc, "rank")
	return rank == 2 or rank == 4 -- (rare elite, rare)
end
local STYLE = {
	unit = { tex = TEX .. "CircleHD", color = TINT.units },
	object = { tex = TEX .. "CircleHD", color = TINT.objects },
	vendor = { tex = TEX .. "CircleHD", color = TINT.vendor },
	objective = { tex = TEX .. "CircleHD", color = { 1, 0.82, 0.2 } },
	start = { tex = "Interface\\GossipFrame\\AvailableQuestIcon", big = true },
	finish = { tex = "Interface\\GossipFrame\\ActiveQuestIcon", big = true },
}

-- a point's colour: its pin's ring, or the whole dot
local function pinColour(d)
	return d.rare and d[4] == "unit" and TINT.rare or (STYLE[d[4]] or STYLE.unit).color or TINT.quests
end
api.dbPinColour = pinColour -- (tests)

-- 3.2.1 (user: "For herbs, ores and treasures use a circular icon of the objects"): such objects show a round icon
-- of what they give (the herb, the ore: the item of that name in Questie's data), else a herb / ore / chest icon.
local HERBS = {}
for _, n in ipairs({ "Peacebloom", "Silverleaf", "Earthroot", "Mageroyal", "Briarthorn", "Stranglekelp", "Bruiseweed",
	"Wild Steelbloom", "Grave Moss", "Kingsblood", "Liferoot", "Fadeleaf", "Goldthorn", "Khadgar's Whisker", "Wintersbite",
	"Firebloom", "Purple Lotus", "Arthas' Tears", "Sungrass", "Blindweed", "Ghost Mushroom", "Gromsblood", "Golden Sansam",
	"Dreamfoil", "Mountain Silversage", "Plaguebloom", "Icecap", "Black Lotus", "Bloodthistle", "Felweed", "Dreaming Glory",
	"Ragveil", "Terocone", "Flame Cap", "Ancient Lichen", "Netherbloom", "Nightmare Vine", "Mana Thistle", "Netherdust Bush" }) do
	HERBS[n:lower()] = true
end
local KIND_ICON = {
	herb = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Flower",
	ore = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Ore",
	treasure = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Chest",
	-- 3.2.1 (user: "fishing pools, mailboxes, forges and anvils, books and tomes, barrels and crates")
	fish = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Fish",
	mail = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Letter",
	forge = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Anvil",
	book = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book",
	crate = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Crate",
}
-- a whole word in a lower-case name
local function word(low, w) return low:find("%f[%a]" .. w .. "%f[%A]") ~= nil end
local function objectKind(name)
	if type(name) ~= "string" then return nil end
	local low = name:lower()
	if HERBS[low] then return "herb" end
	if low:find(" vein$") or low:find(" deposit$") then return "ore" end
	if low:find("chest$") or low:find("strongbox") or low:find("footlocker") or low:find("coffer") or low:find(" trunk$")
		or low:find("treasure") then
		return "treasure"
	end
	if low:find(" school$") or low:find("floating wreckage") or low:find("floating debris") or low:find("waterlogged wreckage") then
		return "fish"
	end
	if word(low, "mailbox") then return "mail" end
	if word(low, "forge") or word(low, "anvil") then return "forge" end
	if word(low, "book") or word(low, "tome") then return "book" end
	if word(low, "barrel") or word(low, "crate") then return "crate" end
	return nil
end
api.dbObjectKind = objectKind
local itemByName = {}
local function itemIdByName(name)
	local low = name:lower()
	if itemByName[low] ~= nil then return itemByName[low] or nil end
	local found = false
	local list = index and index.items
	if list then
		for i, n in ipairs(list.low) do if n == low then found = list.ids[i] break end end
		itemByName[low] = found -- not kept while the index is missing
	end
	return found or nil
end
local function itemIcon(id)
	local f = C_Item and C_Item.GetItemIconByID or rawget(_G, "GetItemIcon")
	if not (id and f) then return nil end
	local ok, icon = pcall(f, id)
	return ok and icon or nil
end
local function objectIcon(name)
	local kind = objectKind(name)
	-- 3.2.1 (user: "Blood of Heroes should show a little circular Blood of Heroes icon"): an object with the name of
	-- an item (it gives that item, as Blood of Heroes, object 176213, gives item 12938) shows that item's icon
	if not kind then return type(name) == "string" and itemIcon(itemIdByName(name)) or nil end
	local id
	if kind == "herb" then
		id = itemIdByName(name)
	elseif kind == "ore" then
		local base = name:gsub(" [Mm]ineral [Vv]ein$", ""):gsub(" [Vv]ein$", ""):gsub(" [Dd]eposit$", "")
		base = base:gsub("^Ooze Covered ", ""):gsub("^Small ", ""):gsub("^Rich ", "")
		id = itemIdByName(base .. " Ore")
	end
	return itemIcon(id) or KIND_ICON[kind]
end
api.dbObjectIcon = objectIcon

-- 3.2.1 (user: "you should be able to track more than one thing"): every row you click stays on the map until you
-- shift-click one of its pins or press Clean Map. tracked: { { key, id, title, points } }
local tracked = {}
local shown = { points = {} } -- all points: { map, x, y, style, label, sub, entry, icon }
local function addSpawns(points, q, id, style, sub)
	local name = get(q, id, "name") or ("#" .. tostring(id))
	local icon = q == "Object" and style == "object" and objectIcon(name) or nil
	local rare = q == "Npc" and isRare(id) or false
	for area, list in pairs(type(get(q, id, "spawns")) == "table" and get(q, id, "spawns") or {}) do
		local map = api.questieUiMap and api.questieUiMap(area)
		if map then
			for _, p in ipairs(type(list) == "table" and list or {}) do
				if #points >= MAX_PINS then return end
				if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and p[1] >= 0 and p[2] >= 0 then
					points[#points + 1] = { map, p[1] / 100, p[2] / 100, style, name, sub, nil, icon, npc = q == "Npc" and id or nil, rare = rare }
				end
			end
		end
	end
end
-- the points for a row: kind key and id -> points, title
function api.dbPointsFor(key, id)
	local points = {}
	if key == "units" then
		addSpawns(points, "Npc", id, "unit", "Unit")
	elseif key == "objects" then
		addSpawns(points, "Object", id, "object", "Object")
	elseif key == "items" then
		local s = api.dbItemSources(id)
		for _, n in ipairs(s.npc) do addSpawns(points, "Npc", n, "unit", "Looted from") end
		for _, o in ipairs(s.object) do addSpawns(points, "Object", o, "object", "Found in") end
		for _, v in ipairs(s.vendor) do addSpawns(points, "Npc", v, "vendor", "Sold by") end
	elseif key == "quests" then
		local by = get("Quest", id, "startedBy")
		if type(by) == "table" then
			for _, n in ipairs(type(by[1]) == "table" and by[1] or {}) do addSpawns(points, "Npc", n, "start", "Starts the quest") end
			for _, o in ipairs(type(by[2]) == "table" and by[2] or {}) do addSpawns(points, "Object", o, "start", "Starts the quest") end
		end
		local fin = get("Quest", id, "finishedBy")
		if type(fin) == "table" then
			for _, n in ipairs(type(fin[1]) == "table" and fin[1] or {}) do addSpawns(points, "Npc", n, "finish", "Ends the quest") end
			for _, o in ipairs(type(fin[2]) == "table" and fin[2] or {}) do addSpawns(points, "Object", o, "finish", "Ends the quest") end
		end
		local obj = get("Quest", id, "objectives")
		if type(obj) == "table" then
			for _, o in ipairs(type(obj[1]) == "table" and obj[1] or {}) do
				if type(o) == "table" and o[1] then addSpawns(points, "Npc", o[1], "objective", "Objective") end
			end
			for _, o in ipairs(type(obj[2]) == "table" and obj[2] or {}) do
				if type(o) == "table" and o[1] then addSpawns(points, "Object", o[1], "objective", "Objective") end
			end
			for _, o in ipairs(type(obj[3]) == "table" and obj[3] or {}) do
				if type(o) == "table" and o[1] then
					local s = api.dbItemSources(o[1])
					for _, n in ipairs(s.npc) do addSpawns(points, "Npc", n, "objective", "Objective: drops it") end
					for _, ob in ipairs(s.object) do addSpawns(points, "Object", ob, "objective", "Objective: in it") end
				end
			end
		end
	end
	local title = get(KIND[key].q, id, "name")
	return points, title
end
-- the map with the most points (the quest's start first)
local function bestMap(points)
	local count, startMap = {}, nil
	for _, p in ipairs(points) do
		count[p[1]] = (count[p[1]] or 0) + 1
		if p[4] == "start" and not startMap then startMap = p[1] end
	end
	if startMap then return startMap end
	local best, n = nil, 0
	for m, c in pairs(count) do if c > n or (c == n and best and m < best) then best, n = m, c end end
	return best
end
api.dbBestMap = bestMap

-- "Level 14-15" of a unit, "Rare" with it; nil when not known
function api.dbLevelText(npc)
	local lo, hi = npc and get("Npc", npc, "minLevel"), npc and get("Npc", npc, "maxLevel")
	if type(lo) ~= "number" or lo <= 0 then return isRare(npc) and "Rare" or nil end
	return (isRare(npc) and "Rare, level " or "Level ") .. ((type(hi) == "number" and hi > lo) and (lo .. "-" .. hi) or lo)
end

local layer, pins = nil, {}
local untrack

-- 3.2.1 (user: "when you zoom with openmap, the pins should grow with it", not as big as the map; then "I can barely
-- see the map pin dots now"): the pins live on the map's canvas, which is scaled when you zoom (OpenMap changes the
-- zoom steps too). So a pin's size is set in screen pixels: px on the map frame, growing to 1.5x when fully zoomed in,
-- divided by the canvas scale. Without the canvas scale: the old size in canvas units (fallback).
-- (user: "Use questie as a reference for how they scale their icons on the world map"): Questie's pins are the map's
-- own pins (HereBeDragons: SetScalingLimits(1, 1.0, 1.2)), so Blizzard's MapCanvasPinMixin:ApplyCurrentScale sizes
-- them: 1 / the canvas scale x Lerp(1.0, 1.2, zoom percent) x the global pin scale. Its icons are 16 x 0.6 (its
-- default icon size) = about 10 pixels. Ours use the same rule and about the same size.
local PIN_PX = 10
local GROW = -0.2 -- 1.0 zoomed out, 0.8 fully zoomed in (user: "slightly smaller when you zoom in on zone maps"; Questie grows to 1.2)
local function screenSize(px, fallback)
	local map = _G.WorldMapFrame
	local sc = map and map.ScrollContainer
	if not sc then return fallback end
	local function call(obj, name)
		if type(obj[name]) ~= "function" then return nil end
		local ok, v = pcall(obj[name], obj)
		return ok and tonumber(v) or nil
	end
	local pct = call(sc, "GetCanvasZoomPercent") or 0
	local grow = 1 + GROW * math.min(math.max(pct, 0), 1)
	local global = call(map, "GetGlobalPinScale") or 1
	local cur = api.mapOwnScale and api.mapOwnScale() or call(sc, "GetCanvasScale")
	if cur and cur > 0 then return px * grow * global / cur end
	-- no canvas scale: the canvas's effective scale against the map frame's
	local es, ms = sc.Child and call(sc.Child, "GetEffectiveScale"), call(map, "GetEffectiveScale")
	if es and ms and es > 0 and ms > 0 then return px * grow * global * ms / es end
	return fallback
end
api.dbScreenSize = screenSize

-- 3.2.10 (user: "Instead of the red dots for units, show a 2d picture of the unit instead"): the display ID of a
-- unit's point (NpcFaces.lua), or nil (no picture known yet: the red dot)
local function faceOf(d)
	return d.npc and d[4] == "unit" and api.npcFace and api.npcFace(d.npc) or nil
end
local function isRound(d) return d[8] ~= nil or d.face ~= nil end
local function sizePin(p, size)
	local d = p.data
	local st = STYLE[d[4]] or STYLE.unit
	-- quest ! and ? and round object icons a little bigger than the dots; a thin dark edge only (not a halo)
	local s = ((st.big and size * 1.4) or (isRound(d) and size * 1.8) or size) * (p.grow or 1)
	p:SetSize(s, s)
	p.shade:SetSize(s * 1.35, s * 1.35)
	p.ring:SetSize(s * 1.18, s * 1.18)
	if p.time and p.time:IsShown() then p.time:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", math.max(size * 0.95, 4), "OUTLINE") end
end
-- 3.2.10 (user: "When you kill a pinned unit, grey out the pin and add a respawn timer"): NodeTimers.lua
local function pinTime(p)
	local d = p.data
	local show = type(d) == "table" and d.dead and (p.count or 1) == 1
	if show and not p.time then
		p.time = p:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		p.time:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
		p.time:SetPoint("TOP", p, "BOTTOM", 0, 0)
		p.time:SetTextColor(1, 1, 1)
	end
	if not p.time then return end
	p.time:SetShown(show and true or false)
	if show then p.time:SetText(api.nodeTimeText(d)) end
end
function api.dbPinTimers()
	if not (layer and layer:IsVisible()) then return end
	for _, p in ipairs(pins) do if p.time and p.time:IsShown() then pinTime(p) end end
end

local function pin(i)
	local p = pins[i]
	if p then return p end
	-- 3.2.2 (ForeverCore's MapCanvas rules, MapSafe.lua): a plain frame made with no parent, OnEnter/OnLeave only;
	-- the shift-click is heard through MapSafe's mouse listener, so the gamepad does not read it as a button
	p = api.mapFrameUnder and api.mapFrameUnder("Frame", layer) or CreateFrame("Frame", nil, layer)
	p.shade = p:CreateTexture(nil, "BACKGROUND")
	p.shade:SetTexture(TEX .. "CircleShadow")
	p.shade:SetVertexColor(0, 0, 0, 0.75)
	p.shade:SetPoint("CENTER")
	p.ring = p:CreateTexture(nil, "BORDER") -- the edge of a round picture, in its kind's colour
	p.ring:SetTexture(TEX .. "CircleHD")
	p.ring:SetVertexColor(1, 0.82, 0.3, 1)
	p.ring:SetPoint("CENTER")
	p.icon = p:CreateTexture(nil, "ARTWORK")
	p.icon:SetAllPoints()
	p.time = false -- (made when a unit is dead)
	p.round = p:CreateTexture(nil, "ARTWORK")
	p.round:SetAllPoints()
	-- (user: "The icons don't look right"): the mask only, no crop of the icon (a crop and a mask together cut the
	-- icon wrong)
	if p.round.SetMask then pcall(p.round.SetMask, p.round, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
	local function onEnter(self)
		local d = self.data
		if not d then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(d[5], 1, 0.82, 0)
		local level = api.dbLevelText(d.npc)
		if d[6] and level then GameTooltip:AddDoubleLine(d[6], level, 0.85, 0.85, 0.85, 1, 1, 1)
		elseif d[6] then GameTooltip:AddLine(d[6], 0.85, 0.85, 0.85) end
		local e = d[7]
		if e and e.title and e.title ~= d[5] then GameTooltip:AddLine(e.title, 1, 1, 1) end
		if (self.count or 1) > 1 then
			GameTooltip:AddLine(("%d spots close together: zoom in to see each"):format(self.count), 0.85, 0.85, 0.85)
		else
			GameTooltip:AddLine(("%.1f, %.1f"):format(d[2] * 100, d[3] * 100), 0.6, 0.6, 0.6)
		end
		if api.nodeTip and (self.count or 1) == 1 and api.nodeTip(d) then
			-- the time first, in gold; how long ago it was killed under it
			local back = api.nodeBackText and api.nodeBackText(d)
			if back then GameTooltip:AddLine(back, 1, 0.82, 0.3) end
			GameTooltip:AddLine(api.nodeTip(d, back ~= nil), 1, 1, 1)
		end
		if api.farmRouteTip then
			local route, hint, nodeHint = api.farmRouteTip(d)
			if route then GameTooltip:AddLine(route, 1, 0.82, 0.3) end
			if nodeHint then
				GameTooltip:AddLine((self.count or 1) > 1 and "Zoom in to take one spot out of the route" or nodeHint, 0.4, 0.8, 1)
			end
			if hint then GameTooltip:AddLine(hint, 0.4, 0.8, 1) end
		end
		GameTooltip:AddLine("Shift-click: take it off the map", 0.4, 0.8, 1)
		GameTooltip:Show()
	end
	local function onLeave() GameTooltip:Hide() end
	local function onClick(self, button)
		if button == "LeftButton" and self.data and self.data[7] and IsShiftKeyDown and IsShiftKeyDown() then
			GameTooltip:Hide()
			untrack(self.data[7])
		elseif button == "LeftButton" and self.data and IsControlKeyDown and IsControlKeyDown() then
			-- 3.2.10 (user: "Control-click a pin to remove that specific node from the route")
			if (self.count or 1) == 1 and api.farmRouteToggleNode and api.farmRouteToggleNode(self.data) then GameTooltip:Hide() end
		elseif button == "LeftButton" and self.data and IsAltKeyDown and IsAltKeyDown() and api.farmRouteTip
			and select(2, api.farmRouteTip(self.data)) then
			GameTooltip:Hide()
			api.setFarmRoute(not api.farmRouteOn())
		end
	end
	p.ftpClick = onClick -- (tests)
	if api.mapPinClicks then
		api.mapPinClicks(p, onClick, onEnter, onLeave)
	else
		p:SetScript("OnEnter", onEnter)
		p:SetScript("OnLeave", onLeave)
	end
	pins[i] = p
	return p
end

-- units that are back: their pins glow once (is(d): whether the point is one of them)
function api.dbPinsBack(is)
	if not (layer and layer:IsVisible() and api.animNodeBack) then return end
	for _, p in ipairs(pins) do
		local d = p.data
		if type(d) == "table" and not d.dead and (p.count or 1) == 1 and is(d) then
			api.animNodeBack(p, p.round, function() return p.data == d and not d.dead end)
		end
	end
end

local lastScale
-- (user: "a little big when you zoom out the map into continent view or full world view"): smaller there
local MAP_TYPE_SIZE = { [0] = 0.55, [1] = 0.55, [2] = 0.7 } -- Enum.UIMapType: Cosmic, World, Continent
local function mapFactor(id)
	id = id or (_G.WorldMapFrame and _G.WorldMapFrame.GetMapID and _G.WorldMapFrame:GetMapID())
	if type(id) ~= "number" or not (C_Map and C_Map.GetMapInfo) then return 1 end
	local ok, info = pcall(C_Map.GetMapInfo, id)
	return ok and type(info) == "table" and MAP_TYPE_SIZE[info.mapType] or 1
end
api.dbMapFactor = mapFactor
local function baseSize(w) return screenSize(PIN_PX, math.max(w / 85, 7)) * mapFactor() end
-- (user: "Questie's map icons load so smoothly on world map and resize amazingly. Maybe we try that again."): as the
-- map's own pins, ours only change size while you zoom (each frame the zoom moves); the map's canvas moves them. On
-- zone maps the "touching pins get smaller" sizes are worked out again in the same step, from the places kept on
-- each pin (p.cx, p.cy, p.tf), so they change smoothly with the zoom. Nothing is drawn again while you zoom.
local shrinkPoints, growFor
local drawPins
local zoneMode = false
local function resizePins()
	local canvas = _G.WorldMapFrame and _G.WorldMapFrame.ScrollContainer and _G.WorldMapFrame.ScrollContainer.Child
	if not canvas then return end
	local size = baseSize(canvas:GetWidth() or 0)
	if api.dbBarPlace then api.dbBarPlace() end -- (the map window's size changed)
	if api.farmRouteResize then api.farmRouteResize() end
	-- (3.2.2 speed) zone maps: each pin keeps its nearest neighbour's distance (drawPins), so a zoom step only
	-- divides it by the new size. Zoomed out past the distance it was looked for up to: drawn again once.
	if zoneMode then
		for _, p in ipairs(pins) do
			if type(p.data) == "table" and type(p.tf) == "number" and p.tf * size > (p.nearCap or 0) then
				if drawPins then drawPins() end
				return
			end
		end
		for _, p in ipairs(pins) do
			if type(p.data) == "table" and type(p.tf) == "number" and p.near then p.grow = growFor(p.near, p.tf * size) end
		end
	end
	for _, p in ipairs(pins) do if type(p.data) == "table" then sizePin(p, size) end end
end
api.dbResizePins = resizePins -- (tests)
-- the canvas's real (effective) scale: it changes when you zoom, also with OpenMap
local function canvasScale(sc)
	local c = api.mapCanvas and api.mapCanvas() or sc.Child
	if not c or type(c.GetEffectiveScale) ~= "function" then return nil end
	local ok, v = pcall(c.GetEffectiveScale, c)
	return ok and v or nil
end

-- (user: "Do something to reduce clutter when so many pins or beads are near eachother"): pins of one tracked thing
-- and one look that would touch on screen become one pin in their middle, a little bigger (up to 1.3x); its tooltip
-- says how many. Zoom in and they come apart (drawn again when the zoom changes).
local function clusterPoints(list, radius)
	local out, grid = {}, {}
	local function cell(v) return math.floor(v / radius) end
	for _, q in ipairs(list) do
		local cx, cy = cell(q.x), cell(q.y)
		local hit
		for gx = cx - 1, cx + 1 do
			for gy = cy - 1, cy + 1 do
				for _, c in ipairs(grid[gx .. ":" .. gy] or {}) do
					if not hit and c.group == q.group and (c.x - q.x) ^ 2 + (c.y - q.y) ^ 2 < (q.r or radius) ^ 2 then hit = c end
				end
			end
		end
		if hit then
			hit.n = hit.n + 1
			hit.sx, hit.sy = hit.sx + q.x, hit.sy + q.y
			hit.x, hit.y = hit.sx / hit.n, hit.sy / hit.n
		else
			local c = { d = q.d, x = q.x, y = q.y, sx = q.x, sy = q.y, n = 1, group = q.group }
			out[#out + 1] = c
			local key = cx .. ":" .. cy
			grid[key] = grid[key] or {}
			table.insert(grid[key], c)
		end
	end
	return out
end
api.dbClusterPoints = clusterPoints -- (tests)

-- (user: "Pins shouldn't be merged on zone map, maybe make ones that touch smaller? ... that makes farming nodes
-- harder"): on zone maps every point keeps its own pin. A pin that would touch its nearest neighbour gets smaller
-- (down to SHRINK_MIN), so they sit side by side. A pin with room stays full size. q.s is the pin's own size.
local SHRINK_MIN = 0.55
-- (3.2.2 speed) each point's distance to its nearest other point, looked for up to cap (farther: math.huge). The
-- places are canvas units, which do not change when you zoom: worked out once per draw, so a zoom step only divides.
-- A grid of cap-sized cells with number keys (no strings, no tables per lookup).
local function nearestPoints(list, cap)
	local grid = {}
	local inv = 1 / cap
	for i, q in ipairs(list) do
		local key = math.floor(q.x * inv) * 1048576 + math.floor(q.y * inv)
		local c = grid[key]
		if c then c[#c + 1] = i else grid[key] = { i } end
	end
	local out = {}
	local cap2 = cap * cap
	for i, q in ipairs(list) do
		local cx, cy = math.floor(q.x * inv), math.floor(q.y * inv)
		local best = cap2
		for gx = cx - 1, cx + 1 do
			for gy = cy - 1, cy + 1 do
				local c = grid[gx * 1048576 + gy]
				if c then
					for k = 1, #c do
						local j = c[k]
						if j ~= i then
							local o = list[j]
							local dx, dy = o.x - q.x, o.y - q.y
							local d2 = dx * dx + dy * dy
							if d2 < best then best = d2 end
						end
					end
				end
			end
		end
		out[i] = best < cap2 and math.sqrt(best) or math.huge
	end
	return out
end
function growFor(near, s) return math.max(SHRINK_MIN, math.min(1, near / s)) end
function shrinkPoints(list)
	local cap = 1
	for _, q in ipairs(list) do if q.s > cap then cap = q.s end end
	local near = nearestPoints(list, cap)
	local out = {}
	for i, q in ipairs(list) do out[i] = growFor(near[i], q.s) end
	return out
end
api.dbShrinkPoints = shrinkPoints -- (tests)

function drawPins()
	local map = _G.WorldMapFrame
	if not (map and map.ScrollContainer and map.ScrollContainer.Child) then return end
	local canvas, isOwn = map.ScrollContainer.Child, false
	if api.mapCanvas then canvas, isOwn = api.mapCanvas() end -- (OpenMap's own in a fight: MapSafe.lua)
	if not layer then
		-- 3.2.2 (MapSafe.lua, ForeverCore's rules): made with no parent; no script on the map's show or close: the
		-- layer's OnUpdate (it runs only while the map shows) sees the map open and change, and draws then
		layer = api.mapFrameUnder and api.mapFrameUnder("Frame", canvas) or CreateFrame("Frame", nil, canvas)
		layer:SetAllPoints(canvas)
		-- the zoom changes the canvas scale over a few frames: each of those frames the pins only change size. On a
		-- continent or the world (merged pins) they are drawn again once, when the zoom has stopped for 0.15 s
		local lastChange, pending = -math.huge, false
		local function tick(what)
			if what ~= "frame" then
				lastScale = canvasScale(map.ScrollContainer)
				pending = false
				drawPins()
				return
			end
			local s = canvasScale(map.ScrollContainer)
			local t = GetTime and GetTime() or 0
			if s ~= lastScale then
				lastScale = s
				resizePins()
				if not zoneMode then pending, lastChange = true, t end
			elseif pending and t - lastChange >= 0.15 then
				pending = false
				drawPins()
			end
		end
		if api.mapWatch then api.mapWatch(layer, map, tick) else layer:SetScript("OnUpdate", function() tick("frame") end) end
		if api.mapFollow then api.mapFollow(layer, drawPins) end
	end
	local om = api.journalOpenMap and api.journalOpenMap()
	local top = om and type(om.ArtTopLevel) == "function" and tonumber((select(2, pcall(om.ArtTopLevel)))) or 0
	layer:SetFrameLevel(isOwn and (canvas:GetFrameLevel() or 1) + 7 or math.max((canvas:GetFrameLevel() or 1) + 7, top + 2))
	local used = 0
	local id = map.GetMapID and map:GetMapID()
	local w, h = canvas:GetWidth() or 0, canvas:GetHeight() or 0
	if type(id) == "number" and w > 0 and api.journalProject then
		local size = baseSize(w)
		local list = {}
		for _, d in ipairs(shown.points) do
			local px, py = api.journalProject(d[1], d[2], d[3], id, om)
			if px then
				-- how near is "touching": the pin's own size (round icons and quest icons are bigger than dots)
				local st = STYLE[d[4]] or STYLE.unit
				d.face = faceOf(d)
				d.dead = api.nodeDead and api.nodeDead(d) or false
				local s = ((st.big and 1.4) or (isRound(d) and 1.8) or 1) * size
				list[#list + 1] = { d = d, x = px * w, y = py * h, s = s, r = s * 1.3, group = tostring(d[7]) .. (d[4] or "") .. tostring(d[8] or d.face) .. (d.dead and "dead" or "") }
			end
		end
		-- zone maps (and smaller): no merging, touching pins get smaller; continent and world maps: merge
		local groups
		zoneMode = mapFactor(id) == 1
		if zoneMode then
			-- the nearest neighbour, looked for up to 3 times the biggest pin (zooming out that far draws again)
			local cap = 1
			for _, q in ipairs(list) do if q.s > cap then cap = q.s end end
			cap = cap * 3
			local near = nearestPoints(list, cap)
			groups = {}
			for i, q in ipairs(list) do
				groups[i] = { d = q.d, x = q.x, y = q.y, n = 1, grow = growFor(near[i], q.s), tf = q.s / size, near = near[i], cap = cap }
			end
		else
			groups = clusterPoints(list, size * 1.8 * 1.3)
		end
		for _, c in ipairs(groups) do
			local d = c.d
			do
				used = used + 1
				local p = pin(used)
				local st = STYLE[d[4]] or STYLE.unit
				p.data = d
				p.count = c.n
				p.cx, p.cy, p.tf = c.x, c.y, c.tf or false -- kept for the zoom (resizePins)
				p.near, p.nearCap = c.near or false, c.cap or 0
				p.grow = c.grow or (c.n > 1 and math.min(1 + 0.1 * math.log(c.n) / math.log(2), 1.3)) or 1
				pinTime(p)
				sizePin(p, size)
				-- grey: killed. Half clear: taken out of the farm route
				p:SetAlpha(api.farmRouteSkips and api.farmRouteSkips(d) and 0.4 or 1)
				local v = d.dead and 0.55 or 1
				p.round:SetDesaturated(d.dead and true or false)
				p.round:SetVertexColor(v, v, v, 1)
				local rc = pinColour(d)
				if d.dead then p.ring:SetVertexColor(0.5, 0.5, 0.5, 1) else p.ring:SetVertexColor(rc[1], rc[2], rc[3], 1) end
				if isRound(d) then
					-- (a picture is set again only when the pin shows another one)
					local look = d[8] or ("npc" .. d.face)
					if p.look ~= look then
						p.look = look
						if d[8] then p.round:SetTexture(d[8])
						else pcall(SetPortraitTextureFromCreatureDisplayID, p.round, d.face) end
					end
					p.round:Show(); p.ring:Show(); p.icon:Hide()
				else
					p.round:Hide(); p.ring:Hide(); p.icon:Show()
					centreIcon(p.icon, st.tex) -- 3.2.2: the "?" and "!" in the middle of the spot
					if d.dead then p.icon:SetVertexColor(0.5, 0.5, 0.5, 1)
					elseif st.color then p.icon:SetVertexColor(rc[1], rc[2], rc[3], 1) else p.icon:SetVertexColor(1, 1, 1, 1) end
				end
				p:SetFrameLevel(layer:GetFrameLevel() + ((st.big and 3) or (isRound(d) and 2) or 1))
				p:ClearAllPoints()
				p:SetPoint("CENTER", layer, "TOPLEFT", c.x, -c.y)
				p:Show()
			end
		end
	end
	for i = used + 1, #pins do pins[i]:Hide(); pins[i].data = false end
	if api.farmRouteDraw then api.farmRouteDraw(layer, shown.points, id, w, h, om) end -- (FarmRoute.lua)
	if api.dbBarPaint then api.dbBarPaint() end -- (MapTab.lua: what is on the map)
end
api.dbDrawPins = drawPins
function api.dbPinsShown() return shown end -- (tests)
function api.dbTracked() return tracked end

local frame -- the window (below)
-- all tracked things' points in one list (MAX_PINS each)
local function rebuild()
	local all = {}
	for _, e in ipairs(tracked) do
		for _, d in ipairs(e.points) do d[7] = e; all[#all + 1] = d end
	end
	shown.points = all
	drawPins()
	-- 3.2.2 (idea 9, MinimapPins.lua): the same things on the minimap; each point's world place is worked out once
	if api.minimapPinsSet then
		local mm = {}
		for _, d in ipairs(all) do
			local face = faceOf(d) or false
			d.dead = api.nodeDead and api.nodeDead(d) or false
			if d.mm and (d.mm.face ~= face or d.mm.dead ~= d.dead) then d.mm = nil end -- (its picture is known now; killed or back)
			if d.mm == nil then
				local c, x, y
				if api.minimapWorld then c, x, y = api.minimapWorld(d[1], d[2], d[3]) end
				local st = STYLE[d[4]] or STYLE.unit
				d.mm = c and { c = c, x = x, y = y, tex = d[8] or st.tex, color = not d[8] and not face and st.color and pinColour(d) or nil, ring = pinColour(d),
					size = (st.big and 14) or ((d[8] or face) and 13) or 9, tip = d[5], face = face, dead = d.dead, point = d } or false
			end
			if d.mm then mm[#mm + 1] = d.mm end
		end
		api.minimapPinsSet("database", mm)
	end
	-- 3.2.2 (user's stutter report: 319 ms after a Database click): only the "(on map)" labels change, so the
	-- rows are painted again; the search is not run again (it went through every name of all four tabs)
	if frame and frame:IsShown() and frame.paint then pcall(frame.paint) end
	if api.mapTabMarks then api.mapTabMarks() end
end
-- unit pictures arrived, or their switch changed (NpcFaces.lua, Config.lua)
function api.dbRebuildPins() if #tracked > 0 then rebuild() end end -- (also NodeTimers.lua: a unit died or is back)
function api.dbPicturesReady()
	if #tracked > 0 then rebuild() return end
	if frame and frame:IsShown() then pcall(frame.paint) end -- (the lists show unit pictures too)
	if api.mapTabMarks then api.mapTabMarks() end
end
local function findTracked(key, id)
	for i, e in ipairs(tracked) do if e.key == key and e.id == id then return i, e end end
	return nil
end
function api.dbIsTracked(key, id) return findTracked(key, id) ~= nil end
untrack = function(e)
	for i, t in ipairs(tracked) do
		if t == e then table.remove(tracked, i) break end
	end
	rebuild()
end
function api.dbUntrack(key, id)
	local _, e = findTracked(key, id)
	if e then untrack(e) return true end
	return false
end
api.dbUntrackEntry = function(e) untrack(e) end -- (tests: the pin's shift-click)

local mapHooked = false
local function hookMap()
	local map = _G.WorldMapFrame
	if mapHooked or not map then return end
	mapHooked = true
	-- (3.2.2, MapSafe.lua) no OnShow or OnMapChanged hook: the layer is made now, while the map is closed, and
	-- its OnUpdate draws when the map opens or changes
	drawPins()
	local om = rawget(_G, "OpenMapAPI")
	if type(om) == "table" and type(om.RegisterCallback) == "function" then
		pcall(om.RegisterCallback, ADDON .. "Database", "OpenMap_StitchedChanged", function() if map:IsShown() then drawPins() end end)
	end
end
-- 3.2.2 (user's stutter report: 319 ms, in combat, with 22 blocked actions of OpenMap's): in combat the map is
-- not opened for you (opening it there is slow, and OpenMap's map buttons are blocked then). The pins are added;
-- the map shows them when you open it.
local function openMapTo(mapID)
	local wm = _G.WorldMapFrame
	if not wm then return end
	if not wm:IsShown() and InCombatLockdown and InCombatLockdown() then
		say("added to the map. Open the map to see it (it does not open by itself in combat).")
		return
	end
	if not wm:IsShown() then
		if type(ToggleWorldMap) == "function" then pcall(ToggleWorldMap)
		elseif type(ShowUIPanel) == "function" then pcall(ShowUIPanel, wm) end
	end
	if InCombatLockdown and InCombatLockdown() then return end -- (3.3.4: nor is an open map turned to another zone)
	if mapID and wm.SetMapID then pcall(wm.SetMapID, wm, mapID) end
end
-- adds the row to what is on the map (a row that is there already: only the map opens on it)
function api.dbShowOnMap(key, id)
	hookMap()
	local _, e = findTracked(key, id)
	if not e then
		local points, title = api.dbPointsFor(key, id)
		if #points == 0 then say(("no map spot known for %s."):format(tostring(title or id))) return false end
		e = { key = key, id = id, title = title, points = points }
		tracked[#tracked + 1] = e
	end
	openMapTo(bestMap(e.points))
	rebuild()
	return true
end
-- a part of a row (one item source icon): its own entry
function api.dbTrackPoints(key, id, title, points)
	hookMap()
	local _, e = findTracked(key, id)
	if not e then
		e = { key = key, id = id, title = title, points = points }
		tracked[#tracked + 1] = e
	end
	openMapTo(bestMap(e.points))
	rebuild()
end
function api.dbOpenEntry(e) openMapTo(bestMap(e.points)) end -- (the bar: a click on a thing opens its map)
function api.dbCleanMap()
	for i = #tracked, 1, -1 do tracked[i] = nil end
	rebuild()
end

---------------------------------------------------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------------------------------------------------
local function addZones(spawns, max)
	local zones = spawnZones(spawns)
	if #zones == 0 then GameTooltip:AddLine("Place not known", 1, 0.5, 0.5) return end
	for i, z in ipairs(zones) do
		if i > (max or 5) then GameTooltip:AddLine(("and %d more zones"):format(#zones - (max or 5)), 0.7, 0.7, 0.7) break end
		GameTooltip:AddDoubleLine(z.name, z.n .. "x", 1, 1, 1, 0.6, 0.6, 0.6)
	end
end
local function whereText(q, id)
	local name = get(q, id, "name")
	if not name then return nil end
	local zone = mainZone(q, id)
	return zone and (name .. "  |cff999999" .. zone .. "|r") or name
end
local function unitTip(id)
	GameTooltip:SetText(get("Npc", id, "name") or ("#" .. id), 1, 0.82, 0)
	local sub = get("Npc", id, "subName")
	if type(sub) == "string" and sub ~= "" then GameTooltip:AddLine("<" .. sub .. ">", 0.85, 0.85, 0.85) end
	local lo, hi = get("Npc", id, "minLevel"), get("Npc", id, "maxLevel")
	if lo then GameTooltip:AddDoubleLine("Level", (hi and hi ~= lo) and (lo .. "-" .. hi) or tostring(lo), 1, 0.82, 0, 1, 1, 1) end
	local rank = get("Npc", id, "rank")
	if type(rank) == "number" and rank > 0 then
		GameTooltip:AddDoubleLine("Rank", ({ "Elite", "Rare elite", "Boss", "Rare" })[rank] or tostring(rank), 1, 0.82, 0, 1, 1, 1)
	end
	local friend = get("Npc", id, "friendlyToFaction")
	if friend then
		GameTooltip:AddDoubleLine("Friendly to", ({ A = "Alliance", H = "Horde", AH = "Alliance and Horde" })[friend] or friend,
			1, 0.82, 0, 0.4, 1, 0.4)
	end
	GameTooltip:AddLine(" ")
	addZones(get("Npc", id, "spawns"))
end
local function objectTip(id)
	GameTooltip:SetText(get("Object", id, "name") or ("#" .. id), 1, 0.82, 0)
	GameTooltip:AddLine(" ")
	addZones(get("Object", id, "spawns"))
end
local function questTip(id)
	GameTooltip:SetText(get("Quest", id, "name") or ("#" .. id), 1, 0.82, 0)
	local by, fin = get("Quest", id, "startedBy"), get("Quest", id, "finishedBy")
	local function first(t, i) return type(t) == "table" and type(t[i]) == "table" and t[i][1] or nil end
	local starter = whereText("Npc", first(by, 1)) or whereText("Object", first(by, 2))
		or (first(by, 3) and ("item: " .. tostring(get("Item", first(by, 3), "name") or first(by, 3))))
	local ender = whereText("Npc", first(fin, 1)) or whereText("Object", first(fin, 2))
	if starter then GameTooltip:AddDoubleLine("Starts", starter, 1, 0.82, 0, 1, 1, 1) end
	if ender then GameTooltip:AddDoubleLine("Ends", ender, 1, 0.82, 0, 1, 1, 1) end
	local text = get("Quest", id, "objectivesText")
	if type(text) == "table" and #text > 0 then
		GameTooltip:AddLine(" ")
		for _, line in ipairs(text) do GameTooltip:AddLine(tostring(line), 1, 1, 1, true) end
	end
	GameTooltip:AddLine(" ")
	local lvl, req = get("Quest", id, "questLevel"), get("Quest", id, "requiredLevel")
	if lvl then GameTooltip:AddDoubleLine("Quest level", tostring(lvl), 1, 0.82, 0, 1, 1, 1) end
	if req then GameTooltip:AddDoubleLine("Needs level", tostring(req), 1, 0.82, 0, 1, 1, 1) end
	local side = api.dbQuestSide(id)
	if side then GameTooltip:AddDoubleLine("Only for", side, 1, 0.82, 0, 1, 1, 1) end
	if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) then
		GameTooltip:AddLine("You have done this quest.", 0.5, 1, 0.5)
	end
end
local SOURCE = {
	npc = { title = "Looted from", q = "Npc", icon = "Interface\\CURSOR\\Attack" },
	object = { title = "Found in", q = "Object", icon = "Interface\\CURSOR\\Interact" },
	vendor = { title = "Sold by", q = "Npc", icon = "Interface\\CURSOR\\Buy" },
}
local function sourceTip(id, which)
	local s = SOURCE[which]
	local list = api.dbItemSources(id)[which]
	GameTooltip:SetText(s.title, 1, 0.82, 0)
	for i, sid in ipairs(list) do
		if i > 5 then GameTooltip:AddLine(("and %d more"):format(#list - 5), 0.7, 0.7, 0.7) break end
		GameTooltip:AddDoubleLine(get(s.q, sid, "name") or ("#" .. sid), mainZone(s.q, sid) or "", 1, 1, 1, 0.6, 0.6, 0.6)
	end
	GameTooltip:AddLine("Click: show them on the map", 0.4, 0.8, 1)
end

---------------------------------------------------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------------------------------------------------
local ROW_H, ROWS = 38, 11
local IN_ALL = 4 -- "All": the best of each kind
local GOLD = { 1, 0.82, 0 }

local function rowText(key, id)
	local q = KIND[key].q
	local name = get(q, id, "name") or ("#" .. tostring(id))
	if key == "items" then
		return qualityHex(itemQuality(id)) .. name .. "|r"
	elseif key == "quests" then
		local lvl = get("Quest", id, "questLevel")
		local done = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id)
		if done then return "|cff777777" .. (lvl and ("[" .. lvl .. "] ") or "") .. name .. "  (done)|r" end
		local hex = "|cffffd100"
		if lvl and type(GetQuestDifficultyColor) == "function" then
			local ok, c = pcall(GetQuestDifficultyColor, lvl)
			if ok and type(c) == "table" and c.r then hex = ("|cff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) end
		end
		return hex .. (lvl and ("[" .. lvl .. "] ") or "") .. name .. "|r"
	elseif key == "units" then
		local sub = get("Npc", id, "subName")
		return "|cffffffff" .. name .. "|r" .. ((type(sub) == "string" and sub ~= "") and ("  |cff999999<" .. sub .. ">|r") or "")
	end
	return "|cffffffff" .. name .. "|r"
end
api.dbRowText = rowText -- (MapTab.lua's results)
api.dbKindQ = function(key) return KIND[key] and KIND[key].q end

-- the second line of a row: level and zone, an item's slot and type, who starts a quest
function api.dbSubText(key, id)
	if key == "units" then
		local level, zone = api.dbLevelText(id), mainZone("Npc", id)
		return level and zone and (level .. ", " .. zone) or level or zone or ""
	elseif key == "items" then
		local info = C_Item and C_Item.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
		if not info then return "" end
		local ok, _, kind, sub, slot = pcall(info, id)
		if not ok then return "" end
		slot = type(slot) == "string" and slot ~= "" and rawget(_G, slot) or nil
		sub = type(sub) == "string" and sub ~= "" and sub or kind
		return type(slot) == "string" and sub and sub ~= slot and (slot .. ", " .. sub) or type(slot) == "string" and slot or sub or ""
	elseif key == "quests" then
		local by = get("Quest", id, "startedBy")
		local function first(i) return type(by) == "table" and type(by[i]) == "table" and by[i][1] or nil end
		local name = (first(1) and get("Npc", first(1), "name")) or (first(2) and get("Object", first(2), "name"))
			or (first(3) and get("Item", first(3), "name"))
		return name and ("Starts: " .. name) or ""
	end
	return mainZone("Object", id) or ""
end

-- how a row looks: its picture (a file, or a unit's display ID) and its kind's colour
function api.dbLook(key, id)
	if key == "units" then
		return nil, api.npcFace and api.npcFace(id) or nil, isRare(id) and TINT.rare or TINT.units
	elseif key == "items" then
		local q = itemQuality(id)
		local c = type(ITEM_QUALITY_COLORS) == "table" and q and ITEM_QUALITY_COLORS[q]
		return itemIcon(id) or TEX .. "Icons\\Question", nil, c and c.r and { c.r, c.g, c.b } or nil
	elseif key == "quests" then
		return STYLE.start.tex, nil, TINT.quests
	end
	return objectIcon(get("Object", id, "name")), nil, TINT.objects
end
-- a round picture with a ring (the lists and the bar): f:Look(key, id). No picture known: a dot in the kind's colour
function api.dbFace(parent, size)
	local T = api.trail
	local f
	if T and T.icon then f = T.icon(parent, size)
	else
		f = CreateFrame("Frame", nil, parent)
		f:SetSize(size, size)
		f.pic = f:CreateTexture(nil, "ARTWORK")
		f.pic:SetPoint("CENTER")
		f.ring = false
		function f:Set(file) self.pic:SetTexture(file); self.pic:SetSize(size * 0.7, size * 0.7); self.pic:Show() end
	end
	f.ftpLook = false
	function f:Look(key, id)
		local file, display, colour = api.dbLook(key, id)
		colour = colour or { 0.6, 0.6, 0.6 }
		local look = display and ("npc" .. display) or file or ("dot" .. colour[1])
		if self.ftpLook ~= look then
			self.ftpLook = look
			local pic = self.pic
			self.ftpFile = nil
			self:Set(file or TEX .. "CircleHD", colour)
			pic:SetVertexColor(1, 1, 1, 1)
			if display then
				self.ftpFile = nil
				pic:SetSize(size * 0.9, size * 0.9)
				pic:SetTexCoord(0, 1, 0, 1)
				pcall(SetPortraitTextureFromCreatureDisplayID, pic, display)
			elseif not file then
				pic:SetSize(size * 0.34, size * 0.34)
				pic:SetVertexColor(colour[1], colour[2], colour[3], 1)
			elseif key == "quests" then
				local dx, dy = iconShift(file) -- (the "!" in the middle)
				pic:SetTexCoord(dx, 1 + dx, dy, 1 + dy)
			end
		end
		if self.ring then self.ring:SetVertexColor(colour[1], colour[2], colour[3], 1) end
	end
	return f
end
-- the round button of a row: + puts it on the map, the map pin (it is there) takes it off. b.key, b.id
function api.dbMapButton(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.ring = b:CreateTexture(nil, "BORDER")
	b.ring:SetTexture(TEX .. "TrailRing")
	b.ring:SetAllPoints()
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(TEX .. "CircleHD")
	hl:SetAllPoints()
	hl:SetVertexColor(1, 1, 1, 0.12)
	b.across, b.down = b:CreateTexture(nil, "ARTWORK"), b:CreateTexture(nil, "ARTWORK")
	b.across:SetSize(size * 0.4, 2)
	b.down:SetSize(2, size * 0.4)
	for _, t in ipairs({ b.across, b.down }) do
		t:SetPoint("CENTER")
		t:SetColorTexture(0.9, 0.87, 0.8, 1)
	end
	b.pin = b:CreateTexture(nil, "ARTWORK")
	b.pin:SetTexture(TEX .. "MapPin")
	b.pin:SetSize(size * 0.62, size * 0.62)
	b.pin:SetPoint("CENTER")
	function b.mark()
		local on = api.dbIsTracked(b.key, b.id)
		b.across:SetShown(not on)
		b.down:SetShown(not on)
		b.pin:SetShown(on)
		if on then b.ring:SetVertexColor(1, 0.75, 0.44, 1) else b.ring:SetVertexColor(0.42, 0.435, 0.47, 1) end
	end
	b:SetScript("OnClick", function()
		if not api.dbUntrack(b.key, b.id) then api.dbShowOnMap(b.key, b.id) end
	end)
	b:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(api.dbIsTracked(b.key, b.id) and "Take it off the map" or "Show it on the map", 1, 0.82, 0)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end
-- where an item comes from, in short lines: { { icon, label, name }, ... }
function api.dbItemLines(id)
	local out, zone = {}, nil
	local s = api.dbItemSources(id)
	for _, w in ipairs({ { "npc", "Npc", "Skull" }, { "object", "Object", "Icons\\Crate" }, { "vendor", "Npc", "Icons\\CoinGold" } }) do
		local ids = s[w[1]]
		if #ids > 0 then
			local name = get(w[2], ids[1], "name") or ("#" .. ids[1])
			out[#out + 1] = { TEX .. w[3], SOURCE[w[1]].title, #ids > 1 and ("%s and %d more"):format(name, #ids - 1) or name }
			zone = zone or mainZone(w[2], ids[1])
		end
	end
	if zone then table.insert(out, 2, { TEX .. "Icons\\Gate", "In", zone }) end
	if #out == 0 then out[1] = { TEX .. "Icons\\Question", "Where to get it is not known", "" } end
	return out
end
-- a row's tooltip (the window and the map's panel)
function api.dbTip(key, id)
	if key == "items" then
		pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id)
		GameTooltip:AddLine("Click: where to get it, on the map", 0.4, 0.8, 1)
	elseif key == "units" then unitTip(id)
	elseif key == "objects" then objectTip(id)
	else questTip(id) end
end

local function build()
	local kit = api.themeKit
	if not kit then return nil end
	local C = kit.C
	local f = CreateFrame("Frame", "ForeverTrackerPlusDatabase", UIParent)
	f:SetSize(760, 600)
	f:SetPoint("CENTER", 0, 20)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if type(UISpecialFrames) == "table" then tinsert(UISpecialFrames, "ForeverTrackerPlusDatabase") end
	kit.solid(f, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(f, C.edge, 2, "BORDER")
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(30)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	local font = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	if font then title:SetFont(font, 15, "") end
	title:SetPoint("CENTER")
	title:SetText("|cffffd100Forever|r|cfff0cf86TrackerPlus|r  |cffb0a99cDatabase|r")
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)

	-- the search box and Clean Map
	local box = CreateFrame("EditBox", nil, f)
	box:SetPoint("TOPLEFT", 10, -40)
	box:SetPoint("TOPRIGHT", -244, -40)
	box:SetHeight(28)
	box:SetAutoFocus(false)
	box:SetFontObject(ChatFontNormal or GameFontHighlight)
	box:SetTextInsets(10, 10, 0, 0)
	kit.solid(box, "BACKGROUND", C.list, 1):SetAllPoints()
	kit.border(box, C.ctrlEdge, 1, "BORDER")
	box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	box.hint:SetPoint("LEFT", 10, 0)
	box.hint:SetText("Search units, objects, items and quests (a name, or an ID)")
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	f.box = box
	local clean = kit.makeButton(f, "Clean Map", 110, function() api.dbCleanMap() end)
	clean:SetPoint("TOPRIGHT", -10, -42)
	-- 3.2.10: the farm route (FarmRoute.lua)
	local route = kit.makeButton(f, "Route: off", 108, function() if api.setFarmRoute then api.setFarmRoute(not api.farmRouteOn()) end end)
	route:SetPoint("TOPRIGHT", -126, -42)
	route:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Farm route", 1, 0.82, 0)
		GameTooltip:AddLine("A gold line on the world map: the shortest loop through all units and objects you show there.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	route:SetScript("OnLeave", function() GameTooltip:Hide() end)
	function api.dbRouteButton()
		local text = api.farmRouteOn and api.farmRouteOn() and "Route: on" or "Route: off"
		if type(route.qtsText) == "table" then route.qtsText:SetText(text) else route:SetText(text) end
	end
	api.dbRouteButton()

	-- the list
	local list = CreateFrame("Frame", nil, f)
	list:SetPoint("TOPLEFT", 10, -76)
	list:SetPoint("BOTTOMRIGHT", -10, 50)
	kit.solid(list, "BACKGROUND", C.panel, 1):SetAllPoints()
	kit.border(list, C.panelEdge, 1, "BORDER")
	list:EnableMouseWheel(true)
	f.list = list
	list.note = list:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	list.note:SetPoint("TOP", 0, -40)
	list.note:SetWidth(600)
	list.note:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
	list.track = list:CreateTexture(nil, "ARTWORK")
	list.track:SetColorTexture(C.track[1], C.track[2], C.track[3], 1)
	list.track:SetPoint("TOPRIGHT", -4, -4)
	list.track:SetPoint("BOTTOMRIGHT", -4, 4)
	list.track:SetWidth(3)
	list.thumb = list:CreateTexture(nil, "OVERLAY")
	list.thumb:SetColorTexture(C.thumb[1], C.thumb[2], C.thumb[3], 1)
	list.thumb:SetWidth(3)

	f.rows = {}
	for i = 1, ROWS do
		local r = CreateFrame("Button", nil, list)
		r:SetHeight(ROW_H)
		r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * (ROW_H + 4))
		r:SetPoint("TOPRIGHT", -14, -6 - (i - 1) * (ROW_H + 4))
		r.key, r.id, r.head = false, nil, false
		r.bg = r:CreateTexture(nil, "BACKGROUND")
		r.bg:SetAllPoints()
		r.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0.06)
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.1)
		r.face = api.dbFace(r, 32)
		r.face:SetPoint("LEFT", 34, 0)
		r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		r.text:SetJustifyH("LEFT")
		r.text:SetWordWrap(false)
		r.right = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- (the second line)
		r.right:SetPoint("TOPLEFT", 76, -21)
		r.right:SetPoint("RIGHT", -130, 0)
		r.right:SetJustifyH("LEFT")
		r.right:SetWordWrap(false)
		r.right:SetTextColor(0.6, 0.6, 0.6)
		r.map = api.dbMapButton(r, 26)
		r.map:SetPoint("RIGHT", -8, 0)
		-- "All": a kind's heading, with a link to all of them
		r.rule = r:CreateTexture(nil, "ARTWORK")
		r.rule:SetColorTexture(C.panelEdge[1], C.panelEdge[2], C.panelEdge[3], 1)
		r.rule:SetHeight(1)
		r.all = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		r.all:SetPoint("RIGHT", -10, -4)
		r.all:SetTextColor(0.561, 0.753, 0.941)
		r.rule:SetPoint("LEFT", r.text, "RIGHT", 10, 0)
		r.rule:SetPoint("RIGHT", r.all, "LEFT", -10, 0)
		r.star = CreateFrame("Button", nil, r)
		r.star:SetSize(16, 16)
		r.star:SetPoint("LEFT", 8, 0)
		r.star.icon = r.star:CreateTexture(nil, "ARTWORK")
		r.star.icon:SetAllPoints()
		r.star.icon:SetTexture(TEX .. "Star")
		r.star:SetScript("OnClick", function()
			local on = api.dbToggleFavourite(r.key, r.id, get(KIND[r.key].q, r.id, "name"))
			r.star.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], on and 1 or 0.18)
			if (f.box:GetText() or "") == "" then f.search() end
		end)
		r.star:SetScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText("Favourite", 1, 0.82, 0)
			GameTooltip:AddLine("Your favourites show when the search box is empty.", 1, 1, 1, true)
			GameTooltip:Show()
		end)
		r.star:SetScript("OnLeave", function() GameTooltip:Hide() end)
		-- items: where it comes from
		r.src = {}
		for n, which in ipairs({ "vendor", "object", "npc" }) do
			local b = CreateFrame("Button", nil, r)
			b:SetSize(18, 18)
			b:SetPoint("RIGHT", -44 - (n - 1) * 22, 0)
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetAllPoints()
			b.icon:SetTexture(SOURCE[which].icon)
			b.which = which
			b:SetScript("OnEnter", function(self)
				self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				sourceTip(r.id, self.which)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", function(self)
				hookMap()
				local points = {}
				local s = SOURCE[self.which]
				for _, sid in ipairs(api.dbItemSources(r.id)[self.which]) do
					addSpawns(points, s.q, sid, self.which == "npc" and "unit" or self.which, s.title)
				end
				if #points == 0 then say("no map spot known.") return end
				api.dbTrackPoints("items:" .. self.which, r.id, get("Item", r.id, "name"), points)
			end)
			r.src[which] = b
		end
		-- quests: one faction only
		r.side = r:CreateTexture(nil, "ARTWORK")
		r.side:SetSize(18, 18)
		r.side:SetPoint("RIGHT", -46, 0)
		r:RegisterForClicks("LeftButtonUp")
		r:SetScript("OnClick", function(self)
			if self.head then f.tab, f.offset = self.head, 0; f.paint() return end
			if not self.id then return end
			local key = self.key
			if IsShiftKeyDown and IsShiftKeyDown() then
				local link
				-- 3.2.2 (user's bug report: "attempt to call a nil value"): no global GetItemInfo on Forever
				local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
				if key == "items" and info then
					local ok, _, l = pcall(info, self.id)
					if ok and type(l) == "string" then link = l end
				end
				link = link or get(KIND[key].q, self.id, "name")
				if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
				return
			end
			api.dbShowOnMap(key, self.id)
		end)
		r:SetScript("OnEnter", function(self)
			if not self.id then return end
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT", -10, -5)
			api.dbTip(self.key, self.id)
			if self.key ~= "items" then GameTooltip:AddLine("Click: show on the map.  Shift-click: into chat", 0.4, 0.8, 1) end
			GameTooltip:Show()
		end)
		r:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.rows[i] = r
	end

	-- the tabs
	f.tabs = {}
	for i, k in ipairs({ { key = "all" }, KINDS[1], KINDS[2], KINDS[3], KINDS[4] }) do
		local t = CreateFrame("Button", nil, f)
		t:SetHeight(32)
		t:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 148.8, 10)
		t:SetWidth(144.8)
		t.bg = t:CreateTexture(nil, "BACKGROUND")
		t.bg:SetAllPoints()
		kit.gradient(t.bg, C.ctrlTop, C.ctrlBottom)
		kit.border(t, C.ctrlEdge, 1, "BORDER")
		local hl = t:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.06)
		t.on = t:CreateTexture(nil, "ARTWORK") -- the open tab's orange line
		t.on:SetColorTexture(TINT.units[1], TINT.units[2], TINT.units[3], 1)
		t.on:SetPoint("BOTTOMLEFT", 1, 1)
		t.on:SetPoint("BOTTOMRIGHT", -1, 1)
		t.on:SetHeight(2)
		t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		t.text:SetPoint("CENTER")
		t.key = k.key
		t:SetScript("OnClick", function()
			f.tab = k.key
			f.offset = 0
			f.paint()
		end)
		f.tabs[i] = t
	end

	f.tab, f.offset, f.results = "all", 0, {}
	function f.search()
		local text = f.box:GetText() or ""
		box.hint:SetShown(text == "" and not box:HasFocus())
		for _, k in ipairs(KINDS) do f.results[k.key] = api.dbSearch(k.key, text) end
		-- this tab has none, another one has: all kinds
		local cur = f.results[f.tab]
		if text ~= "" and cur and #cur.ids == 0 then
			for _, k in ipairs(KINDS) do
				if #f.results[k.key].ids > 0 then f.tab = "all" break end
			end
		end
		f.offset = 0
		f.paint()
	end
	function f.paint()
		-- "All": each kind's heading and its best rows (an empty search: all favourites), else the open kind's rows
		local res, items = f.results[f.tab], {}
		if f.tab == "all" then
			res = f.results.units
			for _, k in ipairs(KINDS) do
				local r = f.results[k.key]
				local n = r and #r.ids or 0
				if n > 0 then
					items[#items + 1] = { head = k.key, n = r.more and (n .. "+") or n }
					for i = 1, r.mode == "fav" and n or math.min(n, IN_ALL) do items[#items + 1] = { key = k.key, id = r.ids[i] } end
				end
			end
		else
			for _, id in ipairs(res and res.ids or {}) do items[#items + 1] = { key = f.tab, id = id } end
		end
		res = res or { ids = {} }
		local total, moreAll = 0, false
		for _, k in ipairs(KINDS) do
			local r = f.results[k.key]
			if r then total, moreAll = total + #r.ids, moreAll or r.more end
		end
		for _, t in ipairs(f.tabs) do
			local r = f.results[t.key]
			local n = r and #r.ids or t.key == "all" and total or 0
			local on = t.key == f.tab
			t.on:SetShown(on)
			t.text:SetText(("%s%s|r |cff999999%s|r"):format(on and "|cffffd100" or "|cffd9d0bf", KIND[t.key] and KIND[t.key].label or "All",
				(r and r.more or not r and moreAll) and (n .. "+") or n))
		end
		local maxOff = math.max(#items - ROWS, 0)
		f.offset = math.min(math.max(f.offset or 0, 0), maxOff)
		for i, r in ipairs(f.rows) do
			local it = items[f.offset + i]
			local id = it and it.id
			r.id, r.key, r.head = id, it and it.key or false, it and it.head or false
			r.bg:SetShown(id ~= nil)
			for _, part in ipairs({ r.face, r.star, r.right, r.map }) do part:SetShown(id ~= nil) end
			r.rule:SetShown(r.head and true or false)
			r.all:SetShown(r.head and true or false)
			r.text:ClearAllPoints()
			if r.head then
				r.text:SetPoint("LEFT", 8, -4)
				r.text:SetText("|cffffd100" .. KIND[r.head].label .. "|r")
				r.all:SetText("Show all " .. it.n)
				for _, b in pairs(r.src) do b:Hide() end
				r.side:Hide()
				r:Show()
			elseif id then
				local tab = r.key
				r.text:SetPoint("TOPLEFT", 76, -5)
				r.text:SetPoint("RIGHT", -130, 0)
				r.text:SetText(rowText(tab, id))
				r.face:Look(tab, id)
				r.right:SetText(api.dbSubText(tab, id))
				r.map.key, r.map.id = tab, id
				r.map.mark()
				r.star.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], favourites(tab)[id] and 1 or 0.18)
				for _, b in pairs(r.src) do b:Hide() end
				r.side:Hide()
				if tab == "items" then
					local s = api.dbItemSources(id)
					local x = 0
					for _, which in ipairs({ "vendor", "object", "npc" }) do
						local b = r.src[which]
						if #s[which] > 0 then
							b:ClearAllPoints()
							b:SetPoint("RIGHT", -44 - x * 22, 0)
							b:Show()
							x = x + 1
						end
					end
				elseif tab == "quests" then
					local side = api.dbQuestSide(id)
					if side then
						r.side:SetTexture(side == "Alliance" and "Interface\\TargetingFrame\\UI-PVP-Alliance" or "Interface\\TargetingFrame\\UI-PVP-Horde")
						r.side:SetTexCoord(0, 0.62, 0, 0.62)
						r.side:Show()
					end
				end
				r:Show()
			else
				r:Hide()
			end
		end
		-- the note under an empty list
		local text = f.box:GetText() or ""
		local note = ""
		if not has() then
			note = "The database needs Questie (and its QuestieDB).\nTurn on Questie, then open this again."
		elseif building then
			note = ("Reading Questie's data ... %d%%"):format(math.floor(progress * 100))
		elseif #items == 0 then
			if res.mode == "fav" then note = "Type a name (3 letters or more) or an ID.\nStar a row to keep it here as a favourite."
			elseif res.mode == "short" then note = "Type 3 letters or more."
			else note = "Nothing found." end
		elseif res.more then
			note = ""
		end
		f.list.note:SetText(note)
		f.list.note:SetShown(note ~= "")
		-- the scroll line
		local listH = f.list:GetHeight() or 400
		if #items > ROWS then
			local th = math.max(listH * ROWS / #items, 20)
			f.list.thumb:SetHeight(th)
			f.list.thumb:ClearAllPoints()
			f.list.thumb:SetPoint("TOPRIGHT", -4, -4 - (listH - 8 - th) * (f.offset / math.max(maxOff, 1)))
			f.list.thumb:Show()
			f.list.track:Show()
		else
			f.list.thumb:Hide()
			f.list.track:Hide()
		end
	end
	list:SetScript("OnMouseWheel", function(_, delta)
		f.offset = (f.offset or 0) - delta * 3
		f.paint()
	end)
	local pending = false
	box:SetScript("OnTextChanged", function()
		if pending then return end
		pending = true
		C_Timer.After(0.15, function() pending = false; f.search() end)
	end)
	box:SetScript("OnEditFocusGained", function() box.hint:Hide() end)
	box:SetScript("OnEditFocusLost", function() box.hint:SetShown((box:GetText() or "") == "") end)
	-- item names and colours arrive later: painted again
	local events = CreateFrame("Frame")
	events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	local painting = false
	events:SetScript("OnEvent", ftpTimed("Tracker/Database", function()
		if not f:IsShown() or (f.tab ~= "items" and f.tab ~= "all") or painting then return end
		painting = true
		C_Timer.After(0.2, function() painting = false; if f:IsShown() then f.paint() end end)
	end))
	return f
end

function api.dbWindow() return frame end -- (tests)
function api.dbRefresh()
	if frame and frame:IsShown() then
		if building then frame.paint() else frame.search() end
	end
end
function api.toggleDatabase()
	if not db then return end
	frame = frame or build()
	if not frame then return end
	if frame:IsShown() then frame:Hide() return end
	frame:Show()
	buildIndex(function() if frame:IsShown() then frame.search() end end)
	frame.search()
end
-- 3.2.1 (user: '"/db Blood of" ... will open the database with "Blood of" pre-typed'): open (never close) the
-- window with that text in the search box; no text: the same as the toggle
function api.openDatabase(text)
	text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
	if text == "" then return api.toggleDatabase() end
	if not db then return end
	frame = frame or build()
	if not frame then return end
	frame:Show()
	frame.box:SetText(text)
	if frame.box.SetCursorPosition then frame.box:SetCursorPosition(#text) end
	buildIndex(function() if frame:IsShown() then frame.search() end end)
	frame.search()
end

-- a key binding (Key Bindings > AddOns): a hidden button the binding clicks
local key = CreateFrame("Button", "ForeverTrackerPlusDatabaseKey", UIParent)
key:Hide()
key:SetScript("OnClick", function() api.toggleDatabase() end)
_G["BINDING_NAME_CLICK ForeverTrackerPlusDatabaseKey:LeftButton"] = "Open the database"

-- 3.2.1 (user: "Add /db as a command"): /db opens the window too, as in other addons. Only when no other addon has /db
-- (other addons use it): then theirs stays, and /ftp db still works.
local function dbTaken()
	for k, v in pairs(_G) do
		if type(k) == "string" and k:sub(1, 6) == "SLASH_" and k ~= "SLASH_FTPDATABASE1" and type(v) == "string"
			and v:lower() == "/db" then
			return k
		end
	end
	return nil
end
local function addDbCommand()
	if dbTaken() then return false end
	_G.SLASH_FTPDATABASE1 = "/db"
	SlashCmdList.FTPDATABASE = function(msg) api.openDatabase(msg) end
	return true
end
api.dbAddCommand = addDbCommand

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	if api.addSlash then
		api.addSlash("db", "open the database: search units, objects, items and quests (needs Questie); also /db; \"/db Blood of\" searches for it", function(arg) api.openDatabase(arg) end)
	end
	if SlashCmdList then addDbCommand() end
end
