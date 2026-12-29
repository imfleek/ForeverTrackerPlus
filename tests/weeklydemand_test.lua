-- 3.3.11: WeeklyDemand: this week's "In Demand" quest, its bosses in our loot data, the dungeon card's line, handing in.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end

local clock, level, log, bags, offer, shared, char = 1000, 60, {}, {}, {}, false, "Ann"
local left = 5000
local laid, frames, slash, chat = 0, {}, {}, {}
local env = setmetatable({
	CreateFrame = function() local f = { RegisterEvent = function() end }; function f:SetScript(k, fn) self[k] = fn end; frames[#frames + 1] = f; return f end,
	UnitLevel = function() return level end, UnitName = function() return char end, GetRealmName = function() return "R" end,
	UnitIsPlayer = function() return shared end, GetServerTime = function() return clock end,
	GetQuestID = function() return offer[1] end,
	C_QuestLog = { GetLogIndexForQuestID = function(id) return log[id] end },
	C_Item = { GetItemCount = function(id) return bags[id] or 0 end },
	C_DateAndTime = { GetSecondsUntilWeeklyReset = function() return left end },
	C_GossipInfo = { GetAvailableQuests = function() local o = {}; for _, id in ipairs(offer) do o[#o + 1] = { questID = id } end; return o end },
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) chat[#chat + 1] = t end },
}, { __index = _G })
env._G = env
local ns = { api = {}, onLogin = {}, db = {} }
assert(loadfile(dir .. "/Tracker/LootData.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local here = ns.lootData.instances.ShapersTerrace
local api = ns.api
api.lootHere = function() return "x", here end
api.dungeonInstance = function() return here and "party" end
api.applyLayout = function() laid = laid + 1 end
api.addSlash = function(n, _, fn) slash[n] = fn end
assert(loadfile(dir .. "/Tracker/WeeklyDemand.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local function fire(e, ...) frames[1].OnEvent(nil, e, ...) end

local bosses = {}
for _, inst in pairs(ns.lootData.instances) do for _, b in ipairs(inst.bosses) do bosses[b.name] = true end end
local all, n = true, 0
for _, q in ipairs(api.weeklyDemandQuests) do for _, it in ipairs(q.items) do n = n + 1; if not bosses[it[3]] then all = false; print("missing", it[3]) end end end
check("all 12 bosses are in our loot data", all and n == 12)

check("not known yet: no quest, no line", api.weeklyDemandNow() == nil and api.weeklyDemandEntry() == nil)
slash.weekly(); check("the command says to talk to Pix", chat[#chat]:find("not known yet", 1, true))
offer = { 96088 }; shared = true; fire("QUEST_DETAIL")
check("a quest another player shares tells nothing", api.weeklyDemandNow() == nil)
shared = false; offer = { 96088, 96075 }; fire("GOSSIP_SHOW")
check("two offered tell nothing", api.weeklyDemandNow() == nil)
offer = { 5, 96088 }; fire("GOSSIP_SHOW")
local q, state = api.weeklyDemandNow()
check("the one he offers is this week's", q and q.id == 96088 and state == "offered")
local e = api.weeklyDemandEntry()
check("the card's line and where to take it", e and e.text:find("Titan Relics", 1, true) and e.text:find("0/3", 1, true) and e.tip()[5][1]:find("Take it from Pix", 1, true))
check("the boss's line", api.weeklyDemandLine({ name = "Nanaya" }) == "Weekly quest: drops the Freya's Sigil" and api.weeklyDemandLine({ name = "Ragnaros" }) == nil)
log[96088] = 3
bags[272028] = 1; fire("BAG_UPDATE_DELAYED"); local once = laid; fire("BAG_UPDATE_DELAYED")
check("an item came: the card is drawn once", once == 1 and laid == 1)
check("in the log, 1 of 3, the boss's item is there", select(2, api.weeklyDemandNow()) == "log" and api.weeklyDemandEntry().text:find("1/3", 1, true) and select(3, api.weeklyDemandBoss({ name = "Nanaya" })) == true)
here = ns.lootData.instances.Stratholme
check("no line in a dungeon without its bosses", api.weeklyDemandEntry() == nil)
here = ns.lootData.instances.ShapersTerrace
ns.db.weeklyBosses = false; check("switched off: no line, no mark", api.weeklyDemandEntry() == nil and api.weeklyDemandBoss({ name = "Nanaya" }) == nil); ns.db.weeklyBosses = nil
level = 59; check("below 60: nothing", api.weeklyDemandNow() == nil); level = 60
log = {}; fire("QUEST_TURNED_IN", 96088)
check("handed in: done, no line", select(2, api.weeklyDemandNow()) == "done" and api.weeklyDemandEntry() == nil)
char = "Bob"; check("another character still has to do it", select(2, api.weeklyDemandNow()) == "offered"); char = "Ann"
clock = clock + 5001; check("after the reset it is not known again", api.weeklyDemandNow() == nil)
left = nil; offer = { 96075 }; fire("GOSSIP_SHOW"); check("no reset time: nothing kept", api.weeklyDemandNow() == nil)
log[96075] = 1; check("the quest log is enough", api.weeklyDemandNow().id == 96075)
print(pass and "ALL OK" or "FAILED"); os.exit(pass and 0 or 1)
