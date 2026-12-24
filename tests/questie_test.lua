local dir = arg[1]
local areas = { [440] = "Tanaris", [33] = "Stranglethorn Vale", [1176] = "Zul'Farrak" }
local data = {
	Quest = {
		[100] = { name = "Gahz'rilla", startedBy = { { 1 } }, finishedBy = { { 2 } }, zoneOrSort = 1176,
			objectives = { { { 3, "Sandfury slain" } }, nil, { { 5, "Ritual Scroll" } } }, preQuestSingle = { 99 }, nextQuestInChain = 101 },
		[99] = { name = "Divino-matic Rod", preQuestSingle = { 98 }, nextQuestInChain = 100 },
		[98] = { name = "Scrying Goggles", nextQuestInChain = 99 },
		[101] = { name = "The Final Piece", questLevel = 47 },
	},
	Npc = {
		[1] = { name = "Marin Noggenfogger", spawns = { [440] = { { 51.6, 26.9 } } } },
		[2] = { name = "Krazek", spawns = { [33] = { { 27.0, 77.1 } } } },
		[3] = { name = "Sandfury Troll", spawns = { [1176] = { { 1, 1 }, { 2, 2 } }, [440] = { { 3, 3 } } } },
		[4] = { name = "Ritualist", spawns = { [33] = { { 5, 5 } } } },
	},
	Item = { [5] = { name = "Ritual Scroll", npcDrops = { 4 } }, [9] = { name = "Carrot on a Stick", questRewards = { 101 } }, [10] = { name = "Junk" } },
	Object = {},
}
_G.LibQuestieDB = {}
if arg[2] == "module" then
	-- no QuestieDB addon: Questie's own QuestieDB module through QuestieLoader
	local qdb = { ItemPointers = {} }
	local names = { Quest = "QueryQuestSingle", Npc = "QueryNPCSingle", Object = "QueryObjectSingle", Item = "QueryItemSingle" }
	for kind, rows in pairs(data) do qdb[names[kind]] = function(id, field) local r = rows[id]; return r and r[field] end end
	for id in pairs(data.Item) do qdb.ItemPointers[id] = true end
	_G.QUESTIE_MODULES = { QuestieDB = qdb }
end
if arg[2] == "module" then _G.LibQuestieDB = nil end
for kind, rows in pairs(_G.LibQuestieDB and data or {}) do
	_G.LibQuestieDB[kind] = { Get = function(id, field) local r = rows[id]; return r and r[field] end }
