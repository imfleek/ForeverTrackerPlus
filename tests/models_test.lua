-- Target circles show the creature's flat portrait before the unit is seen: npc id from a sighting (kept) or Questie's name index
local A = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local timers = {}
_G.C_Timer = { After = function(_, f) timers[#timers + 1] = f end }
local function run() local n = 0 while #timers > 0 and n < 1000 do n = n + 1; table.remove(timers, 1)() end end
_G.strsplit = function(sep, s)
	local out = {}
	for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
	return table.unpack(out)
end
_G.geterrorhandler = function() return print end

local function newFrame(kind)
	local f = { kind = kind, shown = true, scripts = {}, level = 1, w = 0, h = 0 }
	function f:Hide() self.shown = false end
	function f:Show() self.shown = true end
	function f:IsShown() return self.shown end
	function f:SetParent(p) self.parent = p end
	function f:GetParent() return self.parent end
	function f:ClearAllPoints() end
	function f:SetPoint() end
	function f:SetSize(w, h) self.w, self.h = w, h end
	function f:SetFrameLevel(l) self.level = l end
	function f:GetFrameLevel() return self.level end
	function f:EnableMouse() end
	if kind == "PlayerModel" then
		function f:SetCreature(id) self.creature = id; self.creatureCalls = (self.creatureCalls or 0) + 1 end
		function f:SetPortraitZoom(z) self.zoom = z end
		function f:SetKeepModelOnHide() end
		function f:ClearModel() self.creature = nil end
		function f:HasScript(name) return name == "OnModelLoaded" end
		function f:SetScript(name, fn) self.scripts[name] = fn end
	end
	return f
end
local created = 0
_G.CreateFrame = function(kind, _, parent)
	if kind == "PlayerModel" then created = created + 1 end
	local f = newFrame(kind); f.parent = parent; return f
end
_G.UIParent = newFrame("Frame")

local units = {}
_G.UnitExists = function(t) return units[t] ~= nil end
_G.UnitGUID = function(t) return units[t] and units[t].guid end
local sighting
local marks = {}
local ns = { db = {}, isSecret = function() return false end,
	onUnitSighting = function(f) sighting = f end,
	setMark = function(button) marks[#marks + 1] = button end }
ns.rxp = { GetUnitName = function(t) return units[t] and units[t].name end }
local root = { objectives = ns }

-- Questie's database, name index built in slices (a coroutine that yields)
local built, slices = false, 0
_G.LibQuestieDB = { Npc = {
	BuildNameIndexAsync = function(n) for _ = 1, 3 do slices = slices + 1; coroutine.yield() end built = true end,
	IdsByName = function(name) assert(built, "index read before built"); return name == "Kobold Vermin" and { 6 } or nil end,
} }
assert(loadfile(A .. "/Objectives/circle/Models.lua"))("x", root)
check("loaded with a sighting listener and a saved id table", sighting ~= nil and type(ns.db.npcIds) == "table")

local displays, asked = { [6] = 606, [103] = 1103 }, 0
root.tracker = { api = { npcDisplay = function(id) asked = asked + 1; return displays[id] end } }
local drawn = 0
_G.SetPortraitTextureFromCreatureDisplayID = function(tex, d) drawn = drawn + 1; tex.display = d end
local function newButton(name)
	local b = newFrame("Button")
	b.face = newFrame("Texture"); b.face.shown = false
	b.use = { type = "unit", name = name }
	return b
end

local b1 = newButton("Kobold Vermin")
check("unknown id: no portrait yet, Questie index started", ns.showCircleFace(b1, "Kobold Vermin") == false
	and not b1.face.shown and slices == 1)
check("index built a slice per frame, not at once", not built and #timers == 1)
run()
check("index done: the waiting circle gets its portrait", built and b1.face.shown and b1.face.display == 606
	and b1.faceDisplay == 606 and marks[#marks] == b1)
check("no 3D model is made", created == 0)

-- a sighting remembers the id (saved)
local b2 = newButton("Garrick Padfoot")
check("not in Questie: no portrait", ns.showCircleFace(b2, "Garrick Padfoot") == false)
units.nameplate1 = { name = "Garrick Padfoot", guid = "Creature-0-1-0-12-103-0000ABCD" }
sighting("nameplate1")
check("nameplate sighting: id saved and portrait shown", ns.db.npcIds["Garrick Padfoot"] == 103 and b2.face.display == 1103)
units.target = { name = "Garrick Padfoot", guid = "Player-1-0ABC" }
sighting("target")
check("a player of the same name is not taken", ns.db.npcIds["Garrick Padfoot"] == 103)
units.mouseover = { name = "Someone Else", guid = "Creature-0-1-0-12-999-0" }
sighting("mouseover")
check("units no circle wants are not saved", ns.db.npcIds["Someone Else"] == nil)

local before = drawn
ns.showCircleFace(b2, "Garrick Padfoot")
check("same creature again: not drawn again", drawn == before and b2.face.shown)
ns.hideCircleFace(b2)
check("hidden: no portrait", not b2.face.shown and b2.faceDisplay == nil)

-- id known, display still asked for: the mark until it comes
ns.db.npcIds["Mordo"] = 7
local b3 = newButton("Mordo")
check("display not known: no portrait", ns.showCircleFace(b3, "Mordo") == false and not b3.face.shown)
displays[7] = 707
ns.npcDisplayReady()
check("display known: the waiting circle gets it", b3.face.shown and b3.face.display == 707)

-- a client that cannot draw it, or no tracker half: the mark, no error
_G.SetPortraitTextureFromCreatureDisplayID = nil
local b4 = newButton("Mordo")
check("no drawing function: no portrait, no error", ns.showCircleFace(b4, "Mordo") == false and not b4.face.shown)
root.tracker = nil
check("no tracker half: no portrait, no error", ns.showCircleFace(b4, "Mordo") == false)
print(pass and "PASS" or "FAILED")
