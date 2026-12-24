-- 3.2.6: our tooltips get our look (TooltipSkin.lua); other tooltips keep the game's look
local A = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local function frame(name, parent)
	return { GetName = function() return name end, GetParent = function() return parent end }
end
local hooks, scripts = {}, {}
_G.hooksecurefunc = function(t, m, f) hooks[m] = f end
local restored = 0
_G.GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT = {}
_G.GameTooltip_SetBackdropStyle = function() restored = restored + 1 end
local center, border
local line2 = { t = "Click: open the map", GetText = function(s) return s.t end,
	SetTextColor = function(s, r, g, b) s.col = { r, g, b } end }
local line3 = { t = "A plain line", GetText = function(s) return s.t end,
	SetTextColor = function(s, r, g, b) s.col = { r, g, b } end }
_G.GameTooltipTextLeft2, _G.GameTooltipTextLeft3 = line2, line3
local tex = { SetColorTexture = function() end, SetHeight = function() end, SetPoint = function() end,
	Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end }
local tip = {
	NineSlice = { SetCenterColor = function(_, ...) center = { ... } end, SetBorderColor = function(_, ...) border = { ... } end },
	GetName = function() return "GameTooltip" end, NumLines = function() return 3 end,
	CreateTexture = function() return tex end,
	HookScript = function(_, n, f) scripts[n] = f end,
}
_G.GameTooltip = tip
local db = {}
local ns = { api = {}, onLogin = {}, db = db }
assert(loadfile(A .. "/Tracker/TooltipSkin.lua"))("x", { tracker = ns })
local api = ns.api
for _, f in ipairs(ns.onLogin) do f() end

local ours = api.tooltipOwnerIsOurs
check("our named frame is ours", ours(frame("ForeverTrackerPlusOwnTracker")))
check("a child of our frame is ours", ours(frame(nil, frame(nil, frame("RXPFTSomething")))))
check("a flagged map pin is ours", ours({ ftpTip = true }))
check("a game frame is not ours", not ours(frame("PlayerFrame", frame("UIParent"))))
check("hooks are set", hooks.SetOwner and hooks.Show and scripts.OnHide and true)

hooks.SetOwner(tip, frame("ForeverTrackerPlusMenu")); hooks.Show(tip)
check("body turns dark", center and center[1] < 0.1 and center[4] > 0.9)
check("edge turns gold", border and border[1] > 0.5 and border[3] < 0.2)
check("gold top line shows", tex.shown == true)
check("click hint turns blue", line2.col and line2.col[3] > 0.9)
check("plain line stays", line3.col == nil)
-- 3.3.4: whole words only
for _, t in ipairs({ "Alterac Mountains", "Alterac Valley", "Dragonkin", "Dragonmaw Dispatch", "Holds the top of the ship",
	"Alternative", "Clickable list", "Shifting Sands", "Click\195\169" }) do check("no hint: " .. t, not api.tooltipIsHint(t)) end
for _, t in ipairs({ "Click: open", "Click the card: more", "Alt-click: pin", "Alt", "Ctrl+drag: move", "Shift: all",
	"Drag to move.", "Hold Shift: more", "Right-click: menu", "Middle-click: close" }) do check("a hint: " .. t, api.tooltipIsHint(t)) end
line3.t = "Alterac Mountains"; hooks.Show(tip)
check("a zone's name keeps its colour", line3.col == nil)

hooks.SetOwner(tip, frame("PlayerFrame")); hooks.Show(tip)
check("other owners get the game look back", restored == 1 and tex.shown == false)

hooks.SetOwner(tip, frame("ForeverTrackerPlusMenu")); hooks.Show(tip); scripts.OnHide(tip)
check("hide gives the game look back", restored == 2 and tex.shown == false)

db.tooltipSkin = false; center = nil
hooks.SetOwner(tip, frame("ForeverTrackerPlusMenu")); hooks.Show(tip)
check("option off: no skin", center == nil)

local toc = io.open(A .. "/ForeverTrackerPlus.toc"):read("*a")
check("in the toc", toc:find("Tracker/TooltipSkin.lua", 1, true) ~= nil)
-- 3.2.8 (user: "put all tooltip settings in that section"): the setting is on Tooltips > General
local c = io.open(A .. "/Tracker/Config.lua"):read("*a")
local sk = io.open(A .. "/Tracker/TooltipSkin.lua"):read("*a")
check("setting on Tooltips > General", sk:find('tab = "general"', 1, true) ~= nil and c:find('page("tooltipgeneral"', 1, true) ~= nil
	and c:find('key = "tooltips", group = "general"', 1, true) ~= nil)
-- the rest of the beautified look
local fr = io.open(A .. "/Tracker/Own/Frame.lua"):read("*a")
check("zone headers gold by default", fr:find("db.zoneHeaderColor or { 0.94, 0.75, 0.38 }", 1, true) ~= nil)
check("line under zone headers, hidden on reuse", fr:find('db.zoneHairline ~= false', 1, true) ~= nil
	and fr:find('local hair = rawget(fs, "qtsHair")', 1, true) ~= nil)
local cfg = io.open(A .. "/Tracker/Config.lua"):read("*a")
check("window edge gold with an inner line", cfg:find("edge = { 0.541, 0.416, 0.184 }, inner =", 1, true) ~= nil)
check("zone line option", cfg:find("Line under each zone header", 1, true) ~= nil)
local dj = io.open(A .. "/Tracker/Dungeon.lua"):read("*a")
-- 3.2.6 (user: "Remove the second square box border outline."): the card's art has its own frame
check("dungeon card: no second edge", dj:find("body.ftpEdge = kit.border", 1, true) == nil)
local npc = io.open(A .. "/Tracker/NpcPanel.lua"):read("*a")
check("NPC panel gold edge", npc:find("SetBackdropBorderColor(0.541, 0.416, 0.184, 1)", 1, true) ~= nil)
print(pass and "ALL OK" or "SOME FAILED")
