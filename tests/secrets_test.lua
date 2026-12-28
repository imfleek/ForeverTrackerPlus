-- 3.1.2 Guides > Secrets: steps tick themselves, a later step ticks the ones before, faction-only secrets, the found
-- counter (with the sleeping bag and the library), waypoint clicks through several spots, the chat line once.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local function obj() return setmetatable({}, { __index = function() return function() end end }) end

local done, bags, toys = {}, {}, {}
local faction, class, pet = "Horde", "WARRIOR", nil
local chat, waypoints, afters = {}, {}, {}
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = function() return obj() end,
	GetTime = function() return 100 end,
	C_QuestLog = { IsQuestFlaggedCompleted = function(id) return done[id] == true end, GetLogIndexForQuestID = function() return nil end },
	C_Item = { GetItemCount = function(id) return bags[id] or 0 end, GetItemIconByID = function(id) return "icon" .. id end },
	C_Map = { CanSetUserWaypointOnMap = function() return true end, SetUserWaypoint = function(p) waypoints[#waypoints + 1] = p end },
	UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m, x, y } end },
	PlayerHasToy = function(id) return toys[id] == true end,
	UnitFactionGroup = function() return faction end,
	UnitClass = function() return class, class end,
	C_Timer = { After = function(_, fn) afters[#afters + 1] = fn end },
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) chat[#chat + 1] = t end }, GameTooltip = obj(),
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Guides.lua", "t", env))("ForeverTrackerPlus", { tracker = ns,
	setPin = function(map, x, y) env.C_Map.SetUserWaypoint(env.UiMapPoint.CreateFromCoordinates(map, x, y)); return true end })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api

local function rows() return api.guideSecretRows() end
local function find(text) for i, r in ipairs(rows()) do if r[2] and r[2]:find(text, 1, true) then return r, i end end end

local head = rows()[1]
check("header: the counter, Chicken Egg left out for the Horde", head.header and head[3] == "0 of 22 found")
local egg = find("Chicken Egg")
check("Chicken Egg: Alliance only, grey, no steps", egg and egg[3] == "Alliance only" and not find("CLUCK!"))
faction = "Alliance"
check("Alliance: 23 secrets", rows()[1][3] == "0 of 23 found")
check("Alliance: the egg's steps show", find("CLUCK!") ~= nil)
check("3.2.1: Excitable Slime: Horde only, grey for the Alliance", find("Excitable Slime")[3] == "Horde only" and not find("WRIGGLE."))
check("3.2.1: Bloody Map: Horde only, grey for the Alliance", find("Bloody Map")[3] == "Horde only" and not find("Dragonmaw Rumors"))

-- self-ticking steps
local alcaz = find("Alcaz Operative Insignia")
check("Alcaz: a toy, 0 of 4 steps", alcaz[3] == "Toy, 0 of 4 steps")
bags[274041] = 1
local box = find("State Secrets")
check("an item for a quest step: in your bags, turn it in", box[3] == "in your bags: turn it in")
bags[279450] = 6
check("6 insignia: that step and every one before it done", find("Alcaz Operative Insignia")[3] == "Toy, 4 of 4 steps"
	and find("Free Mason Connery")[3] == "done")
bags[279450] = 5
check("5 insignia: not done", find("Collect 6 Fractured Insignia")[3] ~= "done")
toys[279471] = true
check("the toy known: found, one green line", find("Alcaz Operative Insignia")[3] == "found" and not find("Free Mason Connery"))
check("counter counts it", rows()[1][3] == "1 of 23 found")
local foundRow = find("Alcaz Operative Insignia")
check("found: it keeps its own icon and its gold name (user)", not tostring(foundRow[1]):find("ReadyCheck", 1, true)
	and type(foundRow[4]) == "table" and foundRow[4][1] == 1 and foundRow[4][2] == 0.82)

-- optional steps do not count, unordered echoes do not tick each other
check("Traveler's Symbols: optional steps not counted", find("Traveler's Symbols")[3] == "Toy, 0 of 3 steps")
check("optional marked", find("Premo's Poise"))
bags[215425] = 1
check("an echo alone ticks no other echo", find("Swamp Echo")[3] == "done" and find("Graveyard Echo")[3] ~= "done")
bags[278030] = 1
check("Scarlet Banner held: found", find("Scarlet Banner")[3] == "found")

