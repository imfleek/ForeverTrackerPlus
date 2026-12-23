-- R106-100: the dungeon card's instance line: instances this hour of the limit, the next free one, the saved lockout
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local handlers
local function frame()
	return setmetatable({}, { __index = function(t, k)
		if k == "SetScript" then return function(_, _, fn) handlers = fn end end
		return function() end
	end })
end
local clock = 100000
local inside, kind, iname, imap = false, "none", "The Deadmines", 36
local units = {}
local saved = {}
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({
	CreateFrame = frame, GetServerTime = function() return clock end,
	IsInInstance = function() return inside, kind end,
	GetInstanceInfo = function() return iname, kind, 1, "Normal", 5, 0, false, imap end,
	UnitExists = function(u) return units[u] ~= nil end, UnitGUID = function(u) return units[u] end,
	strsplit = function(sep, s) local out = {} for p in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = p end return table.unpack(out) end,
	INSTANCE_RESET_SUCCESS = "%s has been reset.",
	INSTANCE_RESET_FAILED = "Cannot reset %s.  There are players still inside the instance.",
	GetNumSavedInstances = function() return #saved end,
	GetSavedInstanceInfo = function(i) local s = saved[i] return s[1], 1, s[2], 1, true, false, false, false, 5, "Normal", s[3], s[4] end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/InstanceCap.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
ns.onLogin[1]()
local function fire(e, a) handlers(nil, e, a) end
local function enter(name, map) inside, kind, iname, imap = true, "party", name, map; fire("PLAYER_ENTERING_WORLD") end
local function leave() inside, kind = false, "none"; fire("PLAYER_ENTERING_WORLD") end

check("on by default", api.instanceCapOn() == true)
check("nothing yet: 0 of 5", select(1, api.instanceCap()) == 0 and select(2, api.instanceCap()) == 5)
enter("The Deadmines", 36)
check("entering a dungeon: 1 counted", api.instanceCap() == 1)
units.target = "Creature-0-1-36-555-639-0001"
fire("PLAYER_TARGET_CHANGED")
leave(); clock = clock + 60; enter("The Deadmines", 36)
check("back into the same copy: still 1", api.instanceCap() == 1)
units.target = "Creature-0-1-36-777-639-0002"
fire("PLAYER_TARGET_CHANGED")
check("another creature with another zone id (random on Forever): still 1", api.instanceCap() == 1)
leave()
fire("CHAT_MSG_SYSTEM", "The Deadmines has been reset.")
clock = clock + 60; enter("The Deadmines", 36)
check("after the reset message: a new run, 2", api.instanceCap() == 2)
leave()
for i = 1, 3 do clock = clock + 30; enter("Dungeon " .. i, 100 + i); leave() end
local count, limit, wait = api.instanceCap()
check("5 of 5: at the limit, a wait given", count == 5 and limit == 5 and type(wait) == "number" and wait > 0)
local text = api.instanceCapText("The Deadmines")
check("the line: red count and 'next in'", text:find("|cffff40405/5|r", 1, true) ~= nil and text:find("next in", 1, true) ~= nil)
clock = clock + 3600
check("an hour later: under the limit again", api.instanceCap() < 5)
saved[1] = { "The Deadmines", 2 * 86400 + 4 * 3600 + 30, 5, 2 }
check("saved lockout in the line", api.instanceCapText("The Deadmines"):find("Saved 2/5, resets 2d 4h", 1, true) ~= nil)
check("no lockout for another dungeon", api.savedLockout("Wailing Caverns") == nil)
-- 3.2: another addon's count is not read, even when loaded
env.NIT = { hourlyLimit = 10, getInstanceLockoutInfo = function() return 4, 6, clock - 100, 0 end }
local c2, l2, _, src = api.instanceCap()
check("another addon's count ignored: our count, limit 5", c2 ~= 4 and l2 == 5 and src == "ForeverTrackerPlus")
env.NIT = nil
clock = clock + 2 * 86400
fire("PLAYER_ENTERING_WORLD")
leave(); enter("Scarlet Monastery", 44)
check("runs older than a day pruned", #ns.db.instanceRuns <= 2)
ns.db.instanceCap = false
check("option off", api.instanceCapOn() == false)
local src2 = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc", src2:find("Tracker/InstanceCap.lua", 1, true) ~= nil)
-- 3.3.4: players still inside: a reset for who is outside; offline: no reset. The card's run is told
do
	local told
	api.dungeonRunWasReset = function(n) told = n end
	ns.db.instanceRuns = {}
	enter("Blackrock Spire", 229)
	fire("CHAT_MSG_SYSTEM", "Cannot reset Blackrock Spire.  There are players offline in your party.")
	check("offline: nothing was reset", told == nil)
	fire("CHAT_MSG_SYSTEM", "Cannot reset Blackrock Spire.  There are players still inside the instance.")
	check("players still inside: the card is told", told == "Blackrock Spire")
	fire("ZONE_CHANGED_NEW_AREA")
	check("you are inside: still your copy", #ns.db.instanceRuns == 1)
	leave(); enter("Blackrock Spire", 229)
	check("out and in: a new copy", #ns.db.instanceRuns == 2)
end
do -- 3.3.4 (user, image: Hyjal's lock with dead bosses, the card said 0 of 13)
	local lock = { { "Bandalar, Summit Guardian", true }, { "Old Gloomlurker", true }, { "Unknown Words", true },
		{ "Sylvestris and Stormwraith", true }, { "Priestess of the Eclipse", true }, { "The Restoration of Ala'ro", true },
		{ "Tracker Stillwind", false } }
	saved[1] = { "Hyjal Summit", 100000, 7, 6 }
	env.GetSavedInstanceEncounterInfo = function(_, j) return lock[j][1], 1, lock[j][2] end
	ns.lootData = { encounters = { [3339] = { "Time-Lost Battalion" }, [3345] = { "Gharalis the Abyssal" }, [3343] = { "Tracker Stillwind" } } }
	local list = {}
	for _, n in ipairs({ "Bandalar", "Old Gloomlurker", "Time-Lost Battalion", "Sylvestris Dusksong", "Anara Chillwind",
		"Elder Minderel", "Tracker Stillwind", "Gharalis the Abyssal", "Trash" }) do list[#list + 1] = { name = n } end
	local d = api.savedBossKills("Hyjal Summit", 2981, list)
	check("the lock's dead bosses, by our names; an unknown name by its place", d["Bandalar"] and d["Old Gloomlurker"] and d["Time-Lost Battalion"]
		and d["Sylvestris Dusksong"] and d["Anara Chillwind"] and d["Elder Minderel"] and true or false)
	check("alive ones stay alive", not d["Tracker Stillwind"] and not d["Gharalis the Abyssal"] and not d["Trash"])
	env.C_RaidLocks = { IsEncounterComplete = function(map, id) return map == 2981 and id == 3345 end }
	check("a fight asked by its ID", api.savedBossKills("Hyjal Summit", 2981, list)["Gharalis the Abyssal"] == true)
	check("another instance: none", next(api.savedBossKills("Onyxia's Lair", 249, list)) == nil)
end

print(pass and "PASSED" or "FAILED")
