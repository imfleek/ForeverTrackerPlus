-- ForeverTrackerPlus 3.2.6: our tooltips in the addon's own look (user picked "All of them" from the beautified
-- concepts: a dark warm body, a gold edge, a gold line along the top, blue click hints).
--
-- Our code shows its tooltips on the game's GameTooltip (other addons may add lines to it, and item tooltips need it).
-- So the GameTooltip itself is re-coloured, only while its owner is one of our frames: the owner, or a frame it sits
-- in, is named ForeverTrackerPlus* or RXPFT*, or carries ftpTip = true (frames on the game's maps). When it hides, or
-- is taken by any other frame, the game's own look comes back (GameTooltip_SetBackdropStyle, the default style).
-- Lines that start with Click, Shift, Ctrl, Alt, Right-click, Left-click or Drag turn blue (the hints).
-- Nothing is done in combat that the game forbids: colours and one texture of our own only; secret texts are skipped.
-- Option: Settings > Helpers > On screen > "Our tooltip look" (db.tooltipSkin, on by default).
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local BODY = { 0.071, 0.055, 0.035, 0.96 }
local EDGE = { 0.541, 0.416, 0.184, 1 }
local TOP = { 0.784, 0.604, 0.227, 1 }
local HINT = { 0.561, 0.753, 0.941 }
local HINT_WORDS = { "Click", "Shift", "Ctrl", "Alt", "Right-click", "Left-click", "Right click", "Left click", "Drag",
	"Hold", "Middle-click" }

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
-- 3.3.4: a hint starts with one of the words as a whole word ("Alt-click", "Shift: ..."), not only with its letters:
-- "Alterac Mountains" and "Dragonkin" are no hints
local function isHint(plain)
	for _, w in ipairs(HINT_WORDS) do
		if plain:sub(1, #w) == w and not plain:sub(#w + 1, #w + 1):find("[%a\128-\255]") then return true end
	end
	return false
end
api.tooltipIsHint = isHint -- (tests)
local function on() return not (ns.db and ns.db.tooltipSkin == false) end

-- the owner (or a frame it sits in) is ours
local function ours(owner)
	local f, depth = owner, 0
	while type(f) == "table" and depth < 12 do
		if rawget(f, "ftpTip") then return true end
		local ok, name = pcall(function() return f.GetName and f:GetName() end)
		if ok and type(name) == "string" and not isSecret(name)
			and (name:find("^ForeverTrackerPlus") or name:find("^RXPFT")) then return true end
		local okP, p = pcall(function() return f.GetParent and f:GetParent() end)
		if not okP or p == f then break end
		f, depth = p, depth + 1
	end
	return false
end
api.tooltipOwnerIsOurs = ours -- (tests)

local function nine(tip)
	local n = rawget(tip, "NineSlice")
	return type(n) == "table" and n or nil
end
local function colourHints(tip)
	local name = tip.GetName and tip:GetName()
	if type(name) ~= "string" then return end
	for i = 2, (tip.NumLines and tip:NumLines()) or 0 do
		local fs = _G[name .. "TextLeft" .. i]
		local ok, t = pcall(function() return fs and fs:GetText() end)
		if ok and type(t) == "string" and not isSecret(t) then
			local plain = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
			if isHint(plain) then pcall(fs.SetTextColor, fs, HINT[1], HINT[2], HINT[3]) end
		end
	end
end
local function skin(tip)
	local n = nine(tip)
	if n then
		if n.SetCenterColor then pcall(n.SetCenterColor, n, BODY[1], BODY[2], BODY[3], BODY[4]) end
		if n.SetBorderColor then pcall(n.SetBorderColor, n, EDGE[1], EDGE[2], EDGE[3], EDGE[4]) end
	elseif tip.SetBackdropColor then
		pcall(tip.SetBackdropColor, tip, BODY[1], BODY[2], BODY[3], BODY[4])
		if tip.SetBackdropBorderColor then pcall(tip.SetBackdropBorderColor, tip, EDGE[1], EDGE[2], EDGE[3], EDGE[4]) end
	end
	local line = rawget(tip, "ftpTopLine")
	if not line and tip.CreateTexture then
		line = tip:CreateTexture(nil, "OVERLAY")
		line:SetColorTexture(TOP[1], TOP[2], TOP[3], TOP[4])
		line:SetHeight(2)
		line:SetPoint("TOPLEFT", tip, "TOPLEFT", 3, -3)
		line:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -3, -3)
		tip.ftpTopLine = line
	end
	if line then line:Show() end
	colourHints(tip)
	tip.ftpSkinned = true
end
local function unskin(tip)
	if not rawget(tip, "ftpSkinned") then return end
	tip.ftpSkinned = nil
	local line = rawget(tip, "ftpTopLine")
	if line then line:Hide() end
	local style = rawget(_G, "GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT")
	local set = rawget(_G, "GameTooltip_SetBackdropStyle")
	if type(set) == "function" and style then
		pcall(set, tip, style)
		return
	end
	local n = nine(tip)
	local bg, edge = rawget(_G, "TOOLTIP_DEFAULT_BACKGROUND_COLOR"), rawget(_G, "TOOLTIP_DEFAULT_COLOR")
	if n and bg and edge and bg.GetRGB and edge.GetRGB then
		if n.SetCenterColor then pcall(n.SetCenterColor, n, bg:GetRGB()) end
		if n.SetBorderColor then pcall(n.SetBorderColor, n, edge:GetRGB()) end
	end
end
api.tooltipSkinForTests = { skin = skin, unskin = unskin }

local hooked = {}
local function hook(tip)
	if type(tip) ~= "table" or hooked[tip] or not hooksecurefunc then return end
	hooked[tip] = true
	hooksecurefunc(tip, "SetOwner", function(self, owner)
		self.ftpOurs = on() and ours(owner) or nil
		if not self.ftpOurs then unskin(self) end
	end)
	hooksecurefunc(tip, "Show", function(self)
		if rawget(self, "ftpOurs") and on() then skin(self) else unskin(self) end
	end)
	if tip.HookScript then
		tip:HookScript("OnHide", function(self) self.ftpOurs = nil; unskin(self) end)
	end
end
api.tooltipSkinHook = hook -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	hook(rawget(_G, "GameTooltip"))
end

-- Settings > Tooltips > General (3.2.8: Config.lua api.tooltipRows; it was on Helpers > On screen)
api.tooltipRows = api.tooltipRows or {}
api.tooltipRows[#api.tooltipRows + 1] = { tab = "general", declare = function(k)
	k.check("Our tooltip look", function() return on() end,
		function(v) ns.db.tooltipSkin = v and true or false end)
	k.help("this addon's tooltips get a dark body, a gold edge and blue click hints; other tooltips stay as they are")
end }

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 (the "Trail" look the user picked): our own tooltip card, drawn from a list of rows. The best in slot card
-- (GearSources.lua) and the boss card (BossNotes.lua) use it. It takes no mouse, stays on the screen, and is drawn again
-- only when its rows change.
--   local c = api.tipCard("Name"); c:Draw(rows, width) -> height; a row is { k = kind, ... }:
--   picture  key =, name =, right =                      a place's picture with the name on it
--   title    num = or icon =, color =, text =, sub =, note =, noteColor =   the seal with the verdict
--   dots     have =, total =, text =
--   rule                                                 a thin line, gone at its right end
--   head     text =, right =
--   text     text =, right =, size =, color =, rightColor =, wrap =, indent =, tight =
--   bar      text =, tag =, right =, share = 0-1, color =, star =, indent =
--   spec     color =, a =, b =, right =, rightColor =
--   source   key = or icon =, label =, name =, place =, big =
--   ability  icon =, name =, text =, pill =, color =
--   keys     { key, what }, ...                          the strip at the bottom that says what the clicks do
---------------------------------------------------------------------------------------------------------------------
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local PAD = 14
local WHITE = { 1, 1, 1 }
local ROW = {}

local function fade(t, c)
	t:SetColorTexture(1, 1, 1, 1)
	local ok = t.SetGradient and CreateColor and pcall(t.SetGradient, t, "HORIZONTAL",
		CreateColor(c[1], c[2], c[3], 1), CreateColor(c[1], c[2], c[3], 0))
	if not ok then t:SetColorTexture(c[1], c[2], c[3], 0.6) end
end
-- a part from the card's stock; the stock's rest is hidden after each drawing
local function take(self, kind, make)
	local stock = self.stock[kind]
	if not stock then stock = { used = 0 }; self.stock[kind] = stock end
	stock.used = stock.used + 1
	local x = stock[stock.used]
	if not x then x = make(self); stock[stock.used] = x end
	x:ClearAllPoints()
	x:Show()
	return x
end
local function newText(self)
	local fs = self.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 1)
	return fs
