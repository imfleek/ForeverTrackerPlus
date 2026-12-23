-- 3.3.4: the Hardcore helpers (Tracker/Hardcore.lua): who is Hardcore, the danger strip, the known spots, the dungeon
-- locks, no corpse helper, and what a Self-Found character can get
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local ui = dofile("uimock.lua")(1365, 768)
local env = ui.env
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local sounds = 0
local root = { tracker = ns, playSound = function() sounds = sounds + 1 end }
local events, tick = {}, {}
env.CreateFrame = (function(old) return function(...)
	local f = old(...)
	f.RegisterEvent = function(self, e) events[#events + 1] = { self, e } end
	return f
end end)(env.CreateFrame)
local function fire(e, ...) for _, x in ipairs(events) do if x[2] == e and x[1].scripts.OnEvent then x[1].scripts.OnEvent(x[1], e, ...) end end end
local clock, server, level, hard, self, dead, inside, group, ghost, taxi = 1000, 2000000, 20, false, false, false, false, false, false, false
local SECRET = {}
local units, saved, skills, pos = {}, {}, {}, { x = 0.5, y = 0.5 }
local function of(field, default) return function(u) local x = units[u]; if not x then return nil end if x[field] == nil then return default end return x[field] end end
for k, v in pairs({
	issecretvalue = function(v) return v == SECRET end,
	GetTime = function() return clock end, GetServerTime = function() return server end,
	UnitLevel = function(u) if u == "player" then return level end return of("level")(u) end,
	UnitExists = function(u) return units[u] ~= nil end, UnitIsPlayer = of("player", false), UnitPlayerControlled = of("pet", false),
	UnitIsDead = of("dead", false), UnitCanAttack = function(_, u) return units[u].attack ~= false end,
	UnitReaction = of("reaction", 2), UnitClassification = of("class", "normal"), UnitName = of("name"),
	UnitFactionGroup = function(u) if u == "player" then return "Horde" end return of("side")(u) end,
	UnitIsDeadOrGhost = function() return dead end, UnitIsGhost = function() return ghost end, UnitOnTaxi = function() return taxi end,
	IsInInstance = function() return inside, inside and "party" or "none" end, IsInGroup = function() return group end,
	C_GameRules = { IsHardcoreActive = function() return hard end }, C_PlayerInfo = { IsSelfFoundActive = function() return self end },
	C_Map = { GetBestMapForUnit = function() return 1 end, GetPlayerMapPosition = function() return pos end, GetMapWorldSize = function() return 1000, 1000 end },
	GetNumSavedInstances = function() return #saved end,
	GetSavedInstanceInfo = function(i) return saved[i][1], 1, saved[i][2], 1, true, false, false, false, 5, "Normal", 5, 2 end,
	SOUNDKIT = { RAID_WARNING = 1 }, PlaySound = function() end,
	C_DeathInfo = { GetCorpseMapPosition = function() return { x = 0.5, y = 0.3 } end },
	GetCorpseRecoveryDelay = function() return 0 end, GetPlayerFacing = function() return 0 end, GetUnitSpeed = function() return 7 end,
}) do env[k] = v end
env.C_Timer = { After = function() end, NewTicker = function(_, fn) tick[#tick + 1] = fn return { Cancel = function() end } end }
api.playerKey = function() return "Me-Realm" end
api.guideKnownSkills = function() return skills end
api.lootSources = function(id) return id == 1 and { { key = "x" } } or nil end
api.itemOrigin = function(id) return ({ [2] = "Crafted: Tailoring", [3] = "World drop", [4] = "Quest: A", [6] = "Crafted: Blacksmithing 285" })[id] end
local slash
api.addSlash = function(n, _, fn) if n == "hardcore" then slash = fn end end
for _, f in ipairs({ "Trail", "LevelBanner", "InstanceCap", "CorpseRun", "Hardcore" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", root)
end
for _, fn in ipairs(ns.onLogin) do fn() end
local function see(u) clock = clock + 100; units.target = u; fire("PLAYER_TARGET_CHANGED") end
local function strip() local s = api.hardcoreStrip(); return s and s.shown and s or nil end
local function close() if api.hardcoreStrip() then api.hardcoreStrip():Hide() end end
local ogre = { name = "Big Ogre", level = 22, class = "elite" }

check("not Hardcore: no warning", not api.hardcore() and (see(ogre) or true) and not strip())
hard = true; fire("PLAYER_ENTERING_WORLD")
check("the game says Hardcore", api.hardcore() and not api.selfFound())
see(ogre)
local s = strip()
check("an elite above you: the strip", s and s.title.text == "Danger: Big Ogre" and s.big.text == "Level 22" and s.mid.text == "Elite, 2 levels above you" and s.sub.text == "Keep your distance")
local cut = s and ui.cut(s) or {}
check("nothing cut or covered", #cut == 0)
check("with a sound", sounds == 1)
close(); clock = clock + 10; fire("PLAYER_TARGET_CHANGED")
check("the same name: not again at once", not strip())
local function warns(u) close(); see(u); return strip() ~= nil end
check("a skull", warns({ name = "Skull", level = -1 }) and strip().big.text == "Skull" and strip().mid.text == "High level, far above your level")
check("a normal one 3 above: no; 4 above: yes", not warns({ name = "A", level = 23 }) and warns({ name = "B", level = 24 }))
check("an elite far below: no", not warns({ name = "C", level = 10, class = "elite" }))
check("a rare of your level: yes", warns({ name = "D", level = 20, class = "rare" }) and strip().mid.text == "Rare, your level")
check("yellow, dead, a player, a pet, a friend: no", not warns({ name = "E", level = 30, reaction = 4 }) and not warns({ name = "F", level = 30, dead = true })
	and not warns({ name = "G", level = 30, player = true }) and not warns({ name = "H", level = 30, pet = true }) and not warns({ name = "I", level = 30, attack = false }))
check("a secret level or name: no error, no strip", not warns({ name = "J", level = SECRET, class = "elite" }) and not warns({ name = SECRET, level = 30 }))
check("the other side's guard: PvP", warns({ name = "Guard", level = 55, class = "elite", side = "Alliance" }) and strip().sub.text == "An attack on it turns PvP on")
group = true
check("in a group: an elite of your level is fine, 2 above is not", not warns({ name = "K", level = 20, class = "elite" }) and warns({ name = "L", level = 22, class = "elite" }))
group = false
inside = true; check("not in a dungeon", not warns({ name = "M", level = 40, class = "elite" })); inside = false
dead = true; check("not when dead", not warns({ name = "N", level = 40, class = "elite" })); dead = false
ns.db.hardcoreWarn = false; check("switched off", not warns({ name = "O", level = 40, class = "elite" })); ns.db.hardcoreWarn = nil
close(); clock = clock + 100; units.nameplate3 = { name = "Plate", level = 40, class = "elite" }; fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
check("from a nameplate", strip() and strip().title.text == "Danger: Plate")

-- the known spots: 1000 yards wide, you in the middle
ns.rareSpots = { [1] = { { 9, "Old Rare", 24, true, { 90009000, 50005500 } }, { 10, "Low Rare", 8, true, { 50005000 } } } }
local function near() close(); clock = clock + 5; api.hardcoreSpots(); return strip() end
check("50 yards from a spot: careful", near() and strip().title.text == "Careful: Old Rare" and strip().sub.text == "It can appear near here")
check("once in 10 minutes", not near())
clock = clock + 700; pos = { x = 0.5, y = 0.7 }; check("150 yards: nothing", not near())
pos = { x = 0.5, y = 0.5 }; taxi = true; check("on a flight: nothing", not near()); taxi = false
ns.db.hardcoreSpots = false; check("spots off", not near()); ns.db.hardcoreSpots = nil
check("the timer runs the spots", #tick >= 1)

-- the locks
ns.db.instanceRuns = {
	{ name = "The Deadmines", mapID = 36, entered = server - 5 * 3600, left = server - 4 * 3600, char = "Me-Realm" },
	{ name = "Ragefire Chasm", mapID = 389, entered = server - 3600, left = server - 1800, char = "Me-Realm", reset = true },
	{ name = "Shadowfang Keep", mapID = 33, entered = server - 3600, left = server - 1800, char = "Other-Realm" },
	{ name = "Wailing Caverns", mapID = 43, entered = server - 600, char = "Me-Realm" },
}
saved[1] = { "Blackfathom Deeps", 7200 }
local l = api.hardcoreLocks()
check("locks: the game's and our log's; not a reset run, another character's or the run you are in",
	#l == 2 and l[1].name == "Blackfathom Deeps" and l[2].name == "The Deadmines" and l[2].about == true)
check("the words", api.hardcoreLockText(l[1]) == "2h 0m" and api.hardcoreLockText(l[2]) == "about 19h 0m")
check("by name or map", api.hardcoreLock("Deadmines") and api.hardcoreLock("x", 36) and not api.hardcoreLock("Uldaman", 70))
saved[2] = { "The Deadmines", 3600 }
check("the game's answer comes first", #api.hardcoreLocks() == 2 and not api.hardcoreLock("The Deadmines").about)
saved[2] = nil
level = 60; check("level 60: only the game's locks", #api.hardcoreLocks() == 1); level = 20
local tip = {}
api.instanceCapTooltip({ AddLine = function(_, t) tip[#tip + 1] = t end, AddDoubleLine = function(_, a, b) tip[#tip + 1] = a .. "=" .. b end })
check("in the instance tooltip", table.concat(tip, "\n"):find("Locked dungeons\nBlackfathom Deeps=2h 0m\nThe Deadmines=about 19h 0m", 1, true) ~= nil)
local said = {}
slash(nil, function(t) said[#said + 1] = t end)
check("/ftp hardcore", said[1] == "Hardcore: yes. Self-Found: no." and #said == 3)

-- the corpse helper
ghost = true; api.updateCorpseRun()
local c = rawget(env, "ForeverTrackerPlusCorpseRun")
check("Hardcore: no corpse helper", not (c and c.shown))
hard = false; fire("PLAYER_ENTERING_WORLD")
c = rawget(env, "ForeverTrackerPlusCorpseRun")
check("not Hardcore any more: the corpse helper", c and c.shown and #api.hardcoreLocks() == 0)
api.setHardcore(true)
check("your own switch: Hardcore, kept for this character", api.hardcore() and ns.db.hardcoreChars["Me-Realm"] == true and not c.shown)
api.setHardcore(false); check("and off again", not api.hardcore() and ns.db.hardcoreChars["Me-Realm"] == nil)

-- Self-Found
check("not Self-Found: everything", api.selfFoundCan(2) and api.selfFoundCan(3))
self = true; fire("GOSSIP_CLOSED")
check("Self-Found: drops, quests and unknown stay; world drops and others' crafts go", api.selfFound() and api.selfFoundCan(1) and api.selfFoundCan(4)
	and api.selfFoundCan(5) and not api.selfFoundCan(2) and not api.selfFoundCan(3))
skills = { [197] = true }; clock = clock + 10
check("your own craft stays, another profession's goes", api.selfFoundCan(2) and not api.selfFoundCan(6))
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
