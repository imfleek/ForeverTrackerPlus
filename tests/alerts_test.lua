-- 3.3.4 (the "Trail" look): the alerts family (LevelBanner.lua and the helpers that use its parts): the banner, the loot
-- and danger cards, and the slim strips for a flight, a corpse run, a quest close by, a dead end and talent points:
-- the right words, nothing cut or over another, drag, clicks and switches as before
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local function clean(l, list) check(l, #list == 0); if #list > 0 then print("  " .. table.concat(list, "\n  ")) end end
local ui = dofile("uimock.lua")(1365, 768)
local env = ui.env
local ns = { api = {}, onLogin = {}, db = {} }
local api = ns.api
local root = { tracker = ns, setPin = function(m, x, y) ns.pin = { m, x, y } end }
local events = {}
env.CreateFrame = (function(old) return function(...)
	local f = old(...)
	f.RegisterEvent = function(self, e) events[#events + 1] = { self, e } end
	return f
end end)(env.CreateFrame)
local function fire(e, ...) for _, x in ipairs(events) do if x[2] == e and x[1].scripts.OnEvent then x[1].scripts.OnEvent(x[1], e, ...) end end end
local ticker, ghost, taxi, level = {}, false, false, 23
local chat = {}
for k, v in pairs({
	UnitLevel = function() return level end, UnitIsGhost = function() return ghost end, UnitOnTaxi = function() return taxi end,
	IsInInstance = function() return false, "none" end, hooksecurefunc = function() end, StaticPopupDialogs = {},
	DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) chat[#chat + 1] = t end },
	GetPlayerFacing = function() return 0 end, GetUnitSpeed = function() return 7 end, GetCorpseRecoveryDelay = function() return 14 end,
	C_DeathInfo = { GetCorpseMapPosition = function() return { x = 0.5, y = 0.3 } end },
	C_Map = { GetBestMapForUnit = function() return 1 end, GetPlayerMapPosition = function() return { x = 0.5, y = 0.5 } end,
		GetMapWorldSize = function() return 1000, 1000 end, CanSetUserWaypointOnMap = function() return true end },
	UiMapPoint = {}, GameTooltip = env.CreateFrame("GameTooltip", "GameTooltip"),
	C_Item = { GetItemInfo = function(l) return "Eskhandar's Collar", l, 4, 1, 1, "", "", 1, "", 777 end },
	C_QuestLog = { GetTitleForQuestID = function() return "Raptor Thieves" end, GetLogIndexForQuestID = function() return 1 end, GetInfo = function() return { level = 5 } end },
	GetQuestGreenRange = function() return 5 end, UnitClass = function() return "Rogue", "ROGUE", 4 end,
}) do env[k] = v end
env.C_Timer.NewTicker = function(_, fn) ticker[#ticker + 1] = fn return { Cancel = function() end } end
for _, f in ipairs({ "Trail", "LevelBanner", "Helpers", "CorpseRun", "DeadEnd", "Reminders" }) do
	assert(loadfile(dir .. "/Tracker/" .. f .. ".lua", "t", env))("ForeverTrackerPlus", root)
end
api.turnTexture = function(t) t:SetTexture("Interface\\AddOns\\ForeverTrackerPlus\\Textures\\DirArrow") end
api.addSlash = nil
for _, fn in ipairs(ns.onLogin) do pcall(fn) end
local shots = {}

-- the strip by itself -----------------------------------------------------------------------------------------------
local s = env.CreateFrame("Frame")
s:SetPoint("TOP", 0, -20)
api.alertStrip(s, { width = 340, trail = true })
api.alertPut(s.title, "A short one"); api.alertPut(s.big, "10 yds"); s:Fit(340)
check("a strip: 340 wide at least, 64 high", s:GetWidth() == 340 and s:GetHeight() == 64)
api.alertPut(s.title, ("Long words "):rep(8)); s:Fit(340)
check("longer texts: a wider strip", s:GetWidth() > 440)
clean("wide: nothing cut or covered", ui.cut(s))
s:Fit(340, 460)
local tr, bl = select(3, ui.rect(s.title)), (ui.rect(s.big))
check("with a most: the title ends before the number", s:GetWidth() == 460 and tr < bl)
api.alertPut(s.title, "A short one"); s:Fit(340, 460)
check("short again: whole, and small again", s:GetWidth() == 340 and s.title:GetWidth() == s.title:GetStringWidth())
s.trail:Set(0.5)
local l, _, r = ui.rect(s.trail)
local dl, _, dr = ui.rect(s.trail.dot)
check("half way: the dot is in the middle of the trail", math.abs((dl + dr) / 2 - (l + r) / 2) < 1)
s.trail:Set(nil)
check("not known: no dot, no orange", not s.trail.dot.shown and not s.trail.fill.shown)
s:Hide()

-- a flight ----------------------------------------------------------------------------------------------------------
taxi = true
env.UnitGUID = function() return "x" end
env.UnitName = function() return "x" end
env.GetRealmName = function() return "y" end
env.time, env.date = os.time, os.date
api.flightSave()
ns.db.flightNow = { from = "Thunder Bluff, Mulgore", to = "Orgrimmar, Durotar", total = 206, flown = 72, at = os.time() }
api.statsClock = function(v) return ("%d:%02d"):format(math.floor(v / 60), v % 60) end
for _, who in ipairs({ "x", "x-y", "?" }) do
	if ns.db.flightNow and not api.flightNow() then local f = ns.db.flightNow; f.who = who; api.flightRestore(true); if not api.flightNow() then ns.db.flightNow = f end end
end
local bar = api.flightBarFrame()
if bar then
	check("a flight: the strip with route and time left", bar.shown and ui.strip(bar.route.text) == "Thunder Bluff > Orgrimmar" and bar.time.text == "2:14")
	clean("flight: nothing cut or covered", ui.cut(bar))
	check("the trail at a third", math.abs(bar.trail.share - 72 / 206) < 0.01)
	bar.StartMoving = function(self) self.moving = true end
	bar.scripts.OnDragStop(bar)
	check("dragged: the spot is kept", type(ns.db.flightBarPos) == "table" and type(ns.db.flightBarPos[2]) == "number")
	shots.flight = bar
else check("a flight: the strip shows", false) end

-- a corpse run ------------------------------------------------------------------------------------------------------
ghost = true
api.updateCorpseRun()
local c = env.ForeverTrackerPlusCorpseRun
c.scripts.OnUpdate(c, 1)
check("corpse run: the wait, the yards, the healer", c.shown and c.title.text == "You can come back in 14 s" and c.big.text == "200 yds" and c.sub.text:find("Spirit healer: 10 min", 1, true) ~= nil)
clean("corpse run: nothing cut or covered", ui.cut(c))
shots.corpse = c

-- a quest close by --------------------------------------------------------------------------------------------------
taxi = false
api.playerWorldPos = function() return {} end
api.questieAvailableNear = function() return { id = 5, title = "Naga at the Zoram Strand", level = 19, giver = "Marukai", d = 48.2, map = 1, x = 0.1, y = 0.2 } end
api.nearbyQuestTick()
local n = env.ForeverTrackerPlusNearbyQuest
check("a quest close by: quest, yards, giver, the clicks", n and n.shown and n.title.text == "Naga at the Zoram Strand (19)" and n.big.text == "48 yds"
	and n.mid.text == "Quest nearby: Marukai" and n.sub.text:find("waypoint", 1, true) ~= nil)
clean("quest close by: nothing cut or covered", ui.cut(n))
n.scripts.OnClick(n, "LeftButton")
check("click: a waypoint, and it closes", ns.pin and ns.pin[1] == 1 and not n.shown)
shots.nearby = n

-- a dead end --------------------------------------------------------------------------------------------------------
api.questieOn = function() return true end
api.questieGet = function() end
api.questieNextQuests = function() return {} end
api.questRewardLinks = function() return {} end
api.repRewards = function() return {} end
chat = {}
api.deadEndEventForTests(nil, "QUEST_ACCEPTED", 77)
local first = ui.timers; ui.timers = {}
for _, fn in ipairs(first) do fn() end
local d = api.deadEndStrip()
check("a dead end: the chat line as before, and the red strip", #chat == 1 and chat[1]:find("Dead end:", 1, true) and d and d.shown and d.title.text == "Dead end: Raptor Thieves")
clean("dead end: nothing cut or covered", ui.cut(d))
ui.run()
check("it closes by itself", not d.shown)
ns.db.deadEnd = false
api.deadEndEventForTests(nil, "QUEST_ACCEPTED", 77); first = ui.timers; ui.timers = {}
for _, fn in ipairs(first) do fn() end
check("switched off: no strip", not d.shown)
shots.deadend = d

-- breath ------------------------------------------------------------------------------------------------------------
fire("MIRROR_TIMER_START", "BREATH", 30000, 60000, -1, 0, "Breath")
check("30 seconds of breath: no danger card", api.dangerCard() == nil)
fire("MIRROR_TIMER_START", "BREATH", 7600, 60000, -1, 0, "Breath")
local g = api.dangerCard()
check("8 seconds: the red card with 8 dots of 10", g and g.shown and g.seal.num.text == "8" and #g.dots.dots == 10 and g.title.text == "Breath is running out")
clean("danger: nothing cut or covered", ui.cut(g))
ui.clock = ui.clock + 3
ticker[#ticker]()
check("it counts down", g.seal.num.text == "5")
fire("MIRROR_TIMER_STOP", "BREATH")
check("up for air: gone", not g.shown)
fire("MIRROR_TIMER_START", "EXHAUSTION", 5000, 60000, -1, 0, "Fatigue")
check("fatigue: its own words", g.shown and g.title.text == "Fatigue: turn back")
fire("MIRROR_TIMER_STOP", "EXHAUSTION")
ns.db.breathWarn = false
fire("MIRROR_TIMER_START", "BREATH", 5000, 60000, -1, 0, "Breath")
check("switched off: no card", not g.shown)
shots.danger = g

-- talent points, in the tracker --------------------------------------------------------------------------------------
api.unspentTalents = function() return 1 end
local host = env.CreateFrame("Frame")
host:SetSize(250, 20); host:SetPoint("TOPRIGHT", -20, -300)
host.GetFrameStrata = function() return "LOW" end
local h = api.layoutReminders(host, 0, 1)
local row = env.ForeverTrackerPlusReminders
check("talent points: a strip in the tracker, the number in the seal", h > 40 and row.shown and ui.texts(row):find("1|1 talent point to spend|Click: the talent window", 1, true) ~= nil)
clean("talent points: nothing cut or covered at 250 wide", ui.cut(row))
shots.talent = row

-- the banner and the loot card --------------------------------------------------------------------------------------
api.showLevelBanner(23, "Level 22 took 2h 48m  \194\183  1d 14h played")
local b = api.levelBanner()
b.scripts.OnUpdate(b, 1.15)
check("level up: every line at its full length", b.behind:GetWidth() == b.behind.full and b.title.alpha == 1)
shots.level = b
if arg[2] then shots.dump = true end
api.animEnabled = function() return true end
api.gearSheetBisOwned = function() return 9, 17 end
api.lootSources = function() return { { boss = "Plugger Spazzring", inst = "Blackrock Depths" } } end
api.animBisWon("item:1")
b.scripts.OnUpdate(b, 7)
local k = api.lootAlertCard()
k.scripts.OnUpdate(k, 1.15)
check("best in slot won: after the banner, how many you have", k.shown and k.title.text == "Eskhandar's Collar" and ui.strip(k.foot.text) == "You have 9 of 17")
clean("loot card: nothing cut or covered", ui.cut(k))
shots.loot = k
if arg[2] then dofile(arg[2])(ui, shots, { api = api }) end
print(pass and "ALL OK" or "SOME FAILED")
