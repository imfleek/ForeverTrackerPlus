-- 3.2.6 (user: "No DJ, own loot window. Also build the additional features DungeonJournal has into our loot window.
-- Such as Tier Sets, Tarnished Undermine Reals, & PVP."): our loot data (LootData.lua, made from AtlasLootClassic by
-- tests/make_lootdata.lua), its helpers (LootCore.lua) and the loot window (LootWindow.lua).
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local all, named = {}, {}
local function frame(kind, name, parent)
	local f = { kind = kind, name = name, parent = parent, points = {}, shown = true, w = 100, h = 400, scripts = {} }
	local m = {
		ClearAllPoints = function(self) self.points = {} end,
		SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
		Show = function(self) self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end,
		Hide = function(self) self.shown = false end,
		SetShown = function(self, v) self.shown = v and true or false end,
		IsShown = function(self) return self.shown end, IsVisible = function(self) return self.shown end,
		SetSize = function(self, w, h) self.w, self.h = w, h end, SetWidth = function(self, w) self.w = w end,
		SetHeight = function(self, h) self.h = h end, GetWidth = function(self) return self.w end,
		GetHeight = function(self) return self.h end, GetSize = function(self) return self.w, self.h end,
		GetParent = function(self) return self.parent end,
		SetScript = function(self, k, fn) self.scripts[k] = fn end, GetScript = function(self, k) return self.scripts[k] end,
		HookScript = function(self, k, fn) self.scripts[k] = fn end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		SetTexture = function(self, t) self.texture = t end, SetAlpha = function(self, a) self.alpha = a end,
		GetStringWidth = function() return 50 end, GetFont = function() return "font", 12, "" end,
		GetFrameLevel = function(self) return rawget(self, "_flevel") or 1 end, SetFrameLevel = function(self, l) self._flevel = l end, GetPoint = function(self, i) return table.unpack(self.points[i or 1] or {}) end,
		GetNumPoints = function(self) return #self.points end,
		CreateTexture = function(self) return frame("tex", nil, self) end,
		CreateFontString = function(self) return frame("text", nil, self) end,
		GetChecked = function(self) return self.checked end, SetChecked = function(self, v) self.checked = v end,
	}
	all[#all + 1] = f
	if name then named[name] = f end
	return setmetatable(f, { __index = function(_, k) return m[k] or function() end end })
end
local function texts()
	local out = {}
	for _, f in ipairs(all) do
		-- (3.2.6: a hidden frame further up hides it too, as the gear sheet's cells)
		local vis, p = f.shown, f.parent
		while vis and type(p) == "table" do
			if rawget(p, "shown") == false then vis = false end
			p = rawget(p, "parent")
		end
		if f.kind == "text" and type(f.text) == "string" and vis then
			out[#out + 1] = f.text
		end
	end
	return table.concat(out, "\n")
end

local inside = { "party", "The Deadmines", 36 }
local instant = { [9001] = { 4, 4 }, [9002] = { 4, 1, "INVTYPE_CLOAK" }, [9003] = { 2, 8 }, [9004] = { 2, 19 },
	[9005] = { 4, 2 }, [9006] = { 4, 3 }, [9007] = { 4, 0, "INVTYPE_FINGER" }, [9008] = { 4, 6 }, [9009] = { 15, 0 } }
local level = 30
local chat, sounds, now = {}, 0, 100
local classID, side = 9, "Alliance"
local altDown, stats = false, {}
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local slash
api.addSlash = function(word, _, fn) if word == "gear" then slash = fn end end
api.dungeonInstance = function() return inside[1], inside[2], inside[3] end
local col = setmetatable({}, { __index = function() return { 0.5, 0.5, 0.5 } end })
api.themeKit = { C = col,
	solid = function(f) return f:CreateTexture() end, border = function() end, gradient = function() end,
	makeButton = function(parent, label, w, onClick)
		local b = frame("Button", nil, parent); b.text = label; b.w = w; b.scripts.OnClick = onClick; return b
	end }
local env = setmetatable({
	CreateFrame = function(kind, name, parent) return frame(kind, name, parent) end,
	UIParent = frame("Frame", "UIParent"), GameTooltip = frame("tip"),
	UnitClass = function() return "Warlock", "WARLOCK", classID end,
	UnitFactionGroup = function() return side end,
	C_Item = {
		GetItemInfo = function(id) return "Item " .. id, "|cffa335ee|Hitem:" .. id .. "|h[Item " .. id .. "]|h|r", 4, 60, 55,
			"Armor", "Cloth", 1, "INVTYPE_CHEST", "icon" .. id end,
		GetItemCount = function(id) return id == 5191 and 1 or 0 end,
		GetItemInfoInstant = function(id)
			local t = instant[id] or { 4, 1 }
			return id, "Armor", "Cloth", t[3] or "INVTYPE_CHEST", 1, t[1], t[2]
		end,
	},
	C_CurrencyInfo = { GetCurrencyInfo = function(id) return id == 3469 and { quantity = 240, iconFileID = 1 } or nil end },
	issecretvalue = function() return false end, tinsert = table.insert, UISpecialFrames = {},
	UnitName = function() return "Tester" end, GetRealmName = function() return "Realm" end,
	UnitLevel = function() return level end, GetTime = function() return now end,
	PlaySound = function() sounds = sounds + 1 end,
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) chat[#chat + 1] = t end },
	C_Timer = { After = function(_, fn) fn() end },
	IsShiftKeyDown = function() return false end, IsControlKeyDown = function() return false end,
	unpack = table.unpack,
	IsAltKeyDown = function() return altDown end,
	GetFactionInfoByID = function(id) if id == 529 then return "Argent Dawn", "", 6, 9000, 21000, 12000 end end,
	GetItemStats = function(link)
		local id = tonumber(link:match("item:(%d+)"))
		return stats[id] or {}
	end,
	FACTION_STANDING_LABEL6 = "Honored",
}, { __index = _G })
env._G = env
for _, file in ipairs({ "LootData.lua", "LootForever.lua", "BisGuides.lua", "ItemSources.lua", "GearPicks.lua", "RecipeSources.lua", "DungeonInfo.lua", "ItemClasses.lua", "VendorData.lua", "CraftReagents.lua", "LootCore.lua", "LootExtras.lua", "Trail.lua", "LootWindow.lua" }) do
	assert(loadfile(dir .. "/Tracker/" .. file, "t", env))("ForeverTrackerPlus", { tracker = ns })
end
local d = ns.lootData
-- (3.2.8: the guides' lists, BisGuides.lua, are tested on their own below; the tests before use our own lists)
local guides = ns.bisGuides
ns.bisGuides = nil

-- the data
local n = 0
for _ in pairs(d.instances) do n = n + 1 end
check("the loot data: 44 instances (one Onyxia's Lair)", n == 44)
local ony = d.instances.OnyxiasLairNew
check("one Onyxia's Lair: WoW Forever's, its name without (Forever), the old boss and loot", d.instances.Onyxia == nil
	and ony and ony.name == "Onyxia's Lair" and ony.inst == 249 and #ony.bosses[1].items > 5)
local dm = d.instances.TheDeadmines
local function hasGroup(e, name) for _, b in ipairs(e.bosses) do if b.name == name then return true end end return false end
check("The Deadmines: its map and instance IDs, 11 bosses with items (no keys of other dungeons)", dm and dm.inst == 36
	and #dm.bosses == 11 and not hasGroup(dm, "Keys")
	and #dm.bosses[1].items > 0)
check("drop chances from AtlasLoot", next(d.drop) ~= nil)
check("the Tarnished Undermine Reals vendor: its items with their cost", d.collections.reals
	and type(d.collections.reals.groups[1].items[1]) == "table" and d.collections.reals.groups[1].items[1][2] == 125)
check("tier sets, ZG, AQ and dungeon sets", d.collections.tier and d.collections.zgSets and d.collections.aqSets
	and d.collections.dungeonSets)
check("PvP: Forever's honor sets, armor and weapons and the battlegrounds; the old honor lists gone",
	d.collections.pvpForeverSets and d.collections.pvpForeverArmor and d.collections.pvpAV and d.collections.pvpWSG
	and d.collections.pvpAB and not d.collections.pvpClassSets and not d.collections.pvpArmor and not d.collections.pvpWeapons)
local bwd = d.instances.Scholomance
local function keysOf(e) for _, b in ipairs(e.bosses) do if b.name == "Keys" then return b.items end end return {} end
local function hasItem(list, id) for _, x in ipairs(list) do if x == id then return true end end return false end
check("keys: a dungeon keeps only its own keys", hasItem(keysOf(bwd), 13704) and not hasItem(keysOf(bwd), 7146) and not hasItem(keysOf(bwd), 12382)
	and hasItem(keysOf(d.instances.ScarletMonasteryArmory), 7146))
-- 3.2.6: item kind with no slot name (user: "Remove the . before item type")
_G.INVTYPE_NON_EQUIP_IGNORE = ""
check("item kind: an empty slot name gives no leading comma", api.lootItemKind({ slot = "INVTYPE_NON_EQUIP_IGNORE",
	sub = "Junk", type = "Miscellaneous" }) == "Junk" and api.lootItemKind({ slot = "", sub = "", type = "Key" }) == "Key")
-- 3.2.6 (user: "Trash/Recipes/Keys/Books are not bosses." and "Put the shared loot inside bosses")
check("not bosses: Trash, Keys, Books, quest rewards", api.lootNotBoss({ name = "Trash" }) and api.lootNotBoss({ name = "Keys" })
	and api.lootNotBoss({ name = "Books" }) and api.lootNotBoss({ name = "Cleansed Quest Rewards" })
	and not api.lootNotBoss({ name = "Edwin VanCleef" }))
local ig = api.lootInstGroups("Scholomance")
local firstOther, bossAfter = nil, false
for i, g in ipairs(ig.all) do
	if g.other or g.pseudo then firstOther = firstOther or i elseif firstOther then bossAfter = true end
end
check("a dungeon: bosses first, then the others; no shared loot group", firstOther and not bossAfter and #ig.shared == 0)
-- 3.2.6 (user: "You have not met this faction yet." Yes I have...): the newer reputation call, then the list by name
env.C_Reputation = { GetFactionDataByID = function(id) return id == 529 and { name = "Argent Dawn", reaction = 6,
	currentReactionThreshold = 9000, nextReactionThreshold = 21000, currentStanding = 12000 } or nil end,
	GetNumFactions = function() return 2 end,
	GetFactionDataByIndex = function(i) return i == 2 and { name = "Timbermaw Hold", factionID = 0, reaction = 5,
		currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 4000 } or { name = "Header" } end }
local s1, _, v1, top1 = api.lootFactionStanding(529)
local s2 = api.lootFactionStanding(576, "Timbermaw Hold")
check("faction standing: by ID (C_Reputation), and by name in the list", s1 == 6 and v1 == 3000 and top1 == 12000 and s2 == 5
	and api.lootFactionStanding(999, "Nobody") == nil)
env.C_Reputation = nil
-- 3.2.6 (user: "Not a dungeon or raid drop" well state where it's from instead)
local repItem
for _, g in ipairs(d.factions[1].groups) do
	for _, it in ipairs(g.items or {}) do if type(it) == "number" and not repItem then repItem = it end end
end
local craftedId = next(d.crafted)
check("where an item is from: a reputation, a profession", repItem and tostring(api.itemOrigin(repItem)):find(d.factions[1].name, 1, true)
	and api.itemOrigin(craftedId) == "Crafted: " .. d.crafted[craftedId])
-- 3.2.6 (user: "Update + 1, 2, 3, 6"): where a recipe scroll comes from (RecipeSources.lua)
local saveRS = ns.recipeSources
ns.recipeSources = { items = { [9001] = { v = { 1, 2 }, lim = true }, [9002] = { q = { 5 } }, [9003] = { w = 40 } },
	npcs = { [1] = { "Ally Vendor", "A" }, [2] = { "Horde Vendor", "H" } }, quests = { [5] = { "A Quest", "X" } } }
env.UnitFactionGroup = function() return "Horde" end
check("recipe source: a vendor of your side, limited stock; a quest; a world drop",
	api.recipeSource(9001) == "Sold by Horde Vendor (limited stock)" and api.recipeSource(9002) == "Quest: A Quest"
	and api.recipeSource(9003) == "World drop" and api.recipeSource(9004) == nil)
ns.recipeSources = saveRS
local nRS = 0
for _ in pairs(saveRS.items) do nRS = nRS + 1 end
check("RecipeSources.lua: over 1000 recipe scrolls", nRS > 1000)
-- 3.2.6 (user: "Forever loot pack"): WoW Forever loot our AtlasLoot data lacks (LootForever.lua)
local function boss(key, name)
	for i, b in ipairs(d.instances[key].bosses) do if b.name == name then return b, i end end
end
local function has(b, id) for _, x in ipairs(b and b.items or {}) do if x == id then return true end end return false end
local umbra, ui = boss("TheDrownedCity", "Umbra")
local trash, ti = boss("TheDrownedCity", "Trash")
check("Forever loot: a new rare boss with its NPC ID and items, before Trash", umbra and umbra.rare and umbra.npc == 264172
	and has(umbra, 286658) and trash and ti == #d.instances.TheDrownedCity.bosses and ui < ti)
check("Forever loot: a new Trash list with the Forever trash drops", has(trash, 286997) and has(trash, 287006))
check("Forever loot: a Forever boss gets its NPC and display IDs", boss("TheAlcazPrison", "Overseer Wrex").npc == 255391
	and boss("TheAlcazPrison", "Overseer Wrex").d == 7914)
check("Forever loot: an item added to a boss we list", has(boss("TheKrolDokStronghold", "Overlord Mugg"), 275010))
-- 3.2.10: the "quest-item mob is no boss" check (Highland Horror) went with the 2026-12-09 data: no such mob is left
check("Forever loot: chances measured in WoW Forever replace the Classic ones", d.drop[3914][5254] == 33)
check("Forever loot: a Forever item's chance", d.drop[255391] and d.drop[255391][276732] == 32)
-- 3.2.6 (user: "6"): boss facts and our own BiS lists
check("boss facts: encounter IDs, creature types, missable quests", d.encounters[3449] and d.encounters[3449][1] == "Nar'gurk"
	and d.encounters[3449].npc == 258964 and d.bossTypes[250034] == "Beast" and d.missable[1198][1] == 1200)
env.GetNumTalents = function() return 2 end
env.GetTalentInfo = function(tab) return "t", nil, 1, 1, tab == 3 and 5 or 1 end
local cl, spec = api.ourBisSpec()
local headList = d.bis.WARLOCK.Destruction.head
local pick
for _, x in ipairs(headList) do if x < 0 then pick = -x end end
local mine = api.ourBisFor(1)
check("our BiS: your spec from your talent points, the list's pick first", cl == "WARLOCK" and spec == "Destruction"
	and mine and mine[1] == pick and #mine == #headList and api.ourBisPick(pick) and not api.ourBisPick(headList[2]))
-- 3.3.3 (user: "remove the specbistooltip integration"): no level-60 lists of its own any more: without a guide's list
-- the pre-raid list at every level
local oldLevel = env.UnitLevel
env.UnitLevel = function() return 60 end
local m60, from60 = api.ourBisFor(1)
check("our BiS at 60 without a guide: the pre-raid list", m60 and m60[1] == pick and from60 == "pre-raid list")
-- (user: "If removing the integration removes a feature, remake that feature for ourselves"): where an item is from,
-- our own stored sources (ItemSources.lua), with no Questie database loaded
local srcId, srcText
for id, t in pairs(ns.itemSources) do srcId, srcText = id, t break end
check("where an item is from: our own stored sources", srcId and api.itemOrigin(srcId) == srcText and api.lootRepSide(271956) == "Alliance")
env.UnitLevel = oldLevel
check("our BiS under 60: the pre-raid list", select(2, api.ourBisFor(1)) == "pre-raid list")
local preRings = api.ourPreRaidFor(11)
local wl = d.bis.WARLOCK.Destruction
check("pre-raid alternatives: both ring lists together, the picks first, no item twice", preRings
	and #preRings >= #wl.finger1 and preRings[1] == -wl.finger1[1] and api.ourPreRaidFor(1)[1] == -wl.head[1])
env.GetNumTalents = function() return 0 end
check("our BiS: no talent points yet, no list", api.ourBisFor(1) == nil)
-- 3.3.2 (user: "\"your talents\" didn't work for this warlock. It should know he is affli"): the trait system's points
do
	if not ns.talentBuilds then assert(loadfile(dir .. "/Tracker/TalentBuilds.lua"))("ForeverTrackerPlus", { tracker = ns }) end
	local oldT, oldC, oldN = env.C_Traits, env.C_ClassTalents, env.GetNumTalents
	local B, pts, asked = ns.talentBuilds.WARLOCK, {}, 0
	env.GetNumTalents = nil
	env.C_ClassTalents = { GetActiveConfigID = function() return 7 end }
	env.C_Traits = { GetNodeInfo = function(_, id) asked = asked + 1; return { ID = id, ranksPurchased = pts[id] or 0 } end }
	local function spec() api.lootTalentsForget(); return select(2, api.ourBisSpec()) end
	check("traits: no points, no spec", spec() == nil)
	pts[B.talents[17][1]] = 3; pts[B.talents[18][1]] = 2
	check("traits: the most points in the first tree: Affliction", spec() == "Affliction")
	local n = asked
	api.ourBisSpec(); api.ourBisSpec()
	check("traits: kept, not read again for each list", asked == n)
	pts[B.talents[36][1]] = 5
	check("traits: Demonology", spec() == "Demonology")
	pts[B.talents[37][1]] = 9
	check("traits: Destruction", spec() == "Destruction")
	local ok = true
	for _, c in pairs(ns.talentBuilds) do if #c.trees ~= 3 or c.trees[3] ~= #c.talents then ok = false end end
	check("traits: every class has its three trees", ok)
	api.lootTalentsForget()
	env.C_Traits, env.C_ClassTalents, env.GetNumTalents = oldT, oldC, oldN
end
-- 3.2.6 (user: "Add a dropdown in the gear finder tab for you to choose a spec."): the spec you pick wins over talents
local specs = api.ourBisSpecs()
check("specs: your class's three trees", specs[1] == "Affliction" and specs[2] == "Demonology" and specs[3] == "Destruction")
ns.db.lootSpec = "Affliction"
check("a picked spec: its lists, also with no talent points", select(2, api.ourBisSpec()) == "Affliction"
	and api.ourBisFor(1) ~= nil and api.ourPreRaidFor(1)[1] == -d.bis.WARLOCK.Affliction.head[1])
local aff = d.bis.WARLOCK.Affliction.head
check("list place under 60: the pick is best in slot, the rest alternatives", api.ourListTier(-aff[1]) == "bis"
	and api.ourListTier(aff[2]) == "alt" and api.ourListTier(999999) == nil)
ns.db.lootSpec = "Holy" -- (not a warlock spec)
check("a spec your class has not: from talents", api.ourBisSpecPicked() == nil)
ns.db.lootSpec = nil
-- 3.2.6 (user: "druids can't use daggers in off-hand"): a one-hand weapon in the off hand needs dual wield
do
	local oldInstant = env.C_Item.GetItemInfoInstant
	env.C_Item.GetItemInfoInstant = function(id)
		if id == 7001 then return id, "Weapon", "Dagger", "INVTYPE_WEAPON", 1, 2, 15 end
		if id == 7002 then return id, "Weapon", "Dagger", "INVTYPE_WEAPONOFFHAND", 1, 2, 15 end
		return oldInstant(id)
	end
	env.CanDualWield = function() return false end
	check("no dual wield: a dagger in the main hand yes, in the off hand no; an off-hand dagger never",
		api.lootUsableIn(7001, 16) and not api.lootUsableIn(7001, 17) and not api.lootUsable(7002))
	env.CanDualWield = function() return true end
	check("dual wield: a dagger in the off hand yes", api.lootUsableIn(7001, 17) and api.lootUsable(7002))
	env.CanDualWield, env.C_Item.GetItemInfoInstant = nil, oldInstant
end
-- 3.2.6 (user: "In the gear finder, only show things available to the player's faction.")
do
	local oldFac, oldRace = env.UnitFactionGroup, env.UnitRace
	env.UnitFactionGroup = function() return "Horde", "Horde" end
	env.UnitRace = function() return "Orc", "Orc", 2 end
	check("faction: the other side's PvP piece no, yours yes, a neutral item yes", api.lootItemForMe(273325) == false
		and api.lootItemForMe(273324) == true and api.lootItemForMe(5191) == true)
	-- 3.2.8 (user: "Don't show items that aren't available to the users faction."): Theramore Pauldrons (Alliance reputation)
	check("faction: an item of the other side's reputation (Theramore Expeditionary Force) no", api.lootRepSide(271956) == "Alliance"
		and api.lootItemForMe(271956) == false)
	local oldVC = api.vendorCost
	api.vendorCost = function(id) if id == 8805 then return { st = 8, rep = "Darkspear Raiders" } end return oldVC(id) end
	check("faction: an item of your side's reputation yes", api.lootItemForMe(8805) == true)
	-- 3.2.8 (user: "The gearfinder should show me "Raider Gloves" as BiS they're the horde equivalent to the BIS "Theramore
	-- Gloves"" / "Apply this same concept for other classes" / "and vice versa")
	check("faction: Theramore Gloves become Raider Gloves for the Horde", api.lootForMySide(271948) == 272099
		and api.lootFactionTwin(272099) == 271948)
	check("faction: a PvP set piece becomes the other side's (Horde warlock chest to Alliance and back)",
		api.lootFactionTwin(272548) ~= nil and api.lootFactionTwin(api.lootFactionTwin(272548)) == 272548)
	check("faction: reputations by name (Stormwind Alliance, Argent Dawn both)", api.lootRepSideByName("Stormwind") == "Alliance"
		and api.lootRepSideByName("Argent Dawn") == nil)
	api.vendorCost = oldVC
	-- 3.3.3 (user: "a horde player shouldn't see anything that is alliance only. Such as their quest rewards ... and vice
	-- versa"): our stored list (ItemSources.lua), with no Questie database: 60 Layered Tunic (an Alliance quest reward),
	-- 6505 Crescent Staff (a Horde quest reward)
	check("faction from our own list: an Alliance quest reward no, a Horde one yes", api.lootStoredSide(60) == "Alliance"
		and api.lootItemForMe(60) == false and api.lootStoredSide(6505) == "Horde" and api.lootItemForMe(6505) == true)
	local Q = { Item = { [8801] = { questRewards = { 1 } }, [8802] = { questRewards = { 1, 2 } }, [8803] = { vendors = { 10 } } },
		Quest = { [1] = { requiredRaces = 77 }, [2] = { requiredRaces = 0 } }, Npc = { [10] = { friendlyToFaction = "A" } } }
	api.questieOn = function() return true end
	api.questieGet = function(kind, id, field) return Q[kind] and Q[kind][id] and Q[kind][id][field] end
	check("faction from Questie: an Alliance-race quest reward no, one any race can get yes, an Alliance vendor's no",
		api.lootItemForMe(8801) == false and api.lootItemForMe(8802) == true and api.lootItemForMe(8803) == false)
	-- (user: "Why is a fourth line missing from our bis tooltip that should show Blackhand Breadth")
	Q.Item[8804] = { questRewards = { 3, 4 } }
	Q.Quest[3], Q.Quest[4] = { requiredRaces = 77 }, { requiredRaces = 178 }
	env.UnitRace = function() return "Blood Elf", "BloodElf", 10 end
	check("a Horde quest's old race mask (178) counts for every Horde race (Blood Elf)", api.lootItemForMe(8804) == true
		and api.lootMaskSide(178) == "Horde" and api.lootMaskSide(77) == "Alliance" and api.lootMaskSide(255) == "both")
	local oldOwned = api.lootOwned
	api.lootOwned = function(id) return id == 8801 end
	check("an item you have is yours, whatever its quest says", api.lootItemForMe(8801) == true)
	api.lootOwned = oldOwned
	-- (user: "I have the Defiler's Talisman, but it's saying to get Talisman of Arathor"): the other side's item becomes
	-- yours (Talisman of Arathor 20071 <-> Defiler's Talisman 20072)
	check("faction twins: Talisman of Arathor <-> Defiler's Talisman", api.lootFactionTwin(20071) == 20072
		and api.lootFactionTwin(20072) == 20071 and api.lootFactionTwin(19312) == nil)
	check("for your side: the Horde twin; your own item stays; the other side's with no twin: none",
		api.lootForMySide(20071) == 20072 and api.lootForMySide(20072) == 20072 and api.lootForMySide(5191) == 5191)
	api.questieOn, api.questieGet = nil, nil
	env.UnitFactionGroup, env.UnitRace = oldFac, oldRace
end
-- 3.2.6 (user: "Add the sets")
local function group(col, name, side)
	for _, g in ipairs(d.collections[col] and d.collections[col].groups or {}) do
		if g.name == name and g.side == side then return g end
	end
end
local ds2 = group("dungeonSets", "Dungeon Set 2")
check("sets: Dungeon Set 2 is WoW Forever's, one set per spec, with names", ds2 and #ds2.sets == 18
	and d.sets[16671] and #d.sets[16671] == 8 and d.setNames[16671] == "Feralheart Raiment (Balance)")
check("sets: a one-class set knows its class", api.lootSetClasses[16671] == 1024 and api.lootSetClasses[2102] == 1)
check("sets: Forever Tier 1, other dungeon sets, crafted, world and Arathi Basin sets",
	#group("foreverTier", "Forever Tier 1 Sets").sets == 18 and #group("dungeonSets", "Other dungeon sets").sets == 17
	and group("craftedSets", "Leatherworking") and group("worldSets", "WoW Forever")
	and #group("pvpAB", "Sets", "Alliance").sets == 7 and #group("pvpAB", "Sets", "Horde").sets == 6)
local src = io.open(dir .. "/Tracker/LootData.lua"):read("a")
check("the data file says where it comes from (AtlasLoot, GPL)", src:find("AtlasLoot", 1, true) and src:find("GPL", 1, true))

-- the core
check("here: The Deadmines by its instance ID", api.lootHere() == "TheDeadmines")
inside = { "party", "Scarlet Monastery", 189 }
local key, _, wings = api.lootHere()
check("a place with wings: all four, the first picked", wings and #wings == 4 and key == wings[1])
api.lootNextWing()
check("a click on the card's name: the next wing", (api.lootHere()) == wings[2])
-- 3.2.6 (user: "Remove Atiesh as a boss."; "Remove Darkstone Tablet as a boss.")
do
	local function flag(key, name)
		for _, b in ipairs(d.instances[key].bosses) do if b.name == name then return b.notBoss end end
	end
	check("Atiesh and the Darkstone Tablet: no bosses (kept for their items)", flag("Stratholme", "Atiesh") == true
		and flag("UpperBlackrockSpire", "Darkstone Tablet") == true and not flag("UpperBlackrockSpire", "General Drakkisath"))
end
-- 3.2.6 (user: "When you enter Blackrock Spire, ask if it's a UBRS, LBRS or a Full Run."): the run's wing wins
inside = { "party", "Blackrock Spire", 229 }
api.dungeonRunWing = function() return "UpperBlackrockSpire" end
check("Blackrock Spire, UBRS picked for the run: Upper", (api.lootHere()) == "UpperBlackrockSpire")
api.dungeonRunWing = function() return "LowerBlackrockSpire" end
check("Blackrock Spire, LBRS picked for the run: Lower", (api.lootHere()) == "LowerBlackrockSpire")
api.dungeonRunWing = nil
inside = { "party", "Dire Maul", 429 }
api.dungeonRunWing = function() return "DireMaulNorth" end
check("Dire Maul, North picked for the run: North", (api.lootHere()) == "DireMaulNorth")
api.dungeonRunWing = nil
inside = { "party", "The Deadmines", 36 }
check("not a favourite yet", not api.lootFav(5191))
local heard = 0
api.onLootChanged(function() heard = heard + 1 end)
api.lootSetFav(5191, true)
check("a favourite: kept in the saved settings", api.lootFav(5191) and ns.db.lootFavourites[5191] == true
	and api.lootFavCount() == 1 and heard > 0)
api.lootSetFav(5191, false)
check("unstarred", not api.lootFav(5191) and api.lootFavCount() == 0)
check("a set for a Warlock (bit 256): yes", api.lootSetForMe({ c = 256 }) == true)
check("a set for a Priest only (bit 16): no", api.lootSetForMe({ c = 16 }) == false)
check("a set for anyone: yes", api.lootSetForMe({ c = 0 }) == true)
-- 3.2.6 (user: "Shadowcraft doesn't belong to druids."): a set's class from its items' "Classes:" line
-- (WoW Forever has no C_TooltipInfo and no "Classes:" line on dungeon sets: our set table)
local CLASSES = { "Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Death Knight", "Shaman", "Mage", "Warlock", "Monk", "Druid" }
env.GetClassInfo = function(i) return CLASSES[i], "", i end
env.GetNumClasses = function() return #CLASSES end
instant[16707] = { 4, 2 }
classID = 11
check("Shadowcraft (set 184): not for a Druid", api.lootSetForMe(d.sets[184], 184) == false and not api.lootUsable(16707)
	and api.lootSetForMe(d.sets[184]) == false)
check("Dungeon Set 2: Darkmantle (512) not for a Druid, Feralheart (513) yes", api.lootSetForMe(d.sets[512], 512) == false
	and api.lootSetForMe(d.sets[513], 513) == true)
classID = 4
check("Shadowcraft: for a Rogue", api.lootSetForMe(d.sets[184], 184) == true and api.lootUsable(16707))
-- 3.2.6 (user: "Yes, add both"): the game's class data first (ItemClasses.lua), with no tooltip read
local cl2919 = api.lootItemClasses(2919)
check("class data: a priest item is for priests only, known at once", ns.itemClassBits[2919] == 16 and type(cl2919) == "table"
	and cl2919[5] == true and not cl2919[11])
classID = 9
local info = api.lootItemInfo(5191)
check("item info: name, link, quality, icon", info and info.name == "Item 5191" and info.quality == 4 and info.icon == "icon5191")
check("owned items counted", api.lootOwned(5191) and not api.lootOwned(5192))
-- 3.2.10 (user: "Add all three"): where an owned item is
do
	local oldCount, oldWear = env.C_Item.GetItemCount, api.gearWearing
	local bags, bank = { [71] = 1 }, { [72] = 1 }
	env.C_Item.GetItemCount = function(id, withBank) return (bags[id] or 0) + (withBank and bank[id] or 0) end
	api.gearWearing = function(id) return id == 70 end
	bags[70] = 1
	check("where an item is: worn, bags, bank, none", api.lootOwnedWhere(70) == "worn" and api.lootOwnedWhere(71) == "bags"
		and api.lootOwnedWhere(72) == "bank" and api.lootOwnedWhere(73) == nil)
	local red, grey
	local tex = { SetDesaturated = function(_, v) grey = v end, SetVertexColor = function(_, r, g) red = r == 1 and g < 0.5 end }
	api.lootPaintOwned(tex, 72)
	local bankRed = red and grey
	api.lootPaintOwned(tex, 71)
	check("the check is red for the bank, its own green for the bags", bankRed == true and red == false and grey == false)
	env.C_Item.GetItemCount, api.gearWearing = oldCount, oldWear
end
do
	local king
	for _, b in ipairs(ns.lootData.instances.MountHyjal.bosses) do if b.name == "The Wild King" then king = b end end
	local has = false
	for _, id in ipairs(king and king.items or {}) do if id == 278488 then has = true end end
	check("The Wild King drops item 278488", has)
	-- 3.3.2: AtlasLoot v1.6.8
	local function drops(key, name, want)
		for _, b in ipairs(ns.lootData.instances[key].bosses) do
			if b.name == name then for _, id in ipairs(b.items or {}) do if id == want then return true end end end
		end
		return false
	end
	check("Corrupted Shards on the first five Barrow Deeps bosses", drops("BarrowDeepsRaid", "Chillhowl", 277172)
		and drops("BarrowDeepsRaid", "Khalith the Dreadspinner", 277174) and drops("BarrowDeepsRaid", "Elder Tangleclaw", 277175)
		and drops("BarrowDeepsRaid", "Well of Sorrow", 277178) and drops("BarrowDeepsRaid", "Amethrax", 277179))
	-- 3.3.3: raid drops that AtlasLoot does not have or lists with no boss
	check("raid recipes on the raids' trash", drops("BarrowDeepsRaid", "Trash", 279314) and drops("MountHyjal", "Trash", 279315))
	do -- 3.3.13 (user): Mount Hyjal's boss order
		local names = {}
		for _, b in ipairs(ns.lootData.instances.MountHyjal.bosses) do names[#names + 1] = b.name end
		check("Mount Hyjal's boss order", table.concat(names, ", ", 1, 13) == "Bandalar, Ancient of Decay, Time-Lost Battalion, "
			.. "Sylvestris Dusksong, Old Gloomlurker, Gharalis the Abyssal, Kathris the Haunted, Anara Chillwind, Elder Minderel, "
			.. "Tracker Stillwind, Council of Thorns, Nythus the Dreambound, The Wild King")
	end
	check("Wild God's Blessing on The Wild King", drops("MountHyjal", "The Wild King", 291869) and drops("MountHyjal", "The Wild King", 280603))
	check("a drop with a boss now is not under \"Boss not known yet\"", drops("MountHyjal", "Elder Minderel", 278544)
		and not drops("MountHyjal", "Boss not known yet", 278544) and drops("BarrowDeepsRaid", "Umbrinoth", 278948)
		and drops("MountHyjal", "Nythus the Dreambound", 278452))
	check("3.3.6: Umbrinoth's two newest drops", drops("BarrowDeepsRaid", "Umbrinoth", 278685) and drops("BarrowDeepsRaid", "Umbrinoth", 278915)
		and not drops("BarrowDeepsRaid", "Boss not known yet", 278915))
	do
		local mount = 0
		for _, f in ipairs(ns.lootData.factions) do
			for _, g in ipairs(f.key == "TheWatchers" and f.groups or {}) do
				for _, id in ipairs(g.items) do if id == 280579 and g.standing == 8 then mount = mount + 1 end end
			end
		end
		check("3.3.6: The Watchers sell the Shadowsong Prowler at Exalted, listed once", mount == 1)
	end
	do
		local twice
		for _, key in ipairs({ "MountHyjal", "BarrowDeepsRaid" }) do
			for _, b in ipairs(ns.lootData.instances[key].bosses) do
				local seen = {}
				for _, id in ipairs(b.items or {}) do if seen[id] then twice = id end seen[id] = true end
				-- (26 Dec: every drop of both raids has its boss)
				check(key .. ": no list of drops with no known boss", b.name ~= "Boss not known yet")
			end
		end
		check("no raid drop twice on one boss", not twice)
	end
	check("Onyxia's new drops", drops("OnyxiasLairNew", "Onyxia", 17067) and drops("OnyxiasLairNew", "Onyxia", 228162)
		and drops("OnyxiasLairNew", "Onyxia", 228165))
end
local vc
for _, b in ipairs(dm.bosses) do if b.name:find("VanCleef") or b.name:find("Van Cleef") then vc = b end end
check("a boss found by its NPC ID", vc and api.lootBossByNpc(vc.npc) == vc)
inside = { "party", "Blackrock Spire", 229 }
local jed = api.lootBossByNpc(10509)
check("Blackrock Spire: Jed Runewatcher (UBRS) found while the card shows LBRS", jed and jed.name == "Jed Runewatcher"
	and api.lootHere() == "LowerBlackrockSpire")
inside = { "party", "The Deadmines", 36 }
local nb, keys, trash, seven = {}, 0, 0, false
for _, e in pairs(d.instances) do for _, b in ipairs(e.bosses) do
	if b.name == "Keys" and b.notBoss then keys = keys + 1 end
	if b.name == "Trash" and not b.notBoss then trash = trash + 1 end
	if b.name == "Conspicuous Urn" or b.name == "Baelog's Chest" then nb[#nb + 1] = b.notBoss end
	if b.name == "Chest of The Seven" and not b.notBoss then seven = true end
end end
check("Keys, chests and urns: not bosses; Trash stays", keys >= 5 and trash >= 5 and #nb == 2 and nb[1] and nb[2]
	and seven)
local henry
for _, b in ipairs(d.instances.RazorfenDowns.bosses) do if b.npc == 8696 then henry = b end end
check("Henry Stern: kept for his items, marked not a boss", henry and henry.notBoss == true and #henry.items > 0)

-- the window
-- (user: "Remove our loot journal. Keep the gear finder portion section."): the window is the Gear Finder only
check("/ftp gear", slash ~= nil)
api.openLootWindow("TheDeadmines")
local win = named.ForeverTrackerPlusLootWindow
check("the window opens on the Gear Finder, whatever the old journal key", win and win.shown
	and api.lootWindowState().tab == "gear" and api.lootWindowState().home)
local t = texts()
check("no loot journal: no dungeon list, no tabs strip", not t:find("Dungeons", 1, true) and not t:find("Item Sets", 1, true))
check("short coins: 45s 10c, 8c, 3g", api.lootShortCoins(4510) == "45s 10c" and api.lootShortCoins(8) == "8c"
	and api.lootShortCoins(30000) == "3g")
-- 3.2.6 (user: "Gear finder + history"; "The gear finder should source upgrades from our bis lists, then our bis
-- alternative lists; not stat weights."): the slot's best in slot, then its alternatives, in list order
local gid, gid2
for _, it in ipairs(vc.items) do
	if type(it) == "number" then if not gid then gid = it elseif not gid2 and it ~= gid then gid2 = it end end
end
local LIST = {}
local worn = {}
api.gearListFor = function(slot) return LIST[slot] or {}, LIST[slot] and "pre-raid list" or nil end
api.gearWhere = function(id) return worn[id] and "You wear it" or ("Boss of " .. id) end
api.gearWearing = function(id) return worn[id] == true end
api.itemUpgradeGain = function() return 0 end -- (only the green arrows use it)
local oldLevel = level
level = 60 -- (the test items need level 55)
LIST[5] = { { id = gid, tier = "bis" }, { id = gid2, tier = "alt" } }
api.openLootWindow("gearfinder")
win.sub.pick({ index = 5 }) -- Chest
api.lootWindowRefresh()
local gt = texts()
local bisAt, altAt = gt:find("Best in slot for your spec", 1, true), gt:find("Alternatives", 1, true)
check("Gear finder: best in slot, then the alternatives, from our lists, with where they come from", bisAt and altAt
	and bisAt < altAt and gt:find("Boss of " .. gid, 1, true) and gt:find("Boss of " .. gid2, 1, true) ~= nil)
check("Gear finder: kept (not made again on each redraw)", (function()
	local calls = 0
	local old = api.gearListFor
	api.gearListFor = function(...) calls = calls + 1; return old(...) end
	api.lootWindowRefresh()
	api.gearListFor = old
	return calls == 0
end)())
-- (3.2.10, user: "Items you own should continue to show in the list, just with a completion marker.")
local ownedNow = {}
local realOwned = api.lootOwned
api.lootOwned = function(id) return ownedNow[id] == true end
ownedNow[gid] = true; api.lootGearForget(); api.lootWindowRefresh()
gt = texts()
check("Gear finder: an item you own (bags or bank) stays in the list, with the other one", gt:find("Boss of " .. gid, 1, true) ~= nil
	and gt:find("Boss of " .. gid2, 1, true) ~= nil)
ownedNow[gid] = nil; api.lootGearForget()
LIST[5] = { { id = gid2, tier = "alt" } }
api.lootGearForget()
api.lootWindowRefresh()
gt = texts()
check("Gear finder: no best in slot: the alternatives alone", not gt:find("Best in slot for your spec", 1, true)
	and gt:find("Alternatives", 1, true) ~= nil)
LIST[5] = nil
api.lootGearForget()
api.lootWindowRefresh()
check("Gear finder: no list: says so", texts():find("No list for this slot", 1, true) ~= nil)
-- 3.2.6 (user: "Our gear finder tab should resemble a character sheet page.")
LIST[5] = { { id = gid, tier = "bis" }, { id = gid2, tier = "alt" } }
api.lootPickTab("gear")
local sh = rawget(win, "sheet")
gt = texts()
check("gear sheet: the Gear Finder tab's home page is the character sheet", sh and sh.shown and not win.grid.shown
	and api.lootWindowState().home)
check("gear sheet: 16 slots and ranged, the chest's best in slot with its dungeon", #sh.cells == 16 and sh.cells[5].key == "chest"
	and sh.cells[5].item and sh.cells[5].item.id == gid and sh.cells[5].item.tier == "bis"
	and tostring(sh.cells[5].sub.text):find(sh.cells[5].item.boss, 1, true) ~= nil and sh.cells[5].check.shown == false
	and sh.cells[5].pic.alpha == 1)
-- (3.3.4: the dungeon and the rank word are in the slot's tooltip)
do
	local lines, old = {}, env.GameTooltip.AddLine
	env.GameTooltip.AddLine = function(_, t) lines[#lines + 1] = tostring(t) end
	sh.cells[5].scripts.OnEnter(sh.cells[5])
	env.GameTooltip.AddLine = old
	local all = table.concat(lines, "\n")
	check("gear sheet: the slot's tooltip has its boss, dungeon and rank", all:find(sh.cells[5].item.instName, 1, true) and all:find("Best in slot", 1, true) ~= nil)
end
check("gear sheet: the other slots say nothing better; the ranged slot is there", gt:find("Nothing better on our lists", 1, true)
	and sh.ranged.key == "ranged" and sh.cells[13].key == "finger" and sh.cells[14].key == "finger" ~= nil)
check("gear sheet: suggested dungeon with its list items", gt:find("Suggested dungeon", 1, true)
	and tostring(sh.side.count.text):find("1 list item", 1, true) and sh.side.tile.key ~= nil
	and sh.side.rows[1].shown and sh.side.rows[1].name.text == sh.cells[5].item.boss and sh.side.rows[1].items[1].id == gid)
-- 3.3.4 (user's concept picture): a boss under the mouse lights up the slots his items go in
do
	local r = sh.side.rows[1]
	check("boss trail: nothing lit before", not sh.cells[5].lit and not sh.cells[1].lit)
	r.scripts.OnEnter(r)
	check("boss trail: the boss lights the chest, only the chest", sh.cells[5].lit and sh.cells[5].glow.shown and not sh.cells[1].lit
		and not sh.cells[6].lit)
	r.scripts.OnLeave(r)
	check("boss trail: dark again when the mouse leaves", not sh.cells[5].lit and not sh.cells[5].glow.shown)
end
-- the bosses in the dungeon's own order, items of one boss together, what is no boss last
do
	local bs = {}
	for _, b in ipairs(dm.bosses) do if not api.lootNotBoss(b) then bs[#bs + 1] = b end end
	local tr = api.lootBossTrail("TheDeadmines", { { "Head", "bis", 1, nil, 5, "head", bs[4].name }, { "Neck", "alt", 2, nil, nil, "neck", bs[1].name },
		{ "Back", "alt", 3, nil, nil, "back", "Trash" }, { "Feet", "alt", 4, nil, 7, "feet", bs[4].name }, { "Legs", "alt", 5, nil, nil, "legs" } })
	check("boss trail: in the dungeon's order", tr[1].name == bs[1].name and tr[2].name == bs[4].name and #tr >= 3)
	check("boss trail: both items under their boss, two bosses between", #tr[2].items == 2 and tr[2].gap == 2 and tr[1].gap == 0)
	check("boss trail: an item with no known boss is last and says so", tr[#tr].name == "Boss not known" and tr[#tr].other)
end
-- 3.3.3: "Export to WoWSims" at level 60: the guide's enchant as its enchant ID, the suffix as its bonus ID
do
	local oe, op, os, oi, ob = api.bisGuideEnchants, api.enchantPick, ns.simEnchants, env.GetInventoryItemLink, ns.bisSuffixBonus
	local osx = api.ourBisSuffix
	ns.simEnchants = { [-999999] = 8719 }
	ns.bisSuffixBonus = { ["of Test"] = 77 }
	api.ourBisSuffix = function(id) return id == gid and "of Test" or nil end
	api.bisGuideEnchants = function(k) return k == "chest" and { { -999999, "Best" } } or nil end
	api.enchantPick = function() return nil end
	env.GetInventoryItemLink = function(_, inv) return inv == 1 and "|cnIQ4:|Hitem:5191:904:0:0|h[Thing]|h|r" or nil end
	api.lootGearForget()
	local items, count = api.sheetExportItems()
	local x = items[5]
	check("export at 60: the chest's item, its enchant and its suffix", x and x.id == gid and x.enchant == 8719
		and x.link == ("item:%d:8719:::::77"):format(gid))
	check("export at 60: an empty place sends what you wear", count == 2 and items[1] and items[1].id == 5191
		and items[1].link:find("item:5191:904", 1, true) ~= nil)
	api.bisGuideEnchants, api.enchantPick, ns.simEnchants, env.GetInventoryItemLink, ns.bisSuffixBonus, api.ourBisSuffix = oe, op, os, oi, ob, osx
	api.lootGearForget()
end
-- you wear the best in slot: nothing under it on the list is better
worn[gid] = true; api.lootGearForget()
api.lootPickTab("gear")
-- (3.2.8 user: "For slots with "Nothing better on our lists", instead show the BIS item, with a green checkmark ...
-- "BiS Collected" in green."): the best in slot you have shows, collected, with the check; nothing under it
local it = rawget(sh.cells[5], "item")
-- (3.3.4: it steps back: the check, "You wear it" and a dim picture; "BiS Collected" is in its tooltip)
check("gear sheet: you wear the best in slot: it shows as collected, with the check, dimmed",
	it and it.id == gid and it.collected and sh.cells[5].check.shown ~= false
	and tostring(sh.cells[5].sub.text):find("You wear it", 1, true) ~= nil and sh.cells[5].pic.alpha < 0.8)
worn[gid] = nil
ownedNow[gid] = true; api.lootGearForget()
api.lootPickTab("gear")
it = rawget(sh.cells[5], "item")
check("gear sheet: the best in slot in your bags: collected, nothing under it", it and it.id == gid and it.collected)
ownedNow[gid] = nil; api.lootGearForget()
-- you wear the alternative: the best in slot still shows
worn[gid2] = true; api.lootGearForget()
api.lootPickTab("gear")
check("gear sheet: you wear an alternative: the best in slot shows", sh.cells[5].item and sh.cells[5].item.id == gid)
worn[gid2] = nil
-- 3.2.10 (user: "the suggestion area can use 30% room. Our gear finder character pane can use 70%."; "The + inside the
-- enchant box looks ugly and not centered"; "only the idol is clickable"): the sheet is 70%, the plus is drawn, and
-- every slot sits above your character (it took the clicks)
local roomW = ((sh.w or 0) >= 300 and sh.w or (win.w - 22)) - 10
check("gear sheet: 70% of the room, two columns with room between them for your character",
	sh.main.w and math.abs(sh.main.w - math.floor(roomW * 0.7)) <= 1 and sh.cells[1].w and sh.cells[1].w * 2 < sh.main.w - 150)
local mLevel = sh.model and sh.model:GetFrameLevel() or 1
local above = true
for _, c in ipairs(sh.cells) do if c:GetFrameLevel() <= mLevel then above = false end end
check("gear sheet: every slot (and the idol) is above your character", above and sh.ranged:GetFrameLevel() > mLevel)
check("gear sheet: the enchant button's plus is drawn, not a font's +", sh.cells[1].ench and sh.cells[1].ench.plus
	and sh.cells[1].ench.plus.kind ~= "text")
-- 3.2.10 (user: the header): the sheet's line in the title bar, no "Gear Finder" path or title under it, no "Lists for",
-- "Find items by stats >" in the search box's place
local function anyCrumb() for _, c in ipairs(win.crumbs) do if c.shown then return true end end return false end
check("gear sheet header: its line in the footer (after to do & buy), no path, no sheet title, no Lists for, the stats link, no search box",
	tostring(win.footer.text):find("Click a slot", 1, true) and not anyCrumb()
	and not texts():find("Lists for:", 1, true) and select(2, texts():gsub("Gear Finder", "")) == 1
	and win.statsLink.shown ~= false and win.search.shown == false)
-- 3.2.10 (user: "Move \"Find items by stats >\" to the right side in the hint line box", "Center the range weapon/idol
-- slot", the PvP and reputation switches, "use the space better")
check("gear sheet: the stats link in the footer, the idol slot with the weapons under your character, the PvP and reputation dials shown",
	win.statsLink:GetPoint(1) == "BOTTOMRIGHT" and select(2, sh.ranged:GetPoint(1)) == sh.strip and select(2, sh.cells[7]:GetPoint(1)) == sh.strip and win.showPvp.shown ~= false
	and win.showRep.shown ~= false and (function() local t = { sh.main:GetPoint(1) }; return t[#t] == 0 end)())
do
	ns.pvpCosts = ns.pvpCosts or {}
	local had = ns.pvpCosts[424242]
	ns.pvpCosts[424242] = { h = 100, r = 3, st = 8, rep = "Stormpike Guard" }
	if api.lootKindsReset then api.lootKindsReset() end
	check("item kinds: an honor item is PvP; one with a standing needs a reputation; a plain item neither",
		api.lootItemPvp(424242) and api.lootItemNeedsRep(424242) and not api.lootItemPvp(1) and not api.lootItemNeedsRep(1))
	ns.pvpCosts[424242] = had
	api.lootKindsReset()
end
sh.cells[5].scripts.OnClick(sh.cells[5])
local st = api.lootWindowState()
-- 3.2.10 (user: "clicking an item opens a list beside seamlessly"): the list opens beside the sheet
check("gear sheet: a slot click opens its Gear finder list beside the sheet", st.home and st.nav == "gearfinder"
	and st.sub == 5 and sh.shown and win.items.shown and sh.listHead.shown and not sh.side.shown
	and sh.cells[5].glow.shown ~= false and api.lootSheetPick() ~= nil)
-- 3.3.4 (user's concept picture): the slots fold to pictures; the best item has the big card, the others a step each
check("slot list: the sheet folds to its pictures", sh.main.w == 250 and not sh.cells[5].name.shown and not sh.cells[1].sub.shown)
check("slot list: the best item is on the big card, not in the rows again", sh.hero.shown and sh.hero.id == gid and sh.hero.tag.text == "BiS"
	and win.items.trail[1].id == gid2 and win.items.trail[1].shown and not (win.items.trail[2] and win.items.trail[2].shown))
check("slot list: the rank word is a step beside its first item", win.items.trail[1].word.shown and win.items.trail[1].word.text == "Alternative")
do
	local was = LIST[5]
	local ids = {}
	for _, i in ipairs(vc.items) do if type(i) == "number" and i ~= gid and i ~= gid2 and #ids < 2 then ids[#ids + 1] = i end end
	LIST[5] = { was[1], was[2], { id = ids[1], tier = "alt" }, { id = ids[2] or 5191, tier = "alt" } }
	local oldRank = api.ourBisRank
	api.ourBisRank = function(id) return id == gid and "BiS" or id == ids[2] and "Good" or "Great" end
	api.lootGearForget(); api.lootWindowRefresh()
	local tr = win.items.trail
	check("slot list: one step word per rank, not one per item", tr[1].word.text == "Great" and tr[1].word.shown and not tr[2].word.shown
		and tr[3].word.shown and tr[3].word.text == "Good")
	local oldFav = api.lootFav(gid)
	sh.hero.star.scripts.OnClick(sh.hero.star)
	check("slot list: the card's star makes it a favourite", api.lootFav(gid) ~= oldFav)
	sh.hero.star.scripts.OnClick(sh.hero.star)
	local oldVC, oldAP, oldS = api.vendorCost, api.auctionPrice, api.lootSources
	api.lootSources = function() return nil end
	api.vendorCost = function() return { m = 120000, st = 8, rep = "Test Riders" } end
	api.auctionPrice = function() return 50000 end
	api.lootGearForget(); api.lootWindowRefresh()
	check("slot list: a gold price on the right", tostring(tr[1].val.text):find("12 gold", 1, true) ~= nil
		and tostring(tr[1].kind.text):find("AH 5g", 1, true) ~= nil)
	api.vendorCost = function() return nil end
	api.lootWindowRefresh()
	check("slot list: no vendor: the auction price on the right, not twice", tr[1].val.text == "AH 5g" and not tostring(tr[1].kind.text):find("AH", 1, true))
	api.vendorCost, api.auctionPrice, api.lootSources = oldVC, oldAP, oldS
	api.ourBisRank = oldRank
	LIST[5] = was
	api.lootGearForget(); api.lootWindowRefresh()
end
-- 3.3.4 (user: "Let the player select gear to show instead within the list. Let the player select enchants.")
do
	local row = win.items.trail[1]
	check("picks: a row of the list can be picked, the shown item cannot", row.id == gid2 and win.items.trail[1].scripts.OnClick ~= nil)
	sh.hero.scripts.OnClick(sh.hero, "LeftButton")
	check("picks: a click on the item shown changes nothing", api.gearPick("chest") == nil)
	row.scripts.OnClick(row, "LeftButton")
	check("picks: a click shows the item on the sheet", api.gearPick("chest") == gid2 and sh.cells[5].item.id == gid2 and sh.cells[5].item.picked)
	check("picks: it has the card, \"Your pick\"; the old one is in the list again", sh.hero.id == gid2 and sh.hero.tag.text == "Your pick" and win.items.trail[1].id == gid)
	check("picks: back to automatic shows", sh.listHead.auto.shown and not sh.listHead.hands.shown)
	local res = api.lootGearSheet()
	local old, new = false, false
	for _, p in ipairs(res.dungeons) do for _, r in ipairs(p.list) do
		if r[3] == gid then old = true elseif r[3] == gid2 then new = true end
	end end
	check("picks: the dungeons count the picked item, not the old one", not old and (new or not (api.lootSources(gid2) or {})[1]))
	api.lootGearForget(); api.lootWindowRefresh()
	check("picks: kept when the sheet is made again", sh.cells[5].item.id == gid2)
	level = level - 1
	check("picks: your sheet at another level mode has its own", api.gearPick("chest") == nil)
	level = level + 1
	sh.hero.scripts.OnClick(sh.hero, "LeftButton")
	check("picks: a click on your pick: automatic again", api.gearPick("chest") == nil and sh.cells[5].item.id == gid and sh.hero.id == gid and not sh.listHead.auto.shown)
	row = win.items.trail[1]
	row.scripts.OnClick(row, "LeftButton")
	sh.listHead.auto.scripts.OnClick(sh.listHead.auto)
	check("picks: the button does the same", api.gearPick("chest") == nil and sh.cells[5].item.id == gid)
	-- the hands and the fingers
	instant[7001], instant[7002], instant[7003] = { 2, 8, "INVTYPE_2HWEAPON" }, { 4, 0, "INVTYPE_HOLDABLE" }, { 4, 0, "INVTYPE_FINGER" }
	api.gearPickSet("offhand", 1, 7002)
	check("picks: an off hand means a one-hand weapon", api.gearPickHand() == "one")
	api.gearPickSet("mainhand", 1, 7001)
	local r2 = api.lootGearSheet()
	check("picks: a two-hand weapon leaves no off hand", api.gearPick("offhand") == nil and r2.unused and r2.unused.offhand and r2.slots.mainhand[1].id == 7001)
	api.gearPickSet("offhand", 1, 7002)
	check("picks: an off hand puts the two-hand weapon away", api.gearPick("mainhand") == nil and api.lootGearSheet().slots.offhand[1].id == 7002)
	api.gearPickSet("finger", 1, 7003); api.gearPickSet("finger", 2, 7003)
	check("picks: one ring on one finger", api.gearPick("finger", 1) == nil and api.gearPick("finger", 2) == 7003)
	-- the enchants
	local chest = sh.cells[5]
	env.GetInventoryItemID = function() return nil end
	chest.ench.scripts.OnClick(chest.ench)
	local rows = {}
	for _, r in ipairs(win.items.trail) do if r.shown and type(r.enchant) == "table" then rows[#rows + 1] = r end end
	check("picks: the enchant list has a choice", #rows >= 2)
	local want = rows[2].enchant
	rows[2].scripts.OnClick(rows[2], "LeftButton")
	local first = win.items.trail[1]
	check("picks: the enchant you click is first, \"Your pick\"", first.enchant == want and first.word.text == "Your pick" and sh.listHead.auto.shown)
	check("picks: the slot's gem knows it", chest.ench.pickName == want.n and chest.ench.own)
	check("picks: the export has it", want.e ~= nil and api.sheetExportItems()[5].enchant == want.e)
	first.scripts.OnClick(first, "LeftButton")
	check("picks: a click again: the automatic enchant", api.gearEnchPick("chest") == nil)
	env.GetInventoryItemID = nil
	api.gearPickClear()
	check("picks: all cleared", api.gearPick("offhand") == nil and api.gearPick("finger", 2) == nil)
	chest.ench.scripts.OnClick(chest.ench)
	chest.scripts.OnClick(chest)
	api.lootGearForget(); api.lootWindowRefresh()
end
sh.cells[5].scripts.OnClick(sh.cells[5])
check("gear sheet: a second click closes the list: the suggested dungeon shows again", api.lootSheetPick() == nil
	and sh.side.shown ~= false and not win.items.shown and sh.cells[5].name.shown and sh.main.w > 460)
sh.cells[5].scripts.OnClick(sh.cells[5])
-- 3.3.6 (user: "Add a way to back out of this screen, back to the full view")
check("slot list: a Back button before the slot's name", sh.listHead.close.text.text == "< Back" and sh.listHead.close.points[1][1] == "LEFT")
sh.listHead.close.scripts.OnClick(sh.listHead.close)
check("slot list: Back: the whole sheet again", api.lootSheetPick() == nil and not sh.listHead.shown and sh.side.shown ~= false
	and not win.items.shown and sh.cells[5].name.shown and sh.main.w > 460)
sh.cells[5].scripts.OnClick(sh.cells[5])
api.lootPickTab("instances")
check("gear sheet: another tab puts the item column back", win.items:GetParent() ~= sh.right)
api.lootPickTab("gear")
api.gearListFor, api.gearWhere, api.gearWearing = nil, nil, nil
api.lootOwned = realOwned
level = oldLevel
-- the search of every dungeon, raid and collection (still behind the Gear Finder's search box)
local hits, total = api.lootSearchAll("item 5191")
check("search every dungeon: every source counted", total >= 1 and #hits >= 1 and hits[1].groups[1].items[1].id == 5191)
check("search every dungeon: 1 letter is not searched", select(2, api.lootSearchAll("i")) == 0)
check("a resize grip in the corner", win.grip ~= nil and win.grip.scripts and win.grip.scripts.OnMouseDown ~= nil)
check("a key binding: Open the Gear Finder", _G["BINDING_NAME_CLICK ForeverTrackerPlusLootKey:LeftButton"] == "Open the Gear Finder"
	or (rawget(_G, "BINDING_NAME_CLICK ForeverTrackerPlusLootKey:LeftButton") == nil
		and io.open(dir .. "/Bindings.xml"):read("a"):find("ForeverTrackerPlusLootKey", 1, true) ~= nil))
check("the title says Gear Finder", io.open(dir .. "/Tracker/LootWindow.lua"):read("a"):find('win.title:SetText("Gear Finder")', 1, true) ~= nil)
check("no journal code left: no tiles, no Reals or PvP pages", not io.open(dir .. "/Tracker/LootWindow.lua"):read("a"):find("local function drawGrid", 1, true)
	and api.lootRealsGroups == nil and api.lootPvpGroups == nil and api.openLootJournalHome == nil)
api.openLootWindow("gearfinder")
local function rightOf(b) local p = b.points[#b.points]; return p and p[1] == "RIGHT" and p[2] end
check("the dropdowns sit in the title bar: Class, Spec, Level, Slot, Sort", rightOf(win.class) == win.spec
	and rightOf(win.spec) == win.level and rightOf(win.level) == win.slot and rightOf(win.slot) == win.sort
	and (rightOf(win.sort) == win or rightOf(win.sort) == win.reverse))
check("the guides stand side by side, one lit; <NYI> stays on the one with no set", #win.source.list == 3 and (function()
	local on = 0
	for _, b in ipairs(win.source.list) do if b.on then on = on + 1 end end
	return on == 1
end)())
do
	local old, first = ns.db.gearBisSource, nil
	for _, b in ipairs(win.source.list) do if not b.on then first = first or b end end
	first.scripts.OnClick(first)
	check("a click on another guide: its lists", api.bisGuideSource() == first.value and first.on)
	ns.db.gearBisSource = old
	api.lootWindowRefresh()
end
local tp = win.title.points[#win.title.points]
check("the title ends before the dropdowns", tp[1] == "RIGHT" and tp[2] == win.class)
slash()
check("/ftp gear again: closed", not win.shown)
-- 3.2.6 (user: "Add /gf as a command to open gearfinder"): /gf, unless another addon has it
env.SlashCmdList = {}
check("/gf: added", api.gfAddCommand() == true and env.SLASH_FTPGEARFINDER1 == "/gf")
env.SlashCmdList.FTPGEARFINDER()
check("/gf opens the Gear Finder", win.shown)
env.SlashCmdList.FTPGEARFINDER()
check("/gf again: closed", not win.shown)
env.SLASH_FTPGEARFINDER1, env.SLASH_OTHERGF1 = nil, "/GF"
check("another addon has /gf: we leave it", api.gfAddCommand() == false and env.SLASH_FTPGEARFINDER1 == nil)
env.SLASH_OTHERGF1 = nil
-- 3.3.3 (user: "/gf doesn't open the gearfinder, it opens my guild panel?"): the game's own /gf (guild finder) gives way
env.SLASH_GUILDFINDER1, env.SLASH_GUILDFINDER2, env.SLASH_GUILDFINDER3, env.SLASH_GUILDFINDER4 = "/guildfinder", "/guildfinder", "/gf", "/gf"
check("the game's /gf: we take it", api.gfAddCommand() == true and env.SLASH_FTPGEARFINDER1 == "/gf")
check("no /gf left for the guild finder, /guildfinder stays", env.SLASH_GUILDFINDER1 == "/guildfinder"
	and env.SLASH_GUILDFINDER3 == "/guildfinder" and env.SLASH_GUILDFINDER4 == "/guildfinder")
env.SLASH_FTPGEARFINDER1, env.SLASH_GUILDFINDER1, env.SLASH_GUILDFINDER2, env.SLASH_GUILDFINDER3, env.SLASH_GUILDFINDER4 = nil, nil, nil, nil, nil
env.SlashCmdList = nil

-- 3.2.6: what your class can use (LootExtras.lua; the loot window's "My class")
check("a Warlock: cloth yes, plate no", api.lootUsable(5191) and not api.lootUsable(9001))
check("a cloak, a ring, not gear: always", api.lootUsable(9002) and api.lootUsable(9007) and api.lootUsable(9009))
check("a Warlock: a wand yes, a two-handed sword no", api.lootUsable(9004) and not api.lootUsable(9003))
check("a Warlock: no shield", not api.lootUsable(9008))
classID = 1
check("a Warrior at level 30: mail, not plate yet", api.lootUsable(9006) and not api.lootUsable(9001)
	and not api.lootUsable(5191))
level = 40
check("a Warrior at level 40: plate, not mail any more; a shield and a two-handed sword",
	api.lootUsable(9001) and not api.lootUsable(9006) and api.lootUsable(9008) and api.lootUsable(9003))
instant[16707] = { 4, 2 }
classID = 11
check("a Druid: leather", api.lootUsable(9005) and not api.lootUsable(9001))
classID = 9
-- 3.2.6 (user: "Remove class only dial."): no dial; only what your class can use, always
check("no Class only dial; the class filter is always on", rawget(named.ForeverTrackerPlusLootWindow, "classes") == nil
	and ns.db.lootAllClasses == nil)

-- "Drops from" on item tooltips
local vcItem = vc.items[1]
local src = api.lootSources(vcItem)
check("an item's sources: its boss and dungeon", src and src[1].boss == vc.name and src[1].inst == "The Deadmines")
local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end }
api.lootAddSourceLines(tip, vcItem)
check("the tooltip line: Drops from the boss (the dungeon)", lines[1] and lines[1]:find("Drops from:", 1, true)
	and lines[1]:find(vc.name, 1, true) and lines[1]:find("(The Deadmines)", 1, true))
lines = {}
api.lootAddSourceLines(tip, d.collections.reals.groups[1].items[1][1])
check("a Reals item: its cost at the vendor", lines[1] and lines[1]:find("Tarnished Undermine Reals:|r 125", 1, true))
lines = {}
api.lootAddSourceLines(tip, 1)
check("an item from nowhere: no line", #lines == 0)
ns.db.lootTooltip = false
api.lootAddSourceLines(tip, vcItem)
check("switched off: no line", #lines == 0)
ns.db.lootTooltip = nil
-- 3.2.6 (user: "Put the Drops from line at the very bottom of the tooltip, with a divider above it.")
lines = {}
api.lootAddSourceLines(tip, vcItem, true)
check("with a divider: a thin line above Drops from", lines[1] and lines[1]:find("WHITE8X8", 1, true)
	and lines[2] and lines[2]:find("Drops from:", 1, true) ~= nil)
lines = {}
api.lootAddSourceLines(tip, 1, true)
check("no source: no divider either", #lines == 0)
-- (user: "Move the Costs: line to where the Drops from: is")
do
	local oldP, oldS = ns.pvpCosts, api.vendorCostShort
	ns.pvpCosts = { [1] = { h = 100 }, [vcItem] = { h = 5 } }
	api.vendorCostShort = function(id) return id == 1 and "100 honor" or "5 honor" end
	lines = {}
	api.lootAddSourceLines(tip, 1, true)
	check("Costs: under the divider, also with no drop", lines[1] and lines[1]:find("WHITE8X8", 1, true)
		and lines[2] == "|cfff0c060Costs:|r 100 honor" and #lines == 2)
	lines = {}
	api.lootAddSourceLines(tip, vcItem, true)
	check("Costs: after Drops from", lines[2] and lines[2]:find("Drops from:", 1, true) and lines[#lines]:find("Costs:", 1, true) ~= nil)
	ns.pvpCosts, api.vendorCostShort = oldP, oldS
end

-- the favourite drop alert
local link = "|cffa335ee|Hitem:5191::::|h[Item 5191]|h|r"
check("not a favourite: no alert", api.lootFavAlert(link) == false and #chat == 0)
api.lootSetFav(5191, true)
check("a favourite drops: a chat line and a sound", api.lootFavAlert(link) == true and #chat == 1
	and chat[1]:find("[Item 5191]", 1, true) and sounds == 1)
check("the same item again soon (a roll after the loot window): no second alert", api.lootFavAlert(link) == false)
now = now + 31
ns.db.lootFavAlert = false
check("switched off: none", api.lootFavAlert(link) == false)
ns.db.lootFavAlert = nil
check("on again, later: an alert", api.lootFavAlert(link) == true and sounds == 2)

-- 3.3.3: a best in slot item you won
do
	local pick, own = api.ourBisPick, api.lootOwned
	local bis, owned, shown, n0, oldLevel = true, false, {}, #chat, level
	api.ourBisPick = function(id) return bis and id >= 9100 and id < 9200 end
	api.lootOwned = function() return owned end
	local oldU, oldM, oldG = api.lootUsable, api.lootItemForMe, api.levelGearFor
	api.lootUsable, api.lootItemForMe = function() return true end, function() return true end
	api.animBisWon = function(l, lv) shown[#shown + 1] = { l, lv } end
	env.LOOT_ITEM_SELF, env.LOOT_ROLL_YOU_WON = "You receive loot: %s.", "|HlootHistory:%d|h[Loot]|h: You won: %s"
	api.lootLineFormat = function(f) return (f:gsub("|HlootHistory:.-|h.-|h:?%s*", "")) end
	api.lootLineText = api.lootLineFormat
	local function L(id) return ("|cffa335ee|Hitem:%d::::|h[x]|h|r"):format(id) end
	api.lootBisNote(L(9101))
	check("best in slot drops: nothing yet", #shown == 0)
	check("somebody else wins it: nothing", api.lootBisChat("Ann receives loot: " .. L(9101) .. ".") == false
		and api.lootBisChat("|HlootHistory:4|h[Loot]|h: Ann won: " .. L(9101)) == false)
	check("you win it: chat line and banner", api.lootBisChat("|HlootHistory:4|h[Loot]|h: You won: " .. L(9101)) == true
		and #shown == 1 and shown[1][1] == L(9101) and not shown[1][2] and #chat == n0 + 1)
	check("then it comes into your bags: once only", api.lootBisChat("You receive loot: " .. L(9101) .. ".") == false)
	owned = true
	api.lootBisNote(L(9102))
	check("you had one before: nothing", api.lootBisChat("You receive loot: " .. L(9102) .. ".") == false)
	owned = false
	check("looted with no roll: shown", api.lootBisChat("You receive loot: " .. L(9103) .. ".") == true)
	check("not best in slot: nothing", api.lootBisChat("You receive loot: " .. L(9300) .. ".") == false)
	ns.db.lootBisAlert = false
	check("switched off: nothing", api.lootBisChat("You receive loot: " .. L(9104) .. ".") == false)
	ns.db.lootBisAlert = nil
	-- below 60: the Gear Finder's first pick
	local lg, gw, sw, ws = ns.levelGear, ns.gearWeights, api.specWeightsFor, api.levelWornScore
	ns.levelGear, ns.gearWeights, api.specWeightsFor = {}, {}, function() end
	api.levelGearFor = function(s) return s == 5 and { { id = 9301, score = 20 }, { id = 9302, score = 19 } } or {} end
	api.levelWornScore = function() return 10 end
	level = 19
	check("leveling: the best item for your level", api.lootBisChat("You receive loot: " .. L(9301) .. ".") == true and shown[#shown][2] == true)
	check("leveling: the second best: nothing", api.lootBisChat("You receive loot: " .. L(9302) .. ".") == false)
	ns.levelGear, ns.gearWeights, api.specWeightsFor, api.levelWornScore, level = lg, gw, sw, ws, oldLevel
	api.lootUsable, api.lootItemForMe, api.levelGearFor = oldU, oldM, oldG
	api.ourBisPick, api.lootOwned, api.animBisWon, api.lootLineFormat, api.lootLineText = pick, own, nil, nil, nil
end

-- 3.2.6 later: level and slot filters, pins, shared loot, reputation, stat search, abilities
local function navHas(kind, key)
	api.openLootWindow("reals")
	for _, f in ipairs(all) do
		if f.entry and f.entry.kind == kind and (not key or f.entry.key == key) and f.shown then return true end
	end
	return false
end
level = 20
check("level 20 is for The Deadmines", api.lootLevelOk("TheDeadmines", dm) == true)
inside = { "none", "Elwynn", 0 }
check("3.2.8, always for your level: Molten Core is left out at 20", api.lootLevelOk("MoltenCore", d.instances.MoltenCore) == false
	and api.lootLevelOk("TheDeadmines", dm) == true)
level = 60
check("for my level at 60: The Deadmines is left out", api.lootLevelOk("TheDeadmines", dm) == false)
inside = { "party", "The Deadmines", 36 }
check("the dungeon you are in always shows", api.lootLevelOk("TheDeadmines", dm) == true)
inside = { "none", "Elwynn", 0 }
check("at 60: Molten Core shows", api.lootLevelOk("MoltenCore", d.instances.MoltenCore) == true)

ns.db.lootSlot = "finger"
check("slot Finger: a ring yes, a chest no", api.lootSlotOk(9007) and not api.lootSlotOk(5191))
ns.db.lootSlot = "recipe"
instant[9010] = { 9, 2, "" }
instant[9011] = { 9, 0, "" }
check("slot Recipes: a recipe yes", api.lootSlotOk(9010) and not api.lootSlotOk(9007))
check("slot Recipes: a libram (a recipe's Book kind) is no recipe", not api.lootSlotOk(9011))
ns.db.lootSlot = "other"
check("slot Other: not gear", api.lootSlotOk(9009 + 100) == false and (function()
	instant[9011] = { 15, 0, "" }; return api.lootSlotOk(9011) end)())
ns.db.lootSlot = nil

local ig = api.lootInstGroups("TheDeadmines")
local nShared = 0
for _ in pairs(ig.shared) do nShared = nShared + 1 end
check("dungeon groups: its bosses first, extras after", #ig.all >= #dm.bosses and ig.all[1] == dm.bosses[1])
check("shared loot: only items 3 or more bosses drop", (function()
	for id in pairs(ig.shared) do
		local c = 0
		for _, b in ipairs(dm.bosses) do
			for _, it in ipairs(b.items) do if it == id then c = c + 1; break end end
		end
		if c < 3 then return false end
	end
	return true
end)())
if nShared > 0 then check("a Shared loot group", ig.all[#dm.bosses + 1].pseudo == "shared") end

-- reputation
check("the data: 20 factions (AtlasLoot v1.5.8 added the Forever ones)", #d.factions == 20)
for _, f in ipairs(d.factions) do
	if f.name == f.key and f.key:find("%l%u") then check("faction has a real name: " .. f.key, false) end
end
local ad
for _, f in ipairs(d.factions) do if f.id == 529 then ad = f end end
check("Argent Dawn with its standings", ad and ad.groups[1].standing ~= nil)
check("your standing read from the game", (api.lootFactionStanding(529)) == 6)
-- stat search
api.openLootWindow("statsearch")
check("stat search: asks you to tick stats", texts():find("Tick one or more stats", 1, true) ~= nil)
stats[vc.items[1]] = { ITEM_MOD_STAMINA_SHORT = 5 }
ns.db.lootStats = { sta = true }
ns.db.lootAllClasses = true
local oldLvS = level
level = 20 -- (3.2.8: the stats search is for your level: The Deadmines at 20)
api.openLootWindow("statsearch")
tt = texts()
-- 3.3.4 (user's concept picture): a button per stat over the items, no columns; an item's boss and dungeon in its line
check("stat search: the whole page: the stats as buttons, the item rows under them", not win.nav.shown and not win.sub.shown
	and win.items.shown and tt:find("Shadow Resistance", 1, true) and tt:find(vc.name .. ", The Deadmines", 1, true) ~= nil)
do
	local chip
	for _, f in ipairs(all) do if rawget(f, "key") == "sta" and rawget(f, "on") ~= nil and rawget(f, "paint") then chip = f end end
	check("stat search: the picked stat is lit", chip and chip.on)
	chip.scripts.OnClick(chip)
	check("stat search: a click turns it off", not ns.db.lootStats.sta and not chip.on and texts():find("Tick one or more stats", 1, true) ~= nil)
	chip.scripts.OnClick(chip)
	check("stat search: and on again", ns.db.lootStats.sta and chip.on)
end
level = oldLvS
check("stat search: the item with Stamina, under its boss", tt:find("Item " .. vc.items[1], 1, true) and tt:find(vc.name, 1, true))
-- 3.2.8 (user: "Replace the "Search items (everywhere)" searchbar with a searchbar that Searches for items by stat.")
do
	local k, u = api.lootParseStats("stam, hit and Fire Res agi crit xyz")
	check("stat words: stamina, hit, fire resistance, agility, crit; unknown words kept apart", table.concat(k, " ") == "sta hit fire agi crit"
		and u[1] == "xyz" and table.concat((api.lootParseStats("attack power + sp")), " ") == "ap sp")
	ns.db.lootStats = {}
	api.openLootWindow("gearfinder")
	local oldLvB = level
	level = 20
	win.search:SetText("stamina")
	win.search.scripts.OnTextChanged(win.search, true)
	check("the search bar ticks Stamina and opens the stat search", ns.db.lootStats.sta == true and ns.db.lootStats.hit == nil
		and texts():find("Item ", 1, true) ~= nil)
	level = oldLvB
end
ns.db.lootStats = { sta = true, int = true }
api.openLootWindow("statsearch")
check("two stats: an item must have both", texts():find("Item " .. vc.items[1], 1, true) == nil)
check("no Search every dungeon row (user: remove it)", texts():find("Search every dungeon", 1, true) == nil)
-- 3.2.6 (user: "stuck at reading 23 items"): an item the game never sends is not waited for
do
	local getInfo = env.C_Item.GetItemInfo
	env.C_Item.GetItemInfo = function(id) if id == 999001 or id == 999002 then return nil end return getInfo(id) end
	check("an item not come yet: waited for", api.lootItemInfo(999001) == nil and api.lootItemMissing(999001) == false)
	now = now + 11
	check("after 10 seconds: missing, not waited for", api.lootItemMissing(999001) == true)
	api.lootItemInfo(999002)
	check("another item, just asked: still waited for", api.lootItemMissing(999002) == false)
	env.C_Item.GetItemInfo = getInfo
end
ns.db.lootStats, ns.db.lootAllClasses = nil, nil

-- abilities (BossSpells.lua spell IDs, the game's spell name and text)
check("no spell list: no abilities", api.bossAbilities(vc.npc) == nil)
ns.bossSpells = { [vc.npc] = { 111, 222 } }
env.C_Spell = {
	GetSpellInfo = function(id) if id == 111 then return { name = "Thrash", iconID = 7, castTime = 0 } end end,
	GetSpellDescription = function(id) return id == 111 and "Hits more." or "" end,
}
local ab = api.bossAbilities(vc.npc)
check("the boss's abilities: a spell the game knows, its text and cast", ab and #ab == 1 and ab[1].name == "Thrash"
	and ab[1].cast == "Instant" and ab[1].desc == "Hits more." and ab[1].icon == 7)
ns.bossSpellsByName = { ["Atrexis the Grave Knight"] = { 111 } }
ab = api.bossAbilities(nil, "Atrexis the Grave Knight")
check("a boss with no NPC ID (Forever): found by its name", ab and ab[1].name == "Thrash")
check("no NPC ID, unknown name: none", api.bossAbilities(nil, "Nobody") == nil)
-- 3.2.6 (user: "Update + 1, 2"): tactics (BossTactics.lua): how the fight goes first, an ability's own text and role
-- tags, a mechanic with no spell
ns.bossTactics = { [vc.name] = { fight = "Pull him to the door.", notes = { "Hits hard." },
	abil = { { id = 111, name = "Thrash", text = "Tank: face him away.", flags = { "Tank" } },
		{ name = "Floor fire", text = "Step out of it." } } } }
ab = api.bossAbilities(vc.npc, vc.name)
check("tactics: how the fight goes first, the ability's own text and tags, a mechanic with no spell, no spell twice",
	ab and #ab == 3 and ab[1].tactic and ab[1].desc == "Pull him to the door. Hits hard." and ab[2].name == "Thrash"
	and ab[2].desc == "Tank: face him away." and ab[2].tags == "Tank" and ab[3].name == "Floor fire" and ab[3].id == nil)
ns.bossSpells = nil
check("tactics only (no spell list): still shown", api.bossAbilities(nil, vc.name) ~= nil)
ns.bossTactics = nil
local bt = { api = {}, onLogin = {} }
assert(loadfile(dir .. "/Tracker/BossTactics.lua", "t", env))("ForeverTrackerPlus", { tracker = bt })
local nBT, okBT = 0, true
for name, t in pairs(bt.bossTactics) do
	nBT = nBT + 1
	for _, a in ipairs(t.abil or {}) do if type(a.text) ~= "string" then okBT = false end end
end
check("BossTactics.lua: over 100 bosses, each ability with its text", nBT > 100 and okBT)
ns.bossSpells, env.C_Spell = nil, nil
-- the real list: only spell IDs of our bosses
-- 3.2.6 (user: "Change the 3D Model red button to be a button in our Forever artstyle")
local gb = api.lootGoldButton(UIParent, "3D Model", 80, function() end)
gb:SetText("Close model")
check("the gold button: its label changes", gb.label and gb.label.text == "Close model")
local bs = { api = {}, onLogin = {} }
assert(loadfile(dir .. "/Tracker/BossSpells.lua", "t", env))("ForeverTrackerPlus", { tracker = bs })
local bossNpc = {}
for _, e in pairs(d.instances) do for _, b in ipairs(e.bosses) do if b.npc then bossNpc[b.npc] = true end end end
local nBS, ok = 0, true
for npc, list in pairs(bs.bossSpells) do
	nBS = nBS + 1
	if not bossNpc[npc] or type(list[1]) ~= "number" then ok = false end
end
check("BossSpells.lua: our bosses only, spell IDs", nBS > 200 and ok)
-- 3.2.10: the new raids' bosses get their NPC and model IDs; Onyxia keeps hers
local function bossIn(key, name) for _, b in ipairs(d.instances[key].bosses) do if b.name == name then return b end end end
local ch, gh, ony = bossIn("BarrowDeepsRaid", "Chillhowl"), bossIn("MountHyjal", "Gharalis the Abyssal"), bossIn("OnyxiasLairNew", "Onyxia")
check("new raid bosses: NPC and model IDs", ch and ch.npc == 259867 and ch.d == 141938 and gh and gh.npc == 250075 and gh.d == 138177)
check("Forever Onyxia: her NPC, model and level", ony and ony.npc == 10184 and ony.d == 8570 and ony.lvl == 999)
check("new raids: their map IDs", d.instances.BarrowDeepsRaid.inst == 3052 and d.instances.MountHyjal.inst == 2981)
check("new raids: boss fights by encounter ID", d.encounters[3491] and d.encounters[3491].npc == 259867 and d.encounters[3345][1] == "Gharalis the Abyssal")
local forever = 0
for name, list in pairs(bs.bossSpellsByName) do if type(list[1]) == "number" then forever = forever + 1 end end
check("BossSpells.lua: Forever bosses by name", forever >= 40
	and bs.bossSpellsByName["Shade of the Archmage"] ~= nil)
-- 3.2.6 (user: "Loot journal fills"): Trash drop chances, Forever boss levels, Forever keys
local trash, trashChance, lvls = nil, nil, 0
for _, b in ipairs(d.instances.ScarletMonasteryArmory.bosses) do if b.name:find("^Trash") then trash = b end end
for id in pairs(trash and trash.drop or {}) do trashChance = api.lootDropChance(nil, id, trash.drop) end
check("Trash has its own drop chances (no NPC ID)", trash and not trash.npc and type(trashChance) == "number")
check("a boss's NPC chance still wins", api.lootDropChance(642, 1937, { [1937] = 1 }) == 34)
for _, b in ipairs(d.instances.ShapersTerrace and d.instances.ShapersTerrace.bosses or d.instances.TheShapersTerrace.bosses) do
	if b.lvl then lvls = lvls + 1 end
end
check("Forever bosses have levels (Shaper's Terrace)", lvls >= 9)
do
	local list = api.lootCandidates(nil, "The Shaper's Terrace")
	check("the game's \"The Shaper's Terrace\" finds the loot data's \"Shaper's Terrace\"", list[1] == "ShapersTerrace")
	list = api.lootCandidates(nil, "The Deadmines")
	check("a name with \"The\" in both still found", list[1] == "TheDeadmines")
end
local function hasItem(key, id)
	for _, b in ipairs(d.instances[key].bosses) do
		if b.name == "Keys" then for _, it in ipairs(b.items) do if it == id then return true end end end
	end
	return false
end
check("Forever keys: Dalaran Sewer Key, Krol'dok Compound Key", hasItem("TheCityOfDalaran", 277507)
	and hasItem("TheKrolDokStronghold", 267089) and not hasItem("TheCityOfDalaran", 267089))
-- 3.2.6 (user: "1 & 2"): quest XP and levels measured in WoW Forever; scroll drops from SkillUpForever
local dq = { api = {}, onLogin = {} }
assert(loadfile(dir .. "/Tracker/DungeonQuestData.lua", "t", env))("ForeverTrackerPlus", { tracker = dq })
local nx = 0
for _, e in pairs(dq.dungeonQuestData.q) do if e.x then nx = nx + 1 end end
check("dungeon quests: Lonebrow's Journal is level 34, XP on 650+ quests", dq.dungeonQuestData.q[1100].l == 34 and nx >= 650)
check("a scroll's drop list from SkillUpForever (item 4354)", ns.recipeSources.items[4354]
	and ns.recipeSources.items[4354].d and ns.recipeSources.items[4354].d[1] == 674)
-- 3.2.6 (user: "Move the gear finder into /qt under COLLECTIONS, above the Challenges section."): a /qt page
local pk = { pageByKey = {} }
local made
pk.page = function(key) pk.pageByKey[key] = {}; pk.last = key end
pk.custom = function(_, make) if pk.last == "gearfinder" then made = make end end
setmetatable(pk, { __index = function() return function() end end })
for _, d in ipairs(api.pageDeclarers or {}) do d(pk) end
check("a /qt page: Gear Finder, and it grows /qt", made ~= nil and pk.pageByKey.gearfinder.grows == true)
local scrollF = frame("ScrollFrame"); scrollF.h = 400
local contentF = frame("Frame", nil, scrollF)
local holder = frame("Frame", nil, contentF)
holder:SetPoint("TOPLEFT", contentF, "TOPLEFT", 12, -40)
local grew
api.configGrow = function(dw, dh) grew = { dw, dh } end
local gw = made(holder)
local gh = gw.draw(600)
check("/qt too small: asked to grow by the difference", grew and grew[1] == 500 and grew[2] == 566 - (400 - 40 - 24))
check("the window fills the page, without its close button and corner", win.shown and api.lootEmbedded() and win.w == 1100 and gh == 566
	and win.closeButton.shown == false and win.grip.shown == false)
grew = nil; scrollF.h = 900
gh = gw.draw(1200)
check("/qt big enough: no growing; the window fills it", grew == nil and win.w == 1200 and gh == 900 - 40 - 24)
local opened, toggled, shownPage
api.openConfigTab = function(k) opened = k; shownPage = k end
api.configShownPage = function() return shownPage end
api.toggleConfig = function() toggled = true; shownPage = nil end
api.toggleLootWindow()
check("/gf, the book, the minimap button, the key: /qt on the Gear Finder page", opened == "gearfinder")
api.toggleLootWindow()
check("again: /qt closes", toggled == true)
api.openConfigTab, api.configShownPage, api.toggleConfig, api.configGrow = nil, nil, nil, nil
-- 3.2.6 (user: "Enchants not relevant to that specialization are showing."): only enchants that score for your spec
do
	local d = ns.lootData
	local oldE, oldS = d.enchants, d.enchantStats
	d.enchants = { { n = "Big Spell", c = 0, t = 0, m = 0, e = 901 }, { n = "Strong", c = 0, t = 0, m = 0, e = 902 },
		{ n = "Crusade", c = 0, t = 0, m = 0, e = 903 }, { n = "Tiny Stam", c = 0, t = 0, m = 0, e = 904 } }
	d.enchantStats = { [901] = { "+30 Spell Power", { ITEM_MOD_SPELL_POWER_SHORT = 30 } }, [902] = { "+15 Strength", { ITEM_MOD_STRENGTH_SHORT = 15 } },
		[903] = { "Crusade", {}, true }, [904] = { "+1 Stamina", { ITEM_MOD_STAMINA_SHORT = 1 } } }
	env.GetInventoryItemID = function() return 5191 end
	local W = { ITEM_MOD_SPELL_POWER_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 0.5 }
	api.specStatsScore = function(st) local n = 0; for k, v in pairs(st) do n = n + (W[k] or 0) * v end; return n end
	local function names()
		local out = {}
		for _, e in ipairs(api.lootEnchantRows("chest")) do if e.kind == "enchant" then out[#out + 1] = e.o.n end end
		return table.concat(out, ",")
	end
	check("a caster: spell power only (no strength, no weapon proc, no weak stamina)", names() == "Big Spell")
	W = { ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 0.5 }
	local n = names()
	check("a fighter: strength and the weapon proc, no spell power", n:find("Strong", 1, true) and n:find("Crusade", 1, true)
		and not n:find("Big Spell", 1, true))
	-- 3.2.10 (user: "Use [the] enchant recommendations for our enchant list"): the recommended one first, as BiS,
	-- marked when it is on your item; the sheet's enchant button sees the slot can be enchanted
	local oldPick = api.enchantPick
	api.enchantPick = function(slot) if slot == "chest" then return { 904, 0 } end end
	env.GetInventoryItemLink = function() return "|cff1eff00|Hitem:5191:904:0:0|h[Thing]|h|r" end
	local first
	for _, e in ipairs(api.lootEnchantRows("chest")) do if e.kind == "enchant" then first = first or e end end
	check("enchant picks: the recommended enchant first, BiS, on your item", first and first.o.n == "Tiny Stam"
		and first.label == "BiS" and first.worn == true)
	check("enchant picks: the worn enchant is read from the item link", api.lootWornEnchant(5) == 904)
	check("enchant picks: a slot with a fitting enchant can be enchanted", api.lootSlotEnchantable(5) == true)
	api.enchantPick, env.GetInventoryItemLink = oldPick, nil
	d.enchants, d.enchantStats, env.GetInventoryItemID, api.specStatsScore = oldE, oldS, nil, nil
end
do
	local ens = { api = {} }
	assert(loadfile(dir .. "/Tracker/EnchantPicks.lua"))("ForeverTrackerPlus", { tracker = ens })
	local P = ens.enchantPicks
	check("enchant picks data: Balance druids get Arcanum of Focus on the head", P and P.DRUID and P.DRUID.Balance
		and P.DRUID.Balance.head and P.DRUID.Balance.head[1] == 2544)
end
-- 3.2.6 (user: "Suggested Dungeon should open to that dungeon in ForeverDungeonJournal.")
do
	local opened, toggled, src
	local jf = frame("Frame", "ForeverTrackerPlusTestJournal"); jf.shown = false
	env.ForeverDungeonJournalFrame = jf
	env.ForeverDungeonJournal_NS = { DB = { ["The Deadmines"] = {}, ["Dire Maul: East"] = {}, ["Sunken Temple"] = {} },
		DUNGEON_SEARCH_ALIASES = { ["Sunken Temple"] = { "st", "temple of atal'hakkar" } },
		OpenBossPage = function(n) opened = n end, ToggleJournal = function() toggled = true; jf.shown = true end,
		OpenItemSource = function(id) src = id; return true end }
	local J = env.ForeverDungeonJournal_NS
	check("journal names: without The, punctuation, or by its short names", api.lootJournalName(J, "Deadmines") == "The Deadmines"
		and api.lootJournalName(J, "Dire Maul East") == "Dire Maul: East" and api.lootJournalName(J, "The Temple of Atal'Hakkar") == "Sunken Temple"
		and api.lootJournalName(J, "Nowhere") == nil)
	check("click the suggested dungeon: the journal opens on it", api.lootOpenInJournal("Dire Maul East", 5) and toggled and opened == "Dire Maul: East")
	check("a dungeon the journal does not know: it opens on where the first item drops", api.lootOpenInJournal("Nowhere", 123) and src == 123)
	-- 3.3.3: the dungeon card's shift-right-click
	local at
	J.OpenBossPage = function(n, i) opened, at = n, i end
	J.DB["The Deadmines"] = { bosses = { { name = "Rhahk'Zor" }, { name = "Edwin VanCleef", aliases = { "Van Cleef" } }, { name = "Trash Drops", trash = true } } }
	local oldHere = api.lootHere
	api.lootHere = function() return "TheDeadmines", { name = "The Deadmines" } end
	check("a boss: its page in the journal, by name or alias", api.openBossInJournal({ name = "Van Cleef" }) and opened == "The Deadmines" and at == 2)
	check("trash: the journal's trash page", api.openBossInJournal({ name = "Trash" }) and at == 3)
	api.lootHere = function() return nil end
	check("a dungeon we do not know: found by the boss", api.openBossInJournal({ name = "Rhahk'Zor" }) and opened == "The Deadmines" and at == 1)
	check("a boss it does not know: nothing", api.openBossInJournal({ name = "Nobody" }) == false)
	api.lootHere = oldHere
	env.ForeverDungeonJournal_NS, env.ForeverDungeonJournalFrame = nil, nil
	check("no DungeonJournal: nothing", api.lootOpenInJournal("Deadmines", 5) == false and api.openBossInJournal({ name = "Rhahk'Zor" }) == false)
	-- 3.3.3: drop chances as text, also counted from kills
	local oldMobs = ns.goldMobs
	ns.goldMobs = { [999001] = { "x", 1, 1, 0, 0, 0, 598, "273085:41:41" }, [999002] = { "y", 1, 1, 0, 0, 0, 50, "1:5:5" } }
	check("drop chance: counted, almost never, not known", api.lootDropText(999001, 273085) == "6.9%" and api.lootDropText(999001, 5) == "<1%"
		and api.lootDropText(999002, 5) == "?" and api.lootDropText(999002, 1) == "10%" and api.lootDropText(255699, 6641) == "52%")
	ns.goldMobs = oldMobs
end
-- 3.2.6 (user: "shift-j should not be a keybind to open /gear anymore"): the old Shift-J binding is taken off once
do
	local binds, saved = { ["SHIFT-J"] = "CLICK ForeverTrackerPlusLootKey:LeftButton" }, false
	env.GetBindingAction = function(k) return binds[k] end
	env.SetBinding = function(k, a) binds[k] = a end
	env.SaveBindings = function() saved = true end
	ns.db.lootShiftJGone = nil
	check("Shift-J for the Gear Finder: taken off and saved", api.lootDropShiftJ() == true and binds["SHIFT-J"] == nil and saved)
	binds["SHIFT-J"] = "CLICK ForeverTrackerPlusLootKey:LeftButton"
	check("only once (set it again yourself: it stays)", api.lootDropShiftJ() == false and binds["SHIFT-J"] ~= nil)
	ns.db.lootShiftJGone, binds["SHIFT-J"] = nil, "TOGGLEBACKPACK"
	check("Shift-J for something else: left alone", api.lootDropShiftJ() == false and binds["SHIFT-J"] == "TOGGLEBACKPACK")
	env.GetBindingAction, env.SetBinding, env.SaveBindings = nil, nil, nil
end
-- 3.2.6 (user: "If for example Feralheart Legguards are your BIS, and you haven't acquired them or completed the 0.5 quest
-- chain, show in the suggested dungeons to acquire Wildheart Kilt."): a Tier 0.5 piece suggests its Tier 0 piece's dungeon
do
	local dkey
	for k in pairs(d.instances) do dkey = dkey or k end
	local t05, t0 = gid, gid2
	ns.t05Prereq = { [t05] = { t0, 3, "DRUID" } }
	ns.t05StepQuests = { {}, {}, { DRUID = { 99901 } }, {} }
	local doneQ, have = {}, {}
	env.C_QuestLog = { IsQuestFlaggedCompleted = function(q) return doneQ[q] == true end }
	local oldOwned, oldSrc, oldLevel2 = api.lootOwned, api.lootSources, level
	api.lootOwned = function(id) return have[id] == true end
	api.lootSources = function(id) if id == t0 then return { { key = dkey, inst = "X", boss = "Y", npc = 777 } } end return oldSrc(id) end
	level = 60
	local oldList = api.gearListFor
	api.gearListFor = function(slot) return slot == 5 and { { id = t05, tier = "bis" } } or {}, "pre-raid list" end
	local oldChance = api.lootDropChance
	api.lootDropChance = function(npc, id) if npc == 777 and id == t0 then return 12.5 end return oldChance(npc, id) end
	local chance
	local function found()
		api.lootGearForget()
		for _, p in ipairs(api.lootGearSheet().dungeons) do
			for _, x in ipairs(p.list) do if x[3] == t0 and x[4] == t05 then chance = x[5]; return p.key == dkey end end
		end
		return false
	end
	check("Tier 0.5 piece: its Tier 0 piece's dungeon is suggested", api.t05Needs(t05) == t0 and found())
	check("suggested dungeon: the item's drop chance (bottom right of its row)", chance == 12.5)
	have[t0] = true
	check("you own the Tier 0 piece: not suggested", api.t05Needs(t05) == nil and not found())
	have[t0] = nil; doneQ[99901] = true
	check("that chain step is done: not suggested", api.t05Needs(t05) == nil and not found())
	check("not a Tier 0.5 piece: nothing", api.t05Needs(t0) == nil)
	ns.t05Prereq, ns.t05StepQuests, env.C_QuestLog, api.lootDropChance = nil, nil, nil, oldChance
	api.lootOwned, api.lootSources, level, api.gearListFor = oldOwned, oldSrc, oldLevel2, oldList
	api.lootGearForget()
end
do
	local tp = {}
	assert(loadfile(dir .. "/Tracker/T05Prereq.lua", "t", env))("ForeverTrackerPlus", { tracker = tp })
	local n = 0
	for _ in pairs(tp.t05Prereq) do n = n + 1 end
	local fl = tp.t05Prereq[226791]
	check("Tier 0.5 data: 144 pieces; Feralheart Trousers come from Wildheart Kilt (chain step 3)", n == 144 and fl
		and fl[1] == 16719 and fl[2] == 3 and fl[3] == "DRUID" and #tp.t05StepQuests == 4 and #tp.t05StepQuests[3].DRUID == 4)
end
-- 3.2.6 (user: "Add in the spec dropdown for druids, "Feral Both". Reorder the list From Talents, Balance, Resto, Feral
-- DPS, Feral Tank, Feral Both.")
do
	local oldUC = env.UnitClass
	env.UnitClass = function() return "Druid", "DRUID", 11 end
	local sp = api.ourBisSpecs()
	check("druid specs: Balance, Restoration, Feral DPS, Feral Tank (no Feral Both)", sp[1] == "Balance" and sp[2] == "Restoration"
		and sp[3] == "Feral DPS" and sp[4] == "Feral Tank" and sp[5] == nil)
	-- 3.2.8 (user: "you can select more than one at a time. Replace the "Feral Both" with this feature")
	local both = "Feral DPS + Feral Tank"
	check("two specs: ticked in any order, named in dropdown order; the old Feral Both is the same",
		api.ourBisSpecToggle("DRUID", "Feral Tank", "Feral DPS") == both and api.ourBisSpecValid("DRUID", "Feral Both") == both
		and api.ourBisSpecToggle("DRUID", both, "Feral Tank") == "Feral DPS" and api.ourBisSpecToggle("DRUID", "Balance", "Balance") == nil
		and api.ourBisSpecValid("DRUID", "Feral DPS + Fire") == nil)
	ns.db.lootSpec = both
	local picks = api.ourPreRaidTiers(7)
	local b = d.bis.DRUID
	local legs = b[both] and b[both].legs
	check("two specs: both best in slot picks first, then the rest of both lists, once each", legs
		and legs[1] == b["Feral DPS"].legs[1] and legs[2] == b["Feral Tank"].legs[1] and legs[2] == -226799)
	check("two specs: picked; both picks are best in slot", api.ourBisSpecPicked() == both and picks and #picks == 2)
	ns.db.lootSpec = "Balance + Restoration + Feral Tank"
	check("three specs", api.ourBisSpecPicked() == "Balance + Restoration + Feral Tank" and select(2, api.ourBisSpec()) == "Balance + Restoration + Feral Tank"
		and api.ourBisSpecs()[4] == "Feral Tank" and api.ourBisSpecs()[5] == nil)
	ns.db.lootSpec = nil
	env.UnitClass = oldUC
end
-- 3.2.8 (user: "add a dropdown in gearfinder to choose where you source BIS from; wowhead or icyveins")
do
	ns.bisGuides = guides
	local oldUC = env.UnitClass
	env.UnitClass = function() return "Warrior", "WARRIOR", 1 end
	ns.db.lootSpec = "Protection"
	check("guides: Wowhead by default; both have a Protection Warrior list", api.bisGuide() == "wowhead"
		and guides.wowhead.WARRIOR.Protection and guides.wowsims.WARRIOR.Protection ~= nil and guides.icyveins == nil)
	local bis, from = api.ourBisFor(16)
	local picks, rest = api.ourPreRaidTiers(16)
	local hasHacker = false
	for _, x in ipairs(rest or {}) do if x == 13952 then hasHacker = true end end
	check("Wowhead: Ironfoe is best in slot; Iceblade Hacker an alternative", bis and bis[1] == 11684 and from == "Wowhead list"
		and picks[1] == 11684 and hasHacker and api.ourListTier(13952) == "alt" and api.ourBisPick(11684))
	-- 3.2.10 (user: "remove our pre-raid list ... List our source's choices only."): every item is on the guide's list
	do
		local onGuide, all = {}, true
		for _, list in pairs(guides.wowhead.WARRIOR.Protection) do
			for _, x in ipairs(list) do onGuide[x < 0 and -x or x] = true end
		end
		for _, x in ipairs(picks) do if not onGuide[x] then all = false end end
		for _, x in ipairs(rest) do if not onGuide[x] then all = false end end
		check("a guide's list: only its items, not our pre-raid list", all and #rest > 0)
	end
	-- (user: "Instead of just "BIS", can you write "Offensive BIS"..."; "fix the bis enchants too"; "Add the classifying text")
	local he = api.bisGuideEnchants("head")
	check("Wowhead words and enchants: Ironfoe BiS, a Defensive head enchant first, an Offensive one next",
		api.ourBisRank(11684) == "BiS" and api.ourBisRank(13952) == "Good" and he and he[1][2] == "Defensive" and he[2][2] == "Offensive")
	-- 3.2.9 (user: "a mystic medium armor kit is NOT the best enchant" / "Arcanum of Focus would be best ... Were you
	-- looking at the level 60 list or leveling list"): Wowhead's Level 60 tab for Balance
	do
		local E = ns.bisGuideEnchants and ns.bisGuideEnchants.wowhead.DRUID.Balance
		check("Wowhead Balance (level 60): Arcanum of Focus on legs, Mystic Rugged Armor Kit on feet", E and E.legs[1][1] == -22844
			and E.legs[1][2] == "Best" and E.feet[1][1] == 252487 and E.neck ~= nil)
	end
	-- 3.3.3 (user: "Get rid of the icy-veins source now entirely"): saved as the source before: Wowhead now
	ns.db.gearBisSource = "icyveins"
	check("Icy Veins saved from before: Wowhead is used", api.bisGuide() == "wowhead")
	-- 3.3.3 (user: "Yes, add all sets. For specs that have no wowsim list, state "<NYI>" next to it on the dropdown")
	ns.db.gearBisSource = "wowsims"
	bis, from = api.ourBisFor(1)
	check("WoWSims: its first set when none is picked", from == "WoWSims list" and bis and #bis == 1
		and api.bisGuideListName() == api.bisGuideLists("wowsims")[1][2] and not api.bisGuideMissing("wowsims"))
	check("WoWSims: four sets for a Protection Warrior, no list of all", #api.bisGuideLists("wowsims") == 4)
	local wrank = api.ourBisRank(bis[1])
	check("WoWSims: an item has the set's name", wrank == api.bisGuideListName())
	local went = api.bisGuideEnchants("head")
	check("WoWSims: the set's enchant", went and #went == 1 and went[1][2] == wrank)
	do
		local oc = env.UnitClass
		env.UnitClass = function() return "Hunter", "HUNTER", 3 end
		ns.db.lootSpec = "Marksmanship"
		local n = {}
		for _, e in ipairs(api.bisGuideLists("wowsims")) do n[#n + 1] = e[2] end
		check("WoWSims hunter: the site's names", table.concat(n, ",") == "Turret BiS,Turret Pre-BiS,Turret Pre-BiS (Cheap)")
		env.UnitClass = function() return "Druid", "DRUID", 11 end
		ns.db.lootSpec = "Feral DPS"
		local hat = api.ourBisFor(1)
		check("WoWSims cat: Feralheart Cap, as on the site", hat and hat[1] == 226792 and api.bisGuideListName() == "Phase 1")
		local missing = {}
		for _, v in ipairs({ { "DRUID", "Restoration" }, { "SHAMAN", "Restoration" } }) do
			env.UnitClass = function() return v[1], v[1], 1 end
			ns.db.lootSpec = v[2]
			local l = api.bisGuideLists("wowsims")
			local _, f = api.ourBisFor(1)
			if not (api.bisGuideMissing("wowsims") and #l == 1 and l[1][2] == "<NYI>" and f ~= "WoWSims list") then missing[#missing + 1] = v[2] end
		end
		check("WoWSims: <NYI> for the two healers it has no set for, our own list is used", #missing == 0)
		-- 3.3.3 (user: "as well as the holy paladin and healing priest sets")
		for _, v in ipairs({ { "PALADIN", "Holy", "Default" }, { "PRIEST", "Discipline", "Pre-raid" }, { "PRIEST", "Holy", "Pre-raid" } }) do
			env.UnitClass = function() return v[1], v[1], 1 end
			ns.db.lootSpec = v[2]
			local l, _, f = api.bisGuideLists("wowsims"), api.ourBisFor(1)
			check("WoWSims: " .. v[1] .. " " .. v[2] .. " has its set", not api.bisGuideMissing("wowsims") and l[1][2] == v[3] and f == "WoWSims list")
		end
		check("Wowhead is never <NYI>", not api.bisGuideMissing("wowhead"))
		env.UnitClass = function() return "Druid", "DRUID", 11 end
		ns.db.lootSpec = "Feral DPS + Feral Tank"
		check("WoWSims, two specs: one list of both", api.bisGuideLists("wowsims")[1][2] == "All sets" and select(2, api.ourBisFor(1)) == "WoWSims list")
		env.UnitClass = oc
	end
	ns.db.gearBisSource = nil
	-- (user: "I want the level dropdown to show Current Level or Level 60")
	local oldLv60 = level
	level = 30
	check("Level 60 picked: the Gear Finder's view is at 60; outside it your level counts", (function()
		ns.db.lootLevel60 = true
		local inView = api.gearWithView(function() return api.gearAt60() end)
		local outside = api.gearAt60()
		ns.db.lootLevel60 = nil
		return inView == true and outside == false and api.gearScopeWanted() == false
	end)())
	level = oldLv60
	ns.db.lootSpec = "Arms + Protection"
	check("guides: two specs together", select(2, api.ourBisSpec()) == "Arms + Protection" and api.ourBisFor(1) ~= nil)
	env.UnitClass = function() return "Paladin", "PALADIN", 2 end
	ns.db.gearBisSource, ns.db.lootSpec = nil, "Shockadin"
	local _, f2 = api.ourBisFor(1)
	-- (3.3.3: the Retribution page has Shockadin sets since 13 December)
	check("Wowhead has a Shockadin list now", f2 == "Wowhead list")
	ns.db.lootSpec, ns.db.gearBisSource = nil, nil
	-- 3.2.10: three sources, each with its own lists (phase and level); Tier 0.5 items known
	do
		local names = {}
		for _, e in ipairs(api.bisGuideLists("wowtbc")) do names[#names + 1] = e[2] end
		check("sources: Wowhead, wowtbc.gg, WoWSims", table.concat(api.bisGuideOrder, ",") == "wowhead,wowtbc,wowsims")
		check("wowtbc.gg lists: T1 first, then Pre Raid, only max level", table.concat(names, ",") == "T1,Pre Raid,Pre Raid (realistic)")
		check("Wowhead: Current BiS first, then Pre-Raid BiS", api.bisGuideLists("wowhead")[1][2] == "Current BiS" and api.bisGuideLists("wowhead")[2][1] == "wowhead_pre")
		ns.db.gearBisSource, ns.db.gearBisList = "wowtbc", { wowtbc = "wowtbc" }
		check("a list picked: its key, its source's name", api.bisGuide() == "wowtbc" and api.bisGuideNames[api.bisGuide()] == "wowtbc.gg" and api.bisGuideListName() == "Pre Raid")
		ns.db.gearBisList = { wowtbc = "gone" }
		check("an unknown list: the source's first", api.bisGuide() == "wowtbc_t1")
		ns.db.gearBisSource, ns.db.gearBisList = nil, nil
		check("nothing picked: Wowhead's Current BiS", api.bisGuide() == "wowhead")
		-- 3.3.3 (user: "Make sure you add the different types of BIS list options"; image: Feral DPS on Wowhead)
		do
			env.UnitClass = function() return "Druid", "DRUID", 11 end
			ns.db.lootSpec = "Feral DPS"
			local function menu(src)
				local l, k = {}, {}
				for _, e in ipairs(api.bisGuideLists(src)) do l[#l + 1] = e[2]; k[e[2]] = e[1] end
				return table.concat(l, ","), k
			end
			local text, keys = menu("wowhead")
			check("Feral DPS: Wowhead's three sets are in the menu", text == "Current BiS,Pre-Raid BiS,True BiS,Alternative BiS,Recommended Pre-BiS")
			check("WoWSims: its page's names", menu("wowsims") == "Phase 1,Pre-Raid")
			local trueHands = api.ourBisFor(10)
			ns.db.gearBisList = { wowhead = keys["Alternative BiS"] }
			local hands, name = api.ourBisFor(10)
			check("Alternative BiS: the tier gloves, True BiS other ones", hands[1] == 280997 and trueHands[1] == 271948 and name == "Wowhead list")
			check("its name; the set's item is BiS, the other set's an option", api.bisGuideListName() == "Alternative BiS"
				and api.ourBisRank(280997) == "BiS" and api.ourBisRank(271948) == "Option")
			local picks, rest = api.ourPreRaidTiers(10)
			check("one best glove, the others as alternatives", #picks == 1 and #rest > 1)
			check("two rings", #(api.ourPreRaidTiers(11)) == 2)
			check("another class keeps the first list", ns.bisGuides[api.bisGuide()].MAGE == ns.bisGuides.wowhead.MAGE
				and ns.bisGuides.wowhead.DRUID["Feral DPS"] ~= ns.bisGuides[api.bisGuide()].DRUID["Feral DPS"])
			local raid = false
			ns.db.gearBisList = { wowhead = keys["Recommended Pre-BiS"] }
			for _, l in pairs(ns.bisGuides[api.bisGuide()].DRUID["Feral DPS"]) do
				for _, x in ipairs(l) do if math.abs(x) == 280997 or math.abs(x) == 278488 then raid = true end end
			end
			check("a pre-raid set: no raid gear among the alternatives", not raid)
			ns.db.lootSpec = "Balance"
			check("another spec: the source's first list", api.bisGuide() == "wowhead")
			ns.db.lootSpec = "Feral DPS + Feral Tank"
			check("two specs: no sets", api.bisGuide() == "wowhead" and menu("wowhead") == "Current BiS,Pre-Raid BiS")
			-- every set of every spec: has its items, and the menu names are all different
			local bad = {}
			for src, cs in pairs(ns.bisGuideSets) do for c, ss in pairs(cs) do for sp, sets in pairs(ss) do
				env.UnitClass = function() return c, c, 1 end
				ns.db.lootSpec, ns.db.gearBisSource = sp, src
				local seen = {}
				for _, e in ipairs(api.bisGuideLists(src)) do
					if seen[e[2]] then bad[#bad + 1] = "twice " .. c .. sp .. e[2] end
					seen[e[2]] = true
					ns.db.gearBisList = { [src] = e[1] }
					if api.bisGuide() ~= e[1] or e[1]:find("#", 1, true) and not ns.bisGuides[e[1]][c][sp] then bad[#bad + 1] = c .. sp .. e[2] end
				end
				for _, s in ipairs(sets) do
					local n = 0
					for k, v in pairs(s) do if type(k) == "string" then n = n + #v end end
					if n < 12 then bad[#bad + 1] = "short " .. c .. sp .. s[1] end
				end
			end end end
			check("all sets work" .. (bad[1] and (": " .. table.concat(bad, "; ")) or ""), #bad == 0)
			ns.db.lootSpec, ns.db.gearBisSource, ns.db.gearBisList = nil, nil, nil
		end
		check("Tier 0.5: Feralheart Cowl yes, Ironfoe no", api.lootItemT05(226773) == true and api.lootItemT05(11684) == false)
	end
	env.UnitClass = oldUC
	ns.bisGuides = nil
end
-- 3.2.6 (user: "with my spec set to Feral Both, it struggles to populate items")
do
	local A, B = gid, gid2
	local oldList, oldGroup, oldOwned, oldLevel3 = api.gearListFor, api.gearSpecGroup, api.lootOwned, level
	level = 60
	api.gearListFor = function(slot) return slot == 5 and { { id = A, tier = "bis" }, { id = B, tier = "bis" } } or {}, "level-60 list" end
	api.gearSpecGroup = function(id) return id == A and 1 or 2 end
	api.lootOwned = function(id) return id == A end
	api.lootGearForget()
	local chest = api.lootGearSheet().slots.chest
	check("Feral Both: you own the Feral DPS chest; the Feral Tank chest is still suggested", chest and chest[1] and chest[1].id == B)
	api.gearSpecGroup = function() return 1 end
	api.lootGearForget()
	chest = api.lootGearSheet().slots.chest
	check("one list: owning its first item hides the rest; that item shows as collected", chest and #chest == 1
		and chest[1].id == A and chest[1].collected)
	-- 3.2.8 (user: ""Defiler's Leather Shoulders" should say BIS, as the alliance BIS is not available to me."): a best in
	-- slot item the game cannot show: the next item stands in as best in slot
	local oldMiss = api.lootItemMissing
	api.lootOwned = function() return false end
	api.gearListFor = function(slot) return slot == 5 and { { id = 999991, tier = "bis" }, { id = B, tier = "alt" } } or {}, "level-60 list" end
	api.lootItemMissing = function(id) return id == 999991 end
	local oldInfo = api.lootItemInfo
	api.lootItemInfo = function(id) if id == 999991 then return nil end return oldInfo(id) end
	api.lootGearForget()
	chest = api.lootGearSheet().slots.chest
	check("BiS not shown: the next item stands in as best in slot", chest and chest[1] and chest[1].id == B
		and chest[1].tier == "bis" and chest[1].standIn == true)
	api.lootItemMissing, api.lootItemInfo = oldMiss, oldInfo
	-- 3.2.8 (user: "I have 1 of 2 bis rings ... it should mark one slot in sheet to complete, and not offer me an
	-- alternative. This should work the same for trinkets.")
	local oldWear = api.gearWearing
	instant[9011], instant[9012] = { 4, 0, "INVTYPE_FINGER" }, { 4, 0, "INVTYPE_FINGER" }
	api.gearListFor = function(slot) return slot == 11 and { { id = 9011, tier = "bis" }, { id = 9012, tier = "bis" }, { id = 9007, tier = "alt" } } or {}, "list" end
	api.gearWearing = function(id) return id == 9011 end
	api.lootGearForget()
	local fing = api.lootGearSheet().slots.finger
	check("rings: one best in slot worn: the other to get and the worn one collected, no alternative", fing and #fing == 2
		and fing[1].id == 9012 and fing[2].id == 9011 and fing[2].collected)
	-- 3.2.8 (user: "add an X similar to the checkmark over slots that arent used. An off-hand cant be suggested if a 2
	-- handed weapon is being suggested/worn")
	instant[9010] = { 2, 10, "INVTYPE_2HWEAPON" } -- (a staff)
	instant[9013] = { 4, 6, "INVTYPE_HOLDABLE" }
	api.gearWearing = function() return false end
	api.gearListFor = function(slot) return slot == 16 and { { id = 9010, tier = "bis" } } or slot == 17 and { { id = 9013, tier = "bis" } } or {}, "list" end
	api.lootGearForget()
	local res = api.lootGearSheet()
	local mh = res.slots.mainhand
	check("off hand: not used when the main hand shows a two-hand weapon", mh and mh[1].id == 9010
		and res.unused and res.unused.offhand == true and res.slots.offhand == nil)
	api.gearWearing = oldWear
	api.gearListFor, api.gearSpecGroup, api.lootOwned, level = oldList, oldGroup, oldOwned, oldLevel3
	api.lootGearForget()
end
-- 3.2.8 (user: "Add a dropdown in the gear finder of other classes, to view their BIS list, and alternatives")
do
	local oldLevel4 = env.UnitLevel
	env.UnitLevel = function() return 30 end
	ns.db.lootClass = "PRIEST"
	check("view class: another class is viewed; your own class is not", api.gearViewClass() == "PRIEST")
	local c, sp = api.ourBisSpec()
	check("outside the Gear Finder: still your class", c == "WARLOCK")
	local vc, vs, l, from = api.gearWithView(function()
		local a, b = api.ourBisSpec()
		local list, f = api.ourBisFor(1)
		return a, b, list, f
	end)
	check("in the view: the class's first spec and its list, also at your level 30", vc == "PRIEST" and vs == "Discipline"
		and l and #l > 0 and from ~= nil)
	ns.db.lootViewSpec = { PRIEST = "Shadow" }
	check("in the view: the spec picked for that class", select(2, api.gearWithView(api.ourBisSpec)) == "Shadow")
	check("after the view: yours again", api.ourBisSpec() == "WARLOCK" and api.gearViewing() == nil)
	ns.db.lootClass = "WARLOCK"
	check("your own class picked: no view", api.gearViewClass() == nil)
	ns.db.lootClass, ns.db.lootViewSpec, env.UnitLevel = nil, nil, oldLevel4
end
-- 3.2.8 (user: "multiple items can be in the bis list portion if the guide has multiple BIS, for example "BIS vs
-- Undead""; "Reals should show amount of reals needed to buy. Remove "Tarnished""; "Dungeon drops should show the boss
-- they drop from, and the drop %")
do
	local oldG, oldR, oldSrc, oldSpec = ns.bisGuides, ns.bisGuideRanks, ns.db.gearBisSource, api.ourBisSpec
	local c, sp = "WARLOCK", "Affliction"
	api.ourBisSpec = function() return c, sp end
	ns.db.gearBisSource = "wowhead"
	ns.bisGuides = { wowhead = { [c] = { [sp] = { head = { -900001, 900002, 900003, 900004 } } } } }
	ns.bisGuideRanks = { wowhead = { [c] = { [sp] = { [900001] = "BiS", [900002] = "BiS vs Undead", [900003] = "Great",
		[900004] = "Near BiS" } } } }
	check("BiS words: \"BiS vs Undead\" yes; \"Near BiS\", \"Alternative BiS\", \"Great\" no", api.bisGuideBisWord("BiS vs Undead")
		and not api.bisGuideBisWord("Near BiS") and not api.bisGuideBisWord("Alternative BiS") and not api.bisGuideBisWord("Great"))
	local picks, rest = api.ourPreRaidTiers(1)
	check("the guide's pick, then its other BiS item, are best in slot; Great and Near BiS are alternatives",
		picks[1] == 900001 and picks[2] == 900002 and #picks == 2 and rest[1] == 900003 and rest[2] == 900004)
	check("its rank word for the alternatives row", api.ourBisRank(900003) == "Great")
	ns.bisGuides, ns.bisGuideRanks, ns.db.gearBisSource, api.ourBisSpec = oldG, oldR, oldSrc, oldSpec
end
-- 3.2.8 (user: "5"): the chance of at least one list item in one run
check("chance per run: two items of 50% make 75%; none known: nil", api.lootRunChance({ { 1, "bis", 1, nil, 50 }, { 1, "alt", 2, nil, 50 } }) == 75
	and api.lootRunChance({ { 1, "bis", 1 } }) == nil)
check("shopping total: a string", type(api.lootShopText()) == "string")
-- 3.2.10 (user added a BiS button to the character window, then: "Yes, fix and add")
do
	local oldPDF, oldUL, oldToggle, oldCF = env.PaperDollFrame, env.UnitLevel, api.toggleLootWindow, env.CharacterFrame
	env.CharacterFrame = env.CreateFrame("Frame", "CharacterFrame")
	env.PaperDollFrame = env.CreateFrame("Frame", "PaperDollFrame", env.CharacterFrame)
	env.CharacterFrame:Show(); env.PaperDollFrame:Show()
	local toggled = 0
	api.toggleLootWindow = function() toggled = toggled + 1 end
	env.UnitLevel = function() return 59 end
	api.bisButtonUpdate()
	local b = api.bisButtonFrame()
	check("BiS button: also below level 60, named for the addon", b ~= nil and b.name == "ForeverTrackerPlusBiSButton")
	-- 3.2.10 (user: "I don't see the BIS button in my character pane"): on the whole character window (a skin rebuilds
	-- the paper doll), shown only with the Character tab
	check("BiS button: on the character window, shown with the paper doll", b and b.parent == env.CharacterFrame and b.shown ~= false)
	env.PaperDollFrame:Hide(); api.bisButtonUpdate(60)
	check("BiS button: another tab of the character window hides it", b and b.shown == false)
	env.PaperDollFrame:Show(); api.bisButtonUpdate(60)
	if b then
		b.scripts.OnClick(b, "LeftButton")
		check("BiS button: a click opens or closes the Gear Finder", toggled == 1)
		b.scripts.OnClick(b, "RightButton")
		check("BiS button: right-click locks it (saved)", ns.db.bisButtonLocked == true and toggled == 1)
		b.scripts.OnClick(b, "RightButton")
		check("BiS button: right-click again unlocks it", not ns.db.bisButtonLocked)
		b.dragged = true
		b.scripts.OnClick(b, "LeftButton")
		check("BiS button: the release after a drag is no click", toggled == 1 and not b.dragged)
		ns.db.bisButton = false
		api.bisButtonUpdate(60)
		check("BiS button: the setting hides it", b.shown == false)
		ns.db.bisButton = nil
	end
	env.PaperDollFrame, env.UnitLevel, api.toggleLootWindow, env.CharacterFrame = oldPDF, oldUL, oldToggle, oldCF
end
-- 3.2.10 (user: "Instead of listing nothing is better for a feral tank's second trinket, signify multiple utility options
-- as BiS instead of one hard BiS.")
do
	local T1, T2, T3 = 7201, 7202, 7203
	local oldList, oldOwned, oldLv, oldUI, oldInst = api.gearListFor, api.lootOwned, level, api.lootUsableIn, env.C_Item.GetItemInfoInstant
	level = 60
	env.C_Item.GetItemInfoInstant = function(id)
		if id >= 7201 and id <= 7203 then return id, "Armor", "Misc", "INVTYPE_TRINKET", 1, 4, 0 end
		return oldInst(id)
	end
	api.gearListFor = function(slot)
		if slot == 13 or slot == 14 then return { { id = T1, tier = "bis" }, { id = T2, tier = "alt" }, { id = T3, tier = "alt" } }, "level-60 list" end
		return {}, "level-60 list"
	end
	api.lootUsableIn = function() return true end
	local own = { [T1] = true }
	api.lootOwned = function(id) return own[id] == true end
	api.lootGearForget()
	local tr = api.lootGearSheet().slots.trinket or {}
	local shown, coll = nil, nil
	for _, x in ipairs(tr) do if x.collected then coll = x.id else shown = x end end
	check("one best in slot trinket you have: the other place shows the first alternative as a BiS option",
		coll == T1 and shown and shown.id == T2 and shown.option == true)
	own[T2] = true
	api.lootGearForget()
	tr = api.lootGearSheet().slots.trinket or {}
	local n = 0
	for _, x in ipairs(tr) do if x.collected then n = n + 1 end end
	check("you have it and an option too: both places collected", #tr == 2 and n == 2)
	api.gearListFor, api.lootOwned, level, api.lootUsableIn, env.C_Item.GetItemInfoInstant = oldList, oldOwned, oldLv, oldUI, oldInst
	api.lootGearForget()
end
-- 3.2.10 (user: "If an item is unique, only suggest it once. For example persuader on fury warriors." / "Ironfoe is a
-- mainhand only weapon. It has to be equiped in the main hand, which would put Persuader in the off-hand.")
do
	local A, B, C = 7101, 7102, 7103 -- (a unique one-hand weapon, another one-hand weapon, a main-hand-only weapon)
	local oldList, oldOwned, oldLv, oldU, oldUI, oldInst = api.gearListFor, api.lootOwned, level, api.lootItemUnique, api.lootUsableIn, env.C_Item.GetItemInfoInstant
	level = 60
	env.C_Item.GetItemInfoInstant = function(id)
		if id == A or id == B then return id, "Weapon", "Mace", "INVTYPE_WEAPON", 1, 2, 4 end
		if id == C then return id, "Weapon", "Mace", "INVTYPE_WEAPONMAINHAND", 1, 2, 4 end
		return oldInst(id)
	end
	local mh = { { id = A, tier = "bis" }, { id = B, tier = "alt" } }
	api.gearListFor = function(slot)
		if slot == 16 then return mh, "level-60 list" end
		if slot == 17 then return { { id = A, tier = "bis" }, { id = B, tier = "alt" } }, "level-60 list" end
		return {}, "level-60 list"
	end
	api.lootOwned = function() return false end
	api.lootUsableIn = function() return true end
	api.lootItemUnique = function(id) return id == A end
	local function sheet() api.lootGearForget(); return api.lootGearSheet().slots end
	local s = sheet()
	check("unique weapon: in the main hand only; the off hand gets the next item",
		s.mainhand and s.mainhand[1].id == A and s.offhand and s.offhand[1].id == B)
	mh = { { id = A, tier = "bis" }, { id = B, tier = "alt" }, { id = C, tier = "alt" } }
	s = sheet()
	check("a main-hand-only weapon (Ironfoe): it takes the main hand, the unique one-hand weapon (Persuader) the off hand",
		s.mainhand and s.mainhand[1].id == C and s.offhand and s.offhand[1].id == A)
	mh = { { id = A, tier = "bis" }, { id = B, tier = "alt" } }
	api.lootItemUnique = function() return false end
	s = sheet()
	check("not unique: the same weapon may show in both hands", s.mainhand and s.mainhand[1].id == A and s.offhand and s.offhand[1].id == A)
	api.gearListFor, api.lootOwned, level, api.lootItemUnique, api.lootUsableIn = oldList, oldOwned, oldLv, oldU, oldUI
	env.C_Item.GetItemInfoInstant = oldInst
	api.lootGearForget()
end
-- 3.2.9 (user: "I still dont see AH Value/Craft Cost on the gearfinder char sheet")
do
	local oldAP, oldCC = api.auctionPrice, api.lootCraftCost
	api.auctionPrice = function() return 721968 end
	api.lootCraftCost = function() return 400000, true end
	local t = api.lootPriceShort(19050) or ""
	check("sheet prices: \"AH 72g  Craft 40g+\"", t:find("AH 72g  Craft 40g+", 1, true) ~= nil)
	api.auctionPrice, api.lootCraftCost = function() return nil end, function() return nil end
	check("sheet prices: none known: nil", api.lootPriceShort(19050) == nil)
	api.auctionPrice, api.lootCraftCost = oldAP, oldCC
end
-- 3.2.9 (user: "Why is Belt of the Archmage not being suggested BIS here?"): a druid can wear a cloth item on its list
do
	local oldUC, oldGII, oldRank, oldPick = env.UnitClass, env.C_Item and env.C_Item.GetItemInfoInstant, api.ourBisRank, api.ourBisPick
	env.UnitClass = function() return "Druid", "DRUID", 11 end
	env.C_Item = env.C_Item or {}
	env.C_Item.GetItemInfoInstant = function(id) return id, "Armor", "Cloth", "INVTYPE_WAIST", 1, 4, 1 end
	api.ourBisRank = function(id) return id == 18405 and "BiS" or nil end
	api.ourBisPick = function() return false end
	check("druid: Belt of the Archmage (cloth, on the Balance list) is usable", api.lootUsable(18405) == true)
	check("druid: a cloth item not on the list is not", api.lootUsable(18406) == false)
	env.UnitClass, env.C_Item.GetItemInfoInstant, api.ourBisRank, api.ourBisPick = oldUC, oldGII, oldRank, oldPick
end
-- 3.2.8 (user: "also show crafted costs for profession items")
do
	local oldAP, oldVC = api.auctionPrice, api.vendorCost
	check("craft reagents: Mantle of the Timbermaw is tailoring with 4 reagents", ns.craftReagents and ns.craftReagents[19050]
		and ns.craftReagents[19050][1] == 8 and #ns.craftReagents[19050] == 9)
	api.vendorCost = function() return nil end
	api.auctionPrice = function(id) return id == 14342 and 10000 or id == 7076 and 2000 or nil end
	local c, miss = api.lootCraftCost(19050)
	check("craft cost: 5 x 1g + 5 x 20s = 6g, and a reagent with no price", c == 60000 and miss == true)
	api.auctionPrice = function() return nil end
	check("craft cost: no price known: nil", api.lootCraftCost(19050) == nil)
	check("craft cost: not crafted: nil", api.lootCraftCost(1) == nil)
	api.auctionPrice, api.vendorCost = oldAP, oldVC
end
check("shopping total: no \"you have\" count", not api.lootShopText():find("you have", 1, true))
-- 3.2.8 (user: "Add to that line if you need a certain reputation level and if you need a certain pvp rank still")
do
	local oldVC, oldLS, oldFS = api.vendorCost, api.lootSources, api.lootFactionStanding
	local oldList, oldOwned, oldLv = api.gearListFor, api.lootOwned, level
	level = 60
	api.gearListFor = function(slot) return slot == 5 and { { id = gid, tier = "bis" } } or {}, "level-60 list" end
	api.lootOwned = function() return false end
	api.lootGearForget()
	api.lootSources = function() return nil end
	api.vendorCost = function() return { m = 15000, r = 7, st = 8, rep = "Test Riders", c = { { n = 10, id = 20558, name = "Mark" } } } end
	api.lootFactionStanding = function() return 5 end
	local t = api.lootShopText()
	check("still to do & buy: the sheet shows the test chest", t ~= "")
	if t ~= "" then
		check("still to do & buy: the label", t:find("Still to do & buy:", 1, true) ~= nil)
		check("still to do & buy: the rank and standing you need", t:find("Rank 7", 1, true) and t:find("Exalted with Test Riders", 1, true))
		check("still to do & buy: gold in whole gold with its coin", t:find("UI-GoldIcon", 1, true) ~= nil)
		check("still to do & buy: marks as have/need", t:find("%d+/%d+") ~= nil)
	else
		print("skip still to do & buy: the sheet shows nothing here")
	end
	api.lootFactionStanding = function() return 8 end
	check("still to do & buy: no standing once you have it", not api.lootShopText():find("Exalted with", 1, true))
	-- 3.2.10 (user: Amulet of the Darkmoon owned, its 1200 tickets still listed): an item you have costs nothing
	if t ~= "" then
		api.lootOwned = function(id) return id == gid end
		api.lootGearForget()
		check("still to do & buy: the chest you have: nothing to buy", api.lootShopText() == "")
	end
	api.vendorCost, api.lootSources, api.lootFactionStanding = oldVC, oldLS, oldFS
	api.gearListFor, api.lootOwned, level = oldList, oldOwned, oldLv
	api.lootGearForget()
end
-- 3.2.8 (user: "Add an arrow when searching item list that will bring you back to the character pane of the gearfinder.")
do
	api.openLootWindow("statsearch")
	local w = named.ForeverTrackerPlusLootWindow
	if w and w.back then
		check("back arrow: shown in a list, the book hidden", w.back.shown == true and w.book.shown == false)
		w.back.scripts.OnClick(w.back)
		check("back arrow: a click goes back to the gear sheet; the arrow hides", w.back.shown == false and w.book.shown == true)
	else
		check("back arrow: the window has it", false)
	end
end
-- 3.2.8 (user: "Why doesn't balance druid have Eye of Orgrimmar and Rune Band of Wizardry as BiS with wowhead as
-- source"): every item of a best in slot cell is best in slot
do
	local f = guides.wowhead_pre.DRUID.Balance.finger -- (3.2.10: the pre-raid list; the current one has raid rings)
	local has = {}
	for _, x in ipairs(f) do has[x] = true end
	check("Wowhead Balance rings: Songstone, Eye of Orgrimmar and Rune Band of Wizardry are all best in slot",
		has[-12543] and has[-12545] and has[-22339])
	-- 3.2.10 (user: "Yes, update them"): Wowhead's raid sets of 12 December come first; an older "BiS" is "Pre-Raid BiS"
	local W, R = guides.wowhead, ns.bisGuideRanks.wowhead
	check("Wowhead raid sets: Arcane head, Feral Tank head (a gear planner set), Balance neck", W.MAGE.Arcane.head[1] == -280455
		and W.DRUID["Feral Tank"].head[1] == -278488 and W.DRUID.Balance.neck[1] == -278495) -- (Feral Tank, 19 Dec: its head table has raid gear now)
	local oldBis = math.abs(guides.wowhead_pre.MAGE.Arcane.head[1])
	check("Wowhead: the pre-raid pick stays as Pre-Raid BiS, not best in slot now", R.MAGE.Arcane[oldBis] == "Pre-Raid BiS"
		and api.bisGuideBisWord("Pre-Raid BiS") == false and api.bisGuideBisWord("BiS") == true)
	local ony
	for _, i in pairs(ns.lootData.instances) do for _, b in ipairs(i.bosses or {}) do
		if b.npc == 10184 then for _, x in ipairs(b.items or {}) do if x == 228166 then ony = true end end end
	end end
	check("Onyxia drops Key to the Kingdom", ony == true)
end
-- 3.2.8 (user: "Our gearfinder should show gear suffixes")
do
	local oldG, oldS, oldSpec, oldSrc = ns.bisGuides, ns.bisGuideSuffixes, api.ourBisSpec, ns.db.gearBisSource
	ns.bisGuides, ns.db.gearBisSource = guides, "wowhead"
	api.ourBisSpec = function() return "WARLOCK", "Affliction" end
	check("suffix: Master's Boots of Shadow Wrath for Affliction", api.ourBisSuffix(10247) == "of Shadow Wrath")
	check("suffix link: the bonus ID in the link", api.lootSuffixLink(10247, "of Shadow Wrath") == "item:10247::::::::::::1:12761"
		and api.lootSuffixLink(10247, nil) == "item:10247")
	ns.bisGuides, api.ourBisSpec, ns.db.gearBisSource = oldG, oldSpec, oldSrc
end
-- 3.2.10 (user: "Take all data"): AtlasLoot v1.6.7
do
	local D = ns.lootData.instances
	local function boss(key, name) for _, b in ipairs(D[key].bosses) do if b.name == name then return b end end end
	local function drops(b, id) for _, x in ipairs(b and b.items or {}) do if x == id then return true end end return false end
	-- (26 Dec: Umbrinoth drops the last five that had no known boss)
	local u = boss("BarrowDeepsRaid", "Umbrinoth")
	check("the last unplaced raid drops are Umbrinoth's", drops(u, 278685) and drops(u, 278915) and drops(u, 278948) and drops(u, 278972)
		and drops(u, 278974) and boss("BarrowDeepsRaid", "Boss not known yet") == nil and boss("BarrowDeepsRaid", "UNCONFIRMED WICH BOSS DROPS THIS") == nil)
	check("Legplates of Mourning: Kathris, not Nythus", drops(boss("MountHyjal", "Kathris the Haunted"), 278474)
		and not drops(boss("MountHyjal", "Nythus the Dreambound"), 278474))
	check("3.3.9: Chaps of Faded Reverie: Nythus, not the Council; Phantom Commander Cloak: Time-Lost Battalion only; three more plans",
		drops(boss("MountHyjal", "Nythus the Dreambound"), 278408) and not drops(boss("MountHyjal", "Council of Thorns"), 278408)
		and drops(boss("MountHyjal", "Time-Lost Battalion"), 278259) and not drops(boss("MountHyjal", "Council of Thorns"), 278259)
		and drops(boss("MountHyjal", "Trash"), 279310) and drops(boss("MountHyjal", "Trash"), 279311) and drops(boss("MountHyjal", "Trash"), 279314))
	local o = boss("OnyxiasLairNew", "Onyxia")
	check("Onyxia keeps her NPC and model", o and o.npc == 10184 and o.d == 8570 and D.OnyxiasLairNew.inst == 249)
	check("Barrow Deeps: says its last 3 bosses need reputation",
		ns.dungeonInfo.BarrowDeepsRaid.where:find("Honored with The Watchers", 1, true) ~= nil)
end
-- 3.3.3 (user: "I am a level 8 mage. None of these are available to me."): the sheet and a slot's list at level 8
do
	local oldL, oldLv60, oldW = level, ns.db.lootLevel60, api.specWeightsFor local oldG = api.gearListFor; api.gearListFor = oldG or function() return {} end
	for _, f in ipairs({ "GearWeights.lua", "LevelGear.lua", "LevelPicks.lua" }) do
		assert(loadfile(dir .. "/Tracker/" .. f, "t", env))("ForeverTrackerPlus", { tracker = ns })
	end
	api.specWeightsFor = function(c) return ns.gearWeights.classes[c].leveling[1][2] end
	level, ns.db.lootLevel60 = 8, nil
	api.lootGearForget()
	local res = api.lootGearSheet()
	local n = 0
	for _, l in pairs(res.slots) do for _, x in ipairs(l) do n = n + 1; if x.tier ~= "level" then n = -99 end end end
	check("level 8: the sheet shows gear for your level", res.level == 8 and n >= 8)
	local okD, err = pcall(api.lootDrawSheet)
	check("level 8: the sheet draws " .. (okD and "" or tostring(err)), okD)
	-- 3.3.4: a slot's levelling trail: your level is the first stop, the best item first; later levels after it
	do
		api.openLootWindow("gearfinder"); api.lootPickTab("gear")
		check("level 8: the score says your level", sh.score.big.text == "8" and sh.score.of.text == "your level")
		if not api.lootSheetPick() then sh.cells[5].scripts.OnClick(sh.cells[5]) end -- (open since an earlier check)
		local tr = win.items.trail
		check("level 8: the slot's list is a trail from your level", tr[1].shown and tr[1].node.shown and tr[1].node.text.text == "8"
			and tr[1].best.shown and not tr[2].best.shown and not tr[2].node.shown and not sh.hero.shown)
		local id = tr[2].id
		tr[2].scripts.OnClick(tr[2], "LeftButton")
		check("level 8: a click shows another item on the sheet, a level item still, marked in the list", sh.cells[5].item.id == id and sh.cells[5].item.tier == "level"
			and sh.cells[5].item.picked and tostring(tr[2].name.text):find("your pick", 1, true) and not tostring(tr[1].name.text):find("your pick", 1, true))
		tr[2].scripts.OnClick(tr[2], "LeftButton")
		check("level 8: again: the automatic one", sh.cells[5].item.id == tr[1].id)
		sh.cells[5].scripts.OnClick(sh.cells[5])
	end
	ns.db.lootLevel60 = true
	api.lootGearForget()
	check("Level 60 picked: the guide lists again", api.lootGearSheet().level == nil)
	-- 3.3.3 (user: "Add 1, 2 and 3": "Export to WoWSims")
	do
		local oldV = api.gearViewClass
		check("export: no button without the exporter addon", not api.sheetExportReady())
		local got
		env.WowSimsExporter = { ExportGear = function(_, items) got = items; return true end }
		assert(loadfile(dir .. "/Tracker/SimData.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
		check("export: ready with the exporter addon", api.sheetExportReady())
		ns.db.lootLevel60 = nil
		api.lootGearForget()
		local sheet = api.lootGearSheet()
		check("export: the level sheet is sent", sheet.waiting > 0 or api.sheetExport() and got ~= nil)
		local items, count = api.sheetExportItems()
		local same, bad = 0, 0
		for inv, x in pairs(items) do
			same = same + 1
			if inv < 1 or inv > 18 or not x.link:find("^item:" .. x.id) or x.enchant then bad = bad + 1 end
		end
		check("export: character slots, item links, no guide enchants below level 60", same == count and same >= 8 and bad == 0)
		api.gearViewClass = function() return "MAGE" end
		check("export: not for another class's view", not api.sheetExportReady() and not api.sheetExport())
		api.gearViewClass, env.WowSimsExporter = oldV, nil
	end
	level, ns.db.lootLevel60, api.specWeightsFor = oldL, oldLv60, oldW; api.gearListFor = oldG
	ns.levelGear = nil
	api.lootGearForget()
end
print(pass and "PASS" or "FAILED")