end
-- w: the room it has; wrap: more lines when it needs them. Returns the text and its height
local function text(self, value, size, c, w, wrap, justify)
	local fs = take(self, "text", newText)
	fs:SetFont(self.font, size, "")
	fs:SetJustifyH(justify or "LEFT")
	fs:SetTextColor(c[1], c[2], c[3])
	if fs.SetWordWrap then fs:SetWordWrap(wrap and true or false) end
	fs:SetWidth(0)
	fs:SetText(value or "")
	local wide = api.alertTextWidth(fs)
	if w and (wrap or wide > w) then fs:SetWidth(math.max(w, 1)) end
	local h = fs.GetStringHeight and fs:GetStringHeight()
	if type(h) ~= "number" or isSecret(h) or h <= 0 then h = size * 1.2 end
	return fs, math.ceil(h), w and math.min(wide, w) or wide
end
local function newDisc(self)
	local t = self.content:CreateTexture(nil, "ARTWORK")
	if not pcall(t.SetTexture, t, TEX .. "CircleHD", "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(TEX .. "CircleHD") end
	return t
end
local function disc(self, size, c, a)
	local t = take(self, "disc", newDisc)
	t:SetSize(size, size)
	t:SetVertexColor(c[1], c[2], c[3], a or 1)
	return t
end
local function flat(self, w, h, c, a)
	local t = take(self, "flat", function(s) return s.content:CreateTexture(nil, "BORDER") end)
	t:SetSize(math.max(w, 0.01), math.max(h, 0.01))
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end
local function seal(self, size, textSize)
	local s = take(self, "seal", function(f) return api.alertSeal(f, f.content, 40, 16) end)
	s:SetSize(size, size)
	s.light:SetSize(size * 2, size * 2)
	s.num:SetFont(self.font, textSize or size * 0.4, "")
	return s
end

function ROW.picture(self, r, y, w)
	local h = 116
	local p = self.picture
	if not p then p = api.trail.picture(self); self.picture = p end
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", 1, -2)
	p:SetSize(w - 2, h)
	local ok = p:SetPlace(r.key)
	if not ok then h = 46 end
	local right, _, rw = text(self, r.right, 12, api.trail.C.head, w * 0.5)
	right:SetPoint("BOTTOMRIGHT", self, "TOPRIGHT", -PAD, -(h - 6))
	local name = text(self, r.name, 26, api.trail.C.big, w - 2 * PAD - rw - 10)
	name:SetPoint("BOTTOMLEFT", self, "TOPLEFT", PAD, -(h - 1))
	return h + 8
end
function ROW.title(self, r, y, w)
	local C, size = api.trail.C, 56
	local s = seal(self, size, r.num and (#r.num > 3 and 16 or #r.num > 2 and 19 or 24))
	s:SetPoint("TOPLEFT", PAD, -(y + 4))
	s:Look({ text = r.num, icon = r.icon, color = r.color or C.big, glow = 0.35 })
	local left = PAD + size + 12
	local room = w - left - PAD
	local at = y + (r.note and 2 or 8)
	local a, ha = text(self, r.text, 21, C.big, room)
	a:SetPoint("TOPLEFT", left, -at)
	local b, hb = text(self, r.sub, 12, C.head, room, true)
	b:SetPoint("TOPLEFT", left, -(at + ha + 3))
	local bottom = at + ha + 3 + hb
	if r.note then
		local n, hn = text(self, r.note, 12, r.noteColor or C.good, room)
		n:SetPoint("TOPLEFT", left, -(bottom + 2))
		bottom = bottom + 2 + hn
	end
	return math.max(size + 8, bottom - y) + 6
end
function ROW.dots(self, r, y, w)
	local C = api.trail.C
	local d = take(self, "dots", function(f) return api.alertDots(f.content) end)
	d:SetPoint("TOPLEFT", PAD, -(y + 4))
	d:Set(r.have, r.total, w - 2 * PAD)
	local t, h = text(self, r.text, 12, C.label, w - 2 * PAD)
	t:SetPoint("TOPLEFT", PAD, -(y + 21))
	return 21 + h + 6
end
function ROW.rule(self, r, y, w)
	local t = take(self, "rule", function(f) return f.content:CreateTexture(nil, "BORDER") end)
	t:SetPoint("TOPLEFT", PAD, -(y + 5))
	t:SetSize(w - 2 * PAD, 1)
	fade(t, api.trail.C.line)
	return 11
end
function ROW.head(self, r, y, w)
	local C = api.trail.C
	local rw = 0
	if r.right then
		local b, _
		b, _, rw = text(self, r.right, 11, C.quiet)
		b:SetPoint("TOPRIGHT", -PAD, -(y + 4))
	end
	local a, h = text(self, r.text, 15, C.gold, w - 2 * PAD - rw - 8)
	a:SetPoint("TOPLEFT", PAD, -y)
	return h + 5
end
function ROW.text(self, r, y, w)
	local C, size = api.trail.C, r.size or 12
	local left, rw = PAD + (r.indent or 0), 0
	if r.right then
		local b, _
		b, _, rw = text(self, r.right, size, r.rightColor or C.head)
		b:SetPoint("TOPRIGHT", -PAD, -y)
		rw = rw + 10
	end
	local a, h = text(self, r.text, size, r.color or C.label, w - left - PAD - rw, r.wrap)
	a:SetPoint("TOPLEFT", left, -y)
	return h + (r.tight and 1 or 5)
end
function ROW.bar(self, r, y, w)
	local C = api.trail.C
	if r.star then
		local s = take(self, "star", function(f) local t = f.content:CreateTexture(nil, "ARTWORK"); t:SetTexture(TEX .. "Star"); return t end)
		s:SetSize(16, 16)
		s:SetPoint("CENTER", self, "TOPLEFT", PAD + 7, -(y + 7))
	else
		disc(self, 7, r.color or C.quiet):SetPoint("CENTER", self, "TOPLEFT", PAD + 7, -(y + 7))
	end
	local BAR, NUM = 52, 40
	local n, h = text(self, r.right, 12, WHITE, NUM, false, "RIGHT")
	n:SetPoint("TOPRIGHT", -PAD, -y)
	local room = w - 2 * PAD - 22 - (r.right and NUM + 8 or 0)
	if r.share then
		room = room - BAR - 8
		local x = w - PAD - NUM - 8 - BAR
		flat(self, BAR, 4, WHITE, 0.13):SetPoint("TOPLEFT", x, -(y + 6))
		if r.share > 0 then flat(self, BAR * math.min(r.share, 1), 4, r.star and C.done or C.quiet):SetPoint("TOPLEFT", x, -(y + 6)) end
	end
	local tw = 0
	local tag, _
	if r.tag then tag, _, tw = text(self, r.tag, 11, C.big); tw = tw + 6 end
	local a, _, aw = text(self, r.text, 12, r.color or C.label, room - tw)
	a:SetPoint("TOPLEFT", PAD + 22, -y)
	if tag then tag:SetPoint("TOPLEFT", PAD + 22 + aw + 6, -(y + 1)) end
	return h + 5
end
function ROW.spec(self, r, y, w)
	local C = api.trail.C
	disc(self, 10, r.color or C.quiet):SetPoint("TOPLEFT", PAD, -(y + 3))
	local hole = take(self, "hole", function(f)
		local t = newDisc(f)
		t:SetDrawLayer("ARTWORK", 1)
		return t
	end)
	hole:SetSize(5, 5)
	hole:SetVertexColor(C.card[1], C.card[2], C.card[3], 1)
	hole:SetPoint("CENTER", self, "TOPLEFT", PAD + 5, -(y + 8))
	local b, h, rw = text(self, r.right, 12, r.rightColor or C.head)
	b:SetPoint("TOPRIGHT", -PAD, -y)
	local a = text(self, r.a, 12, r.color or C.label, 62)
	a:SetPoint("TOPLEFT", PAD + 17, -y)
	local s = text(self, r.b, 12, C.label, w - 2 * PAD - 84 - rw - 8)
	s:SetPoint("TOPLEFT", PAD + 84, -y)
	return h + 5
end
function ROW.source(self, r, y, w)
	local C, size = api.trail.C, 48
	local left, rw = PAD + size + 10, 0
	if r.big then
		local b, _
		b, _, rw = text(self, r.big, #r.big > 5 and 20 or 26, C.big)
		b:SetPoint("RIGHT", self, "TOPRIGHT", -PAD, -(y + size / 2 + 2))
		rw = rw + 10
	end
	local s = seal(self, size)
	s:SetPoint("TOPLEFT", PAD, -(y + 2))
	s:Look({ icon = r.icon, color = C.line })
	-- the place's own picture in the round frame
	if r.key and not r.icon and api.placeArt then
		s.ftpFile = nil
		s.pic:ClearAllPoints()
		s.pic:SetPoint("CENTER")
		s.pic:SetSize(size * 0.94, size * 0.94)
		if api.placeArt(s.pic, r.key, size, size) then s.pic:Show() else s:Look({ icon = TEX .. "Skull", color = C.line }) end
	end
	local room = w - left - PAD - rw
	local a, ha = text(self, r.label, 11, C.quiet, room)
	a:SetPoint("TOPLEFT", left, -(y + 3))
	local b, hb = text(self, r.name, 13, WHITE, room)
	b:SetPoint("TOPLEFT", left, -(y + 5 + ha))
	local c, hc = text(self, r.place, 11, C.label, room, true)
	c:SetPoint("TOPLEFT", left, -(y + 7 + ha + hb))
	return math.max(size + 6, 7 + ha + hb + hc) + 5
end
function ROW.ability(self, r, y, w)
	local C, size = api.trail.C, 34
	local s = seal(self, size)
	s:SetPoint("TOPLEFT", PAD, -(y + 1))
	s:Look({ icon = r.icon or TEX .. "Icons\\Warning", color = r.color or C.todo })
	local left, pw = PAD + size + 9, 0
	if r.pill then
		local c = r.color or C.quiet
		local t, _, tw = text(self, r.pill, 10, { 0.1, 0.07, 0.05 })
		t:SetShadowOffset(0, 0)
		pw = tw + 14
		local x = w - PAD - pw
		disc(self, 14, c):SetPoint("TOPLEFT", x, -y)
		disc(self, 14, c):SetPoint("TOPLEFT", x + pw - 14, -y)
		flat(self, pw - 14, 14, c):SetPoint("TOPLEFT", x + 7, -y)
		t:SetPoint("CENTER", self, "TOPLEFT", x + pw / 2, -(y + 7))
		pw = pw + 8
	end
	local a, ha = text(self, r.name, 13, C.head, w - left - PAD - pw)
	a:SetPoint("TOPLEFT", left, -y)
	local hb = 0
	if r.text and r.text ~= "" then
		local b, _
		b, hb = text(self, r.text, 11, C.label, w - left - PAD, true)
		b:SetPoint("TOPLEFT", left, -(y + ha + 2))
	end
	return math.max(size + 2, ha + 2 + hb) + 7
end
-- the clicks: a key and what it does, as many in a line as fit
function ROW.keys(self, r, y, w)
	local C = api.trail.C
	local back = flat(self, w - 4, 1, C.hint, 0.06)
	back:SetPoint("TOPLEFT", 2, -(y + 4))
	flat(self, w - 2, 1, C.edge):SetPoint("TOPLEFT", 1, -(y + 3))
	local x, at = PAD, y + 11
	for _, k in ipairs(r) do
		local t, _, tw = text(self, k[1], 11, C.head)
		local d, _, dw = text(self, k[2], 11, C.hint)
		local need = tw + 10 + 5 + dw
		if x > PAD and x + need > w - PAD then x, at = PAD, at + 21 end
		flat(self, tw + 10, 16, C.quiet, 0.55):SetPoint("TOPLEFT", x, -at)
		local face = take(self, "face", function(f) return f.content:CreateTexture(nil, "ARTWORK") end)
		face:SetSize(tw + 8, 14)
		face:SetColorTexture(0.11, 0.13, 0.16, 1)
		face:SetPoint("TOPLEFT", x + 1, -(at + 1))
		t:SetPoint("CENTER", face, "CENTER")
		d:SetPoint("LEFT", face, "RIGHT", 6, 0)
		x = x + need + 12
	end
	local h = at + 16 - y + 7
	back:SetHeight(h - 6)
	return h, true
end

local function signature(rows, w, font)
	local out = { w, font }
	for _, r in ipairs(rows) do
		for _, key in ipairs({ "k", "key", "name", "text", "right", "num", "icon", "sub", "note", "have", "total", "tag", "share", "a", "b",
			"label", "place", "big", "pill", "star" }) do out[#out + 1] = tostring(r[key]) end
		for _, c in ipairs({ "color", "rightColor", "noteColor" }) do
			local v = r[c]
			out[#out + 1] = v and (v[1] .. "," .. v[2] .. "," .. v[3]) or "-"
		end
		for _, k in ipairs(r) do out[#out + 1] = k[1] .. k[2] end
	end
	return table.concat(out, "\1")
end

function api.tipCard(name)
	if not (api.trail and api.alertSeal) then return nil end -- (no toolkit)
	local c = CreateFrame("Frame", name, UIParent)
	c:SetFrameStrata("TOOLTIP")
	c:EnableMouse(false)
	if c.SetClampedToScreen then c:SetClampedToScreen(true) end
	c:Hide()
	c.stock = {}
	c.drawCard = api.trail.card(c)
	-- (the picture is a frame of its own: the texts stand on a frame over it)
	c.content = CreateFrame("Frame", nil, c)
	c.content:SetAllPoints()
	c.content:SetFrameLevel((c:GetFrameLevel() or 1) + 4)
	c.top = api.alertTopLine(c.content, 3)
	c.top:Set(api.trail.C.done)
	function c:Draw(rows, w)
		local font = api.alertFontFile()
		local sig = signature(rows, w, font)
		if sig == self.sig then return self:GetHeight(), false end
		self.font, self.rows = font, rows
		for _, stock in pairs(self.stock) do stock.used = 0 end
		if self.picture then self.picture:Hide() end
		local y, flush = 11, false
		if rows[1] and rows[1].k == "picture" then y = 0 end
		for _, r in ipairs(rows) do
			local h
			h, flush = ROW[r.k](self, r, y, w)
			y = y + h
		end
		if not flush then y = y + 6 end
		for _, stock in pairs(self.stock) do for i = stock.used + 1, #stock do stock[i]:Hide() end end
		self:SetSize(w, y)
		self.drawCard(w, y)
		self.sig = sig
		return y, true
	end
	return c
end

-- the edges of a frame on the screen (left, right, top, bottom in UIParent units), or nil: hidden, or not readable
function api.tipRect(f)
	if not (f and f.IsShown) then return nil end
	local ok, l, r, t, b, s = pcall(function()
		if not f:IsShown() then return end
		return f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom(), f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	end)
	if not ok or isSecret(l) or isSecret(r) or isSecret(t) or isSecret(b) or isSecret(s) then return nil end
	if not (type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number") then return nil end
	return l * s, r * s, t * s, b * s
end