end
for kind, rows in pairs(_G.LibQuestieDB and data or {}) do
	_G.LibQuestieDB[kind].GetAllIds = function() local ids = {}; for id in pairs(rows) do ids[#ids + 1] = id end; table.sort(ids); return ids end
end
local ctrl, tickers = false, {}
_G.IsControlKeyDown = function() return ctrl end
_G.C_Timer = { NewTicker = function(_, fn) local t = { fn = fn, Cancel = function(self) self.done = true end }; tickers[#tickers + 1] = t; return t end }
_G.GetItemInfo = function(id) return nil end
_G.GetQuestLogRewardMoney = function(id) return ({ [100] = 4500, [101] = 12000 })[id] or 0 end
_G.QuestieLoader = { ImportModule = function(_, name)
	if _G.QUESTIE_MODULES and _G.QUESTIE_MODULES[name] then return _G.QUESTIE_MODULES[name] end
	if name == "QuestieDB" then return {} end
	return { db = {}, GetQuestLogRewardXP = function(_, id) return ({ [100] = 3300, [101] = 4100 })[id] or 0 end } end }
_G.Questie = { API = { isReady = true, RegisterOnReady = function() end } }
local complete = false
_G.C_AddOns = { IsAddOnLoaded = function(n) return n == "Questie" end }
_G.C_Map = { GetAreaInfo = function(id) return areas[id] end }
_G.C_QuestLog = { IsComplete = function() return complete end, GetTitleForQuestID = function(id) return data.Quest[id] and data.Quest[id].name end }
local api = {}
api.tipGold = function(c) return ("%dg %ds"):format(math.floor(c / 10000), math.floor(c / 100) % 100) end
local ns = { api = api, onLogin = {}, db = { questie = true, questieChain = true, questieChainReward = true } }
assert(loadfile(dir .. "/Tracker/Questie.lua"))("x", { tracker = ns })
local tip = { AddLine = function(_, text) print("  " .. (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end }
print("tooltip (no Ctrl):")
api.addQuestieLines(tip, 100)
for _, tk in ipairs(tickers) do while not tk.done do tk.fn() end end
ctrl = true
print("tooltip (Ctrl held, reward items loaded):")
api.addQuestieLines(tip, 100)
print("zone while in progress:", api.questieZone(100))
local function pts(list) local o = {} for _, p in ipairs(list or {}) do o[#o + 1] = ("%d:%g,%g"):format(p[1], p[2], p[3]) end return table.concat(o, " ") end
print("points while in progress:", pts(api.questiePoints(100)))
complete = true
print("points once complete:", pts(api.questiePoints(100)))
print("zone once complete:", api.questieZone(100))
Questie.API.isReady = false
print("Questie not ready ->", tostring(api.questieZone(100)), "| option:", api.questieOn())
Questie.API.isReady = true; ns.db.questie = false
print("option off ->", tostring(api.questieZone(100)))

-- 3.2.2 (user: the big quest item button at Flame Crest for "Egg Collection"): the item button's places leave out
-- finished objectives and places inside a dungeon
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
ns.db.questie = true; complete = false
-- 3.3.4 (user): the chain's final rewards have item pictures: one round picture for each item, on its own line
do
	local lines, icons = {}, {}
	local t = { AddLine = function(_, text) lines[#lines + 1] = text end }
	local oldItem = _G.C_Item
	_G.C_Item = { GetItemIconByID = function(id) return 900000 + id end }
	api.tipDecor = function() return { room = function() return "<room>" end, icon = function(_, file) icons[#icons + 1] = { file, #lines } end } end
	api.addQuestieLines(t, 100)
	local ok = #icons > 0
	for _, i in ipairs(icons) do ok = ok and lines[i[2]]:sub(1, 6) == "<room>" and i[1] > 900000 end
	check("chain rewards: a round picture on each item's line", ok)
	api.tipDecor = function() return nil end
	lines = {}
	api.addQuestieLines(t, 100)
	check("chain rewards: another tooltip: the picture in the text", table.concat(lines):find("|T900", 1, true) ~= nil)
	api.tipDecor, _G.C_Item = nil, oldItem
end
_G.GetTime = function() return 0 end
_G.Enum = { UIMapType = { Dungeon = 4 } }
api.questieUiMap = function(area) return ({ [440] = 71, [33] = 224, [1176] = 219 })[area] end
_G.C_Map.GetMapInfo = function(map) return { mapType = map == 219 and 4 or 3 } end
local objs = { { text = "Sandfury Troll slain: 2/2", finished = true }, { text = "Ritual Scroll: 0/1", finished = false } }
_G.C_QuestLog.GetQuestObjectives = function() return objs end
check("item button: a finished objective's places are left out", pts(api.questieActionPoints(100)) == "33:5,5")
objs[1].finished = false
_G.GetTime = function() return 10 end -- past the cache
check("item button: a dungeon's places are left out", pts(api.questieActionPoints(100)) == "440:3,3 33:5,5")
check("instance area: no game map, or a dungeon map", api.questieIsInstanceArea(1176) and api.questieIsInstanceArea(999)
	and not api.questieIsInstanceArea(440))
-- (user: still under the ground) Questie's own dungeon list: an area tied to a zone map still counts as a dungeon
_G.QUESTIE_MODULES = _G.QUESTIE_MODULES or {}
local hadZoneDB = _G.QUESTIE_MODULES.ZoneDB
_G.QUESTIE_MODULES.ZoneDB = { IsDungeonZone = function(area) return area == 440 end }
check("Questie's dungeon list: a dungeon even with a zone map", api.questieIsInstanceArea(440) == true)
_G.GetTime = function() return 20 end
check("item button: its places left out too", pts(api.questieActionPoints(100)) == "33:5,5")
_G.QUESTIE_MODULES.ZoneDB = hadZoneDB
-- (user's /ftp marker: quest 7201's only place was on the whole Eastern Kingdoms map) a continent-wide place is left out
_G.Enum.UIMapType.Continent = 2
local mapInfo = _G.C_Map.GetMapInfo
_G.C_Map.GetMapInfo = function(map) return { mapType = map == 224 and 2 or mapInfo(map).mapType } end
_G.GetTime = function() return 30 end
check("item button: a continent-wide place is left out", pts(api.questieActionPoints(100)) == "440:3,3"
	and api.questieIsRoughArea(33) and not api.questieIsRoughArea(440))
_G.C_Map.GetMapInfo = mapInfo
data.Quest[102] = { name = "Use it here", objectives = { nil, nil, { { 10, "Junk" } } } }
check("item button: nothing known for an open objective: nil (the quest's map marker is used)", api.questieActionPoints(102) == nil)
-- 3.3.3: the places of an item itself (Chen's Empty Keg: an object on the ground)
data.Item[11] = { name = "Keg", objectDrops = { 7 } }; data.Object[7] = { name = "Keg", spawns = { [440] = { { 4, 4 } }, [1176] = { { 1, 1 } } } }
check("an item's places: its object and mobs, none in a dungeon", pts(api.questieItemPoints(11)) == "440:4,4" and pts(api.questieItemPoints(5)) == "33:5,5")
check("an item nobody has: nil", api.questieItemPoints(10) == nil)
print(pass and "ALL OK" or "SOME FAILED")
-- 3.3.4: Felwood's plants: Questie's wrong places are replaced, so the six Corrupted Whipper Roots are six places
do
	local wrong = { [164888] = { 45.19, 21.6 }, [173284] = { 50.59, 18.26 }, [174605] = { 49.42, 12.17 }, [174606] = { 40.56, 20.35 },
		[174607] = { 50.61, 18.24 }, [174686] = { 49.58, 12.09 } }
	local list, apart = {}, true
	for id, p in pairs(wrong) do
		data.Object[id] = { name = "Corrupted Whipper Root", spawns = { [361] = { p } } }
		local q = api.questieGet("Object", id, "spawns")[361][1]
		for _, o in ipairs(list) do if math.abs(o[1] - q[1]) + math.abs(o[2] - q[2]) < 2 then apart = false end end
		list[#list + 1] = q
	end
	local r = api.questieGet("Object", 174607, "spawns")[361][1]
	print((#list == 6 and apart and r[1] == 43 and r[2] == 47) and "ok   Felwood plants: six whipper roots, six places"
		or "FAIL Felwood plants: six whipper roots, six places")
	print(api.questieGet("Object", 174607, "name") == "Corrupted Whipper Root" and "ok   the plant's name stays Questie's" or "FAIL plant name")
end
