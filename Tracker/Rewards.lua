-- 3.2 Rewards: on a quest's reward choice
--   a green arrow on each reward that is better than what you wear (db.rewardArrow): its main stat, stamina, armor
--     and weapon damage, weighed for your class (or the stat you pick, db.rewardStat), against the item in the same
--     slot (the weaker one for rings, trinkets and one-hand weapons); armor your class cannot wear is never an upgrade.
--   a disenchant icon on each reward that can be disenchanted (db.rewardDisenchant): green or better armor and
--     weapons; hover the reward: what it most likely disenchants into (the game's well-known level ranges).
--   auto pick (db.autoReward, off by default): with "Turn in finished quests" on (AutoQuest.lua), the best upgrade
--     ("upgrade", the reward that sells for the most when none is better) or the reward that sells for the most
--     ("value") is taken for you. Shift held: you pick, as every automation.
--   3.2.6: "sells for the most" uses the auction price (TradeSkillMaster or Auctionator) when it is higher.
-- CONSTRAINT: GetNumQuestChoices, GetQuestItemLink and GetQuestReward are old globals (not in the Forever ledger):
-- each is checked before use. An item whose data is not loaded yet makes the pick wait (asked again shortly).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function g(name) local fn = rawget(_G, name); return type(fn) == "function" and fn or nil end
local function itemInfo(link)
	local fn = (C_Item and C_Item.GetItemInfo) or g("GetItemInfo")
	if not fn or not link then return nil end
	local ok, name, _, quality, ilvl, minLevel, _, _, _, equipLoc, _, price, classID, subclassID = pcall(fn, link)
	if not ok or name == nil then return nil end
	return { quality = tonumber(quality) or 0, ilvl = tonumber(ilvl) or 0, minLevel = tonumber(minLevel) or 0,
		equipLoc = equipLoc, price = tonumber(price) or 0, classID = tonumber(classID), subclassID = tonumber(subclassID) }
end
local function itemStats(link)
	local fn = (C_Item and C_Item.GetItemStats) or g("GetItemStats")
	if not fn or not link then return {} end
	local ok, stats = pcall(fn, link)
	return ok and type(stats) == "table" and stats or {}
end

---------------------------------------------------------------------------------------------------------------------
-- Scoring
---------------------------------------------------------------------------------------------------------------------
local CLASS_STAT = { WARRIOR = "str", PALADIN = "str", DEATHKNIGHT = "str", HUNTER = "agi", ROGUE = "agi",
	DRUID = "agi", SHAMAN = "int", PRIEST = "int", MAGE = "int", WARLOCK = "int", MONK = "agi" }
local STAT_KEY = { str = "ITEM_MOD_STRENGTH_SHORT", agi = "ITEM_MOD_AGILITY_SHORT", int = "ITEM_MOD_INTELLECT_SHORT",
	spi = "ITEM_MOD_SPIRIT_SHORT", sta = "ITEM_MOD_STAMINA_SHORT" }
-- the heaviest armor each class wears (Enum.ItemArmorSubclass: 1 cloth, 2 leather, 3 mail, 4 plate), and from what level
local ARMOR = { WARRIOR = { 3, 4, 40 }, PALADIN = { 3, 4, 40 }, DEATHKNIGHT = { 4 }, HUNTER = { 2, 3, 40 },
	SHAMAN = { 2, 3, 40 }, ROGUE = { 2 }, DRUID = { 2 }, MONK = { 2 }, PRIEST = { 1 }, MAGE = { 1 }, WARLOCK = { 1 } }
local SHIELD_CLASSES = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local SLOTS = { INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
	INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
	INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
	INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 } }

local function myClass()
	local ok, _, file = pcall(UnitClass, "player")
	return ok and not isSecret(file) and file or "WARRIOR"
end
local function mainStat()
	local pick = db and db.rewardStat
	if pick and pick ~= "auto" and STAT_KEY[pick] then return pick end
	return CLASS_STAT[myClass()] or "str"
