-- Makes Tracker/BisData.lua (3.2.6): SpecBisTooltip's WoW Forever level-60 best-in-slot lists (used with permission),
-- for when SpecBisTooltip is not loaded. Run from tests/: texlua make_bisdata.lua <AddOns folder> ..
local ADDONS, OUT = arg[1], arg[2] or ".."
assert(ADDONS, "usage: texlua make_bisdata.lua <AddOns folder> [repo]")
local SBT = {}
function SBT:GetBisPool() return "CLASSIC" end
function SBT:IsForever() return true end
local function run(file)
	local f = assert(io.open(ADDONS .. "/SpecBisTooltip/data/" .. file, "rb"))
	local src = f:read("a"); f:close()
	assert(load(src, file, "t", setmetatable({}, { __index = _G })))("SpecBisTooltip", SBT)
end
run("datawowhead-forever.lua")
run("datasources-forever.lua")
local BIS = SBT:GetBisTable().CLASSIC
local T = SBT:GetTranslationMap()
SBT:TranslationenUS()
-- SpecBisTooltip's spec numbers (the druid has four) -> our names (LootCore.lua TREES)
local SPECS = {
	WARRIOR = { "Arms", "Fury", "Protection" }, PALADIN = { "Holy", "Protection", "Retribution" },
	HUNTER = { "Beast Mastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
	PRIEST = { "Discipline", "Holy", "Shadow" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
	MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
	DRUID = { "Balance", "Feral DPS", "Feral Tank", "Restoration" },
}
local SLOT = { INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
	INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands",
	INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger",
	INVTYPE_TRINKET = "trinket", INVTYPE_WEAPON = "weapon", INVTYPE_2HWEAPON = "weapon",
	INVTYPE_WEAPONMAINHAND = "weapon", INVTYPE_WEAPONOFFHAND = "offhand", INVTYPE_SHIELD = "offhand",
	INVTYPE_HOLDABLE = "offhand", INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged",
	INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "ranged" }
local KIND = { drop = "Drop", sold = "Vendor", reward = "Quest", created = "Crafted", contained = "Container" }
-- where an item is from, in short words: "Drop: General Drakkisath (Blackrock Spire)"
local function where(src)
	if type(src) ~= "string" or src:find("^unknown") then return nil end
	local kind = src:match("^%a+[;:](%a+)=")
	local t = T[src]
	local name, zone = t and t[1], t and t[2]
	if not name or name == "" then return KIND[kind] end
	if zone == "CRAFTING" then zone = "" end
	return (KIND[kind] and (KIND[kind] .. ": ") or "") .. name .. ((zone and zone ~= "") and (" (" .. zone .. ")") or "")
end
local classes = {}
for c in pairs(BIS) do classes[#classes + 1] = c end
table.sort(classes)
local out, items, wh = {}, 0, {}
out[#out + 1] = "-- 3.2.6: level-60 best-in-slot lists of WoW Forever, SpecBisTooltip's (used with permission). Made by"
out[#out + 1] = "-- tests/make_bisdata.lua: do not edit by hand. ns.bisData.lists[class][spec][slot] = { item IDs }; .where[id] = text"
out[#out + 1] = "local _, root = ...; local ns = root.tracker"
out[#out + 1] = "ns.bisData = { lists = {"
for _, c in ipairs(classes) do
	out[#out + 1] = ("\t%s = {"):format(c)
	for i, spec in ipairs(SPECS[c] or {}) do
		local list = BIS[c][i] and BIS[c][i]["BIS,PVE,P1"]
		if list then
			local slots = {}
			local ids = {}
			for id in pairs(list) do ids[#ids + 1] = id end
			table.sort(ids)
			for _, id in ipairs(ids) do
				local e = list[id]
				local s = SLOT[e[2]]
				if s then
					slots[s] = slots[s] or {}
					table.insert(slots[s], id)
					items = items + 1
					wh[id] = wh[id] or where(e[1])
				end
			end
			local names = {}
			for s in pairs(slots) do names[#names + 1] = s end
			table.sort(names)
			local parts = {}
			for _, s in ipairs(names) do parts[#parts + 1] = ("%s={%s}"):format(s, table.concat(slots[s], ",")) end
			out[#out + 1] = ("\t\t[%q] = { %s },"):format(spec, table.concat(parts, ", "))
		end
	end
	out[#out + 1] = "\t},"
end
out[#out + 1] = "}, where = {"
local wids = {}
for id in pairs(wh) do wids[#wids + 1] = id end
table.sort(wids)
for _, id in ipairs(wids) do out[#out + 1] = ("\t[%d] = %q,"):format(id, wh[id]) end
out[#out + 1] = "} }"
local f = assert(io.open(OUT .. "/Tracker/BisData.lua", "wb"))
f:write(table.concat(out, "\n"), "\n"); f:close()
print(("classes %d, items %d, sources %d"):format(#classes, items, #wids))
