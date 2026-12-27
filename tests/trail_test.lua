-- the shared parts of the Trail look (Tracker/Trail.lua)
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end
local M = {}
local function obj()
	return setmetatable({ w = 0, h = 0, shown = true }, { __index = function(_, k) return M[k] or function() end end })
end
M.SetSize = function(s, w, h) s.w, s.h = w, h end
M.SetWidth = function(s, w) s.w = w end
M.SetHeight = function(s, h) s.h = h end
M.GetWidth = function(s) return s.w end
M.GetHeight = function(s) return s.h end
M.Show = function(s) s.shown = true end
M.Hide = function(s) s.shown = false end
M.SetShown = function(s, v) s.shown = v and true or false end
M.SetTexture = function(s, f) s.file = f end
M.SetTexCoord = function(s, ...) s.coords = { ... } end
M.SetVertexColor = function(s, ...) s.color = { ... } end
M.SetColorTexture = function(s, ...) s.color = { ... } end
M.SetText = function(s, t) s.txt = t end
M.GetFont = function() return "f", 12, "" end
M.SetFont = function(s, _, n) s.fsize = n end
M.SetCooldown = function(s, a, b) s.start, s.dur, s.sets = a, b, (rawget(s, 'sets') or 0) + 1 end
M.Pause = function(s) s.paused = true end
M.Resume = function(s) s.paused = false end
for _, k in ipairs({ "CreateTexture", "CreateFontString", "CreateMaskTexture" }) do M[k] = function() return obj() end end
local ns = { api = {} }
local SECRET = {}
local env = setmetatable({ CreateFrame = function() return obj() end, GetTime = function() return 5000 end,
	issecretvalue = function(v) return v == SECRET end }, { __index = _G })
local f = assert(loadfile(dir .. "/Tracker/Trail.lua", "t", env))
f("ForeverTrackerPlus", { tracker = ns })
local T = ns.api.trail
check("the toolkit loads", type(T) == "table")
local r = T.row(obj())
r:Set({ { state = "done" }, { state = "next", icon = 123 }, { state = "todo", text = "3" } }, 200)
check("three stops, two lines", #r.nodes == 3 and #r.lines == 2)
check("done: only the check", r.nodes[1].check.shown and not r.nodes[1].ring.shown)
check("next: glows and is bigger", r.nodes[2].glow.shown and r.nodes[2].w > r.nodes[1].w)
check("to do: a number, no glow", r.nodes[3].text.txt == "3" and not r.nodes[3].glow.shown)
check("orange behind you, grey ahead", r.lines[1].color[1] == 1 and r.lines[2].color[1] < 0.5)
r:Set({ { state = "todo" } }, 200)
check("fewer stops: the rest hides", not r.nodes[2].shown and not r.lines[1].shown and not r.lines[2].shown)
r:Set({}, 200)
check("no stops: nothing shows", not r.nodes[1].shown)
local n = T.node(obj(), 20)
n:Set({ state = "done", icon = 5, lock = true })
check("a locked boss: the padlock, not the check", n.lock.shown and not n.check.shown)
check("a game icon loses its dark frame", n.pic.coords[1] == 0.08)
n:Set({ state = "done", icon = "Interface\\AddOns\\X\\Star" })
check("our own picture is shown whole", n.pic.coords[1] == 0)
local d = T.dots(obj())
d:Set(3, 8, 100); check("dots", #d.dots == 8 and d.dots[3].color[1] == 1 and d.dots[4].color[1] < 0.5)
d:Set(9, 5, 100); check("never more than there are", d.dots[5].color[1] == 1 and not d.dots[6].shown)
-- a bar: its fill is a share of the width; a secret width (a game tooltip) is never used in a sum
local onSize
local oldScript = M.SetScript
M.SetScript = function(_, k, fn) if k == "OnSizeChanged" then onSize = fn end end
local b = T.bar(obj(), 6)
M.SetScript = oldScript
b.w = 100; b:Set(0.5); check("bar: half full", b.fill.w == 50 and b.fill.shown)
b.w = 200; onSize(b); check("bar: grows with its frame", b.fill.w == 100)
M.SetValue = function(s, v) s.value = v end
b.w = SECRET
check("bar: a secret width gives no error", pcall(onSize, b) and pcall(b.Set, b, 0.25))
check("bar: the game's own status bar fills it then", rawget(b, "live") and b.live.shown and b.live.value == 0.25 and not b.fill.shown)
b.w = 100; b:Set(1); check("bar: back to our own fill", not b.live.shown and b.fill.shown and b.fill.w == 100)
local a = T.arc(obj(), 40)
a:Set(0.5); check("half a ring stands still", a.cd.paused and math.abs(a.cd.start - 4500) < 1)
a:Set(0.5); check("the same share: nothing drawn again", a.cd.sets == 1)
a:Set(SECRET); check("a secret value is left alone", a.cd.sets == 1)
a:Set(1); check("a full ring stays", a.cd.start > 4000)
a:Set(0); check("an empty ring hides", not a.cd.shown)
a:Run(5000, 30); check("a live ring runs", a.cd.shown and a.cd.paused == false and a.cd.dur == 30)
local p = T.picture(obj())
check("no picture: hidden", p:Set(nil) == false and not p.shown)
p:SetSize(400, 100); p:Set("x"); check("a wide place cuts top and bottom", p.art.coords[1] == 0 and p.art.coords[3] == 0.25 and p.art.coords[4] == 0.75)
p:SetSize(100, 100); p:Set("x"); check("a square place cuts the sides", p.art.coords[1] == 0.25 and p.art.coords[3] == 0)
local fs = T.big(obj(), 2); check("a big number", fs.fsize == 24)
check("knows a game item picture from our own", T.isGameIcon("Interface\\Icons\\INV_Sword_04") and T.isGameIcon(132889) and not T.isGameIcon("Interface\\AddOns\\X\\Icons\\Star"))
print(pass and "PASSED" or "FAILED")
os.exit(pass and 0 or 1)
