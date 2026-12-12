-- 3.2.6 (user: "replace our layerswap integration and tracker button using this addon instead"): the Layer Anarchy
-- button on the Quests header (Tracker/LayerButton.lua).
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c end

local function frame(name)
	local f = { name = name, shown = false, scripts = {}, points = {}, alpha = 1, mouse = false, kids = {} }
	local methods = {
		Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
		IsShown = function(self) return self.shown end, SetShown = function(self, v) self.shown = v and true or false end,
		SetScript = function(self, k, fn) self.scripts[k] = fn end, GetScript = function(self, k) return self.scripts[k] end,
		HookScript = function(self, k, fn) self.scripts["hook" .. k] = fn end,
		CreateTexture = function() return frame("tex") end, CreateFontString = function() return frame("text") end,
		SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
		ClearAllPoints = function(self) self.points = {} end,
		GetFrameLevel = function() return 5 end, IsMouseOver = function() return false end,
		SetText = function(self, t) self.text = t end, GetText = function(self) return self.text end,
		IsEnabled = function(self) return self.enabled end,
		SetAlpha = function(self, a) self.alpha = a end, GetAlpha = function(self) return self.alpha end,
		EnableMouse = function(self, v) self.mouse = v and true or false end, IsMouseEnabled = function(self) return self.mouse end,
		GetChildren = function(self) return table.unpack(self.kids) end,
	}
	return setmetatable(f, { __index = function(_, k) return methods[k] or function() end end })
end

