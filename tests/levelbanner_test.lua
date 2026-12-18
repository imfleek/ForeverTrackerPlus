-- 3.2 (user): the level-up banner (Tracker/LevelBanner.lua)
local root = arg[1] or ".."
local fails = 0
local function check(name, ok) print((ok and "ok   " or "FAIL ") .. name); if not ok then fails = fails + 1 end end
local function obj()
	local o = { shown = false, alpha = 1, scale = 1, text = "", points = {} }
	return setmetatable(o, { __index = function(t, k)
		if k == "CreateTexture" or k == "CreateFontString" then return function(self) return obj() end end
		if k == "SetText" then return function(self, v) self.text = v end end
		if k == "Show" then return function(self) self.shown = true end end
		if k == "Hide" then return function(self) self.shown = false end end
		if k == "SetAlpha" then return function(self, v) self.alpha = v end end
		if k == "SetScale" then return function(self, v) self.scale = v end end
		if k == "SetScript" then return function(self, n, f) self[n] = f end end
		if k == "SetPoint" then return function(self, ...) self.points[#self.points + 1] = { ... } end end
		if k == "GetTop" then return function() return 768 end end
		if k == "GetCenter" then return function() return 512, 600 end end
		if k == "GetEffectiveScale" then return function() return 1 end end
		if k == "GetFrameLevel" then return function() return 1 end end
		if type(k) == "string" and k:match("^%u") then return function() end end
	end })
end
local env = setmetatable({ CreateFrame = function() return obj() end, UIParent = obj(), StaticPopup1 = obj() }, { __index = _G })
local db = {}
local ns = { api = {}, db = db }
assert(loadfile(root .. "/Tracker/LevelBanner.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local api = ns.api
api.showLevelBanner(23, "Level 22 took 1h 2m")
local b = api.levelBanner()
check("shown", b and b.shown)
check("level in the diamond", b.level.text == "23")
check("title", b.title.text == "LEVEL 23")
check("sub line", b.sub.text == "Level 22 took 1h 2m")
check("placed at the popup's height, on UIParent (not anchored to it)", b.points[1][2] == env.UIParent and b.points[1][1] == "TOP")
check("starts small and faded", b.seal.alpha == 0)
b.OnUpdate(b, 0.5)
check("comes in", b.seal.alpha > 0.5 and b.title.alpha > 0)
b.OnUpdate(b, 7)
check("goes away", not b.shown)
db.levelBanner = false
b.shown = false
api.showLevelBanner(24)
check("off: not shown", not b.shown)

-- 3.3.3: a favourite item dropped
do
	local clock, combat, off = 10, false, false
	env.GetTime = function() return clock end
	env.InCombatLockdown = function() return combat end
	env.C_Item = { GetItemInfo = function(l) return "Item " .. l:match("item:(%d+)"), l, 3, 1, 1, "", "", 1, "", 777 end }
	api.animEnabled = function(k) return k == "favdrop" and not off end
	check("favourite drop: the banner with its name", api.animFavDrop("item:5") and b.shown and b.title.text == "Item 5"
		and b.sub.text == "Your favourite dropped" and b.level.text == "")
	api.animFavDrop("item:6")
	check("a second one waits", b.title.text == "Item 5")
	b.OnUpdate(b, 7)
	check("then it shows", b.shown and b.title.text == "Item 6")
	b.OnUpdate(b, 7)
	check("then the banner goes", not b.shown)
	combat = true
	api.animFavDrop("item:7")
	check("in a fight: it waits", not b.shown)
	combat = false
	api.favDropFightEnd()
	check("after the fight: it shows", b.shown and b.title.text == "Item 7")
	b.OnUpdate(b, 7)
	combat = true
	api.animFavDrop("item:8")
	clock, combat = 100, false
	api.favDropFightEnd()
	check("a fight of more than a minute: too late, not shown", not b.shown)
	api.animEnabled = function(k) return k == "biswon" end
	check("best in slot won: its own words and switch", api.animBisWon("item:10") and b.sub.text == "You won a best in slot item"
		and api.animFavDrop("item:11") == false)
	b.OnUpdate(b, 7)
	api.animEnabled = function() return not off end
	off = true
	check("switched off: nothing", api.animFavDrop("item:9") == false and not b.shown)
end

-- 3.3.2 (user): the game's own level toast ends while our banner is on
local function anim(delay, dur)
	local a = { anim1 = { GetStartDelay = function() return delay end, GetDuration = function() return dur end } }
	function a:IsPlaying() return self.playing end
	function a:Play(_, offset) self.playing, self.offset = true, offset end
	function a:Stop() self.playing = false end
	return a
end
local function region() return { shown = true, grow = anim(0, 1), Hide = function(self) self.shown = false end } end
env.Enum = { EventToastEventType = { LevelUp = 0, LevelUpSpell = 1 } }
env.EventToastManagerFrame = { GLine = region(), GLine2 = region(), BlackBG = region() }
env.TopBannerMgr = {}
env.TopBannerManager_Show = function(f) env.TopBannerMgr.currentBanner = { frame = f } end
env.TopBannerManager_BannerFinished = function() end
env.hooksecurefunc = function(name, f) local o = env[name]; env[name] = function(...) o(...); f(...) end end
assert(loadfile(root .. "/Tracker/LevelBanner.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
local function toast(kind)
	local f = { toastInfo = { eventType = kind }, hideAutomatically = true, showAnim = anim(1.8, 0.5), hideAnim = anim(1.8, 0.5) }
	f.showAnim.playing = true
	f.GetParent = function() return env.EventToastManagerFrame end
	return f
end
local t = toast(0)
env.TopBannerManager_Show(t)
check("banner off: the game's level toast stays", t.showAnim.playing and not t.hideAnim.playing)
db.levelBanner = nil
t = toast(1)
env.TopBannerManager_Show(t)
check("the new spell toast stays", t.showAnim.playing and not t.hideAnim.playing and env.EventToastManagerFrame.GLine.shown)
t = toast(0)
env.TopBannerManager_Show(t)
check("banner on: the game's level toast ends", not t.showAnim.playing and t.hideAnim.playing and t.hideAnim.offset > 2.28 and t.hideAnim.offset < 2.3)
check("its lines and band are gone", not env.EventToastManagerFrame.GLine.shown and not env.EventToastManagerFrame.BlackBG.shown)
t = toast(0)
env.TopBannerMgr.currentBanner = { frame = t }
env.TopBannerManager_BannerFinished()
check("a level toast that waited ends too", t.hideAnim.playing)
if fails > 0 then print("SOME FAILED") else print("ALL OK") end