-- 3.2.10: Dawn Waker is solved: found with Eluvi'tor (or the Shen'dorei Wisp pet)
done[93161] = true
local dawn = find("Dawn Waker")
check("Dawn Waker: solved now, earlier steps ticked by a later one", not dawn[3]:find("unsolved", 1, true)
	and find("Ancient Heirloom ring")[3] == "done" and find("Forge Eluvi'tor at Altairus")[3] ~= "done")
for _, id in ipairs({ 282404, 282548, 282547, 282431, 282699, 282707, 283387 }) do bags[id] = 1 end
check("every step before the forge done: not found yet", find("Dawn Waker")[3] ~= "found"
	and find("Quel'Serrar or Quel'Shalla in your group")[3] ~= "done")
bags[284042] = 1
check("Eluvi'tor held: Dawn Waker found", find("Dawn Waker")[3] == "found")
bags[284042] = nil
ns.db.secretsProgress = nil
local wisp = rawget(env, "C_PetJournal")
env.C_PetJournal = { GetPetInfoByItemID = function(id) if id == 282291 then return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, 4242 end end,
	GetNumCollectedInfo = function(sp) return sp == 4242 and 1 or 0 end }
check("the Shen'dorei Wisp owned: Dawn Waker found", find("Dawn Waker")[3] == "found")
env.C_PetJournal = wisp

-- the other two secrets count
done[79976] = true; done[82208] = true
check("sleeping bag and library in the counter", rows()[1][3] == "4 of 23 found")

