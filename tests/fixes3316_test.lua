-- 3.3.16 (user: "Take all", 1 Jan): more fights tick off on the dungeon card, our own raid fights stay as they are, and the
-- new drops are in the lists.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local function none() return setmetatable({}, { __index = function() return function() end end }) end
local ns = { api = {}, onLogin = {}, db = {} }
local env = setmetatable({ CreateFrame = none, C_Timer = { After = function() end }, UnitFactionGroup = function() return "Horde" end,
	UnitClass = function() return "Mage", "MAGE", 8 end, InCombatLockdown = function() return false end }, { __index = _G })
env._G = env
for _, f in ipairs({ "LootData", "LootForever", "BossNotes", "LootCore" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
end
local D = ns.lootData
local known = {}
for _, e in pairs(D.instances) do for _, b in ipairs(e.bosses) do if b.name then known[b.name] = b end end end
local function kills(id)
	local f, out = D.encounters[id], {}
	if not f then return out end
	out[f[1]] = true
	for _, n in ipairs(f.also or {}) do out[n] = true end
	return out
end
for id, name in pairs({ [3301] = "Arcanic Enigma", [3478] = "Deathless Marrow", [2955] = "Dreamscythe", [2958] = "Hazzas",
	[2957] = "Jammal'an the Prophet", [3758] = "Theldren - Tier 0.5 Sets", [3759] = "Isalien - Tier 0.5 Sets",
	[3760] = "Sothos and Jarien's Heirlooms - Tier 0.5 Sets", [3761] = "Mor Grayhoof - Tier 0.5 Sets" }) do
	check(("fight %d marks %s, an entry of ours"):format(id, name), kills(id)[name] and known[name] ~= nil)
end
check("Jammal'an's fight marks the balcony too", kills(488)["Balcony Minibosses"] and kills(2957)["Ogom the Wretched"])
local strange = {}
for id, f in pairs(D.encounters) do for _, n in ipairs(f.also or {}) do if not known[n] then strange[#strange + 1] = id .. " " .. n end end end
check("a fight never marks a name our lists do not have", #strange == 0)
check("our raid fights win: 3491 is Chillhowl, 3488 has Umbrinoth's NPC ID", D.encounters[3491][1] == "Chillhowl"
	and D.encounters[3491].npc == 259867 and D.encounters[3488].npc == 259913)
local function drops(name, id) for _, x in ipairs(known[name] and known[name].items or {}) do if x == id then return true end end return false end
check("the four new drops", drops("Techbot", 9277) and drops("Mekgineer Thermaplugg", 9299) and drops("Tribute", 13444) and drops("Tribute", 13446))
check("not confirmed on Wowhead: left out", not drops("Gelihast", 251377) and not drops("Phalanx", 11746))
-- the new rare spots and mobs
local rs = { api = {}, onLogin = {} }
assert(loadfile(dir .. "/Tracker/RareSpots.lua", "t", env))("ForeverTrackerPlus", { tracker = rs })
local araga
for _, list in pairs(rs.rareSpots) do for _, r in ipairs(list) do if r[1] == 14222 then araga = r end end end
local found = false
for _, s in ipairs(araga and araga[5] or {}) do if s == 38648882 then found = true end end
check("a new spot of Araga", found)
local f = assert(io.open(dir .. "/Tracker/GoldData.lua", "rb")); local gold = f:read("a"); f:close()
check("the new mobs in the gold data", gold:find('[1841] = { "Scarlet Executioner"', 1, true) and gold:find('[11726] = { "Hive\'Zora Tunneler"', 1, true)
	and gold:find('[272374] = { "Enormous Crustacean"', 1, true))
check("names we correct stay", gold:find('[256478] = { "Druid of the Claw"', 1, true) and gold:find('[259905] = { "Ravus and Darlissa"', 1, true))
-- 3.3.16: a skull boss (999 in the data) is "Boss", never "Level 999": run the real lines with a raid and a dungeon boss
local function lines(file, pattern)
	local h = assert(io.open(dir .. "/Tracker/" .. file, "rb")); local s = h:read("a"); h:close()
	local out = {}
	for l in s:gmatch("[^\r\n]+") do if l:find(pattern) then out[#out + 1] = l end end
	return out
end
local function run(l, head, tail, lvl) return assert(load(head .. "\n" .. l .. "\n" .. tail, l, "t"))({ lvl = lvl }) end
local note, card = lines("BossNotes.lua", "if b%.lvl then facts"), lines("DungeonBosses.lua", "if b%.lvl then parts")
check("one line each prints the level", #note == 1 and #card == 1)
check("boss page: Boss / Level 60", run(note[1], "local b = ... local facts = {}", "return facts[1]", 999) == "Boss"
	and run(note[1], "local b = ... local facts = {}", "return facts[1]", 60) == "Level 60")
check("card tooltip: Boss / Level 60", run(card[1], "local b = ... local parts = {}", "return parts[1]", 999) == "Boss"
	and run(card[1], "local b = ... local parts = {}", "return parts[1]", 60) == "Level 60")
local sub, skull = lines("DungeonBosses.lua", "^%s*local level = b%.lvl"), lines("DungeonBosses.lua", "^%s*local skull = ")
check("the card's Next line: Boss / Level 60", #sub == 1 and #skull == 1 and run(skull[1] .. "\n" .. sub[1], "local b = ...", "return level", 999) == "Boss"
	and run(skull[1] .. "\n" .. sub[1], "local b = ...", "return level", 60) == "Level 60")
local model, farm = lines("DungeonBosses.lua", "%(level %%d%)"), lines("GoldFarm.lua", "if x%.lmin >= 99 then")
check("the 3D model's title and the Gold Journal too", #model == 1 and model[1]:find("b.lvl < 99", 1, true) and #farm == 1)
print(pass and "PASS" or "FAILED")
if not pass then os.exit(1) end
