-- 3.3.4 (user: "Improve the gear finder functionality. Let the player select gear to show instead within the list. Let
-- the player select enchants."): what you picked for the Gear Finder's sheet: an item for a place ("finger2") and an
-- enchant for a slot ("chest"). Kept per character, class, spec and level mode (db.gearPicks), so another spec's sheet
-- and your sheet while you level keep their own. LootWindow.lua G.applyPicks puts them on the sheet.
local _, root = ...
local ns = root.tracker
local api = ns.api

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function locOf(id)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	local ok, _, _, _, loc = pcall(fn or function() end, id)
	return ok and type(loc) == "string" and not isSecret(loc) and loc or nil
end
local function whose()
	local okN, name = pcall(UnitName or function() end, "player")
	local okR, realm = pcall(GetRealmName or function() end)
	if not okN or type(name) ~= "string" or isSecret(name) then return nil end
	local class, spec
	if api.ourBisSpec then class, spec = api.ourBisSpec() end
	local okL, lv = pcall(UnitLevel or function() end, "player")
	local max = api.gearAt60 and api.gearAt60() or okL and type(lv) == "number" and not isSecret(lv) and lv >= 60
	return table.concat({ name .. "-" .. (okR and type(realm) == "string" and realm or "?"), tostring(class), tostring(spec), max and "60" or "level" }, "|")
end
-- the picks of the sheet shown now: { g = { [place] = item ID }, e = { [slot] = { e, s, i, n } } }; make: also when none
local function here(make)
	local db = ns.db
	if not db then return nil end
	local function get()
		local k = whose()
		if not k then return nil end
		if type(db.gearPicks) ~= "table" then
			if not make then return nil end
			db.gearPicks = {}
		end
		local t = db.gearPicks[k]
		if type(t) ~= "table" and make then t = {}; db.gearPicks[k] = t end
		if type(t) ~= "table" then return nil end
		t.g, t.e = type(t.g) == "table" and t.g or {}, type(t.e) == "table" and t.e or {}
		return t
	end
	return (api.gearWithView or function(fn) return fn() end)(get)
end
local function changed()
	if api.lootGearForget then api.lootGearForget() end
end
-- the item picked for a slot's place (1, or 2 for the second ring and trinket), or nil
function api.gearPick(sk, place)
	local t = here()
	return t and t.g[sk .. (place or 1)] or nil
end
function api.gearPickSet(sk, place, id)
	local t = here(true)
	if not t then return end
	place = place or 1
	if type(id) == "number" then
		-- (one ring cannot be on both fingers)
		for k, v in pairs(t.g) do if v == id and (k:match("^%a+") == sk or api.lootItemUnique and api.lootItemUnique(id)) then t.g[k] = nil end end
		-- (a two-hand weapon leaves no off hand)
		if sk == "mainhand" and locOf(id) == "INVTYPE_2HWEAPON" then t.g.offhand1 = nil
		elseif sk == "offhand" and t.g.mainhand1 and locOf(t.g.mainhand1) == "INVTYPE_2HWEAPON" then t.g.mainhand1 = nil end
	end
	t.g[sk .. place] = id
	changed()
end
-- the picked items as a set: the automatic choice leaves them out
function api.gearPickIDs()
	local t, out = here(), {}
	for _, id in pairs(t and t.g or {}) do out[id] = true end
	return out
end
-- "two": a two-hand weapon is picked; "one": a one-hand weapon or an off hand is; nil: neither
function api.gearPickHand()
	local t = here()
	if not t then return nil end
	if t.g.mainhand1 then return locOf(t.g.mainhand1) == "INVTYPE_2HWEAPON" and "two" or "one" end
	return t.g.offhand1 and "one" or nil
end
-- the enchant picked for a slot: our data's entry { e, s, i, n, ... }, else what was kept of it; nil: none
local function same(a, b)
	if a.e and b.e then return a.e == b.e and (a.i or 0) == (b.i or 0) and (a.s or 0) == (b.s or 0) end
	return (a.s ~= nil and a.s == b.s) or (a.i ~= nil and a.i == b.i)
end
api.gearEnchSame = same
function api.gearEnchPick(sk)
	local t = here()
	local p = t and t.e[sk]
	if type(p) ~= "table" then return nil end
	for _, o in ipairs(ns.lootData and ns.lootData.enchants or {}) do if same(o, p) then return o end end
	return p
end
function api.gearEnchPickSet(sk, o)
	local t = here(true)
	if not t then return end
	t.e[sk] = type(o) == "table" and { e = o.e, s = o.s, i = o.i, n = o.n } or nil
	changed()
end
function api.gearPickClear()
	local t = here()
	if t then t.g, t.e = {}, {} end
	changed()
end
