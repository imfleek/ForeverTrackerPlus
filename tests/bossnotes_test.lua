-- 3.2.6: summoned and event bosses (BossNotes.lua; user: "Faction tags and summoned bosses"): every note is for a boss
-- of our loot data, and summoned or event bosses do not count for the clear.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local ns = { api = {}, onLogin = {} }
local api = ns.api
local env = setmetatable({}, { __index = _G })
assert(loadfile(dir .. "/Tracker/LootData.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
assert(loadfile(dir .. "/Tracker/LootForever.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
assert(loadfile(dir .. "/Tracker/BossNotes.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })

local byNpc, byName = {}, {}
for _, e in pairs(ns.lootData.instances) do
	for _, b in ipairs(e.bosses) do
		if b.npc then byNpc[b.npc] = b end
		byName[b.name] = b
	end
end
local src = io.open(dir .. "/Tracker/BossNotes.lua"):read("a")
local missing, n = {}, 0
for npc, name in src:gmatch("%[(%d+)%] = {[^\n]-}, %-%- ([^\n]+)") do
	n = n + 1
	local b = byNpc[tonumber(npc)]
	if not (b and b.name:find(name:gsub("%p", "%%%0"), 1) == 1) then missing[#missing + 1] = npc .. " " .. name end
end
check(("every note is a boss of our loot data, by NPC ID and name (%d notes)"):format(n), n >= 24 and #missing == 0)
if #missing > 0 then print("  " .. table.concat(missing, ", ")) end
local sothos = byName["Sothos and Jarien's Heirlooms - Tier 0.5 Sets"]
check("Sothos and Jarien (no NPC ID): by name", sothos and api.bossNote(sothos) and api.bossNote(sothos).optional)
local gahz = byNpc[7273]
check("Gahz'rilla: summoned with the Mallet, not needed for the clear", api.bossNote(gahz).how:find("Mallet", 1, true)
	and not api.bossCounts(gahz))
check("Ragnaros: summoned, but needed for the clear", api.bossNote(byNpc[11502]) and api.bossCounts(byNpc[11502]))
check("Balzaphon: Scourge Invasion only", api.bossNote(byNpc[14684]).event == "scourge" and not api.bossCounts(byNpc[14684]))
check("a plain boss counts, a rare does not", api.bossCounts(byNpc[639] or { name = "x" }) and not api.bossCounts({ name = "y", rare = true }))
check("no note for a plain boss", api.bossNote({ name = "Edwin VanCleef", npc = 639 }) == nil)
check("no faction words in the notes (no boss is for one faction)", not src:find("Alliance only", 1, true)
	and not src:find("Horde only", 1, true))
-- 3.3.15: the Council of Thorns: 30 yards everywhere, and the times Baelin is weak
do
	local n2 = { api = {}, onLogin = {} }
	for _, f in ipairs({ "BossTactics", "BossNotes" }) do
		assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", { tracker = n2 })
	end
	local t = n2.bossTactics["Council of Thorns"]
	local all = t.fight .. table.concat(t.notes, " ")
	for _, a in ipairs(t.abil) do all = all .. a.text end
	check("Council of Thorns: keep them 30 yards apart, never 20", all:find("30 yards", 1, true) and not all:find("20 yards", 1, true)
		and type(t.fight) == "string")
	check("Council of Thorns: when Baelin is weak", all:find("1:06, 2:16 and 3:26", 1, true) ~= nil)
end
print(pass and "PASS" or "FAILED")