end
api.rewardMainStat = mainStat
-- 3.3.4: a weapon ("id" known) also asks LootExtras.lua, which knows the weapons each class can use: an axe is no
-- upgrade for a mage
local function canWear(info, id)
	if not info then return false end
	if info.classID == 2 and id and api.lootUsable and not api.lootUsable(id) then return false end
	if info.classID == 4 then -- armor
		local sub = info.subclassID
		if sub == 6 then return SHIELD_CLASSES[myClass()] == true end
		if sub and sub >= 1 and sub <= 4 then
			local a = ARMOR[myClass()] or { 1 }
			local best = a[1]
			if a[2] and (UnitLevel("player") or 1) >= (a[3] or 1) then best = a[2] end
			return sub <= best
		end
	end
	return true
end
-- 3.2.6 (user: "Pawn and stat weights"): how items are scored (db.upgradeScore): "auto" (Pawn when it is loaded and
-- has a scale on, else the simple score), "simple", "pawn" (Pawn's public PawnGetItemData and
-- PawnGetSingleValueFromItem with your first visible scale; nothing of Pawn is copied) or "weights" (your own stat
-- weights, db.statWeights, set on Quests > Rewards). The same score drives the reward arrows, the auto pick, the loot
-- journal's arrows and the Gear finder.
local WEIGHTS = { -- the stats you can weigh: parts of the game's stat keys (GetItemStats)
	{ key = "str", name = "Strength", m = { "STRENGTH" } }, { key = "agi", name = "Agility", m = { "AGILITY" } },
	{ key = "sta", name = "Stamina", m = { "STAMINA" } }, { key = "int", name = "Intellect", m = { "INTELLECT" } },
	{ key = "spi", name = "Spirit", m = { "SPIRIT" } }, { key = "ap", name = "Attack Power", m = { "ATTACK_POWER" } },
	{ key = "sp", name = "Spell Damage", m = { "SPELL_DAMAGE", "SPELL_POWER" } }, { key = "heal", name = "Healing", m = { "HEALING" } },
	{ key = "crit", name = "Critical Strike", m = { "CRIT" } }, { key = "hit", name = "Hit", m = { "HIT" } },
	{ key = "mp5", name = "Mana per 5 sec.", m = { "MANA_REGEN", "POWER_REGEN0" } }, { key = "def", name = "Defense", m = { "DEFENSE" } },
	{ key = "armor", name = "Armor", m = { "RESISTANCE0_NAME" } }, { key = "dps", name = "Weapon damage per second", m = { "DAMAGE_PER_SECOND" } },
}
api.statWeightList = WEIGHTS
-- the starting weights: the simple score's (your class's main stat 1, stamina 0.6, spirit 0.3 for casters, armor 0.03,
-- weapon damage per second 3)
function api.defaultStatWeights()
	local main = CLASS_STAT[myClass()] or "str"
	local w = { sta = 0.6, armor = 0.03, dps = 3 }
	w[main] = 1
	if main == "int" then w.spi = 0.3 end
	return w
end
local function weights()
	if not db then return api.defaultStatWeights() end
	if type(db.statWeights) ~= "table" then db.statWeights = api.defaultStatWeights() end
	return db.statWeights
end
local function weightScore(link)
	local s = itemStats(link)
	local w = weights()
	local total = 0
	for k, v in pairs(s) do
		v = tonumber(v) or 0
		if type(k) == "string" and v ~= 0 then
			for _, st in ipairs(WEIGHTS) do
				local found = false
				for _, part in ipairs(st.m) do if k:find(part, 1, true) then found = true end end
				if found then total = total + v * (tonumber(w[st.key]) or 0); break end
			end
		end
	end
	return total
