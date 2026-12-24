-- ForeverTrackerPlus: a layer swap button on the tracker's "Quests" header, for LayerSwap or Layer Anarchy.
-- 3.2 (user: "a button to the right of Quests in the Quests header that will use LayerSwap's swap layer button").
-- 3.2.6 (user: "replace our layerswap integration and tracker button using this addon instead" [Layer Anarchy], then
-- "Add back support for layer-swap, if the user uses that addon instead of Layer Anarchy"): one button, two addons.
-- LayerSwap first when it is loaded (Layer Anarchy turns itself off while LayerSwap is loaded), else Layer Anarchy.
-- Neither addon is copied; only their public names are used:
--   LayerSwap (Adam5288, all rights reserved): LayerSwap_SwapKey() (its "Swap layer" key), LayerSwapPanel.swapButton
--     (its Swap button, read live), LayerSwapMini (.text, .status: its mini bar), LayerSwapDB.hosting (nil = on),
--     /ls on, /ls off, /ls mini, /ls (opens its window)
--   Layer Anarchy (srhinos, GPL-3.0): LayerAnarchy_Swap() and LayerAnarchy_Toggle() (its "Swap layer" and "Show or
--     hide" keys), LayerAnarchyBox (.line1.text the layer, .line1.back "back after 4m", .line2 the status, .swap its
--     Swap button and .label), LayerAnarchyDB.settings (.help Host, nil = on; .hidden; .minimized), /la host on|off
-- A click while the addon's Swap button is off (combat, a group, the wait) is kept: the moment it is on again, the
-- icon glows, a sound plays and a chat line says so - you click once more to swap. It cannot press for you: a swap
-- sends chat messages, which the game sends only from a real click or key press.
-- Right of the icon: the addon's two lines on top of each other, read twice a second from its own frame. Both draw
-- that text only while their frame is shown, so with "Hide ... window" on we keep it shown but invisible (alpha 0,
-- no mouse) and copy its text here.
-- 3.3.4 (the Trail look, user picked the concept art): a round button. Its ring says it all: orange with a glow = you can
-- swap, blue and filling = the wait (as long as the addon says "4:10"), grey = blocked.
-- Options (old names kept): db.layerSwapButton, db.layerSwapText, db.layerSwapHideMini.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local button
local function isLoaded(name)
	local f = C_AddOns and C_AddOns.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
	local ok, v = pcall(f or function() end, name)
	return ok and v and true or false
end
local function readText(fs)
	if type(fs) ~= "table" or not fs.GetText then return nil end
	local ok, t = pcall(fs.GetText, fs)
	if ok and issecretvalue and issecretvalue(t) then return t, true end
	return ok and type(t) == "string" and t or nil
end
-- 3.2.6 (user: "Condense the layerswaping text so that it fits without wordwrapping on both lines"): the addons'
-- words made shorter ("Off – LayerSwap loaded" -> "Off: LayerSwap", "Next swap 4:10" -> "Next 4:10")
local SHORT = {
	{ "^Off – (.-) loaded$", "Off: %1" }, { " loaded$", "" },
	{ "Ready to swap", "Ready" }, { "Next swap", "Next" }, { "No layers here", "No layers" },
	{ "back after ", "back " }, { "^·%s*", "" }, { "Detecting%.%.%.", "Detecting…" },
	{ " – ", ": " }, { "   +", "  " },
}
local function short(t)
	for _, r in ipairs(SHORT) do t = t:gsub(r[1], r[2]) end
	return t
end
local function clean(t)
	if type(t) ~= "string" then return nil end
	t = t:gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
	t = short(t)
	return t ~= "" and t or nil
end
local function slash(key, msg)
	local cmd = type(SlashCmdList) == "table" and SlashCmdList[key]
	if type(cmd) ~= "function" then return false end
	local ok, err = pcall(cmd, msg)
	if not ok and geterrorhandler then geterrorhandler()(err) end
	return ok
end
local function callGlobal(name)
	local fn = rawget(_G, name)
	if type(fn) ~= "function" then return false end
	local ok, err = pcall(fn)
	if not ok and geterrorhandler then geterrorhandler()(err) end
	return ok
