-- 3.3.4 the waypoint arrow in the Trail look (Objectives/arrow): the ring, the text beside it, its states, the step
-- timer, the small circles, and that nothing secure is touched in combat
local dir = arg[1]
local pass = true
local function check(l, c, got) print((c and "ok   " or "FAIL ") .. l .. (c and "" or "  got: " .. tostring(got))); pass = pass and c and true or false end
_G.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.Saturate = function(v) return Clamp(v, 0, 1) end
_G.Round = function(v) return math.floor(v + 0.5) end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

local combat, now, speed = false, 100, { 0, 7 }
local touched = 0 -- a secure button changed in combat
local M, frame = {}, nil
local all = {}
function frame(kind, secure)
	local f = { kind = kind, secure = secure, shown = true, alpha = 1, w = 0, h = 0, scripts = {}, attrs = {}, level = 1, texts = 0 }
	all[#all + 1] = f
	return setmetatable(f, { __index = function(_, k) return M[k] or (type(k) == "string" and k:find("^%u") and function() end or nil) end })
end
local function guard(s) if s.secure and combat then touched = touched + 1 end end
M.Show = function(s) guard(s); s.shown = true end
M.Hide = function(s) guard(s); s.shown = false end
M.SetShown = function(s, v) guard(s); s.shown = v and true or false end
M.IsShown = function(s) return s.shown end
M.SetSize = function(s, w, h) guard(s); s.w, s.h = w, h end
M.SetWidth = function(s, w) s.w = w end
M.GetWidth = function(s) return s.w end
M.GetHeight = function(s) return s.h end
M.SetAlpha = function(s, a) s.alpha = a end
M.GetAlpha = function(s) return s.alpha end
M.SetPoint = function(s, ...) guard(s); s.point = { ... } end
M.ClearAllPoints = function(s) guard(s) end
M.SetAttribute = function(s, k, v) guard(s); s.attrs[k] = v end
M.GetAttribute = function(s, k) return s.attrs[k] end
M.SetText = function(s, t) s.text, s.texts = t, s.texts + 1 end
M.GetText = function(s) return s.text end
M.GetStringWidth = function(s) return #(s.text or "") * 5 end
M.GetStringHeight = function() return 11 end
M.GetFont = function() return "font", 9, "" end
M.GetFrameLevel = function(s) return s.level end
M.SetFrameLevel = function(s, l) s.level = l end
M.GetFrameStrata = function() return "MEDIUM" end
M.GetEffectiveScale = function() return 1 end
M.IsMouseOver = function() return false end
M.IsMouseEnabled = function() return true end
M.IsPlaying = function() return true end
M.SetTexture = function(s, t) s.tex = t end
M.SetRotation = function(s, r) s.turn = r end
M.SetVertexColor = function(s, ...) s.color = { ... } end
M.SetDesaturated = function(s, v) s.grey = v end
M.SetCooldown = function(s, a, d) s.start, s.dur, s.sets = a, d, (s.sets or 0) + 1 end
M.SetScript = function(s, k, fn) s.scripts[k] = fn end
M.HookScript = M.SetScript
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture", "CreateAnimationGroup", "CreateAnimation" }) do
	M[k] = function() return frame(k) end
end
_G.CreateFrame = function(kind, _, _, template) return frame(kind, template == "SecureActionButtonTemplate") end
_G.UIParent = frame("UIParent"); UIParent.w, UIParent.h = 1365, 768
_G.GameFontNormal = frame("font")
_G.GetTime = function() return now end
_G.InCombatLockdown = function() return combat end
_G.UnitIsGhost = function() return false end
_G.GetUnitSpeed = function() return speed[1], speed[2] end
_G.GetCursorPosition = function() return 0, 0 end

local af = frame("af")
af.w, af.h, af.cx, af.cy = 32, 32, 600, 400
rawset(af, "GetCenter", function(s) return s.cx, s.cy end)
af.texture, af.text, af.orientation, af.distance = frame("t"), frame("t"), 0.5, 412
local steps = {}
for i = 1, 200 do steps[i] = { index = i, elements = {}, completed = i < 6 } end
local uses, timer = {}, nil
local views, events = {}, {}
local ns = {
	rxp = { arrowFrame = af, RXPFrame = { activeSteps = {} }, currentGuide = { steps = steps }, activeTheme = { texturePath = "x" },
		GetUnitName = function() end },
	db = { enabled = true, arrowButton = true, arrowSatellites = true, arrowCollapse = false, arrowAlpha = 1 },
	useAttributes = { "type", "item" }, roundMask = "mask",
	relativeScale = function() return 1 end, rxpProfile = function() return {} end, activeTimer = function() if timer then return timer[1], timer[2], timer[3] end end,
	activeUses = function() return uses end, stepHasAction = function() return false end, texture = function(n) return n end,
	isSecret = function() return false end, summarizeStep = function(s) return "Do step " .. s.index end,
	onView = function(f) views[#views + 1] = f end, onUnitSighting = function() end, listen = function(h) for k, v in pairs(h) do events[k] = v end end,
	eachLiveUnit = function() end, addWantedUnits = function() end, updateCooldown = function() end, updateCooldowns = function() end,
	hideCircle = function(b, art) if not b:IsShown() then return false end b:Hide(); art:Hide() return true end,
	newPortraits = function() return { get = function() end, attach = function() end } end, setMark = function() end,
	drawsIcon = function(u) return u.type ~= "unit" end, tooltipOwnedBy = function() return false end, releaseOwnTooltip = function() end,
	hideTooltip = function() end, sizeCircle = function(b, d) b.icon:SetSize(d, d) end, sizeUnseenMark = function() end,
	setAction = function(b, u) b.use = u; b:SetAttribute("type", u.type) end, clearAction = function(b) b.use = nil; b:SetAttribute("type", nil) end,
	newSecureButton = function() return frame("Button", true) end,
	buildCircleArt = function(b, host) b.icon, b.mark, b.cross, b.armGlow, b.cooldown = frame(), frame(), frame(), frame(), frame() end,
}
local burst = 0
local tracker = { api = { animArrive = function() burst = burst + 1 end } }
local root = { objectives = ns, tracker = tracker }
local before = #all
for _, name in ipairs({ "Button", "Pin", "Moons", "Drag", "Arrow" }) do
	assert(loadfile(dir .. "/Objectives/arrow/" .. name .. ".lua"))("ForeverTrackerPlus", root)
end
check("it loads before the toolkit", #all > before)
assert(loadfile(dir .. "/Tracker/Trail.lua"))("ForeverTrackerPlus", root)
local tick
for _, f in ipairs(all) do if f.scripts.OnUpdate then tick = f.scripts.OnUpdate end end
local cover = ns.arrow.cover
local art = cover.art
local function run(n) for _ = 1, n or 1 do now = now + 0.2; tick(nil, 0.2) end end
local function view() for _, f in ipairs(views) do f() end; run(2) end
local function lines()
	local out = {}
	for _, f in ipairs(all) do if f.kind == "CreateFontString" and f.text and f.text ~= "" then out[f.text] = f end end
	return out
end
local function says(t) local l = lines()[t]; return l ~= nil end

local function target(i, yards) af.element = { step = steps[i] }; steps[i].active = true; af.distance = yards end
uses = { { type = "item", id = 5, icon = 5 }, { type = "spell", id = 7 }, { type = "unit", name = "Webwood Spider", kind = "enemy" } }
target(6, 412); view()
check("a big round pin", cover.shown and cover.w == 32 * 1.75, cover.w)
check("far: the yards, the time to go at your running speed, what to do", says("412") and says("yds") and says("0:59 to go") and says("Do step 6"))
check("far: an empty ring, no light, no check", art.arc.share == 0 and not art.near.shown and not art.check.shown, art.arc.share)
check("the point turns to the target", art.tip.shown and art.tip.turn == 0.5)
check("the steps on a trail: two behind, this one, two ahead", says("6") and says("7") and says("8") and not says("9"))
speed[1] = 14; af.distance = 206; run()
check("half way: half the ring, the time at your speed now", math.abs(art.arc.share - 0.5) < 0.01 and says("0:15 to go"), art.arc.share)
af.distance = 18; run()
check("near: the ring glows", art.near.shown and art.arc.share > 0.9 and says("18"))
af.distance = 7; run()
check("arrived: Here, a full ring, a small check beside the item, one burst", says("Here") and art.arc.share == 1 and art.check.shown and art.check.w < 30 and burst == 1)
check("arrived: no yards and no time left on the screen", not says("yds") and not says("0:01 to go"))
af.distance = 10; run(); af.distance = 7; run()
check("a step back: still Here, no second burst", says("Here") and burst == 1)
af.distance = 40; run()
check("you walk off: the yards again", says("40") and not art.check.shown)
-- cheap: nothing is written while nothing moves
local function writes() local n = 0; for _, f in ipairs(all) do n = n + f.texts + (f.sets or 0) end return n end
run(3); local w = writes(); run(50)
check("standing still: no text, no ring drawn again", writes() == w, writes() - w)
-- a new target starts its own ring, from its own yards
target(7, 40); view()
check("a new target: its ring starts new (never over less than 100 yards)", math.abs(art.arc.share - 0.6) < 0.01 and says("Do step 7"), art.arc.share)
target(8, 5); view()
check("a target at your feet: Here, no burst", says("Here") and burst == 1)
-- three digits in the trail
target(124, 300); view()
check("a long guide: three digits", says("124") and says("126"))
-- the step timer
timer = { "The boat leaves", now - 18, now + 42.1 }; run(2)
check("a timer: its time in the pin, the way stays beside it, the ring is the timer's", art.clock.shown and art.arc.share == 0 and says("300") and art.clock.ring.sets == 1)
af.alpha = 0; af.wrongContinent = true; run(3)
check("a timer with no target: Wait, and what for", says("Wait") and says("The boat leaves") and not art.tip.shown)
af.wrongContinent = nil; timer = nil; run(4)
check("the timer is over: the ring and the words are back", not art.clock.shown and says("300") and says("Do step 124"))
-- the circles
local moon = ns.arrow.moonButtons
check("two circles, the unit's name under its own", moon[1].shown and moon[2].shown and says("Webwood Spider") and moon[2].art.label.shown and not moon[1].art.label.shown)
uses[4] = { type = "item", id = 9, icon = 9 }; view()
check("more circles: no names (no room)", not moon[2].art.label.shown)
-- the text stays on the screen, and clear of the circles
local function blockAt() for _, f in ipairs(all) do if f.point and f.point[2] == art and (f.point[1] == "LEFT" or f.point[1] == "RIGHT") then return f.point[1], f.point[4], f.point[5], f.h end end end
local side, x = blockAt()
check("the text is right of the pin, clear of its point", side == "LEFT" and x > cover.w / 2)
af.cx = 1340; view()
check("at the right edge: left of the pin, the pin whole", blockAt() == "RIGHT" and cover.point[4] <= 1365 - cover.w / 2)
af.cx, af.cy = 600, 760; timer = { "The boat leaves\nsoon", now, now + 60 }; view()
local _, _, down, tall = blockAt()
check("at the top: the pin and the text whole", cover.point[5] <= 768 - cover.w / 2 and tall > 40 and cover.point[5] + down + tall / 2 <= 768, tall)
timer = nil
af.cy = 400; view()
-- colour and opacity
ns.db.arrowColor, ns.db.arrowAlpha = { 0.2, 0.4, 0.6 }, 0.5; ns.applyArrowLook(); run()
check("your arrow colour is on the point, your opacity on the pin", art.tip.grey and art.tip.color[2] == 0.4 and art.alpha == 0.5)
ns.db.arrowColor, ns.db.arrowAlpha = false, 1; ns.applyArrowLook(); run()
check("no colour: gold again", not art.tip.grey and art.tip.color[1] == 1 and art.alpha == 1)
-- combat
combat = true; touched = 0
target(7, 90); view(); af.distance = 3; run(3); af.cx = 700; run(3); timer = { "x", now, now + 9 }; run(3)
check("in combat: the ring and the text go on, no secure button is touched", touched == 0 and says("Here"), touched)
combat = false; timer = nil; events.PLAYER_REGEN_ENABLED(); run(2)
check("after combat: it catches up", math.abs(cover.point[4] - 700) < 1)
print(pass and "ALL OK" or "SOME FAILED")
os.exit(pass and 0 or 1)