end
-- Pawn's first visible scale: its name and its shown name, or nil (asked again after 2 seconds at most)
local pawnCache = { at = nil }
local function pawnScaleNow()
	local list = g("PawnGetAllScalesEx")
	if not list or not g("PawnGetItemData") or not g("PawnGetSingleValueFromItem") or not rawget(_G, "PawnIsInitialized") then return nil end
	local ok, scales = pcall(list)
	if not ok or type(scales) ~= "table" then return nil end
	for _, sc in ipairs(scales) do
		if type(sc) == "table" and sc.IsVisible and type(sc.Name) == "string" then return sc.Name, sc.LocalizedName or sc.Name end
	end
	return nil
end
local function pawnScale()
	local now = GetTime and GetTime() or 0
	if pawnCache.at and now - pawnCache.at < 2 then return pawnCache.name, pawnCache.shown end
	pawnCache.at = now
	pawnCache.name, pawnCache.shown = pawnScaleNow()
	return pawnCache.name, pawnCache.shown
end
local function pawnScore(link, scale)
	local okD, item = pcall(PawnGetItemData, link)
	if not okD or type(item) ~= "table" then return 0 end
	local okV, v = pcall(PawnGetSingleValueFromItem, item, scale)
	return okV and tonumber(v) or 0
end
-- 3.2.6 (user: "Yes, weights"): your spec's stat weights (GearWeights.lua, from Geared Forever): the talent tree
-- with the most points; level 60 = its raid weights, below 60 = its curve at your level, no talent points = the
-- class's leveling curve. Ratings count per 1 %; spell and melee hit (and crit) count at the higher weight; spell power
-- at the higher of its damage and healing weights; weapon damage per second by hand (main, off hand, ranged, wand).
local function curveAt(curve, level)
	if type(curve) ~= "table" or #curve == 0 then return nil end
	local a, b = curve[1], curve[#curve]
	if level <= a[1] then b = a
	elseif level >= b[1] then a = b
	else
		for i = 1, #curve - 1 do
			if level >= curve[i][1] and level <= curve[i + 1][1] then a, b = curve[i], curve[i + 1]; break end
		end
	end
	local t = b[1] > a[1] and (level - a[1]) / (b[1] - a[1]) or 0
	local out = {}
	for k, v in pairs(a[2]) do out[k] = v + ((b[2][k] or 0) - v) * t end
	for k, v in pairs(b[2]) do if out[k] == nil then out[k] = v * t end end
	return out
end
-- 3.3.3 (user: "Add an option for the user to choose their stat weight source."): db.weightSource "wowsims": WoWSims'
-- weights (SimData.lua) at level 60, for the specs it has; "geared" (nil) and every other case: Geared Forever's.
-- A picked spec that shares its talent tree with another (Feral Tank, Survival Melee, Shockadin) has its own weights.
local SIM_NAME = { ["Feral (Cat)"] = "Feral DPS" }
local function simWeights(class, tree, name)
	local S = db and db.weightSource == "wowsims" and ns.simWeights and ns.simWeights[class]
	if not (S and name) then return nil end
	local OTHER = { DRUID2 = "Feral Tank", HUNTER3 = "Survival Melee", PALADIN3 = "Shockadin" }
	local other, picked = OTHER[class .. tostring(tree)], api.ourBisSpecPicked and api.ourBisSpecPicked()
	if other and picked == other and S[other] then return S[other], other end
	name = SIM_NAME[name] or name
	return S[name], name
end
local simpleScore -- (below)
local specCache = { key = nil }
function api.specWeights()
	local G = ns.gearWeights
	if type(G) ~= "table" then return nil end
	local class, tree
	if api.ourTalentTree then class, tree = api.ourTalentTree() end
	local c = class and G.classes[class]
	if not c then return nil end
	local okL, level = pcall(UnitLevel, "player")
	level = okL and type(level) == "number" and not isSecret(level) and level or 60
	local key = class .. tostring(tree) .. level .. tostring(db and db.weightSource)
		.. tostring(tree and api.ourBisSpecPicked and api.ourBisSpecPicked())
	if specCache.key == key then return specCache.w, specCache.name, specCache.sim end
	local spec = tree and c[tree]
	local w, sim, simName
	if spec and level >= 60 then
		sim, simName = simWeights(class, tree, spec.name)
		w = sim or spec.raid
	elseif spec then w = curveAt(spec.curve, level)
	else w = curveAt(c.leveling, level) end
	specCache.key, specCache.w, specCache.name = key, w, sim and simName or spec and spec.name or "Leveling"
	specCache.sim = sim and "WoWSims" or nil
	return w, specCache.name, specCache.sim
end
-- 3.3.3: the weights of a class ("MAGE") and spec name ("Fire"; nil or unknown: its leveling weights) at a level
function api.specWeightsFor(class, spec, level)
	local c = class and ns.gearWeights and ns.gearWeights.classes[class]
	if not c then return nil end
	if type(spec) == "string" then
		for i = 1, 3 do
			local t = c[i]
			if t and (spec:find(t.name, 1, true) == 1 or (t.name:find("^Feral") and spec:find("^Feral"))) then
				return level >= 60 and t.raid or curveAt(t.curve, level)
			end
		end
	end
	return curveAt(c.leveling, level)
end
local function specScore(link, weights) -- weights: another spec's; nil: yours
	local G, W = ns.gearWeights, weights or api.specWeights()
	if not (G and W) then return simpleScore(link) end
	local info = itemInfo(link)
	local loc = info and info.equipLoc or ""
	local off = loc == "INVTYPE_WEAPONOFFHAND" or loc == "INVTYPE_HOLDABLE" or loc == "INVTYPE_SHIELD"
	local melee = loc == "INVTYPE_WEAPON" or loc == "INVTYPE_2HWEAPON" or loc == "INVTYPE_WEAPONMAINHAND"
	local wand = info and info.classID == 2 and info.subclassID == 19
	local total = 0
	for k, v in pairs(itemStats(link)) do
		local s = G.keys[k]
		v = tonumber(v)
		if s and v and v ~= 0 then
			local w
			if s == "dps" then
				w = (off and (W.dpsoh or (W.dpsmelee or 0) * 0.5)) or (melee and W.dpsmelee) or (wand and W.dpswand)
					or W.dpsranged or W.dps or 0
			elseif s == "hit" or s == "shit" then w = math.max(W.hit or 0, W.shit or 0)
			elseif s == "crit" or s == "scrit" then w = math.max(W.crit or 0, W.scrit or 0)
			elseif k == "ITEM_MOD_SPELL_POWER_SHORT" then w = math.max(W.sp or 0, W.heal or 0)
			else w = W[s] or 0 end
			if w > 0 then total = total + (G.rating[s] and v / G.rating[s] or v) * w end
		end
	end
	return total
end
api.specScore = specScore -- (tests)
-- 3.2.6 (user picked "Enchants for the gear planner"): an enchant's stats by your spec's weights (VendorData.lua:
-- GetItemStats keys; PCT_<key> = that rating in percent; WEAPON_DAMAGE = flat damage, as about damage / 2.5 per
-- second); nil without weights
function api.specStatsScore(stats)
	local G, W = ns.gearWeights, api.specWeights()
	if not (G and W and type(stats) == "table") then return nil end
	local total = 0
	for k, v in pairs(stats) do
		v = tonumber(v) or 0
		local pct = type(k) == "string" and k:match("^PCT_(.+)$")
		local s = G.keys[pct or k]
		if k == "WEAPON_DAMAGE" then
			total = total + v / 2.5 * (W.dpsmelee or W.dps or W.dpsranged or 0)
		elseif s then
			local w
			if s == "hit" or s == "shit" then w = math.max(W.hit or 0, W.shit or 0)
			elseif s == "crit" or s == "scrit" then w = math.max(W.crit or 0, W.scrit or 0)
			elseif (pct or k) == "ITEM_MOD_SPELL_POWER_SHORT" then w = math.max(W.sp or 0, W.heal or 0)
			else w = W[s] or 0 end
			if w > 0 then total = total + ((not pct and G.rating[s]) and v / G.rating[s] or v) * w end
		end
	end
	return total
end
-- the way items are scored now: "pawn" (with the scale), "spec", "weights" or "simple"
local function scoreMode()
	local mode = db and db.upgradeScore or "auto"
	if mode == "auto" or mode == "pawn" then
		local scale, shown = pawnScale()
		if scale then return "pawn", scale, shown end
		if mode == "pawn" then return "simple" end
		return ns.gearWeights and "spec" or "simple"
	end
	if mode == "weights" then return "weights" end
	if mode == "spec" and ns.gearWeights then return "spec" end
	return "simple"
end
function api.upgradeScoreName()
	local mode, _, shown = scoreMode()
	if mode == "pawn" then return "Pawn: " .. tostring(shown) end
	if mode == "weights" then return "your stat weights" end
	if mode == "spec" then
		local _, name, sim = api.specWeights()
		return ("your spec's weights (%s%s)"):format(name or "?", sim and (", " .. sim) or "")
	end
	return "the simple score"
end
-- main stat 1, stamina 0.6, spirit 0.3 for casters, armor 0.03, weapon damage per second 3
function simpleScore(link)
	local s = itemStats(link)
	local main = mainStat()
	local function v(key) return tonumber(s[key]) or 0 end
	local total = v(STAT_KEY[main]) + v(STAT_KEY.sta) * 0.6 + v("RESISTANCE0_NAME") * 0.03
		+ v("ITEM_MOD_DAMAGE_PER_SECOND_SHORT") * 3
	if main == "int" then total = total + v(STAT_KEY.spi) * 0.3 end
	return total
end
local function score(link)
	local mode, scale = scoreMode()
	if mode == "pawn" then return pawnScore(link, scale) end
	if mode == "weights" then return weightScore(link) end
	if mode == "spec" then return specScore(link) end
	return simpleScore(link)
end
api.rewardScore = score
local function wornLoc(slot)
	local ok, link = pcall(GetInventoryItemLink, "player", slot)
	local info = ok and type(link) == "string" and itemInfo(link)
	return info and info.equipLoc or nil
end
-- what the item would take the place of. 3.3.4: a one-hand weapon counts for the off hand only when you can wear one
-- there, and with a two-hand weapon on, a weapon for one hand has to beat that weapon (the empty off hand counted as
-- 0, so every one-hander was an upgrade); a two-hander has to beat both hands
local MAIN, BOTH = { 16 }, { 16, 17, sum = true }
local function slotsFor(info)
	local loc = info and info.equipLoc or ""
	local slots = SLOTS[loc]
	if not slots then return nil end
	if loc == "INVTYPE_2HWEAPON" then return BOTH end
	if slots[1] == 16 or slots[1] == 17 then
		if wornLoc(16) == "INVTYPE_2HWEAPON" then return MAIN end
		if loc == "INVTYPE_WEAPON" and not (api.lootDualWield and api.lootDualWield()) then return MAIN end
	end
	return slots
end
local equippedScore
function equippedScore(slots)
	if slots.sum then return equippedScore({ slots[1] }) + equippedScore({ slots[2] }) end
	local worst
	for _, slot in ipairs(slots) do
		local ok, link = pcall(GetInventoryItemLink, "player", slot)
		local sc = (ok and type(link) == "string") and score(link) or 0
		if worst == nil or sc < worst then worst = sc end
	end
	return worst or 0
end
local DE_GREEN = { { 15, "Strange Dust, Lesser Magic Essence" }, { 20, "Strange Dust, Greater Magic Essence" },
	{ 25, "Strange Dust, Lesser Astral Essence" }, { 30, "Soul Dust, Greater Astral Essence" },
	{ 35, "Soul Dust, Lesser Mystic Essence" }, { 40, "Vision Dust, Greater Mystic Essence" },
	{ 45, "Vision Dust, Lesser Nether Essence" }, { 50, "Dream Dust, Greater Nether Essence" },
	{ 55, "Dream Dust, Lesser Eternal Essence" }, { 999, "Illusion Dust, Greater Eternal Essence" } }
local DE_BLUE = { { 25, "Small Glimmering Shard" }, { 30, "Large Glimmering Shard" }, { 35, "Small Glowing Shard" },
	{ 40, "Large Glowing Shard" }, { 45, "Small Radiant Shard" }, { 50, "Large Radiant Shard" },
	{ 55, "Small Brilliant Shard" }, { 999, "Large Brilliant Shard" } }
local function disenchantText(info)
	if not info or not (info.classID == 2 or info.classID == 4) or info.quality < 2 then return nil end
	-- (what players got in WoW Forever): a blue up to item level 20 gives dust or essence like a green, an epic gives
	-- a Nexus Crystal from item level 56 and shards below it, a green weapon of 21-30 still Greater Magic Essence
	if info.quality >= 4 and info.ilvl >= 56 then return "Nexus Crystal" end
	if info.quality == 2 and info.classID == 2 and info.ilvl > 20 and info.ilvl <= 30 then
		return (info.ilvl <= 25 and "Strange Dust" or "Soul Dust") .. ", Greater Magic Essence"
	end
	local list = (info.quality == 2 or info.quality == 3 and info.ilvl <= 20) and DE_GREEN or DE_BLUE
	for _, r in ipairs(list) do if info.ilvl <= r[1] then return r[2] end end
	return nil
end
api.rewardDisenchantText = disenchantText
-- 3.2.6 (user: "Gear finder"): how much better an item is than what you wear in its slot (the same score as the
-- reward arrows); nil: not gear, armor you cannot wear, or not loaded yet (pending true)
function api.itemUpgradeGain(link)
	local info = itemInfo(link)
	if not info then return nil, true end
	local slots = slotsFor(info)
	if not slots or not canWear(info, tonumber(tostring(link):match("item:(%d+)"))) then return nil end
	-- (3.2.6 gear finder sheet: the third value is what you wear's score, for the gain in percent)
	local base = equippedScore(slots)
	return score(link) - base, nil, base
end

-- every reward choice: { link, info, value, gain, upgrade, de }; pending: an item's data is not loaded yet
function api.rewardChoices()
	local out, pending = {}, false
	local num, getLink = g("GetNumQuestChoices"), g("GetQuestItemLink")
	if not (num and getLink) then return out, false end
	local okN, n = pcall(num)
	n = okN and tonumber(n) or 0
	for i = 1, n do
		local ok, link = pcall(getLink, "choice", i)
		link = ok and type(link) == "string" and link or nil
		local info = itemInfo(link)
		if not info then pending = true end
		local count = 1
		local getInfo = g("GetQuestItemInfo")
		if getInfo then local okC, _, _, c = pcall(getInfo, "choice", i); count = okC and tonumber(c) or 1 end
		-- 3.2.6 (user): with TradeSkillMaster or Auctionator, the auction price when it is higher than the vendor's
		-- (a soulbound reward has no auction price, so its vendor price stays)
		local price = info and info.price or 0
		local id = link and tonumber(link:match("item:(%d+)"))
		local ah = id and api.auctionPrice and api.auctionPrice(id)
		if ah and ah > price then price = ah end
		local r = { index = i, link = link, info = info, value = info and price * math.max(count, 1) or 0, auction = ah }
		local slots = info and slotsFor(info)
		if slots and canWear(info, id) then
			r.gain = score(link) - equippedScore(slots)
			r.upgrade = r.gain > 0.5
		end
		r.de = disenchantText(info)
		out[i] = r
	end
	return out, pending
end
-- the choice to take: mode "upgrade" (best gain; else the most valuable) or "value"
function api.pickReward(mode)
	local list, pending = api.rewardChoices()
	if #list < 2 then return nil end
	if pending then return nil, true end
	local best
	if mode == "upgrade" then
		for _, r in ipairs(list) do
			if r.upgrade and (not best or r.gain > best.gain) then best = r end
		end
	end
	if not best then
		for _, r in ipairs(list) do if not best or r.value > best.value then best = r end end
	end
	return best and best.index or nil
end

---------------------------------------------------------------------------------------------------------------------
-- Marks on the reward buttons
---------------------------------------------------------------------------------------------------------------------
local marks = {}
local function rewardButton(i)
	local frame = rawget(_G, "QuestInfoRewardsFrame")
	if frame and type(frame.RewardButtons) == "table" then
		for _, b in ipairs(frame.RewardButtons) do
			if b.type == "choice" and b.GetID and b:GetID() == i and b:IsShown() then return b end
		end
	end
	local b = rawget(_G, "QuestInfoRewardsFrameQuestInfoItem" .. i)
	if b and (b.type == nil or b.type == "choice") then return b end
	return nil
end
local function markFor(button)
	local m = marks[button]
	if m then return m end
	m = CreateFrame("Frame", nil, button)
	m:SetAllPoints()
	m:SetFrameLevel(button:GetFrameLevel() + 6)
	m:EnableMouse(false)
	m.arrow = m:CreateTexture(nil, "OVERLAY")
	m.arrow:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
	m.arrow:SetTexCoord(0, 1, 1, 0) -- pointing up
	m.arrow:SetSize(16, 16)
	m.arrow:SetPoint("BOTTOMLEFT", m, "BOTTOMLEFT", 22, 0)
	m.de = m:CreateTexture(nil, "OVERLAY")
	m.de:SetTexture("Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Shard")
	m.de:SetSize(13, 13)
	m.de:SetPoint("TOPLEFT", m, "TOPLEFT", 1, -1)
	if button.HookScript then
		button:HookScript("OnEnter", function(self)
			local d = marks[self] and marks[self].data
			if not (d and GameTooltip:IsOwned(self)) then return end
			if d.upgrade and db.rewardArrow ~= false then GameTooltip:AddLine("Upgrade for you", 0.3, 1, 0.3) end
			if d.de and db.rewardDisenchant ~= false then GameTooltip:AddLine("Disenchants into: " .. d.de, 0.75, 0.55, 1, true) end
			GameTooltip:Show()
		end)
	end
	marks[button] = m
	return m
end
local function hideMarks() for _, m in pairs(marks) do m:Hide(); m.data = nil end end
local retries = 0
local function markRewards()
	hideMarks()
	if not db or (db.rewardArrow == false and db.rewardDisenchant == false) then return end
	local list, pending = api.rewardChoices()
	for i, r in ipairs(list) do
		local b = rewardButton(i)
		if b then
			local m = markFor(b)
			m.data = r
			m.arrow:SetShown(db.rewardArrow ~= false and r.upgrade == true)
			m.de:SetShown(db.rewardDisenchant ~= false and r.de ~= nil)
			m:Show()
		end
	end
	if pending and retries < 4 then
		retries = retries + 1
		C_Timer.After(0.4, function() pcall(markRewards) end)
	end
end
api.rewardMark = markRewards -- (tests)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", ftpTimed("Tracker/Rewards", function(_, event)
	if event == "QUEST_COMPLETE" then
		retries = 0
		C_Timer.After(0.05, function() pcall(markRewards) end)
	else
		hideMarks()
	end
end))
ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	for _, e in ipairs({ "QUEST_COMPLETE", "QUEST_FINISHED" }) do pcall(events.RegisterEvent, events, e) end
end

