-- 3.3.4 (the Trail look): the small windows that share Menu.lua's parts: the bug report's three stops, the question
-- about another quest tracker, and the minimap buttons' tips and padlock.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local M, named, buttons = {}, {}, {}
local function obj(kind) return setmetatable({ kind = kind, shown = true, s = {} }, { __index = function(_, k) return M[k] or function() end end }) end
M.SetText = function(f, t) f.txt = t end
M.GetText = function(f) return f.txt end
M.Show = function(f) f.shown = true end
M.Hide = function(f) f.shown = false end
M.IsShown = function(f) return f.shown end
M.SetShown = function(f, v) f.shown = v and true or false end
M.SetScript = function(f, k, fn) f.s[k] = fn end
M.SetSize = function(f, w, h) f.w, f.h = w, h end
M.SetHeight = function(f, h) f.h = h end
M.GetWidth = function(f) return rawget(f, "w") or 100 end
M.GetHeight = function(f) return rawget(f, "h") or 26 end
M.GetStringWidth = function(f) return #(rawget(f, "txt") or "") * 6 end
M.GetStringHeight = function() return 40 end
M.GetEffectiveScale = function() return 1 end
M.GetCenter = function() return 900, 500 end
M.IsMouseOver = function() return true end
M.SetFocus = function(f) f.focus = true end
M.HighlightText = function(f) f.marked = true end
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture" }) do M[k] = function() return obj(k) end end
local ctrl, reloaded, disabled = false, 0, {}
local timers, events = {}, nil
local env = setmetatable({
	CreateFrame = function(kind, name) local f = obj(kind); if name then named[name] = f else events = f end; if kind == "Button" then buttons[#buttons + 1] = f end return f end,
	UIParent = obj(), Minimap = obj(), GameTooltip = obj(), UISpecialFrames = {}, IsControlKeyDown = function() return ctrl end,
	C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }, InCombatLockdown = function() return false end,
	ReloadUI = function() reloaded = reloaded + 1 end, StaticPopupDialogs = {}, StaticPopup_Show = function() error("the game's popup") end,
	C_AddOns = { IsAddOnLoaded = function(n) return n == "KalielsTracker" end, GetAddOnMetadata = function(n) return n end,
		DisableAddOn = function(n) disabled[#disabled + 1] = n end },
	hooksecurefunc = function(t, k, fn) local old = t[k]; t[k] = function(...) old(...); fn(...) end end,
	GetTime = function() return 10 end,
}, { __index = _G })
env._G = env
local ns = { api = {}, onLogin = {}, db = { locked = true }, say = function() end }
local root = { tracker = ns, BRAND = "ForeverTrackerPlus" }
local function load(f) assert(loadfile(dir .. "/Tracker/" .. f, "t", env))("ForeverTrackerPlus", root) end
local api = ns.api
load("Trail.lua"); load("Menu.lua"); load("BugReport.lua")

-- the bug report
api.showBugReport()
local f = named.ForeverTrackerPlusBugReport
local function states() local out = {}; for i = 1, 3 do out[i] = f.trail.nodes[i].ftpState end return table.concat(out, ",") end
check("bug report: opens with all selected, copy is next", f.shown and f.edit.focus and f.edit.marked and states() == "done,next,todo")
f.edit.s.OnKeyDown(f.edit, "C")
check("C without Ctrl: nothing copied", states() == "done,next,todo")
ctrl = true
f.edit.s.OnKeyDown(f.edit, "C")
check("Ctrl+C: paste is next", states() == "done,done,next")
f.edit.s.OnTextChanged(f.edit, true)
check("typing drops the selection: select first", states() == "next,todo,todo")
f.edit.s.OnKeyDown(f.edit, "C")
check("nothing selected: Ctrl+C is not counted", states() == "next,todo,todo")
f.pick.s.OnClick(f.pick)
check("a click on Select all: copy is next", states() == "done,next,todo")
ctrl = false

-- another quest tracker: our window, not the game's popup
load("Conflicts.lua")
events.s.OnEvent(events, "PLAYER_ENTERING_WORLD", true, false)
timers[#timers]()
local w = named.ForeverTrackerPlusConflict
check("conflict: asked in our own window", w and w.shown and w.text.txt:find("KalielsTracker", 1, true) and not w.text.txt:find("%s", 1, true))
check("its three choices", w.buttons[1].label.txt == "Disable ForeverTrackerPlus" and w.buttons[2].label.txt == "Disable KalielsTracker"
	and w.buttons[3].label.txt == "Keep both")
local escapes = false
for _, n in ipairs(env.UISpecialFrames) do escapes = escapes or n == "ForeverTrackerPlusConflict" end
check("Escape does not answer it", not escapes)
w.close.s.OnClick(w.close)
check("the X changes nothing", not w.shown and #disabled == 0 and reloaded == 0 and not ns.db.conflictKept)
w.buttons[2].s.OnClick(w.buttons[2])
check("the other addon off, then a reload", disabled[1] == "KalielsTracker" and #disabled == 1 and reloaded == 1)
w.buttons[3].s.OnClick(w.buttons[3])
check("keep both is remembered", ns.db.conflictKept.KalielsTracker == true and reloaded == 1)

-- the minimap buttons
api.setLocked = function(v) ns.db.locked = v end
local toggled = 0
api.toggleConfig = function() toggled = toggled + 1 end
ns.onLogin = {}
load("Minimap.lua")
ns.onLogin[1]()
local b = api.minimapButtons.minimap
check("locked: the padlock shows", b.lock[1].shown and b.lock[3].shown)
b.s.OnEnter(b)
local tip = api.tools.tipFrame()
check("its tip lists each click", tip.shown and tip.status.txt == "Tracker is locked" and tip.rows[1].text.txt == "open the settings"
	and tip.rows[2].text.txt == "unlock the tracker" and tip.rows[3].head.txt == "Drag")
b.s.OnClick(b, "RightButton")
check("right-click: unlocked, the tip and the padlock follow", ns.db.locked == false and tip.rows[2].text.txt == "lock the tracker"
	and not b.lock[1].shown)
api.setLocked(true)
check("locked elsewhere: the padlock is back", b.lock[1].shown)
b.s.OnClick(b, "LeftButton")
check("click: the settings", toggled == 1)
b.s.OnLeave(b)
check("the mouse leaves: the tip goes", not tip.shown)
print(pass and "ALL OK" or "SOME FAILED")