end
local function wantHidden()
	return ns.db and ns.db.layerSwapHideMini ~= false and ns.db.layerSwapText ~= false and ns.db.layerSwapButton ~= false
end

---------------------------------------------------------------------------------------------------------------------
-- LayerSwap
---------------------------------------------------------------------------------------------------------------------
local LS = { key = "LayerSwap", name = "LayerSwap", logo = "Interface\\AddOns\\LayerSwap\\Media\\logo" }
function LS.loaded() return isLoaded("LayerSwap") and type(rawget(_G, "LayerSwap_SwapKey")) == "function" end
function LS.swapState()
	local panel = rawget(_G, "LayerSwapPanel")
	local b = type(panel) == "table" and panel.swapButton
	if type(b) ~= "table" or not b.GetText then return nil end
	local ok, text = pcall(b.GetText, b)
	local okE, on = pcall(b.IsEnabled, b)
	return ok and text or nil, okE and on
end
-- its mini bar lines (its name line, then its status line)
function LS.lines()
	local m = rawget(_G, "LayerSwapMini")
	if type(m) ~= "table" then return nil end
	local parts = {}
	for _, fs in ipairs({ m.text, m.status }) do
		local t, secret = readText(fs)
		if secret then
			-- a secret text (in a battleground the place name can be one): it cannot be read or changed, but a
			-- FontString can still show it, so it is passed on as it is
			parts[#parts + 1] = t
			parts.secret = true
		else
			t = clean(t)
			if t then parts[#parts + 1] = t end
		end
	end
	return #parts > 0 and parts or nil
end
function LS.window() local m = rawget(_G, "LayerSwapMini"); return type(m) == "table" and m or nil end
-- LayerSwap never sets its bar's alpha or mouse itself
function LS.mouse(m, hide)
	for _, f in ipairs({ m, m.logo }) do
		if type(f) == "table" and f.EnableMouse then pcall(f.EnableMouse, f, not hide) end
	end
end
-- a mini bar that is off is turned on through its own /ls mini (a switch, so only while it is off; it saves it)
function LS.ensure()
	local m = LS.window()
	if m and m.IsShown and m:IsShown() then return end
	slash("LAYERSWAP", "mini")
end
function LS.hosting()
	local db = rawget(_G, "LayerSwapDB")
	if type(db) ~= "table" then return nil end
	return db.hosting ~= false
end
function LS.hostToggle(on) return slash("LAYERSWAP", on and "off" or "on") end
function LS.click() callGlobal("LayerSwap_SwapKey") end
-- 3.2.1 (user: "if you right click the white text, open the /ls window"): its own /ls (no word)
function LS.textClick() return slash("LAYERSWAP", "") end
LS.textTip = function() return "Right-click: open the LayerSwap window" end
LS.uses = "Uses LayerSwap's own Swap layer button"
LS.blocked = "LayerSwap is blocked now. You get a sign when you can swap."
LS.ready = "LayerSwap is ready. Click the LayerSwap icon on the Quests header to swap."
LS.stop = "LayerSwap: no longer waiting."

---------------------------------------------------------------------------------------------------------------------
-- Layer Anarchy
---------------------------------------------------------------------------------------------------------------------
local LA = { key = "LayerAnarchy", name = "Layer Anarchy", logo = "Interface\\AddOns\\LayerAnarchy\\Media\\layers" }
local function laSettings()
	local db = rawget(_G, "LayerAnarchyDB")
	return type(db) == "table" and type(db.settings) == "table" and db.settings or nil
end
function LA.loaded() return isLoaded("LayerAnarchy") and type(rawget(_G, "LayerAnarchy_Swap")) == "function" end
function LA.window() local b = rawget(_G, "LayerAnarchyBox"); return type(b) == "table" and b or nil end
function LA.swapState()
	local box = LA.window()
	local b = box and box.swap
	if type(b) ~= "table" then return nil end
	local text = readText(b.label)
	local okE, on = pcall(b.IsEnabled, b)
	return text, okE and on
end
-- the layer ("Layer B  back after 4m"), then the status
function LA.lines()
	local box = LA.window()
	if not box then return nil end
	local parts = {}
	local title = type(box.line1) == "table" and box.line1 or nil
	local layer, secret = readText(title and title.text)
	if secret then parts[#parts + 1] = layer; parts.secret = true
	else
		layer = clean(layer)
		local back = clean((readText(title and title.back)))
		if layer and back then layer = layer .. "  |cff999999" .. back .. "|r" end
		if layer then parts[#parts + 1] = layer end
	end
	local status, secret2 = readText(box.line2)
	if secret2 then parts[#parts + 1] = status; parts.secret = true
	else
		status = clean(status)
		if status then parts[#parts + 1] = status end
	end
	return #parts > 0 and parts or nil
end
-- no mouse on its window and its parts; the mouse state each had is kept and given back
local function eachPart(f, fn, depth)
	fn(f)
	if (depth or 0) >= 3 or not f.GetChildren then return end
	for _, c in ipairs({ f:GetChildren() }) do eachPart(c, fn, (depth or 0) + 1) end
end
function LA.mouse(box, hide)
	eachPart(box, function(f)
		if not (f.EnableMouse and f.IsMouseEnabled) then return end
		if hide then
			local ok, on = pcall(f.IsMouseEnabled, f)
			if ok and on then f.ftpMouse = true; pcall(f.EnableMouse, f, false) end
		elseif f.ftpMouse then
			f.ftpMouse = nil
			pcall(f.EnableMouse, f, true)
		end
	end)
end
-- its window is drawn only while shown and not small (minimized): a hidden one is shown through its own
-- LayerAnarchy_Toggle; a small one is made full size (its own saved setting, then a hide and show so it draws again)
function LA.ensure()
	local s = laSettings()
	local toggle = rawget(_G, "LayerAnarchy_Toggle")
	if not s or type(toggle) ~= "function" then return end
	local box = LA.window()
	if box and box.IsShown and box:IsShown() then return end
	if s.minimized == true then
		s.minimized = nil
		if s.hidden ~= true then pcall(toggle) end -- hidden now
		pcall(toggle) -- shown, full size
	elseif s.hidden == true then
		pcall(toggle)
	end
end
function LA.hosting()
	local s = laSettings()
	if not s then return nil end
	return s.help ~= false
end
function LA.hostToggle(on) return slash("LAYERANARCHY", on and "host off" or "host on") end
function LA.click() callGlobal("LayerAnarchy_Swap") end
local peek = false -- (Layer Anarchy) a right-click on our text: its window shows as it draws it
function LA.textClick()
	if wantHidden() then
		peek = not peek
		api.layerSwapHideMini()
	else
		callGlobal("LayerAnarchy_Toggle")
	end
end
LA.textTip = function()
	local shownNow
	if wantHidden() then shownNow = peek
	else local s = laSettings(); shownNow = not (s and s.hidden == true) end
	return "Right-click: " .. (shownNow and "hide" or "show") .. " the Layer Anarchy window"
end
LA.uses = "Uses Layer Anarchy's own Swap button"
LA.blocked = "Layer Anarchy can't swap now. You get a sign when you can."
LA.ready = "Layer Anarchy is ready. Click the layer icon on the Quests header to swap."
LA.stop = "Layer Anarchy: no longer waiting."

-- the addon in use: LayerSwap when loaded (Layer Anarchy is off then), else Layer Anarchy
local function active()
	if LS.loaded() then return LS end
	if LA.loaded() then return LA end
	return nil
end
api.layerSwapAddon = function() local b = active(); return b and b.key or nil end -- (tests, Config)
api.layerSwapLoaded = function() return active() ~= nil end
api.layerSwapName = function() local b = active(); return b and b.name or "LayerSwap" end
api.layerSwapState = function() local b = active(); if b then return b.swapState() end end -- (tests)
local function miniText() local b = active(); return b and b.lines() or nil end
api.layerSwapMiniText = miniText -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- the window made invisible, its text copied
---------------------------------------------------------------------------------------------------------------------
-- 3.2 (user: "turn on mini-bar, but you set that window to invisible"); 3.2.1 (user: "I can still see LayerSwap's
-- minibar"): the window's own alpha is checked each time, and it is hidden again the moment it is shown (OnShow hook)
local function hideMini(hide)
	local b = active()
	local w = b and b.window()
	if not w or not w.SetAlpha then return end
	hide = (hide and not (b == LA and peek)) and true or false
	local want = hide and 0 or 1
	local okA, alpha = pcall(w.GetAlpha, w)
	if w.ftpHidden == hide and okA and alpha == want then return end
	if not hide and w.ftpHidden == nil then return end -- never hidden by us: left as the addon draws it
	w.ftpHidden = hide
	pcall(w.SetAlpha, w, want)
	b.mouse(w, hide)
end
local function ensureMini()
	if not wantHidden() then return end
	local b = active()
	if b then b.ensure() end
end
api.layerSwapEnsureMini = ensureMini -- (tests)
local hookedOn = {}
local function keepMini()
	local b = active()
	local w = b and b.window()
	if w and not hookedOn[w] and w.HookScript then
		hookedOn[w] = true
		pcall(w.HookScript, w, "OnShow", function() hideMini(wantHidden() and button ~= nil) end)
		-- 3.2.10 (user: "sometimes Anarchy's own swap window shows momentarily, when the world refresh timer is counting
		-- down"): Layer Anarchy (0.2.6+, its Opacity option) sets its window's alpha on every redraw; set back to 0 in
		-- the same frame, so it is never drawn
		if type(hooksecurefunc) == "function" then
			pcall(hooksecurefunc, w, "SetAlpha", function(self, a)
				if self.ftpHidden and a ~= 0 then pcall(self.SetAlpha, self, 0) end
			end)
		end
	end
	if not button then return end
	local ok, err = pcall(ensureMini)
	if not ok and geterrorhandler then geterrorhandler()(err) end
	hideMini(wantHidden())
end
api.layerSwapKeepMini = keepMini -- (tests)
api.layerSwapHideMini = function() hideMini(wantHidden() and button ~= nil and button:IsShown()) end

-- 3.2.6 (user: "fits without wordwrapping on both lines"): a line still too wide for the room left of the quest
-- count gets a smaller font (down to 7), not "..."; back to its own size when it fits
local MIN_SIZE = 7
-- 3.2.10 (GoldFarm.lua; user: "Move the lootbag icon before the layerswap icon"): "Quests", the gold bag, then the
-- layer icon and its text
local function textLeft(b) return b end
local function fitLine(b, fs)
	if not (fs and fs.GetFont and fs.SetFont) then return end
	local ok = pcall(function()
		local font, size, flags = fs:GetFont()
		if type(font) ~= "string" or type(size) ~= "number" then return end
		fs.ftpSize = rawget(fs, "ftpSize") or size
		local base = fs.ftpSize
		if size ~= base then fs:SetFont(font, base, flags) end
		local lb = textLeft(b)
		local left = lb.GetRight and lb:GetRight()
		local right = b.labelRight and b.labelRight.GetLeft and b.labelRight:GetLeft()
		if type(left) ~= "number" or type(right) ~= "number" then return end
		local room = right - left - 10
		local width = (fs.GetUnboundedStringWidth or fs.GetStringWidth)(fs)
		if issecretvalue and issecretvalue(width) then return end
		if type(width) ~= "number" or room <= 0 or width <= room then return end
		fs:SetFont(font, math.max(MIN_SIZE, math.floor(base * room / width * 10) / 10), flags)
	end)
	return ok
end

-- 3.2 (user): the two lines on top of each other, right of the icon; one line alone is centred on it
local function paintText(b)
	local top, bottom = b.label, b.label2
	if not (top and bottom) then return end
	local lines = ns.db and ns.db.layerSwapText ~= false and miniText() or nil
	local one, two = lines and lines[1] or "", lines and lines[2] or ""
	if lines and lines.secret then
		b.labelText, b.labelText2 = false, false -- a secret cannot be compared: drawn each time
	else
		-- the same text: refit only when the room changed (the tracker made wider or narrower)
		local okR, room = pcall(function() return b.labelRight:GetLeft() - textLeft(b):GetRight() end)
		room = okR and type(room) == "number" and math.floor(room) or nil
		local sameRoom = room == rawget(b, "ftpRoom")
		b.ftpRoom = room
		if b.labelText == one and b.labelText2 == two then
			if not sameRoom then fitLine(b, top); fitLine(b, bottom) end
			return
		end
		b.labelText, b.labelText2 = one, two
	end
	top:ClearAllPoints()
	-- the right edge is pinned at the same height as the left one: a BOTTOMLEFT with a RIGHT gave the line no
	-- height, and nothing showed (user: "now there's no layer text")
	local hasTwo = lines and lines[2] ~= nil
	if hasTwo then
		top:SetPoint("BOTTOMLEFT", textLeft(b), "RIGHT", 4, 0)
		if b.labelRight then top:SetPoint("BOTTOMRIGHT", b.labelRight, "LEFT", -6, 0) end
	else
		top:SetPoint("LEFT", textLeft(b), "RIGHT", 4, 0)
		if b.labelRight then top:SetPoint("RIGHT", b.labelRight, "LEFT", -6, 0) end
	end
	top:SetText(one)
	bottom:SetText(two)
	bottom:SetShown(hasTwo and true or false)
	fitLine(b, top)
	fitLine(b, bottom)
	if b.textHit then b.textHit:SetShown(lines ~= nil) end
end

-- 3.2 (user, fix 1): the icon goes grey while the addon's own Swap button is off
local WAIT_FOR = 15 * 60 -- a kept click is dropped after 15 minutes
local function clock() return GetTime and GetTime() or 0 end
local function say(text)
	if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r: " .. text) end
end
local function setReady(b, ready)
	b.ready = ready and true or nil
	if api.animLayerSwapReady then api.animLayerSwapReady(b.glow, ready) elseif b.glow then b.glow:SetShown(ready) end
end
-- the seconds the addon says you must wait ("Wait 0:30", "Next 4:10"), or nil
local function waitLeft(swapText)
	local function read(t, pattern)
		if type(t) ~= "string" or (issecretvalue and issecretvalue(t)) then return nil end
		local m, sec = t:match(pattern)
		return m and tonumber(m) * 60 + tonumber(sec) or nil
	end
	local left = read(swapText, "(%d+):(%d%d)")
	for _, t in ipairs(not left and miniText() or {}) do left = left or read(t, "Next%D*(%d+):(%d%d)") end
	return left and left > 0 and left or nil
end
-- the ring, the glow and the status line's colour; drawn only when the state changes. The ring fills from the moment
-- we first saw this wait to its end: the game's own cooldown swipe draws it, no timer of ours
local LOOK = { ready = { 1, 0.616, 0.27 }, wait = { 0.561, 0.753, 0.941 }, off = { 0.42, 0.435, 0.47 }, open = { 0.788, 0.635, 0.29 } }
local TEXT_LOOK = { ready = { 1, 0.69, 0.416 }, wait = LOOK.wait, off = { 0.765, 0.776, 0.804 }, open = { 1, 1, 1 } }
local function paintState(b, on, swapText)
	if not b.ring then return end
	local left = on == false and waitLeft(swapText) or nil
	local state = on == true and "ready" or on == nil and "open" or (left or type(rawget(b, "waiting")) == "number") and "wait" or "off"
	local arc = rawget(b, "arc")
	if arc then
		if left then
			local stop = clock() + left
			if not rawget(b, "waitEnd") or math.abs(stop - b.waitEnd) > 3 then
				b.waitEnd = stop
				arc:Run(clock(), left, LOOK.wait)
			end
		else
			b.waitEnd = nil
		end
		arc:SetShown(left ~= nil)
	end
	local key = state .. (left and arc and "+" or "")
	if rawget(b, "look") == key then return end
	b.look = key
	local c = left and arc and LOOK.off or LOOK[state] -- (under a filling ring: grey)
	b.ring:SetVertexColor(c[1], c[2], c[3])
	b.halo:SetShown(state == "ready")
	local t = TEXT_LOOK[state]
	if b.label2 then b.label2:SetTextColor(t[1], t[2], t[3]) end
end
local function shade(b)
	local addon = active()
	local swapText, on = api.layerSwapState()
	local off = on == false
	local waiting = type(b.waiting) == "number"
	if waiting and on == true then
		b.waiting = nil
		setReady(b, true)
		if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then (root.playSound or pcall)(PlaySound, SOUNDKIT.READY_CHECK) end
		say(addon and addon.ready or LS.ready)
	elseif waiting and clock() - b.waiting > WAIT_FOR then
		b.waiting = nil
	end
	if b.ready == true and off then setReady(b, false) end -- blocked again before you clicked
	paintState(b, on, swapText)
	if rawget(b, "off") == off then return end
	b.off = off
	if b.icon.SetDesaturated then b.icon:SetDesaturated(off) end
	b.icon:SetAlpha(off and 0.5 or 1)
end
api.layerSwapShade = shade -- (tests)

-- 3.2 (user): the addon's Host (other players can swap through you): its state, and a right-click turns it on or off
function api.layerSwapHosting() local b = active(); if b then return b.hosting() end return nil end
function api.layerSwapHostToggle()
	local b = active()
	local on = b and b.hosting()
	if not b or on == nil then return false end
	return b.hostToggle(on)
end
function api.layerSwapOpenWindow() local b = active(); return b and b.textClick() or false end
function api.layerSwapClick() local b = active(); if b then b.click() end end

-- a card with a sign for each click (Menu.lua), or the game's tooltip with the same words
function api.plainTip(owner, title, status, rows, feet)
	if not GameTooltip then return end
	owner.ftpTip = true; GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(title, 1, 0.82, 0)
	for _, l in ipairs(rows) do
		local c = l[4] or { 1, 1, 1 }
		GameTooltip:AddLine(l[2] .. ": " .. l[3], c[1], c[2], c[3])
	end
	if status then GameTooltip:AddLine(status, 1, 1, 1) end
	for _, t in ipairs(feet or {}) do GameTooltip:AddLine(t, 0.6, 0.6, 0.6) end
	GameTooltip:Show()
end
local function showTip(...) return (api.tools and api.tools.tip or api.plainTip)(...) end
local function hideTip(self)
	if api.tools and api.tools.hideTip then api.tools.hideTip(self) end
	if GameTooltip then GameTooltip:Hide() end
end

local SIZE = 20 -- (the Quests header is 24 high)
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local function place()
	local header = api.ownQuestsHeaderFrame and api.ownQuestsHeaderFrame()
	local addon = active()
	local want = header and addon and ns.db and ns.db.layerSwapButton ~= false
	if not want then
		if button then button:Hide() end
		hideMini(false)
		if api.placeGoldBag then pcall(api.placeGoldBag, nil) end
		return header ~= nil
	end
	if not button then
		button = CreateFrame("Button", "ForeverTrackerPlusLayerSwap", header)
		button:SetSize(SIZE, SIZE)
		local function art(layer, file, size, sub)
			local t = button:CreateTexture(nil, layer, nil, sub)
			t:SetTexture(TEX .. file)
			t:SetPoint("CENTER")
			t:SetSize(size, size)
			return t
		end
		button.halo = art("BACKGROUND", "TrailGlow", SIZE * 1.6, -2)
		button.halo:SetVertexColor(1, 0.616, 0.27)
		button.halo:SetAlpha(0.75)
		button.halo:Hide()
		art("BACKGROUND", "CircleHD", SIZE):SetVertexColor(0.11, 0.115, 0.14)
		button.icon = button:CreateTexture(nil, "ARTWORK")
		button.icon:SetPoint("CENTER")
		button.icon:SetSize(SIZE * 0.66, SIZE * 0.66)
		button.ring = art("OVERLAY", "TrailRing", SIZE)
		button.hl = button:CreateTexture(nil, "HIGHLIGHT")
		button.hl:SetAllPoints(button.icon)
		button.hl:SetBlendMode("ADD")
		button.hl:SetAlpha(0.4)
		local T = api.trail
		if T and T.arc then
			button.arc = T.arc(button, SIZE)
			button.arc:SetPoint("CENTER")
			button.arc:Hide()
		end
		-- the sign after a click you made while it was blocked: a stronger light that pulses
		local glow = art("OVERLAY", "TrailGlow", SIZE * 1.9, 1)
		glow:SetBlendMode("ADD")
		glow:SetVertexColor(1, 0.75, 0.35)
		glow:Hide()
		button.glow = glow
		button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		button:SetScript("OnClick", function(self, mouse)
			local b = active()
			if not b then return end
			if mouse == "RightButton" then
				-- 3.2.6 (user: "shift-Rightclicking the button should open the respective addon's owns window")
				if IsShiftKeyDown and IsShiftKeyDown() then api.layerSwapOpenWindow() else api.layerSwapHostToggle() end
				if self:IsMouseOver() and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
				return
			end
			local _, on = b.swapState()
			if on == false then
				-- blocked now: keep the click (a second click lets it go)
				if type(self.waiting) == "number" then
					self.waiting = nil
					say(b.stop)
				else
					self.waiting = clock()
					say(b.blocked)
				end
			else
				self.waiting = nil
				setReady(self, false)
				b.click()
			end
			if self:IsMouseOver() and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
		end)
		button:SetScript("OnEnter", function(self)
			local b = active()
			if not b then return end
			local text, on = b.swapState()
			if issecretvalue and issecretvalue(text) then text = nil end
			local rows, feet = {}, {}
			if on == false then
				local waits = type(self.waiting) == "number"
				rows[1] = { "left", "Click", waits and "stop waiting" or "get a sign when you can swap" }
				feet[1] = waits and "You get a sign when you can swap." or "You can't swap now" .. (text and " (" .. text .. ")" or "") .. "."
			else
				rows[1] = { "left", "Click", text or "Swap layer" }
			end
			local host, status = b.hosting(), nil
			if host ~= nil then
				status = "Host: " .. (host and "|cff40ff40on|r" or "|cff999999off|r")
				rows[#rows + 1] = { "right", "Right-click", "turn Host " .. (host and "off" or "on") }
			end
			rows[#rows + 1] = { "right", "Shift-right-click", (b.textTip():gsub("^Right%-click: ", "")) }
			feet[#feet + 1] = b.uses
			showTip(self, b.name, status, rows, feet)
		end)
		button:SetScript("OnLeave", hideTip)
		-- the addon's frames are read twice a second while ours shows
		local since = 0
		button:SetScript("OnUpdate", function(self, elapsed)
			since = since + (tonumber(elapsed) or 0)
			if since < 0.5 then return end
			since = 0
			local ok, err = pcall(shade, self)
			if not ok and geterrorhandler then geterrorhandler()(err) end
			keepMini()
			paintText(self)
		end)
		local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		button.label = label
		local label2 = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label2:SetJustifyH("LEFT")
		label2:SetWordWrap(false)
		button.label2 = label2
		button.look = false -- (the state is drawn once the texts are there)
		-- over the two lines: a right-click opens the addon's window (the header has no click of its own there)
		local hit = CreateFrame("Button", nil, button)
		hit:RegisterForClicks("RightButtonUp")
		hit:SetScript("OnClick", function(self, mouse)
			if mouse ~= "RightButton" then return end
			api.layerSwapOpenWindow()
			if self:IsMouseOver() and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
		end)
		hit:SetScript("OnEnter", function(self)
			local b = active()
			if not b then return end
			showTip(self, b.name, nil, { { "right", "Right-click", (b.textTip():gsub("^Right%-click: ", "")) } })
		end)
		hit:SetScript("OnLeave", hideTip)
		button.textHit = hit
	end
	-- the addon's own logo (a stock icon when its file is missing)
	if button.logo ~= addon.logo then
		button.logo = addon.logo
		if button.icon:SetTexture(addon.logo) == false then button.icon:SetTexture("Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Portal") end
		button.hl:SetTexture(addon.logo)
	end
	button:SetParent(header)
	button:ClearAllPoints()
	-- right after the word "Quests", or after the gold bag when it shows
	if api.placeGoldBag then pcall(api.placeGoldBag, button) end
	local bag = api.goldBagFrame and api.goldBagFrame()
	if bag and bag:IsShown() then button:SetPoint("LEFT", bag, "RIGHT", 4, 0)
	elseif header.text then button:SetPoint("LEFT", header.text, "RIGHT", 5, 0) else button:SetPoint("LEFT", header, "LEFT", 60, 0) end
	button:SetFrameLevel((header:GetFrameLevel() or 1) + 3)
	button.labelRight = header.count
	button:Show()
	local left = textLeft(button)
	button.label2:ClearAllPoints()
	button.label2:SetPoint("TOPLEFT", left, "RIGHT", 4, -1)
	-- it stops short of the quest count on the right
	if header.count then button.label2:SetPoint("TOPRIGHT", header.count, "LEFT", -6, -1) end
	local hit = button.textHit
	hit:ClearAllPoints()
	hit:SetPoint("TOPLEFT", left, "TOPRIGHT", 2, 4)
	hit:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 2, -4)
	if header.count then hit:SetPoint("RIGHT", header.count, "LEFT", -6, 0) else hit:SetWidth(110) end
	hit:SetFrameLevel(button:GetFrameLevel() + 1)
	button:Show()
	shade(button)
	button.labelText = false
	keepMini()
	paintText(button)
	return true
end
api.applyLayerSwapButton = place

ns.onLogin[#ns.onLogin + 1] = function()
	-- the header is made with our tracker: tried again for a while if it is not there yet
	local tries = 0
	local function try()
		tries = tries + 1
		if not place() and tries < 20 and C_Timer and C_Timer.After then C_Timer.After(1, try) end
	end
	try()
	-- the addon may make its frame after us: checked once a second (only reads while it is already right)
	if C_Timer and C_Timer.NewTicker then
		C_Timer.NewTicker(1, function()
			if button and active() then keepMini() end
		end)
	end
end

-- /ftp layer: what the button reads and shows (user: "I don't see the two lines")
if api.addSlash then
	api.addSlash("layer", "what the layer button reads and shows", function(_, say2)
		local function show(v)
			if issecretvalue and issecretvalue(v) then return "secret" end
			if type(v) == "string" then return '"' .. v:gsub("|", "||") .. '"' end
			return tostring(v)
		end
		local b = active()
		say2(("LayerSwap loaded: %s; Layer Anarchy loaded: %s; in use: %s"):format(tostring(LS.loaded()), tostring(LA.loaded()),
			b and b.name or "none"))
		if not b then return end
		local w = b.window()
		say2(("its %s: %s, shown %s"):format(b == LS and "mini bar" or "window", w and "yes" or "no",
			w and w.IsShown and tostring(w:IsShown()) or "-"))
		local lines = b.lines()
		say2(("its lines: %s / %s"):format(show(lines and lines[1]), show(lines and lines[2])))
		local text, on = b.swapState()
		say2(("its Swap button: %s, on %s; Host: %s"):format(show(text), tostring(on), tostring(b.hosting())))
		if w then
			local okA, a = pcall(w.GetAlpha, w)
			say2(("made invisible by us: %s (its alpha now: %s); wanted: %s"):format(w.ftpHidden and "yes" or "no",
				okA and show(a) or "?", wantHidden() and "yes" or "no"))
		end
		if b == LS and not (w and w.IsShown and w:IsShown()) then
			say2("LayerSwap fills its text only while its mini bar is on: turn it on (/ls, the Mini bar button). We make it invisible and show its text here.")
		end
		say2(("setting layer text: %s"):format(ns.db and ns.db.layerSwapText == false and "off" or "on"))
		if not button then say2("our button: not made (no Quests header yet?)") return end
		say2(("our button: shown %s"):format(tostring((button:IsShown()))))
		for i, fs in ipairs({ button.label, button.label2 }) do
			say2(("line %d: %s, shown %s"):format(i, show(fs and fs:GetText()), fs and tostring((fs:IsShown())) or "-"))
		end
	end)
end