---------------------------------------------------------------------------------------------------------------------
-- Settings: Helpers > Rewards
---------------------------------------------------------------------------------------------------------------------
api.pageDeclarers = api.pageDeclarers or {}
api.pageDeclarers[#api.pageDeclarers + 1] = function(k)
	k.page("rewards", "quests", "Rewards")
	k.pageByKey.rewards.cardTitle = "Picking a quest reward"
	k.heading("Marks")
	k.check("Arrow on upgrades (also in the Gear Finder)", function() return db.rewardArrow ~= false end,
		function(v) db.rewardArrow = v and true or false end)
	k.help("a green arrow on a reward, and on a Gear Finder item, that is better than what you wear")
	k.check("Star on quests with your best item", function() return db.bestRewardMark ~= false end,
		function(v) db.bestRewardMark = v and true or false; if api.bestRewardRebuild then api.bestRewardRebuild() end; if api.applyLayout then api.applyLayout() end end)
	k.help("a gold star on a quest in the tracker when its reward is the best item you can get now for a slot (below level 60, as the Gear Finder)")
	k.choice("Stat to weigh", function()
		return { { "auto", "Your class's" }, { "str", "Strength" }, { "agi", "Agility" }, { "int", "Intellect" },
			{ "spi", "Spirit" }, { "sta", "Stamina" } }
	end, function() return db.rewardStat or "auto" end, function(v) db.rewardStat = v end,
		function() return db.rewardArrow ~= false or (db.autoReward or "off") == "upgrade" end, 24)
	-- 3.2.6 (user: "Pawn and stat weights")
	k.choice("Score items with", function()
		return { { "auto", "Pawn if loaded, else my spec's weights" }, { "spec", "My spec's weights" },
			{ "simple", "Simple (main stat, stamina)" }, { "pawn", "Pawn" }, { "weights", "My stat weights" } }
	end, function() return db.upgradeScore or "auto" end, function(v) db.upgradeScore = v end, nil, 24)
	k.help("for the green arrows, the auto pick, and the Gear Finder. Pawn uses your first scale that is on in Pawn. My spec's weights: the weights for your talent tree with the most points, at your level")
	-- 3.3.3 (user: "Add an option for the user to choose their stat weight source.")
	k.choice("Stat weights from", function()
		return { { "geared", "Geared Forever" }, { "wowsims", "WoWSims" } }
	end, function() return db.weightSource == "wowsims" and "wowsims" or "geared" end, function(v)
		db.weightSource = v == "wowsims" and v or nil
		if api.lootChanged then api.lootChanged() end
	end, function() local m = db.upgradeScore or "auto"; return m == "auto" or m == "spec" end, 24)
	k.help("for \"My spec's weights\". WoWSims has level 60 weights only, and none for Mage, Warlock, Restoration, or Holy and Protection Paladin: there, and below level 60, Geared Forever's are used")
	local function weightsOn() return db.upgradeScore == "weights" end
	for _, st in ipairs(WEIGHTS) do
		local max, step = 3, 0.05
		if st.key == "armor" then max, step = 0.2, 0.01 elseif st.key == "dps" then max, step = 6, 0.1 end
		k.slider(st.name, 0, max, step, "%.2f", function() return tonumber(weights()[st.key]) or 0 end,
			function(v) weights()[st.key] = v end, weightsOn, 48)
	end
	k.buttons("Weights for my class", {
		{ "Weights for my class", function() db.statWeights = api.defaultStatWeights(); if k.refresh then k.refresh() end end, 170 },
	})
	k.help("puts the weights back to your class's simple score. Then set the stats your spec needs, for example Hit and Critical Strike")
	k.check("Disenchant icon", function() return db.rewardDisenchant ~= false end,
		function(v) db.rewardDisenchant = v and true or false end)
	k.help("on rewards that can be disenchanted; hover to see what they most likely give")
	k.heading("Auto pick")
	k.choice("Pick the reward for me", function()
		return { { "off", "Off: I pick" }, { "upgrade", "Best upgrade" }, { "value", "Sells for the most" } }
	end, function() return db.autoReward or "off" end, function(v) db.autoReward = v end)
	k.help("needs \"Turn in finished quests\" (Helpers > NPCs). Picks the best upgrade, else the most valuable reward. Hold Shift to pick yourself.")
	k.pageByKey.rewards.reset = k.reset
end
