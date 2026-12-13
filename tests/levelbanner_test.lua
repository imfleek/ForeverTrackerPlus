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
