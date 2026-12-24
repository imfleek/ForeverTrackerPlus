-- ForeverTrackerPlus: the alerts, one family (3.3.4, the "Trail" look: the user picked the concept art): a round seal on
-- a trail. The bigger the moment, the bigger the seal:
--   big     a level (or a battleground's end): the seal with the new level on a trail of levels, orange behind you, grey
--           ahead; "LEVEL UP" and a line under it: how long the last level took and your time played
--   medium  loot: a card with the item's picture in a seal in its quality's colour, its name, and where it drops or how
--           many best in slot items you have; and danger (Helpers.lua, breath), the same card in red
--   slim    helpers (flight, corpse run, a quest close by, a dead end, talent points): a strip with a small seal, one
--           gold number and a trail that shows how far
-- The parts are here for the other files: api.alertSeal, api.alertCard, api.alertStrip, api.alertText, api.alertPut.
-- Big and medium show at the top middle of the screen, where the battleground resurrect timer window shows (user; the
-- game's first popup, StaticPopup1: its place is read once and copied, they are not anchored to it).
-- The seal drops in, the burst rings out, the lines grow outward from it, then the texts rise into place. It stays
-- 4 seconds and fades. No sound of its own (the game plays its level-up sound). Never takes the mouse.
-- Option: Statistics > Options > "Level-up banner" (db.levelBanner, on by default). /ftp levelup shows a test one.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local T = api.trail
if not T then return end -- (no toolkit: no banner, and the game's own level toast stays)

local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local C = T.C
local WIDTH, HEIGHT, SEAL = 860, 126, 104
local STOPS = { -280, -160, 160, 280 } -- the two levels behind you and the two ahead, from the seal
local MAX_LEVEL = 60
local ENTER, HOLD, FADE = 1.1, 4, 1
local GOLD = { 1, 0.79, 0.36 }
local CREAM = { 0.93, 0.88, 0.76 }
local RED = { 1, 0.353, 0.29 }

---------------------------------------------------------------------------------------------------------------------
-- The parts
---------------------------------------------------------------------------------------------------------------------
local function gradient(t, c, a1, a2, c2)
	c2 = c2 or c
	t:SetColorTexture(1, 1, 1, 1)
	local ok = t.SetGradient and CreateColor and pcall(t.SetGradient, t, "HORIZONTAL",
		CreateColor(c[1], c[2], c[3], a1), CreateColor(c2[1], c2[2], c2[3], a2))
	if not ok then t:SetColorTexture(c[1], c[2], c[3], math.max(a1, a2) * 0.6) end
end
local function glowTex(parent, layer, c, a, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetTexture(TEX .. "MarkerGlow")
	t:SetBlendMode("ADD")
	t:SetVertexColor(c[1], c[2], c[3], a or 1)
	return t
end
-- a text in the player's font (Fonts.lua; else the game's), at a size; api.alertFonts(owner) after a font change
local function fontFile()
	local chosen = api.fontPath and api.fontPath()
	if chosen then return chosen end
	return (GameFontNormal and GameFontNormal.GetFont and GameFontNormal:GetFont()) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end
local function alertText(owner, parent, size, c, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	owner.ftpFonts = owner.ftpFonts or {}
	owner.ftpFonts[#owner.ftpFonts + 1] = { fs, size }
	owner.ftpFontFile = owner.ftpFontFile or fontFile()
	fs:SetFont(owner.ftpFontFile, size, "")
	fs:SetTextColor(c[1], c[2], c[3])
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetJustifyH(justify or "LEFT")
	if fs.SetWordWrap then fs:SetWordWrap(false) end
	return fs
end
local function alertFonts(owner)
	local file = fontFile()
	if owner.ftpFontFile == file then return end
	owner.ftpFontFile = file
	for _, x in ipairs(owner.ftpFonts or {}) do x[1]:SetFont(file, x[2], "") end
end
-- a text only when it changed (these lines are written many times a second); true when it did
local function put(fs, text)
	text = text or ""
	if fs.ftpPut == text then return false end
	fs.ftpPut = text
	fs:SetText(text)
	return true
end
local function width(fs)
	local w = fs.GetStringWidth and fs:GetStringWidth()
	return type(w) == "number" and not (issecretvalue and issecretvalue(w)) and w or 0
end
api.alertText, api.alertFonts, api.alertPut, api.alertTextWidth, api.alertFontFile = alertText, alertFonts, put, width, fontFile

-- progress dots (T.dots) with the last one you have bigger and glowing: :Set(have, total, width, color)
function api.alertDots(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.row = T.dots(f)
	f.row:SetPoint("LEFT")
	f.dots = f.row.dots
	f.light = glowTex(f, "ARTWORK", C.done, 0.9, 2)
	f.light:SetSize(26, 26)
	f.at = f:CreateTexture(nil, "OVERLAY")
	f.at:SetTexture(TEX .. "CircleHD")
	f.light:SetPoint("CENTER", f.at, "CENTER")
	function f:Set(have, total, w, color)
		self:SetSize(math.max(w, 1), 12)
		self.row:Set(have, total, w, color)
		local dot = have > 0 and self.dots[math.min(have, total)]
		self.at:SetShown(dot and true or false)
		self.light:SetShown(dot and true or false)
		if not dot then return end
		local c = color or C.done
		local size = math.min(12, w / math.max(total, 1) * 1.1)
		self.at:SetSize(size, size)
		self.at:SetVertexColor(c[1] * 0.4 + 0.6, c[2] * 0.4 + 0.6, c[3] * 0.4 + 0.6)
		self.light:SetVertexColor(c[1], c[2], c[3], 0.9)
		self.at:ClearAllPoints()
		self.at:SetPoint("CENTER", dot, "CENTER")
	end
	return f
end

-- a seal: a round dark disc with a ring, a picture or a number in it, a soft light round it
--   :Look({ icon =, text =, color = the ring's, textColor =, glow = 0-1 })
local function alertSeal(owner, parent, size, textSize)
	local f = T.icon(parent, size)
	f.light = glowTex(f, "BACKGROUND", C.big, 0, -3)
	f.light:SetPoint("CENTER")
	f.light:SetSize(size * 2.1, size * 2.1)
	f.num = alertText(owner, f, textSize or size * 0.5, { 1, 0.91, 0.69 }, "CENTER")
	f.num:SetPoint("CENTER", 0, 0)
	function f:Look(o)
		local c = o.color or C.big
		self:Set(o.icon, c)
		put(self.num, o.text)
		local tc = o.textColor or { 1, 0.91, 0.69 }
		self.num:SetTextColor(tc[1], tc[2], tc[3])
		self.light:SetVertexColor(c[1], c[2], c[3], o.glow or 0)
	end
	return f
end
api.alertSeal = alertSeal

-- a thin line of light along a card's top edge, gone at both ends: :Set(color)
local function topLine(parent, thick)
	local l = parent:CreateTexture(nil, "ARTWORK")
	l:SetPoint("TOPLEFT", 6, 0); l:SetPoint("TOPRIGHT", parent, "TOP", 0, 0); l:SetHeight(thick or 2)
	local r = parent:CreateTexture(nil, "ARTWORK")
	r:SetPoint("TOPRIGHT", -6, 0); r:SetPoint("TOPLEFT", parent, "TOP", 0, 0); r:SetHeight(thick or 2)
	return { Set = function(_, c) gradient(l, c, 0, 1); gradient(r, c, 1, 0) end }
end
api.alertTopLine = topLine

-- the medium card: near black, its seal in the middle of the top edge, texts for the others to place on .content
local function alertCard(name, w, h, sealSize, textSize)
	local f = CreateFrame("Frame", name, UIParent)
	f:SetSize(w, h)
	f:SetFrameStrata("HIGH")
	f:EnableMouse(false)
	f:Hide()
	f.body = CreateFrame("Frame", nil, f)
	f.body:SetAllPoints()
	f.drawCard = T.card(f.body)
	f.drawCard(w, h)
	f.top = topLine(f.body, 3)
	f.content = CreateFrame("Frame", nil, f)
	f.content:SetAllPoints()
	f.content:SetFrameLevel((f.body:GetFrameLevel() or 1) + 1)
	f.burst = glowTex(f.content, "BORDER", GOLD)
	f.burst:SetPoint("CENTER", f, "TOP")
	f.burst:SetAlpha(0)
	f.seal = alertSeal(f, f.content, sealSize, textSize)
	f.seal:SetPoint("CENTER", f, "TOP")
	f.size = sealSize
	function f:Width(v)
		v = math.floor(v + 0.5)
		if self.ftpW == v then return end
		self.ftpW = v
		self:SetWidth(v)
		self.drawCard(v, h)
	end
	return f
end
api.alertCard = alertCard

-- the slim strip: dresses frame f (a Frame or a Button; its place, its clicks and its drag stay its owner's).
--   f.seal, f.title, f.big (the gold number), f.mid (a second line, when there is no trail), f.sub, f.right (bottom right),
--   f.trail:Set(share 0-1 or nil: not known), f:Fit(least, most): as wide as its texts need; f:Dress(w, h)
-- No soft shadow (user, 3.2.4).
local STRIP_H = 64
local function trailLine(owner, parent, goal)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(12)
	local function round(size, c, layer, sub)
		local t = f:CreateTexture(nil, layer or "ARTWORK", nil, sub)
		if not pcall(t.SetTexture, t, TEX .. "CircleHD", "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(TEX .. "CircleHD") end
		t:SetSize(size, size)
		t:SetVertexColor(c[1], c[2], c[3], 1)
		return t
	end
	f.back = f:CreateTexture(nil, "BACKGROUND")
	f.back:SetPoint("LEFT"); f.back:SetPoint("RIGHT", -3, 0); f.back:SetHeight(3)
	f.back:SetColorTexture(0.29, 0.306, 0.341, 1)
	f.fill = f:CreateTexture(nil, "BORDER")
	f.fill:SetPoint("LEFT"); f.fill:SetHeight(3)
	f.fill:SetColorTexture(C.done[1], C.done[2], C.done[3], 1)
	f.start = round(7, C.done)
	f.start:SetPoint("LEFT")
	if goal then
		f.goal = f:CreateTexture(nil, "ARTWORK")
		f.goal:SetTexture(goal)
		f.goal:SetSize(16, 16)
		f.goal:SetPoint("RIGHT", 4, 1)
	else
		f.goal = round(11, { 0.545, 0.561, 0.596 })
		f.goal:SetPoint("RIGHT")
		f.hole = round(7, C.card, "ARTWORK", 1)
		f.hole:SetPoint("CENTER", f.goal, "CENTER")
	end
	f.light = glowTex(f, "ARTWORK", C.done, 0.9, 2)
	f.light:SetSize(26, 26)
	f.dot = round(10, { 1, 0.88, 0.69 }, "OVERLAY")
	f.light:SetPoint("CENTER", f.dot, "CENTER")
	function f:Set(share)
		local w = self:GetWidth() or 0
		if self.share == share and self.ftpW == w then return end
		self.share, self.ftpW = share, w
		local on = share ~= nil
		self.fill:SetShown(on); self.dot:SetShown(on); self.light:SetShown(on)
		if not on then return end
		share = math.min(math.max(share, 0), 1)
		local x = 5 + math.max(w - 10, 0) * share
		self.fill:SetWidth(math.max(x, 0.01))
		self.dot:ClearAllPoints()
		self.dot:SetPoint("CENTER", self, "LEFT", x, 0)
	end
	return f
end
function api.alertStrip(f, o)
	o = o or {}
	local disc = {}
	for i, c in ipairs({ C.edge, C.card }) do
		local t = f:CreateTexture(nil, "BACKGROUND", nil, i - 8)
		if not pcall(t.SetTexture, t, TEX .. "CircleHD", "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(TEX .. "CircleHD") end
		t:SetVertexColor(c[1], c[2], c[3], 1)
		disc[i] = t
	end
	-- the card starts in the middle of the round end: its own left edge is not drawn
	local body = CreateFrame("Frame", nil, f)
	local drawCard, parts = T.card(body)
	for _, i in ipairs({ 1, 4, 7 }) do parts[i]:Hide() end
	local content = CreateFrame("Frame", nil, f)
	content:SetAllPoints()
	content:SetFrameLevel((body:GetFrameLevel() or 1) + 1)
	f.content = content
	f.seal = alertSeal(f, content, STRIP_H - 8, o.sealText or 28)
	f.title = alertText(f, content, 13, C.head)
	f.big = alertText(f, content, 20, C.big, "RIGHT")
	f.mid = alertText(f, content, 11, C.label)
	f.sub = alertText(f, content, 11, C.label)
	f.right = alertText(f, content, 11, C.label, "RIGHT")
	if o.trail then f.trail = trailLine(f, content, o.goal) end
	-- the mouse is on it (a strip you can click): a soft light
	f.over = content:CreateTexture(nil, "BACKGROUND")
	f.over:SetPoint("TOPLEFT", STRIP_H / 2, -1); f.over:SetPoint("BOTTOMRIGHT", -2, 1)
	f.over:SetColorTexture(1, 0.9, 0.6, 0.07)
	f.over:Hide()
	function f:Dress(w, h)
		if self.ftpW == w and self.ftpH == h then return end
		self.ftpW, self.ftpH = w, h
		self:SetSize(w, h)
		for i, t in ipairs(disc) do
			t:ClearAllPoints()
			t:SetPoint("CENTER", self, "LEFT", h / 2, 0)
			t:SetSize(h - (i - 1) * 2, h - (i - 1) * 2)
		end
		local x = h / 2 - 16
		body:ClearAllPoints()
		body:SetPoint("TOPLEFT", self, "TOPLEFT", x, 0)
		body:SetSize(w - x, h)
		drawCard(w - x, h)
		self.seal:ClearAllPoints()
		self.seal:SetPoint("CENTER", self, "LEFT", h / 2, 0)
		self.seal:SetSize(h - 8, h - 8)
		local left = h + 8
		self.textLeft = left
		local two = o.rows == 2
		local function row(fs, side, part)
			fs:ClearAllPoints()
			if side == "LEFT" then fs:SetPoint("LEFT", self, "TOPLEFT", left, -h * part)
			else fs:SetPoint("RIGHT", self, "TOPRIGHT", -12, -h * part) end
		end
		row(self.title, "LEFT", two and 0.32 or 0.25)
		row(self.big, "RIGHT", 0.27)
		row(self.mid, "LEFT", 0.52)
		row(self.sub, "LEFT", two and 0.69 or 0.77)
		row(self.right, "RIGHT", 0.77)
		if self.trail then
			self.trail:ClearAllPoints()
			self.trail:SetPoint("LEFT", self, "TOPLEFT", left, -h * 0.52)
			self.trail:SetWidth(math.max(w - left - 12, 1))
		end
	end
	function f:Fit(least, most)
		alertFonts(self)
		local left = STRIP_H + 8
		for _, fs in ipairs({ self.title, self.mid, self.sub }) do if fs.ftpCut then fs.ftpCut = nil; fs:SetWidth(0) end end
		local function pair(a, b)
			local wa, wb = width(a), width(b)
			return left + wa + (wb > 0 and wb + 14 or 0) + 14
		end
		local want = math.ceil(math.max(least or 0, pair(self.title, self.big), pair(self.sub, self.right), left + width(self.mid) + 14))
		-- (a number that ticks does not make the strip shake: it gets smaller only by more than 12)
		if self.ftpW and want < self.ftpW and self.ftpW - want <= 12 then want = self.ftpW end
		if most and want > most then
			-- (too long: the text ends in dots, it never runs into the number)
			want = most
			local function cut(fs, other)
				local room = most - left - 14 - (width(other) > 0 and width(other) + 14 or 0)
				if width(fs) > room then fs.ftpCut = true; fs:SetWidth(room) end
			end
			cut(self.title, self.big); cut(self.sub, self.right)
			if width(self.mid) > most - left - 14 then self.mid.ftpCut = true; self.mid:SetWidth(most - left - 14) end
		end
		self:Dress(want, STRIP_H)
	end
	f:Dress(o.width or 300, o.height or STRIP_H)
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- Big and medium: how they come and go
---------------------------------------------------------------------------------------------------------------------
-- 0..1 between start and finish, fast at first, slow at the end
local function ease(t, start, finish)
	if t <= start then return 0 end
	if t >= finish then return 1 end
	local p = (t - start) / (finish - start)
	return 1 - (1 - p) ^ 3
end

-- f: .seal, .burst, .size (the seal's), .fade = what comes with the lines, .grow = the lines, .rise = the texts
local function place(self, t)
	local size = self.size
	local seal = ease(t, 0, 0.4)
	self.seal:SetAlpha(seal)
	self.seal:SetScale(1.7 - 0.7 * seal)
	local burst = ease(t, 0.1, 0.9)
	self.burst:SetSize(size * (1 + 3 * burst), size * (1 + 3 * burst))
	self.burst:SetAlpha(0.9 * (1 - burst))
	local lines = ease(t, 0.2, 0.95)
	for _, x in ipairs(self.fade) do x:SetAlpha(lines) end
	for _, l in ipairs(self.grow or {}) do l:SetWidth(math.max(1, l.full * lines)) end
	for i, x in ipairs(self.rise) do
		local p = i == 1 and ease(t, 0.35, 0.95) or ease(t, 0.55, ENTER)
		x[1]:SetAlpha(p)
		x[1]:SetPoint("TOP", self, "TOP", x.x or 0, x[2] - (i == 1 and 14 * (1 - p) or 0))
	end
end

local busy = false -- (a banner is on screen)
local nextDrop -- (below: the next loot card that waits)
local function onUpdate(self, elapsed)
	self.t = self.t + elapsed
	local t = self.t
	if t >= ENTER + HOLD + FADE then busy = false; self.what = nil; self:Hide(); nextDrop() return end
	if t <= ENTER + 0.1 then place(self, t) end
	self:SetAlpha(t < ENTER + HOLD and 1 or 1 - (t - ENTER - HOLD) / FADE)
end
-- where the battleground resurrect timer window shows: the game's first popup (StaticPopup1), its top read once
-- (not anchored to it); the game's own place for it (135 below the top) when it cannot be read
local popupY
local function putAtPopup(f)
	if not popupY then
		local y = -135
		local popup = rawget(_G, "StaticPopup1")
		local ok, py = pcall(function() return popup:GetTop() end)
		local top = UIParent:GetTop()
		if ok and type(py) == "number" and top then
			local scale = (popup:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
			y = py * scale - top
		end
		popupY = math.min(y, -20)
	end
	-- (the seal is half above the frame's top: it must not leave the screen)
	f:SetPoint("TOP", UIParent, "TOP", 0, math.min(popupY, -(f.size / 2 + 8)))
end

local banner
local function build()
	if banner then return banner end
	banner = CreateFrame("Frame", "ForeverTrackerPlusLevelBanner", UIParent)
	banner.size = SEAL
	banner:SetSize(WIDTH, HEIGHT)
	putAtPopup(banner)
	banner:SetFrameStrata("HIGH")
	banner:EnableMouse(false)
	banner:Hide()
	-- the band: dark in the middle, gone at both ends, on a frame under the rest
	banner.band = CreateFrame("Frame", nil, banner)
	banner.band:SetAllPoints()
	local left = banner.band:CreateTexture(nil, "BACKGROUND")
	left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMRIGHT", banner.band, "BOTTOM")
	gradient(left, C.card, 0, 0.9)
	local right = banner.band:CreateTexture(nil, "BACKGROUND")
	right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMLEFT", banner.band, "BOTTOM")
	gradient(right, C.card, 0.9, 0)
	local content = CreateFrame("Frame", nil, banner)
	content:SetAllPoints()
	content:SetFrameLevel((banner.band:GetFrameLevel() or 1) + 1)
	-- the trail: the two lines start at the seal's sides; the two hairlines at the bottom start in the middle
	banner.grow = {}
	local function line(point, relPoint, x, full, thick)
		local l = content:CreateTexture(nil, "ARTWORK")
		l:SetHeight(thick)
		l:SetPoint(point, banner, relPoint, x, 0)
		l.full = full
		banner.grow[#banner.grow + 1] = l
		return l
	end
	local side = SEAL / 2 - 2
	banner.behind = line("RIGHT", "TOP", -side, WIDTH / 2 - side, 4)
	banner.ahead = line("LEFT", "TOP", side, WIDTH / 2 - side, 4)
	banner.under = { line("RIGHT", "BOTTOM", 0, WIDTH / 2 - 60, 1), line("LEFT", "BOTTOM", 0, WIDTH / 2 - 60, 1) }
	banner.burst = glowTex(content, "BORDER", GOLD)
	banner.burst:SetPoint("CENTER", banner, "TOP")
	-- the levels before and after
	banner.stops = {}
	for i, x in ipairs(STOPS) do
		local n = T.node(content, 36)
		n:SetPoint("CENTER", banner, "TOP", x, 0)
		n.text:SetFont(fontFile(), 15, "")
		banner.stops[i] = n
	end
	banner.fade = { banner.band, banner.stops[1], banner.stops[2], banner.stops[3], banner.stops[4] }
	banner.seal = alertSeal(banner, content, SEAL, 52)
	banner.seal:SetPoint("CENTER", banner, "TOP")
	banner.level, banner.icon = banner.seal.num, banner.seal.pic
	banner.title = alertText(banner, content, 38, C.big, "CENTER")
	banner.sub = alertText(banner, content, 15, C.head, "CENTER")
	banner.rise = { { banner.title, -(SEAL / 2 + 6) }, { banner.sub, -(SEAL / 2 + 50) } }
	banner:SetScript("OnUpdate", onUpdate)
	return banner
end

local card
local waiting = {} -- { link, at, sub, kind }: loot cards that wait
local function clock() return GetTime and GetTime() or 0 end
local function play(f)
	-- a big moment comes while a loot card is up: the card comes again after it
	if f ~= card and card and card:IsShown() and card.what then
		card.what.at = clock()
		table.insert(waiting, 1, card.what)
		card.what = nil
		card:Hide()
	end
	f.t = 0
	busy = true
	place(f, 0)
	f:SetAlpha(1)
	f:Show()
end

-- c: gold for a level and a win, red for a loss (3.2); level: the levels beside the seal, else a plain line
local function dressBanner(b, c, level)
	alertFonts(b)
	for i, n in ipairs(b.stops) do
		local at = level and level + ({ -2, -1, 1, 2 })[i]
		local ok = at and at >= 1 and at <= MAX_LEVEL or false
		if ok then n:Set({ state = i <= 2 and "done" or "todo", text = tostring(at) }) end
		n:SetShown(ok)
	end
	gradient(b.behind, level and C.done or c, 0, 1, level and C.next or c)
	gradient(b.ahead, level and { 0.545, 0.561, 0.596 } or c, 1, 0)
	gradient(b.under[1], c, 0, 0.75)
	gradient(b.under[2], c, 0.75, 0)
	b.burst:SetVertexColor(c[1], c[2], c[3], 1)
	b.title:SetTextColor(c[1], c[2], c[3])
end

-- 3.2 (user): the battleground ended. result: "won", "lost" or "draw"; sub: the line under it; side: the winner
local ICONS = { Alliance = TEX .. "Icons\\BannerBlue", Horde = TEX .. "Icons\\BannerRed" }
function api.showResultBanner(result, sub, side)
	local b = build()
	local c = result == "lost" and RED or result == "draw" and CREAM or C.big
	dressBanner(b, c)
	b.seal:Look({ icon = ICONS[side] or TEX .. "Icons\\Swords", color = c, glow = 0.55 })
	put(b.title, result == "won" and "VICTORY" or result == "lost" and "DEFEAT" or "DRAW")
	put(b.sub, sub)
	play(b)
end

-- show it for `level`; sub: the line under it (or nil)
function api.showLevelBanner(level, sub)
	local db = ns.db
	if not db or db.levelBanner == false or type(level) ~= "number" then return end
	local b = build()
	dressBanner(b, C.big, level)
	b.seal:Look({ text = tostring(level), color = GOLD, glow = 0.55 })
	put(b.title, "LEVEL UP")
	put(b.sub, sub)
	play(b)
end
api.levelBanner = function() return banner end -- (tests)

-- 3.3.3 (user: "When a favourite item drops, you get a sound and a chat line ... nobody made that animation. can we
-- resume this"): an item you starred dropped (LootExtras.lua): its picture in the seal, its name in its quality's
-- colour. One after the other when two drop. In a fight it waits for the end, a minute at most. Its switch: GENERAL >
-- Animations (db.animOff.favdrop).
local QUALITY = { [2] = { 0.12, 1, 0 }, [3] = { 0.235, 0.55, 1 }, [4] = { 0.706, 0.361, 1 }, [5] = { 1, 0.5, 0 } }
local CARD_W, CARD_H, CARD_SEAL = 300, 104, 68
local function buildCard()
	if card then return card end
	card = alertCard("ForeverTrackerPlusLootAlert", CARD_W, CARD_H, CARD_SEAL)
	putAtPopup(card)
	card.star = card.seal:CreateTexture(nil, "OVERLAY", nil, 3)
	card.star:SetTexture(TEX .. "Star")
	card.star:SetSize(24, 24)
	card.star:SetPoint("TOPRIGHT", 7, 5)
	card.sub = alertText(card, card.content, 12, C.head, "CENTER")
	card.title = alertText(card, card.content, 22, C.head, "CENTER")
	card.foot = alertText(card, card.content, 12, C.label, "CENTER")
	card.dots = api.alertDots(card.content)
	card.dots:SetPoint("LEFT", card.foot, "RIGHT", 10, 0)
	card.fade = { card.body }
	card.rise = { { card.title, -52 }, { card.sub, -36 }, { card.foot, -81 } }
	card:SetScript("OnUpdate", onUpdate)
	return card
end
-- the boss and the place it drops from (here first), else where it comes from; nil: not known
local function dropLine(id)
	if not id then return nil end
	local list = api.lootSources and api.lootSources(id)
	local here = api.lootHere and api.lootHere()
	local pick
	for _, s in ipairs(list or {}) do
		if s.boss and (not pick or (here and s.key == here)) then pick = s end
	end
	if pick then return ("%s, %s"):format(pick.boss, pick.inst) end
	return api.itemOrigin and api.itemOrigin(id) or nil
end
local function bisProgress()
	local fn = (tonumber(UnitLevel and UnitLevel("player")) or 1) >= MAX_LEVEL and api.gearBisOwned or api.gearSheetBisOwned
	if not fn then return nil end
	if api.gearBisOwnedForget then api.gearBisOwnedForget() end -- (the new one counts)
	return fn()
end
local function showDrop(w)
	local link = w.link
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	local name, quality, icon
	if fn then
		local ok, n, _, q, _, _, _, _, _, _, ic = pcall(fn, link)
		if ok then name, quality, icon = n, q, ic end
	end
	name = name or link:match("%[(.-)%]")
	if not name then return end
	local id = tonumber(link:match("item:(%d+)"))
	if not icon and C_Item and C_Item.GetItemIconByID then
		local ok, ic = pcall(C_Item.GetItemIconByID, id)
		icon = ok and ic or nil
	end
	local f = buildCard()
	alertFonts(f)
	local c = QUALITY[quality] or C.big
	f.top:Set(c)
	f.burst:SetVertexColor(c[1], c[2], c[3], 1)
	f.seal:Look({ icon = icon or TEX .. "Icons\\Question", color = c, glow = 0.5 })
	f.star:SetShown(w.kind == "favdrop")
	put(f.sub, w.sub)
	put(f.title, name)
	f.title:SetTextColor(c[1] * 0.75 + 0.25, c[2] * 0.75 + 0.25, c[3] * 0.75 + 0.25)
	-- the last line: your best in slot items, else where it drops
	local have, total
	if w.progress then
		local ok, h, t = pcall(bisProgress)
		if ok and type(t) == "number" and t > 0 then have, total = h, t end
	end
	local dotsW = 0
	if total then
		put(f.foot, ("You have |cfff4c654%d|r of %d"):format(have, total))
		dotsW = total * 11
		f.dots:Set(have, total, dotsW)
	else
		local ok, from = pcall(dropLine, id)
		put(f.foot, ok and from or "")
	end
	f.dots:SetShown(total ~= nil)
	f.rise[3].x = total and -(dotsW + 10) / 2 or 0
	f:Width(math.max(CARD_W, width(f.title) + 48, width(f.sub) + 48, width(f.foot) + (total and dotsW + 10 or 0) + 48))
	f.what = w
	play(f)
end
api.lootAlertCard = function() return card end -- (tests)
nextDrop = function()
	if busy or (InCombatLockdown and InCombatLockdown()) then return end
	while waiting[1] do
		local w = table.remove(waiting, 1)
		if clock() - w.at <= 60 and api.animEnabled and api.animEnabled(w.kind) then
			showDrop(w)
			if busy then return end
		end
	end
end
local function queue(link, sub, kind, progress)
	if type(link) ~= "string" or not (api.animEnabled and api.animEnabled(kind)) then return false end
	waiting[#waiting + 1] = { link = link, at = clock(), sub = sub, kind = kind, progress = progress }
	nextDrop()
	return true
end
function api.animFavDrop(link) return queue(link, "Your favourite dropped", "favdrop") end
-- a best in slot item you won (LootExtras.lua); forLevel: the best for your level, not a guide's pick
function api.animBisWon(link, forLevel)
	return queue(link, forLevel and "You won the best item for your level" or "You won a best in slot item", "biswon", not forLevel)
end
local fightEnd = CreateFrame("Frame")
fightEnd:RegisterEvent("PLAYER_REGEN_ENABLED")
fightEnd:SetScript("OnEvent", function() nextDrop() end)
api.favDropFightEnd = function() nextDrop() end -- (tests)

-- 3.3.2 (user: only our banner on a new level): the game's own "You've Reached / Level N" toast
-- (EventToastManagerFrame) ends as it comes up while our banner is on. Only the toast of the type LevelUp: a new
-- spell or dungeon still shows. Its own fade-out is started at its last moment, so the game itself ends the toast
-- and shows the next one; none of its functions is called from here (no taint).
local LEVEL_TOAST = Enum and Enum.EventToastEventType and Enum.EventToastEventType.LevelUp
local function endGameToast()
	if not ns.db or ns.db.levelBanner == false then return end
	local current = TopBannerMgr and TopBannerMgr.currentBanner
	local f = current and current.frame
	local info = f and f.toastInfo
	if not info or info.eventType ~= LEVEL_TOAST or not f.hideAutomatically then return end
	local manager = EventToastManagerFrame
	if f:GetParent() ~= manager then return end
	local hide = f.hideAnim
	if not hide or not hide.anim1 or hide:IsPlaying() then return end
	if f.showAnim then f.showAnim:Stop() end
	for _, key in ipairs({ "GLine", "GLine2", "BlackBG" }) do -- its gold lines and dark band
		local t = manager[key]
		if t then
			if t.grow then t.grow:Stop() end
			t:Hide()
		end
	end
	hide:Play(false, math.max(0, hide.anim1:GetStartDelay() + hide.anim1:GetDuration() - 0.01))
end
if LEVEL_TOAST and hooksecurefunc and EventToastManagerFrame and TopBannerManager_Show and TopBannerManager_BannerFinished then
	local function hook() pcall(endGameToast) end
	hooksecurefunc("TopBannerManager_Show", hook)
	hooksecurefunc("TopBannerManager_BannerFinished", hook) -- a toast that waited for another banner
end

if api.addSlash then
	api.addSlash("bgbanner", "show the battleground victory banner (a test)", function()
		api.showResultBanner("won", "A test of the victory banner", UnitFactionGroup and UnitFactionGroup("player"))
	end)
	api.addSlash("favdrop", "show the favourite drop banner (a test, with an item you wear)", function()
		local link
		for _, slot in ipairs({ 16, 5, 7, 1, 8 }) do
			link = link or (GetInventoryItemLink and GetInventoryItemLink("player", slot))
		end
		if not api.animFavDrop(link or "item:6948") then
			DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r The favourite drop banner is off (GENERAL > Animations).")
		end
	end)
	api.addSlash("biswon", "show the best in slot banner (a test, with an item you wear)", function()
		local link
		for _, slot in ipairs({ 16, 5, 7, 1, 8 }) do
			link = link or (GetInventoryItemLink and GetInventoryItemLink("player", slot))
		end
		if not api.animBisWon(link or "item:6948") then
			DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r The best in slot banner is off (GENERAL > Animations).")
		end
	end)
	api.addSlash("levelup", "show the level-up banner (a test)", function()
		local level = UnitLevel and UnitLevel("player") or 1
		local was = ns.db and ns.db.levelBanner
		if ns.db then ns.db.levelBanner = nil end
		api.showLevelBanner(level, "A test of the level-up banner")
		if ns.db then ns.db.levelBanner = was end
	end)
end
