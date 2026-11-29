-- 3.2.2 (user: "A", ForeverCore note 6): our own right-click menu (Tracker/Menu.lua), not Blizzard's MenuUtil.
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function mock(kind)
	local o = { shown = true, text = "", scripts = {}, events = {}, kind = kind or "Frame", mouse = true }
	return setmetatable(o, { __index = function(t, k)
		if k == "Show" then return function(s) s.shown = true; if s.scripts.OnShow then s.scripts.OnShow(s) end end end
		if k == "Hide" then return function(s) s.shown = false; if s.scripts.OnHide then s.scripts.OnHide(s) end end end
		if k == "IsShown" or k == "IsVisible" then return function(s) return s.shown end end
		if k == "SetText" then return function(s, v) s.text = v end end
		if k == "GetText" then return function(s) return s.text end end
		if k == "SetScript" then return function(s, n, fn) s.scripts[n] = fn end end
		if k == "RegisterEvent" then return function(s, e) s.events[e] = true end end
		if k == "UnregisterEvent" then return function(s, e) s.events[e] = nil end end
		if k == "EnableMouse" then return function(s, v) s.mouse = v end end
		if k == "IsMouseOver" then return function(s) return s.over end end
		if k == "GetStringWidth" then return function(s) return #s.text * 6 end end
		if k == "CreateTexture" or k == "CreateFontString" then return function() return mock() end end
		return function() end
	end })
end

local ns = { api = {}, onLogin = {}, db = {} }
local special = {}
local env = setmetatable({
	CreateFrame = function(kind) return mock(kind) end,
	UIParent = mock(), UISpecialFrames = special,
	GetCursorPosition = function() return 100, 200 end,
	geterrorhandler = function() return function() end end,
}, { __index = _G })
env._G = env
assert(loadfile(dir .. "/Tracker/Menu.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })
for _, fn in ipairs(ns.onLogin) do fn() end
local api = ns.api
local frame = api.contextMenuFrame()
check("made at login, hidden", frame ~= nil and not frame.shown)
check("Escape closes it", special[1] == "ForeverTrackerPlusMenu")

local owner = mock()
local clicked
local opened = api.contextMenu(owner, function(o, root)
	root:SetTag("MENU_QUEST_OBJECTIVE_TRACKER")
	root:CreateTitle("A quest")
	root:CreateButton("Focus", function() clicked = o end)
	root:CreateDivider()
	root:CreateButton("Abandon quest", function() end)
	root:CreateDivider()
end)
local rows = api.contextMenuRows()
check("it opens", opened == true and frame.shown)
check("the lines in order", rows[1].text.text == "A quest" and rows[2].text.text == "Focus" and rows[4].text.text == "Abandon quest")
check("a title is not clickable", rows[1].mouse == false and rows[2].mouse == true)
check("a divider at the end is dropped", not rows[5] or not rows[5].shown)
check("lines are Buttons (gamepad)", rows[2].kind == "Button")
check("listens for clicks elsewhere while open", frame.events.GLOBAL_MOUSE_DOWN == true)

rows[2].scripts.OnClick(rows[2])
check("click a line: it runs and the menu closes", clicked == owner and not frame.shown)
check("closed: stops listening", frame.events.GLOBAL_MOUSE_DOWN == nil)

api.contextMenu(owner, function(_, root) root:CreateButton("X", function() end) end)
frame.over = true; frame.scripts.OnEvent(frame, "GLOBAL_MOUSE_DOWN")
check("click on the menu: stays open", frame.shown)
frame.over = false; frame.scripts.OnEvent(frame, "GLOBAL_MOUSE_DOWN")
check("click elsewhere: closes", not frame.shown)

api.contextMenu(owner, function(_, root) root:CreateButton("X", function() end) end)
owner.shown = false; frame.scripts.OnUpdate(frame)
check("owner hides: closes", not frame.shown)
owner.shown = true

check("nothing to show: no menu", api.contextMenu(owner, function() end) == false and not frame.shown)
check("a bad build: no error, no menu", api.contextMenu(owner, function() error("x") end) == false)

-- the three menus use it, not Blizzard's
for _, f in ipairs({ "Tracker/QuestClicks.lua", "Tracker/Own/Legacy.lua", "Tracker/Own/Recipes.lua" }) do
	local src = io.open(dir .. "/" .. f):read("a")
	check(f .. ": our menu, no MenuUtil", src:find("api.contextMenu(", 1, true) ~= nil and src:find("MenuUtil", 1, true) == nil)
end
check("the quest menu keeps its Wowhead line",
	io.open(dir .. "/Tracker/QuestClicks.lua"):read("a"):find("api.addWowheadMenuLine(nil, root, id)", 1, true) ~= nil)
check("in the toc", io.open(dir .. "/ForeverTrackerPlus.toc"):read("a"):find("Tracker/Menu.lua", 1, true) ~= nil)

print(pass and "ALL OK" or "SOME FAILED")
