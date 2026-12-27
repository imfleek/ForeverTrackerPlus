-- 3.3.9 (Tracker/Tier1.lua): the Tier 1 set page and the source of its pieces
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local ns = { db = {}, onLogin = {}, api = {} }
local api, root = ns.api, { tracker = ns }
local class, done, bags, went = "MAGE", {}, {}, nil
_G.UnitClass = function() return "x", class, 1 end
api.guideQuestDone = function(id) return done[id] or false end
api.guideQuestInLog = function(id) return id == 99042 end
api.guideItemCount = function(id) return bags[id] or 0 end
api.guideWaypoint = function(m, x) went = { m, x } end
assert(loadfile(dir .. "/Tracker/Tier1.lua"))("ForeverTrackerPlus", root)
for _, f in ipairs(ns.onLogin) do f() end
local function find(t) for _, r in ipairs(api.tier1Rows()) do if r[2] == t then return r end end end

-- the data: six slots, three quests and tokens each, every class a piece, no ID twice
local seen, twice, classes = {}, false, true
local function once(id) if seen[id] then twice = true end; seen[id] = true end
for _, s in ipairs(api.tier1Slots) do
	for _, w in ipairs({ "Warden", "Sentinel", "Harbinger" }) do once(s[w][1]); once(s[w][2]) end
	for _, a in ipairs(s.asks) do once(a[1]) end
	local n = 0
	for _, ids in pairs(s.pieces) do n = n + 1; for _, id in ipairs(ids) do once(id) end end
	classes = classes and n == 9
end
check("six slots, nine classes each, no ID twice", #api.tier1Slots == 6 and classes and not twice)
-- the set list of the loot data has the same pieces
local text = assert(io.open(dir .. "/Tracker/LootForever.lua", "rb")):read("*a")
local missing = 0
for _, s in ipairs(api.tier1Slots) do for _, ids in pairs(s.pieces) do for _, id in ipairs(ids) do if not text:find(tostring(id), 1, true) then missing = missing + 1 end end end end
check("every piece is in our set lists", missing == 0)

check("a mage's helm: the Warden's token, Onyxia", find("Corrupted Helm of the Warden")[3] == "Onyxia, Onyxia's Lair" and find("Helm: The Eyes of the Spire")[3] == "0 of 3 items")
bags[279031], bags[285808] = 1, 1
check("two items in your bags", find("Helm: The Eyes of the Spire")[3] == "2 of 3 items" and find("Eye of Blackhand")[3] == "you have it")
check("one piece for a mage in the tip", #find("Helm: The Eyes of the Spire").tip == 2)
local loren
for _, r in ipairs(api.tier1Rows()) do if r[2] == "Bring them to Loren Ravenlock" then loren = loren or r end end
loren.onClick()
check("a click: the waypoint to Loren", went and went[1] == 2482 and went[2] == 0.686)
find("Helm: The Eyes of the Spire").onClick()
check("a click on the slot closes it", not find("Eye of Blackhand"))
find("Helm: The Eyes of the Spire").onClick()
done[98970] = true
check("done: hidden", not find("Helm: The Eyes of the Spire"))
ns.db.chainsShowDone = true
check("done quests shown when asked", find("Helm: The Eyes of the Spire")[3] == "done")
check("not the full set yet: no Ravenlock's Quest", not find("Ravenlock's Quest"))
for _, s in ipairs(api.tier1Slots) do done[s.Warden[1]] = true end
check("all six done: Ravenlock's Quest", find("Ravenlock's Quest") ~= nil)
class = "WARRIOR"
check("a warrior: the Harbinger's token, two helms to choose from", find("Corrupted Helm of the Harbinger") and #find("Helm: The Eyes of the Spire").tip == 3)
check("source of a piece, short and long", api.tier1Source(280904) == "Quest: The Eyes of the Spire"
	and api.tier1Source(280904, true) == "Quest: The Eyes of the Spire (Corrupted Helm of the Harbinger: Onyxia, Onyxia's Lair)" and api.tier1Source(1) == nil)
local gs = assert(io.open(dir .. "/Tracker/GearSources.lua", "rb")):read("*a")
check("the Gear Finder asks for it (three places)", select(2, gs:gsub("api%.tier1Source and", "")) == 3)
-- the gold flash
local flashes, fight = 0, false
api.animTier1Flash = function() flashes = flashes + 1 end
_G.InCombatLockdown = function() return fight end
class, bags, done = "MAGE", { [279031] = 1 }, {}
api.tier1Look()
check("flash: not for what you have at login", flashes == 0)
bags[285808] = 1
api.tier1Look(); api.tier1Look()
check("flash: a new item, once", flashes == 1)
bags[279033] = 1
api.tier1Look()
check("flash: not for another class's token", flashes == 1)
bags[285960] = 1
api.tier1Look(true)
check("flash: not for what the bank shows when it opens", flashes == 1)
fight, bags[279040] = true, 1
api.tier1Look()
check("flash: not in a fight", flashes == 1)
fight = false
api.tier1Look()
check("flash: after the fight", flashes == 2)
done[99004], bags[279028] = true, 1
api.tier1Look()
check("flash: not when that piece is done", flashes == 2)
print(pass and "ALL OK" or "SOME FAILED")
