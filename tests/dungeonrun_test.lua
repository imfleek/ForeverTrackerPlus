-- 3.2.6 (no DungeonJournal): our own dungeon run (DungeonPlus.lua) for the card: kept over a /reload, the gold gained
-- inside (not at a vendor), bosses killed by the combat log's UNIT_DIED (rares and bosses with no encounter), a reset.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local db = {}
local clockNow, gameNow, money = 100000, 50, 1000
local inside = { "party", "The Deadmines", 36 }
local logEvent
local dead = false
local merchant = { shown = false, IsShown = function(self) return self.shown end }
local function strsplit(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
	return table.unpack(out)
end
local bosses = { { name = "Rhahk'Zor", npc = 644 }, { name = "Miner Johnson", npc = 3586, rare = true },
	{ name = "Van Cleef", npc = 639 } }

local lastEnv
local function loadRun()
	local frames = {}
	local ns = { api = {}, onLogin = {}, db = db,
		lootData = { encounters = { [999] = { "Van Cleef", npc = 639, also = { "Cookie" } } }, instances = {
			LowerBlackrockSpire = { bosses = { { name = "Highlord Omokk" }, { name = "War Master Voone" }, { name = "Trash" } } },
			UpperBlackrockSpire = { bosses = { { name = "Pyroguard Emberseer" }, { name = "General Drakkisath" }, { name = "Trash" } } },
			DireMaulEast = { bosses = { { name = "Alzzin the Wildshaper" }, { name = "Trash" } } },
			DireMaulWest = { bosses = { { name = "Prince Tortheldrin" }, { name = "Trash" } } },
			DireMaulNorth = { bosses = { { name = "King Gordok" }, { name = "Trash" } } },
			ScarletMonasteryGraveyard = { bosses = { { name = "Bloodmage Thalnos" } } },
			ScarletMonasteryLibrary = { bosses = { { name = "Arcanist Doan" } } },
			ScarletMonasteryArmory = { bosses = { { name = "Herod" } } },
			ScarletMonasteryCathedral = { bosses = { { name = "High Inquisitor Whitemane" } } },
		} } }
	local api = ns.api
	api.playerKey = function() return WHO or "Me" end -- (Core.lua)
	api.dungeonInstance = function() return inside[1], inside[2], inside[3] end
	api.lootHere = function() return "TheDeadmines", { bosses = bosses } end
	api.lootBossByNpc = function(npc) for _, b in ipairs(bosses) do if b.npc == npc then return b end end end
	local env = setmetatable({
		CreateFrame = function()
			local f = { scripts = {} }
			frames[#frames + 1] = f
			return setmetatable(f, { __index = function(_, k)
				if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
				return function() end
			end })
		end,
		GetTime = function() return gameNow end, time = function() return clockNow end,
		GetMoney = function() return money end, MerchantFrame = merchant,
		GetItemInfo = function(link)
			local id = tonumber(link:match("item:(%d+)"))
			return "x", link, 1, 1, 1, "", "", 1, "", 1, ({ [2589] = 25, [5193] = 1500, [5191] = 9999 })[id]
		end,
		UnitIsDeadOrGhost = function() return dead end,
		CombatLogGetCurrentEventInfo = function() return table.unpack(logEvent) end,
		strsplit = strsplit, issecretvalue = function() return false end,
		DEFAULT_CHAT_FRAME = { AddMessage = function() end }, C_Timer = { After = function() end, NewTicker = function() end },
	}, { __index = _G })
	env._G = env
	lastEnv = env
	assert(loadfile(dir .. "/Tracker/DungeonPlus.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
	for _, fn in ipairs(ns.onLogin) do fn() end
	local onEvent
	for _, f in ipairs(frames) do if f.scripts.OnEvent then onEvent = f.scripts.OnEvent end end
	return api, function(...) onEvent(nil, ...) end
end

local api, fire = loadRun()
local run = api.dungeonRunInfo()
check("inside: a run started, kept in the saved settings with its clock time", run and db.dungeonRunSave == run
	and run.wall == clockNow and run.key == "36")
-- gold
money = 1500; fire("PLAYER_MONEY")
check("gold looted inside: counted (5 silver)", run.money == 500)
merchant.shown = true
money = 4000; fire("PLAYER_MONEY")
check("gold from a vendor: not counted", run.money == 500)
merchant.shown = false
money = 3000; fire("PLAYER_MONEY")
check("gold spent: not counted", run.money == 500)
-- kills from the UNIT_DIED event (the combat log is forbidden for addons on Forever)
gameNow = 170
fire("UNIT_DIED", "Creature-0-1-2-3-3586-0000AB")
check("a rare died (no encounter): killed this run", api.dungeonRunKilled("Miner Johnson", 3586))
fire("UNIT_DIED", "Creature-0-1-2-3-9999-0000AB")
check("another NPC died: not a kill", #run.kills == 1)
fire("UNIT_DIED", "Player-1-0000AB")
check("a player died: not a kill", #run.kills == 1)
fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1, 644)
check("a boss's encounter: killed", api.dungeonRunKilled("Rhahk'Zor", 644) and #run.kills == 2)
fire("UNIT_DIED", "Creature-0-1-2-3-644-0000AB")
check("the same boss's death after its encounter: not counted twice", #run.kills == 2)
-- 3.2.6: the run log: trash, Need rolls, item value
lastEnv.UnitGUID, lastEnv.UnitReaction = function() return "Creature-0-1-2-3-1729-0000AB" end, function() return 2 end
api.dungeonNoteUnit("target")
fire("UNIT_DIED", "Creature-0-1-2-3-1729-0000AB")
lastEnv.UnitGUID, lastEnv.UnitReaction = function() return "Creature-0-1-2-3-1730-0000AC" end, function() return 2 end
api.dungeonNoteUnit("target")
fire("UNIT_DIED", "Creature-0-1-2-3-1730-0000AC")
lastEnv.UnitGUID, lastEnv.UnitReaction = function() return "Creature-0-1-2-3-4075-0000AD" end, function() return 4 end
api.dungeonNoteUnit("target")
fire("UNIT_DIED", "Creature-0-1-2-3-4075-0000AD")
check("never the combat log (forbidden on Forever)", not io.open(dir .. "/Tracker/DungeonPlus.lua"):read("a"):find('"COMBAT_LOG_EVENT_UNFILTERED"', 1, true))
check("trash: two hostile NPCs killed (a neutral rat not counted, bosses not counted)", run.trash == 2)
fire("CHAT_MSG_LOOT", "You have selected Need for: |cff0070dd|Hitem:5191::::|h[Cruel Barb]|h|r")
fire("CHAT_MSG_LOOT", "You have selected Need for: |cff0070dd|Hitem:5193::::|h[Cape of the Brotherhood]|h|r")
fire("CHAT_MSG_LOOT", "You won: |cff0070dd|Hitem:5193::::|h[Cape of the Brotherhood]|h|r")
check("Need rolls: two, one won", #run.needs == 2 and not run.needs[1].won and run.needs[2].won)
fire("CHAT_MSG_LOOT", "You receive loot: |cff9d9d9d|Hitem:2589::::|h[Linen Cloth]|hx4.")
fire("CHAT_MSG_LOOT", "You receive loot: |cff0070dd|Hitem:5193::::|h[Cape of the Brotherhood]|h|r.")
fire("CHAT_MSG_LOOT", "Ana receives loot: |cff0070dd|Hitem:5191::::|h[Cruel Barb]|h|r.")
check("item value: your loot at the vendor's price (4 x 25 + 1500; not Ana's)", run.itemValue == 1600)
-- 3.2.6 (user): the auction value, with TradeSkillMaster or Auctionator
check("the looted items kept (4 Linen Cloth, 1 Cape; not Ana's)", run.items and run.items[2589] == 4
	and run.items[5193] == 1 and run.items[5191] == nil)
check("no TSM, no Auctionator: no auction value", api.dungeonAuctionValue() == nil)
lastEnv.Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
	assert(caller == "ForeverTrackerPlus"); return ({ [2589] = 100, [5193] = 50000 })[id] end } } }
local ahv, ahs = api.dungeonAuctionValue()
check("Auctionator: 4 x 100 + 50000", ahv == 50400 and ahs == "Auctionator")
lastEnv.TSM_API = { GetCustomPriceValue = function(src, item)
	if src == "DBRecent" then return ({ ["i:2589"] = 150 })[item] end
	if src ~= "DBMarket" then return nil end
	return ({ ["i:2589"] = 200, ["i:5193"] = 60000 })[item] end }
ahv, ahs = api.dungeonAuctionValue()
-- 3.2.8 (user: "TSM AuctionDB Recent Value, then Market Value as a backup")
check("TSM by default: Recent Value, else Market Value: 4 x 150 + 60000", ahv == 60600 and ahs == "TSM")
-- 3.2.8 (user: "Add an option to choose between Auctionator or TSM Auction Price source.")
db.auctionSource = "auctionator"
ahv, ahs = api.dungeonAuctionValue()
check("Auctionator picked: its prices, with TSM loaded too", ahv == 50400 and ahs == "Auctionator")
local oldAuc = lastEnv.Auctionator
lastEnv.Auctionator = nil
check("Auctionator picked but not loaded: TSM", api.auctionSource() == "TSM" and api.auctionPrice(5193) == 60000)
lastEnv.Auctionator, db.auctionSource = oldAuc, nil
-- 3.2.8 (user: "or the RecentValue is significantly lower showing market manipulation for scans")
check("TSM: Recent Value below half the Market Value: Market Value", (function()
	local old = lastEnv.TSM_API
	lastEnv.TSM_API = { GetCustomPriceValue = function(src) return src == "DBRecent" and 20000 or 60000 end }
	local low = api.auctionPrice(5193)
	lastEnv.TSM_API = { GetCustomPriceValue = function(src) return src == "DBRecent" and 40000 or 60000 end }
	local fair = api.auctionPrice(5193)
	lastEnv.TSM_API = old
	return low == 60000 and fair == 40000
end)())
lastEnv.TSM_API = { GetCustomPriceValue = function() error("TSM broke") end }
check("TSM errors: Auctionator's price instead", api.auctionPrice(5193) == 50000)
-- 3.2.10 (user: "use the most recently updated price source by default, TSM or Auctionator")
do
	lastEnv.GetRealmName = function() return "PvP" end
	lastEnv.time = function() return 2000000 end
	check("newest, no ages known: TSM first", db.auctionSource == nil and api.auctionSource() == "TSM")
	api.auctionNoteTsmData("AUCTIONDB_NON_COMMODITY_DATA", "PvP-Horde", "return {downloadTime=1990000,fields={}}")
	api.auctionNoteTsmData("AUCTIONDB_NON_COMMODITY_DATA", "Other-Horde", "return {downloadTime=1999999,fields={}}")
	api.auctionNoteTsmData("AUCTIONDB_REGION_SALE", "Forever-US", "return {downloadTime=1999999,fields={}}")
	check("TSM age: its realm data only", api.auctionAges().TSM == 10000)
	lastEnv.AUCTIONATOR_SAVEDVARS = { TimeOfLastBrowseScan = 1999000, TimeOfLastGetAllScan = 1000 }
	check("Auctionator newer: Auctionator", api.auctionSource() == "Auctionator" and api.auctionAges().Auctionator == 1000)
	local age, src = api.auctionAge()
	check("the age of the source in use", age == 1000 and src == "Auctionator")
	lastEnv.AUCTIONATOR_SAVEDVARS = { TimeOfLastBrowseScan = 1900000 }
	check("TSM newer: TSM", api.auctionSource() == "TSM")
	db.auctionSource = "auctionator"
	check("a pick is kept", api.auctionSource() == "Auctionator")
	db.auctionSource = nil
	lastEnv.AUCTIONATOR_SAVEDVARS = nil
	check("age text", api.auctionAgeText(600) == "10 min" and api.auctionAgeText(3 * 3600) == "3 h" and api.auctionAgeText(5 * 86400) == "5 days")
end
-- 3.2.8 (user: "If user doesnt have either addon, add a hint to install one of the addons.")
do
	local fh = assert(io.open((arg[1] or "..") .. "/Tracker/Config.lua", "r")); local c = fh:read("a"); fh:close()
	check("settings: the install hint when neither price addon is loaded", c:find("No price addon found: install TSM (TradeSkillMaster) or Auctionator", 1, true) ~= nil
		and c:find("api.auctionSource and api.auctionSource()) and \"\" or", 1, true) ~= nil)
end
-- 3.2.8 (user: "Default to Auctionator if the user doesn't have TSM installed")
do
	local old = lastEnv.TSM_API
	lastEnv.TSM_API = nil
	check("no pick, no TSM: Auctionator", db.auctionSource == nil and api.auctionSource() == "Auctionator" and api.auctionPrice(5193) == 50000)
	lastEnv.TSM_API = old
end
lastEnv.TSM_API, lastEnv.Auctionator = nil, nil
-- a /reload: the game's clock starts again; the run comes back with its time, kills and gold

clockNow, gameNow = clockNow + 300, 5
api, fire = loadRun()
local back = api.dungeonRunInfo()
check("after a /reload: the same run (its kills and gold)", back and back.key == "36" and #back.kills == 2 and back.money == 500)
check("its time goes on from the clock time (" .. tostring(gameNow - back.start) .. " s)", gameNow - back.start == 300)
check("killed bosses still killed", api.dungeonRunKilled("Rhahk'Zor", 644))
do -- 3.3.4: a boss dead in the raid lock counts as dead, but not as a kill of this run
	local oldK = #api.dungeonRunInfo().kills
	api.savedBossKills = function() return { ["Lock Boss"] = true } end
	api.dungeonSavedRefresh()
	check("dead in the lock: dead on the card, no kill of this run", api.dungeonRunKilled("Lock Boss") == true and api.dungeonRunKilled("Other") == false
		and #api.dungeonRunInfo().kills == oldK)
	api.savedBossKills = nil
	api.dungeonSavedRefresh()
	check("no lock any more: alive", api.dungeonRunKilled("Lock Boss") == false)
end
-- the reset button
api.dungeonRunReset()
local fresh = api.dungeonRunInfo()
check("reset: a new run, no kills, no gold, from now", fresh ~= back and #fresh.kills == 0 and fresh.money == 0
	and fresh.start == gameNow and db.dungeonRunSave == fresh)
-- out for longer than 30 minutes: a new run when you come back (also after a /reload)
inside = { nil }
fire("PLAYER_ENTERING_WORLD")
check("left: the run stopped", fresh.left ~= nil)
-- time outside: stepped out 2 minutes, then a corpse run of 1 minute
gameNow = gameNow + 120
inside = { "party", "The Deadmines", 36 }
fire("PLAYER_ENTERING_WORLD")
check("back after 2 minutes: the same run, 2:00 outside", api.dungeonRunInfo() == fresh and fresh.outside == 120)
dead = true
inside = { nil }
fire("PLAYER_ENTERING_WORLD")
gameNow, clockNow = gameNow + 60, clockNow + 60
dead = false
inside = { "party", "The Deadmines", 36 }
fire("PLAYER_ENTERING_WORLD")
check("a corpse run of a minute: kept apart", fresh.corpse == 60 and fresh.outside == 120)
inside = { nil }
fire("PLAYER_ENTERING_WORLD")
clockNow = clockNow + 31 * 60
inside = { "party", "The Deadmines", 36 }
api, fire = loadRun()
check("back after 31 minutes: a new run", api.dungeonRunInfo() ~= nil and api.dungeonRunInfo().wall == clockNow)
-- 3.3.4 (user: "When I exit dungeon and reset instances, the dungeon card did not reset when re-entering")
do
	local function go(there) inside = there and { "party", "The Deadmines", 36 } or { nil }; fire("PLAYER_ENTERING_WORLD") end
	local old = api.dungeonRunInfo()
	old.kills[1] = { "Van Cleef", 5 }
	go(false)
	check("another dungeon was reset: not this run", api.dungeonRunWasReset("Blackrock Spire") == false)
	check("this one was reset", api.dungeonRunWasReset("The Deadmines") == true)
	gameNow = gameNow + 10; go(true)
	local new = api.dungeonRunInfo()
	check("back in after a reset: a new run, no kills, time from now", new ~= old and #new.kills == 0 and new.start == gameNow
		and not new.wasReset and db.dungeonRunSave == new)
	api.dungeonRunWasReset("The Deadmines")
	fire("ZONE_CHANGED_NEW_AREA")
	check("reset while you are inside: your run goes on", api.dungeonRunInfo() == new)
	go(false); go(true)
	check("then out and in: a new run", api.dungeonRunInfo() ~= new)
	local kept = api.dungeonRunInfo()
	go(false); go(true)
	check("out and in with no reset: the same run", api.dungeonRunInfo() == kept)
	go(false)
	api, fire = loadRun()
	check("a /reload outside, then the reset: the saved run is marked", api.dungeonRunInfo() == nil
		and api.dungeonRunWasReset("The Deadmines") == true)
	go(true)
	check("and you get a new run", api.dungeonRunInfo() ~= kept)
end
-- 3.2.6 (user: "Take Henry Stern off the boss list"): an entry marked notBoss is not a boss on the card
bosses[#bosses + 1] = { name = "Henry Stern", npc = 8696, notBoss = true }
local names = {}
for _, b in ipairs(api.dungeonBossList()) do names[#names + 1] = b.name end
check("the boss list leaves out a notBoss entry (Henry Stern)", #names == 3 and not table.concat(names, ","):find("Henry", 1, true))
-- 3.2.6 (user): the splits tooltip for the card's timer line
local tip = api.dungeonSplitsTip()
check("splits tooltip: a title and a line", type(tip) == "table" and type(tip[1]) == "table"
	and tostring(tip[1][1]):find("Splits:", 1, true) == 1 and #tip >= 2)
-- 3.2.6 (user: "Trash should be the last \"boss\" on the dungeon card")
table.insert(bosses, 1, { name = "Trash", items = { 1 } })
names = {}
for _, b in ipairs(api.dungeonBossList()) do names[#names + 1] = b.name end
check("Trash goes last on the card", #names == 4 and names[4] == "Trash" and names[1] ~= "Trash")
table.remove(bosses, 1)
-- 3.2.6 (user: "6"): the encounter ID names the boss (any language, any fight name), and the other bosses of the fight
local runNow = api.dungeonRunInfo()
fire("ENCOUNTER_END", 999, "Edwin VanCleef", 1, 5, 1)
check("an encounter by its ID: our boss name and NPC ID, and the other boss of the fight",
	api.dungeonRunKilled("Van Cleef") and api.dungeonRunKilled(nil, 639) and api.dungeonRunKilled("Cookie")
	and not api.dungeonRunKilled("Edwin VanCleef") and runNow == api.dungeonRunInfo())
-- 3.2.6 (user: "When entering Stratholme, ask if the user is doing Live, Undead or a Full Run."): the card shows that
-- side's bosses; a full run shows all. Event bosses only while the event is on, or once killed.
local strat = { { name = "Skul", npc = 10393 }, { name = "Baron Rivendare", npc = 10440 }, { name = "Balnazzar", npc = 10813 },
	{ name = "Ramstein the Gorger", npc = 10439 }, { name = "Atiesh", npc = 16387, notBoss = true },
	{ name = "Balzaphon", npc = 14684 }, { name = "Trash", items = { 1 } } }
local oldHere = api.lootHere
api.lootHere = function() return "Stratholme", { bosses = strat } end
local function list()
	local out = {}
	for _, b in ipairs(api.dungeonBossList()) do out[#out + 1] = b.name end
	return table.concat(out, ",")
end
-- 3.2.6 (user: "Add the fade animation."): Live or Undead picked: the other side's portraits fade, then the layout
local fadedNames, laid = nil, 0
api.applyLayout = function() laid = laid + 1 end
api.dungeonBossPortraits = function(names) fadedNames = names; return { "p" } end
api.animStratFade = function(frames, done) check("the fade gets the portraits", frames[1] == "p"); done() end
api.dungeonSetStratSide("live")
check("Live picked: the undead bosses fade, then one layout", fadedNames and fadedNames["Baron Rivendare"]
	and not fadedNames["Skul"] and laid == 1)
fadedNames = nil
api.dungeonSetStratSide("full")
check("Full Run picked: nothing fades, one layout", fadedNames == nil and laid == 2)
api.applyLayout, api.dungeonBossPortraits, api.animStratFade = nil, nil, nil
api.dungeonSetStratSide("live")
check("Strat live: live side only, Trash last (" .. list() .. ")", list() == "Skul,Balnazzar,Balzaphon,Trash")
api.dungeonSetStratSide("undead")
check("Strat undead: undead side only (" .. list() .. ")", list() == "Baron Rivendare,Ramstein the Gorger,Trash")
api.dungeonSetStratSide("full")
check("Strat full run: every boss, never Atiesh (" .. list() .. ")", list() == "Skul,Baron Rivendare,Balnazzar,Ramstein the Gorger,Balzaphon,Trash")
check("the side is kept on the run", api.dungeonStratSide() == "full")
local eventOn = false
api.bossNote = function(b) if b.name == "Balzaphon" then return { event = "scourge" } end end
api.dungeonEventOn = function() return eventOn end
check("no Scourge Invasion: no event boss", not list():find("Balzaphon", 1, true))
eventOn = true
check("Scourge Invasion on: the event boss shows", list():find("Balzaphon", 1, true) ~= nil)
api.bossNote, api.dungeonEventOn, api.lootHere = nil, nil, oldHere
-- 3.2.6 (user: "When you enter Blackrock Spire, ask if it's a UBRS, LBRS or a Full Run.")
do
	local shown, dialogs = nil, {}
	lastEnv.StaticPopupDialogs, lastEnv.StaticPopup_Show = dialogs, function(n) shown = n end
	local wing = "LowerBlackrockSpire"
	local d = { LowerBlackrockSpire = { bosses = { { name = "Highlord Omokk" }, { name = "War Master Voone" }, { name = "Trash" } } },
		UpperBlackrockSpire = { bosses = { { name = "Pyroguard Emberseer" }, { name = "General Drakkisath" }, { name = "Trash" } } } }
	api.lootHere = function() local w = api.dungeonRunWing() or wing; return w, d[w] end
	api.dungeonSetStratSide(nil)
	api.dungeonMaybeAskStrat()
	check("in Blackrock Spire: the LBRS / UBRS / Full Run question", shown == "FTP_BRS_RUN"
		and dialogs.FTP_BRS_RUN.button1 == "LBRS" and dialogs.FTP_BRS_RUN.button2 == "UBRS" and dialogs.FTP_BRS_RUN.button3 == "Full Run")
	dialogs.FTP_BRS_RUN.OnCancel(nil, nil, "clicked")
	check("UBRS picked: the run's wing is Upper", api.dungeonStratSide() == "ubrs" and api.dungeonRunWing() == "UpperBlackrockSpire"
		and list() == "Pyroguard Emberseer,General Drakkisath,Trash")
	dialogs.FTP_BRS_RUN.OnAccept()
	check("LBRS picked: Lower", api.dungeonRunWing() == "LowerBlackrockSpire" and list() == "Highlord Omokk,War Master Voone,Trash")
	dialogs.FTP_BRS_RUN.OnAlt()
	check("Full Run: both parts, Lower first, one Trash (" .. list() .. ")", api.dungeonRunWing() == nil
		and list() == "Highlord Omokk,War Master Voone,Pyroguard Emberseer,General Drakkisath,Trash")
	shown = nil
	api.dungeonMaybeAskStrat()
	check("answered: not asked again this run", shown == nil)
	api.lootHere = oldHere
end
-- 3.2.6 (user: "Do the same for Dire Maul: East, West, North or Full Run."): four answers in our own small window
do
	local function stub()
		local o = { scripts = {} }
		return setmetatable(o, { __index = function(_, k)
			if k == "SetScript" then return function(self, n, fn) self.scripts[n] = fn end end
			if k == "SetText" then return function(self, t) self.text_ = t end end
			if k == "Show" then return function(self) self.shown = true end end
			if k == "Hide" then return function(self) self.shown = false end end
			if k == "CreateFontString" then return function() return stub() end end
			return function() end
		end })
	end
	local realCF = lastEnv.CreateFrame
	lastEnv.CreateFrame = function() return stub() end
	local wing = "DireMaulEast"
	local d = { DireMaulEast = { bosses = { { name = "Alzzin the Wildshaper" }, { name = "Trash" } } },
		DireMaulWest = { bosses = { { name = "Prince Tortheldrin" }, { name = "Trash" } } },
		DireMaulNorth = { bosses = { { name = "King Gordok" }, { name = "Trash" } } } }
	api.lootHere = function() local w = api.dungeonRunWing() or wing; return w, d[w] end
	api.dungeonSetStratSide(nil)
	api.dungeonMaybeAskStrat()
	local box = api.dungeonRunAskBox()
	local labels = {}
	for i, b in ipairs(box and box.buttons or {}) do labels[i] = b.text_ end
	check("in Dire Maul: our window asks East / West / North / Full Run", box and box.shown
		and table.concat(labels, ",", 1, 4) == "East,West,North,Full Run" and box.buttons[5].shown == false)
	box.buttons[2].scripts.OnClick(box.buttons[2])
	check("West picked: the window shuts, the run's wing is West", not box.shown and api.dungeonStratSide() == "dmw"
		and api.dungeonRunWing() == "DireMaulWest" and list() == "Prince Tortheldrin,Trash")
	box.buttons[3].scripts.OnClick(box.buttons[3])
	check("North picked: North", api.dungeonRunWing() == "DireMaulNorth" and list() == "King Gordok,Trash")
	box.buttons[4].scripts.OnClick(box.buttons[4])
	check("Full Run: East, West, North, one Trash (" .. list() .. ")",
		list() == "Alzzin the Wildshaper,Prince Tortheldrin,King Gordok,Trash")
	box.shown = false
	api.dungeonMaybeAskStrat()
	check("answered: not asked again this run", not box.shown)
	-- 3.2.6 (user: "Do the same for Scarlet Monestary. Graveyard, Libary, Armory, Cathedral or a Full Run.")
	local sm = { ScarletMonasteryGraveyard = { bosses = { { name = "Bloodmage Thalnos" } } },
		ScarletMonasteryLibrary = { bosses = { { name = "Arcanist Doan" } } },
		ScarletMonasteryArmory = { bosses = { { name = "Herod" } } },
		ScarletMonasteryCathedral = { bosses = { { name = "High Inquisitor Whitemane" } } } }
	api.lootHere = function() local w = api.dungeonRunWing() or "ScarletMonasteryArmory"; return w, sm[w] end
	api.dungeonSetStratSide(nil)
	api.dungeonMaybeAskStrat()
	labels = {}
	for i, b in ipairs(box.buttons) do labels[i] = b.text_ end
	check("in Scarlet Monastery: Graveyard / Library / Armory / Cathedral / Full Run", box.shown
		and table.concat(labels, ",") == "Graveyard,Library,Armory,Cathedral,Full Run")
	box.buttons[4].scripts.OnClick(box.buttons[4])
	check("Cathedral picked: Cathedral only", api.dungeonRunWing() == "ScarletMonasteryCathedral" and list() == "High Inquisitor Whitemane")
	box.buttons[5].scripts.OnClick(box.buttons[5])
	check("Full Run: all four wings in order (" .. list() .. ")",
		list() == "Bloodmage Thalnos,Arcanist Doan,Herod,High Inquisitor Whitemane")
	api.dungeonSetStratSide(nil)
	wing = "DireMaulEast"
	api.lootHere = function() local w = api.dungeonRunWing() or wing; return w, d[w] end
	api.dungeonMaybeAskStrat()
	check("back in Dire Maul: four buttons again, the fifth hidden", box.buttons[4].text_ == "Full Run" and box.buttons[5].shown == false)
	lastEnv.CreateFrame, api.lootHere = realCF, oldHere
end
-- 3.2.6 (user: "Do the same for Maraudon: Purple, Orange or Full Run.")
do
	local shown, dialogs = nil, {}
	lastEnv.StaticPopupDialogs, lastEnv.StaticPopup_Show = dialogs, function(n) shown = n end
	local mara = { bosses = { { name = "Veng" }, { name = "Noxxion" }, { name = "Razorlash" }, { name = "Maraudos" }, { name = "Lord Vyletongue" },
		{ name = "Meshlok the Harvester", rare = true }, { name = "Princess Theradras" }, { name = "Trash" } } }
	api.lootHere = function() return "Maraudon", mara end
	api.dungeonSetStratSide(nil)
	api.dungeonMaybeAskStrat()
	local m = dialogs.FTP_MARA_RUN
	check("in Maraudon: the Purple / Orange / Full Run question", shown == "FTP_MARA_RUN" and m.button1 == "Purple"
		and m.button2 == "Orange" and m.button3 == "Full Run")
	m.OnAccept()
	check("Purple: its bosses and the inner ones (" .. list() .. ")", list() == "Maraudos,Lord Vyletongue,Meshlok the Harvester,Princess Theradras,Trash")
	m.OnCancel(nil, nil, "clicked")
	check("Orange: its bosses and the inner ones (" .. list() .. ")", list() == "Veng,Noxxion,Razorlash,Princess Theradras,Trash")
	m.OnAlt()
	check("Full Run: every boss", list() == "Veng,Noxxion,Razorlash,Maraudos,Lord Vyletongue,Meshlok the Harvester,Princess Theradras,Trash")
	api.lootHere = oldHere
end
-- 3.3.4: Trash is no boss; another character or an old save does not get the run back
do
	local list = bosses
	bosses = { { name = "Rhahk'Zor", npc = 644 }, { name = "Van Cleef", npc = 639 }, { name = "Trash" } }
	inside = { nil }; api, fire = loadRun(); db.dungeonRunSave = nil
	inside = { "party", "The Deadmines", 36 }; fire("PLAYER_ENTERING_WORLD")
	check("Trash is not counted as a boss", api.dungeonBossTotal() == 2)
	local mine = api.dungeonRunInfo()
	local function again(name)
		WHO = name
		local a = loadRun()
		WHO = nil
		return a.dungeonRunInfo()
	end
	db.dungeonRunSave = mine; mine.char, mine.seen = nil, nil
	local first = again("Me")
	clockNow = clockNow + 60
	check("a /reload: the same run", again("Me") == first)
	check("another character: not that run", again("Alt") ~= first)
	db.dungeonRunSave = first; first.seen = clockNow; clockNow = clockNow + 31 * 60
	check("last seen 31 minutes ago: a new run", again("Me") ~= first)
	bosses = list
end
print(pass and "PASS" or "FAILED")