-- several spots: each click the next
local guard = find("Find the slain Night Watch Guard")
check("ten spots", guard[3] == "10 spots" and guard.onClick ~= nil)
guard.onClick(); guard.onClick()
check("each click: the next spot", #waypoints == 2 and (waypoints[1][2] ~= waypoints[2][2] or waypoints[1][3] ~= waypoints[2][3]))
check("chat says which spot", chat[#chat]:find("(2 of 10)", 1, true) ~= nil)

-- hide found ones
ns.db.secretsShowFound = false
check("found secrets hidden", not find("Alcaz Operative Insignia") and find("Night Watchman's Torch") ~= nil)

-- the chat line: old finds stay quiet, a new one is said once
chat = {}
api.guideAnnounceSecrets()
check("first look: no chat line for old finds", #chat == 0)
done[98372] = true
api.guideAnnounceSecrets(); api.guideAnnounceSecrets()
local said = 0
for _, t in ipairs(chat) do if t:find("Secret found: Night Watchman's Torch", 1, true) then said = said + 1 end end
check("a new find: said once", said == 1)

-- the page
local pages = {}
local kit = { page = function(key) pages[#pages + 1] = key end, heading = function() end, check = function() end,
	help = function() end, note = function() end, custom = function() end, buttons = function() end, input = function() end, choice = function() end,
	pageByKey = setmetatable({}, { __index = function(t, k) local p = {}; rawset(t, k, p) return p end }), refresh = function() end }
api.declareGuidePages(kit)
check("a Secrets page", table.concat(pages, ","):find("secrets", 1, true) ~= nil)
check("no Sleeping bag page: it is part of Secrets (user)", not table.concat(pages, ","):find("bedroll", 1, true))
ns.db.secretsShowFound = true
local bedRow
for _, r in ipairs(api.guideSecretRows()) do if r[2] == "Cozy Sleeping Bag" then bedRow = r end end
check("Secrets lists the Cozy Sleeping Bag chain", bedRow ~= nil)
check("Cozy Sleeping Bag: the picture of its item", bedRow[1] == "icon211527")
do
	local list, names = api.guideSecretRows(), {}
	for _, r in ipairs(list) do if not r.header and r.split ~= nil or r[2] == "Cozy Sleeping Bag" then names[#names + 1] = r[2] end end
	check("order (user): Cozy Sleeping Bag first, Chicken Egg last", list[2][2] == "Cozy Sleeping Bag" and names[#names] == "Chicken Egg")
end

-- 3.2.1: Bloody Map for the Horde; a quest secret with its reward item in bags is found
faction = "Horde"
check("Bloody Map: steps for the Horde", find("Dragonmaw Rumors") ~= nil and find("Bloody Map")[3] ~= "found")
done[95682] = true
check("Bloody Map: Open the Maw done: found", find("Bloody Map")[3] == "found")
done[95682] = nil; bags[271745] = 1
check("Bloody Map: the map in your bags: found", find("Bloody Map")[3] == "found")
done[79976] = nil; bags[211527] = 1
check("Cozy Sleeping Bag in your bags: found", find("Cozy Sleeping Bag")[3] == "found")
faction = "Alliance"

-- 3.2.2 (idea 7, SecretChecklist's checks): kept steps, a quest in the log, the bank
local inLog = {}
env.C_QuestLog.GetLogIndexForQuestID = function(id) return inLog[id] and 1 or nil end
env.UnitName = function() return "Tester" end
env.GetRealmName = function() return "Realm" end
inLog[3861] = true
check("CLUCK! in your log: the /chicken step is done", find("/chicken at a farm chicken")[3] == "done")
inLog[3861] = nil
check("the quest left the log: the step is kept", find("/chicken at a farm chicken")[3] == "done"
	and ns.db.secretsProgress["Tester-Realm"].egg[1] == true)
bags[278030] = nil; bags[215426] = 1
find("Graveyard Echo")
bags[215426] = nil
check("an echo given to the statue (gone from the bags): still done", find("Graveyard Echo")[3] == "done")
local bankAsked
env.C_Item.GetItemCount = function(id, bank) bankAsked = bank; return bags[id] or 0 end
find("Graveyard Echo")
check("items in the bank count too", bankAsked == true)

-- 3.3.6: Red Bag, Hyjal Postal Satchel, Lyn the Ignored, Ta'shkal
env.UnitName = function(u) if u == "pet" then return pet end return "Tester" end
local total = rows()[1].need
check("Ta'shkal: hunters only, not in a warrior's counter", find("Ta'shkal")[3] == "Hunter only" and not find("Corrupted Cat Figurine"))
class = "HUNTER"
check("a hunter: two more secrets, with their steps", rows()[1].need == total + 2 and find("Corrupted Cat Figurine")[3] == "8 spots")
pet = "Cat"
check("another pet: not found", find("Ta'shkal")[3] == "Hunter pet, 0 of 2 steps")
pet = "Ta'shkal"
check("Ta'shkal is your pet: found", find("Ta'shkal")[3] == "found")
pet = nil
check("the pet put away: still found", find("Ta'shkal")[3] == "found")
bags[275989] = 1
check("Tome of Dalaran: the Black Tome is done too, the key is not", find("Black Tome")[3] == "done" and find("Dalaran Sewer Key")[3] ~= "done")
check("Lyn: a wipe or another boss changes nothing", not api.guideBossWon(3310, 0) and not api.guideBossWon(3309, 1)
	and find("Lyn the Ignored")[3] == "Hidden boss, 2 of 4 steps")
check("Lyn killed: found", api.guideBossWon(3310, 1) and find("Lyn the Ignored")[3] == "found")
done[84146] = true
check("Red Bag Blues done: the three quests before it too", find("Red Bag and Sun Shades")[3] == "Quest chain, 4 of 7 steps")
bags[258323] = 4
check("4 Missing Mail: turn them in", find("Unfrozen Deliveries")[3] == "in your bags: turn it in")
bags[260307] = 1
check("Hyjal Postal Satchel in your bags: found", find("Hyjal Postal Satchel")[3] == "found")
-- 3.3.6: Coldflame Saber, Wolfsbane, Serpent Form, Coldrasp, First Mate Band
local worn = {}
env.C_Item.IsEquippedItem = function(id) return worn[id] == true end
faction, class = "Alliance", "WARRIOR"
check("a warrior: the class secrets are grey, with no steps", find("Coldflame Saber")[3] == "Mage only" and find("Serpent Form")[3] == "Druid only"
	and find("Coldrasp")[3] == "Hunter only" and not find("Scroll of the Saber"))
check("Wolfsbane: Horde only for the Alliance", find("Wolfsbane")[3] == "Horde only")
faction = "Horde"
check("Wolfsbane: Paladin only for a Horde warrior", find("Wolfsbane")[3] == "Paladin only")
class = "PALADIN"
done[95036] = true
check("A Moon-Kissed Blade done: the chain before it too, the gem quest on its own", find("The Debt")[3] == "done" and find("Seeking the Kor Gem")[3] ~= "done")
done[95140] = true
check("Old Fire-Eye done: Wolfsbane found", find("Wolfsbane")[3] == "found")
class = "MAGE"
bags[273637] = 1
check("Blade of Silverlaine: one step, the scroll is open", find("Coldflame Saber")[3] == "Hidden item, 1 of 3 steps")
bags[273637] = nil; bags[276631] = 1
check("Coldflame Saber in your bags: found", find("Coldflame Saber")[3] == "found")
class = "DRUID"
for _, id in ipairs({ 6473, 10410, 10411, 10412, 10413 }) do bags[id] = 1 end
check("five Fang pieces in your bags: not found yet", find("Serpent Form")[3] == "Hidden look, 5 of 6 steps")
for _, id in ipairs({ 6473, 10410, 10411, 10412 }) do worn[id] = true end
check("four worn: not found", find("Serpent Form")[3] ~= "found")
worn[10413] = true
check("all five worn: found", find("Serpent Form")[3] == "found")
worn = {}
check("taken off again: still found", find("Serpent Form")[3] == "found")
class = "HUNTER"
pet = "Coldrasp"
check("Coldrasp is your pet: found", find("Coldrasp")[3] == "found")
pet = nil
bags[284715], bags[284716] = 1, nil
check("First Mate Band: its step is done, the secret stays unsolved", find("Band of the Better Half")[3] == "unsolved")
-- 3.3.9: Taldramir, for three classes, not solved
class = "ROGUE"
check("Taldramir: not for a rogue, not in the counter", find("Taldramir, the Whispering Wood")[3] == "Other classes only" and not find("The Bookworm"))
class = "PRIEST"
done[94922] = true
check("The Bookworm done: the steps before it too", find("Twisted Bough of the World Tree")[3] == "done" and find("Sharing Knowledge")[3] == "done" and find("The Book Thief")[3] ~= "done")
bags[266436] = 24
check("24 leaves: not enough", find("Undying Leaves")[3] ~= "done")
bags[266436] = 25
check("25 leaves: done, the vessels are not", find("Undying Leaves")[3] == "done" and find("Six ritual vessels")[3] ~= "done")
check("the end is not known", find("Finish the staff")[3] == "unsolved" and find("Taldramir, the Whispering Wood")[3] ~= "found")
bags[266153] = 1
check("the staff in your bags: found", find("Taldramir, the Whispering Wood")[3] == "found")
-- 3.3.10: the still, the meal, and two that nobody solved
class, faction = "WARRIOR", "Alliance"
bags[247824] = 1
check("Applejack Still: the bottle in your bags, turn it in", find("An Apple Treat")[3] == "in your bags: turn it in" and find("Buy 4 Shiny Red Apples")[3] == "done")
faction = "Horde"
check("Applejack Still: Alliance only", find("Applejack Still")[3] == "Alliance only")
bags[251525] = 1
check("Savory Whimsyfin Delight: cooked, found", find("Savory Whimsyfin Delight")[3] == "found")
bags[251525] = nil
check("eaten: still found", find("Savory Whimsyfin Delight")[3] == "found")
bags[274616] = 1
check("The Drunken Dwarf: the drink ticks, the cellar stays unsolved", find("Aetherstill Spirits")[3] == "done" and find("Open the cellar")[3] == "unsolved" and find("The Drunken Dwarf")[3] ~= "found")
waypoints = {}
local wreck = find("Find out what the wrecks are for")
if wreck.onClick then pcall(wreck.onClick) end
check("the submarines: no waypoint into the sharks", wreck[3] == "unsolved" and #waypoints == 0)
print(pass and "ALL OK" or "SOME FAILED")