local swapped, toggled, made = 0, 0, nil
local api = {}
local slashes = {}
api.addSlash = function(name, _, fn) slashes[name] = fn end
local ns = { api = api, onLogin = {}, db = {} }
local header = frame("header"); header.text = frame("Quests"); header.count = frame("count")
api.ownQuestsHeaderFrame = function() return header end
local hostCmd
local env = setmetatable({
	CreateFrame = function(_, name) local f = frame(name); if name or not made then made = f end; return f end,
	C_AddOns = { IsAddOnLoaded = function(n) return n == "LayerAnarchy" end },
	C_Timer = { After = function() end },
	GameTooltip = setmetatable({ lines = {} }, { __index = function(t, k)
		if k == "AddLine" then return function(self, s) self.lines[#self.lines + 1] = s end end
		return function() end end }),
	SlashCmdList = { LAYERANARCHY = function(msg) hostCmd = msg end },
}, { __index = _G })
env._G = env
env.hooksecurefunc = function(t, name, fn)
	local orig = t[name]
	rawset(t, name, function(...) local r = orig(...); fn(...); return r end)
end
env.LayerAnarchy_Swap = function() swapped = swapped + 1 end
-- its window: the layer line (a button with .text and .back), the status, the Swap button with a label
local box = frame("LayerAnarchyBox"); box.shown = true; box.mouse = true
box.line1 = frame("title"); box.line1.mouse = true; box.line1.text = frame("t"); box.line1.back = frame("b")
box.line2 = frame("status")
box.swap = frame("swap"); box.swap.mouse = true; box.swap.label = frame("label"); box.swap.enabled = true
box.line1.text.text, box.line2.text, box.swap.label.text = "Layer B", "Ready to swap", "Swap layer"
box.kids = { box.line1, box.swap }
env.LayerAnarchyBox = box
env.LayerAnarchyDB = { settings = {} }
env.LayerAnarchy_Toggle = function()
	toggled = toggled + 1
	local s = env.LayerAnarchyDB.settings
	s.hidden = not s.hidden or nil
	box.shown = not s.hidden and not s.minimized
end
assert(loadfile(dir .. "/Tracker/LayerButton.lua", "t", env))("ForeverTrackerPlus", { tracker = ns })

ns.onLogin[1]()
check("made on login and shown", made and made.shown)
check("right of \"Quests\"", made.points[1] and made.points[1][2] == header.text and made.points[1][3] == "RIGHT")
check("Layer Anarchy's own icon", made.icon.name == "tex")
made.scripts.OnEnter(made)
check("tooltip: Layer Anarchy, Click: Swap layer, Host on", env.GameTooltip.lines[1] == "Layer Anarchy"
	and env.GameTooltip.lines[2] == "Click: Swap layer" and table.concat(env.GameTooltip.lines, "|"):find("Host: |cff40ff40on", 1, true))
env.GameTooltip.lines = {}
made.scripts.OnClick(made, "LeftButton")
check("a click calls LayerAnarchy_Swap", swapped == 1)
made.scripts.OnClick(made, "RightButton")
check("right-click: /la host off", hostCmd == "host off")
env.LayerAnarchyDB.settings.help = false
made.scripts.OnClick(made, "RightButton")
check("Host off: right-click turns it on", hostCmd == "host on" and api.layerSwapHosting() == false)
-- the text and the invisible window
check("its window: invisible, no mouse on it or its parts", box.alpha == 0 and box.mouse == false and box.swap.mouse == false
	and box.line1.mouse == false)
check("its two lines on our header", made.label.text == "Layer B" and made.label2.text == "Ready")
box.line1.back.text = "back after 4m"
made.labelText = false
made.scripts.OnUpdate(made, 0.6)
check("the back-after text is added in grey", made.label.text:find("back 4m", 1, true) ~= nil)
made.textHit.scripts.OnClick(made.textHit, "RightButton")
check("right-click the text: its window shows, with its mouse back", box.alpha == 1 and box.mouse == true and box.swap.mouse == true)
made.textHit.scripts.OnClick(made.textHit, "RightButton")
check("right-click again: invisible again", box.alpha == 0 and box.mouse == false)
-- 3.2.6 (user: "Condense the layerswaping text so that it fits without wordwrapping on both lines")
box.line1.text.text, box.line1.back.text, box.line2.text = "Layer –", nil, "Off – LayerSwap loaded"
made.scripts.OnUpdate(made, 0.6)
check("shorter words: Off: LayerSwap", made.label2.text == "Off: LayerSwap")
-- still too wide: a smaller font, back to its own size when it fits
local sizes = {}
local function fontOf(fs, width)
	fs.size = 10
	fs.GetFont = function(self) return "F", self.size, "" end
	fs.SetFont = function(self, _, n) self.size = n; sizes[#sizes + 1] = n end
	fs.GetUnboundedStringWidth = function(self) return width * self.size / 10 end
end
fontOf(made.label, 60); fontOf(made.label2, 125)
made.GetRight = function() return 100 end
header.count.GetLeft = function() return 210 end -- 110 wide, 100 room
made.labelText = false
made.scripts.OnUpdate(made, 0.6)
check("a line that fits keeps its size", made.label.size == 10)
check("a line too wide gets a smaller font", made.label2.size == 8)
header.count.GetLeft = function() return 330 end -- a wider tracker: 220 room
made.scripts.OnUpdate(made, 0.6)
check("the tracker wider: its own size again", made.label2.size == 10)
box.line1.text.text, box.line2.text = "Layer B", "Ready to swap"
made.scripts.OnUpdate(made, 0.6)
-- 3.2.6 (user): shift-right-click on the icon shows its window too, Host stays as it is
env.IsShiftKeyDown = function() return true end
hostCmd = nil
made.scripts.OnClick(made, "RightButton")
check("shift-right-click: its window shows, no Host change", box.alpha == 1 and hostCmd == nil)
made.scripts.OnClick(made, "RightButton")
check("shift-right-click again: invisible again", box.alpha == 0)
env.IsShiftKeyDown = nil
-- a click while it can't swap waits
box.swap.enabled, box.swap.label.text = false, "Swap layer"
made.scripts.OnUpdate(made, 0.6)
check("its Swap button off: our icon goes grey", made.off == true)
made.scripts.OnClick(made, "LeftButton")
check("a click while blocked waits (no swap)", swapped == 1 and type(made.waiting) == "number")
box.swap.enabled = true
made.scripts.OnUpdate(made, 0.6)
check("on again: the sign (ready), full colour", made.ready == true and made.off == false and rawget(made, "waiting") == nil)
made.scripts.OnClick(made, "LeftButton")
check("then a click swaps", swapped == 2 and rawget(made, "ready") == nil)
-- its window hidden or small: brought back (it draws only while shown)
env.LayerAnarchyDB.settings.hidden = true; box.shown = false
api.layerSwapKeepMini()
check("its window hidden: shown again through LayerAnarchy_Toggle", box.shown == true and toggled == 1)
env.LayerAnarchyDB.settings.minimized = true; box.shown = false
api.layerSwapKeepMini()
check("its window small: full size again", env.LayerAnarchyDB.settings.minimized == nil and box.shown == true)
-- 3.2.10 (user: "sometimes Anarchy's own swap window shows momentarily"): it sets its own alpha on every redraw
check("hidden by us before its redraw", box.alpha == 0)
box:SetAlpha(1)
check("its redraw sets alpha 1: back to 0 at once", box.alpha == 0)
-- the setting off: its window as it draws it
ns.db.layerSwapHideMini = false
api.layerSwapKeepMini()
check("hiding off: its window shows, with its mouse", box.alpha == 1 and box.mouse == true)
ns.db.layerSwapHideMini = nil
ns.db.layerSwapButton = false
api.applyLayerSwapButton()
check("button off: hidden, and its window as it draws it", made.shown == false and box.alpha == 1)
ns.db.layerSwapButton = nil
-- one file for both addons
local toc = io.open(dir .. "/ForeverTrackerPlus.toc"):read("a")
check("in the toc; the old files gone", toc:find("Tracker/LayerButton.lua", 1, true) ~= nil
	and not toc:find("LayerSwapButton", 1, true) and not toc:find("LayerAnarchyButton", 1, true)
	and io.open(dir .. "/Tracker/LayerSwapButton.lua") == nil and io.open(dir .. "/Tracker/LayerAnarchyButton.lua") == nil)
local deps = toc:match("OptionalDeps:([^\n]*)") or ""
check("OptionalDeps: both addons", deps:find("LayerSwap", 1, true) ~= nil and deps:find("LayerAnarchy", 1, true) ~= nil)
check("Layer Anarchy in use", api.layerSwapAddon() == "LayerAnarchy" and api.layerSwapName() == "Layer Anarchy")
-- 3.2.6 (user: "Add back support for layer-swap, if the user uses that addon instead of Layer Anarchy"):
-- LayerSwap loaded too (Layer Anarchy is off then): LayerSwap is used
env.C_AddOns.IsAddOnLoaded = function(n) return n == "LayerAnarchy" or n == "LayerSwap" end
local lsSwaps = 0
env.LayerSwap_SwapKey = function() lsSwaps = lsSwaps + 1 end
check("LayerSwap loaded too: LayerSwap in use", api.layerSwapAddon() == "LayerSwap")
api.applyLayerSwapButton()
env.GameTooltip.lines = {}
made.scripts.OnEnter(made)
check("tooltip says LayerSwap", env.GameTooltip.lines[1] == "LayerSwap")
local before = swapped
made.scripts.OnClick(made, "LeftButton")
check("a click calls LayerSwap_SwapKey, not Layer Anarchy", lsSwaps == 1 and swapped == before)
env.C_AddOns.IsAddOnLoaded = function() return false end
check("neither loaded: no button", api.layerSwapLoaded() == false and api.applyLayerSwapButton() == true and made.shown == false)
check("/ftp layer", type(slashes.layer) == "function")
print(pass and "ALL OK" or "SOME FAILED")
