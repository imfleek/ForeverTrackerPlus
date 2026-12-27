-- ForeverTrackerPlus 3.3.4: the shared parts of the "Trail" look (the user picked the concept art for every module).
-- One trail for things that have an order or a goal: round stops on a line, orange behind you, the next stop bigger and
-- glowing, grey ahead. All parts are plain textures (tests/make_trail.py), so they are cheap: nothing here runs on a
-- timer, and a Set with the same values does nothing.
--   T.C                    the colours
--   T.card(frame)          near black card behind a frame; returns fn(w, h) (call it when the size changes)
--   T.icon(parent, size)   a round picture (mask), :Set(texture or nil)
--   T.node(parent, size)   a stop: :Set({ state =, icon =, text =, size =, color =, lock = })
--                          state "done" | "next" | "todo" | "skip"
--   T.row(parent)          a whole trail: :Set({ { state =, icon =, text = }, ... }, width, { size =, nextSize =, vertical = })
--   T.dots(parent)         small progress dots: :Set(have, total, width)
--   T.bar(parent)          a thin progress bar: :Set(share 0-1, color or nil)
--   T.arc(parent, size)    a ring that fills: :Set(share 0-1, color), :Run(start, duration, color) for a live timer
--   T.picture(parent)      a place's picture with a dark fade at the bottom: :Set(texture, coords or nil) or :SetPlace(instance key) -> shown or not
--   T.big(fs, scale)       a big headline number: the text's own font, larger, gold
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local T = {}
api.trail = T

T.C = {
	card = { 0.055, 0.059, 0.071 }, edge = { 0.24, 0.25, 0.27 },
	done = { 1, 0.616, 0.27 }, next = { 1, 0.75, 0.44 }, todo = { 0.42, 0.435, 0.47 }, line = { 0.24, 0.25, 0.27 },
	big = { 0.957, 0.776, 0.329 }, gold = { 0.941, 0.753, 0.376 }, head = { 0.949, 0.902, 0.784 },
	label = { 0.86, 0.83, 0.77 }, quiet = { 0.64, 0.604, 0.537 }, hint = { 0.561, 0.753, 0.941 },
	good = { 0.45, 0.95, 0.45 }, bad = { 1, 0.353, 0.29 }, seal = { 0.11, 0.10, 0.095 },
}
local C = T.C

local function tint(t, c, a) t:SetVertexColor(c[1], c[2], c[3], a or 1) end
local function tex(parent, layer, file, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	if not pcall(t.SetTexture, t, TEX .. file, "CLAMP", "CLAMP", "TRILINEAR") then t:SetTexture(TEX .. file) end
	return t
end
local function flat(parent, layer, c, a, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetColorTexture(c[1], c[2], c[3], a or 1)
	return t
end
local function clamp(v) v = tonumber(v) or 0; return v < 0 and 0 or v > 1 and 1 or v end

---------------------------------------------------------------------------------------------------------------------
-- The card
local CORNER, SHARE = 16, 16 / 64
function T.card(frame)
	local own = {}
	for i = 1, 9 do own[i] = tex(frame, "BACKGROUND", "TrailCard", -8) end
	local lastW, lastH
	return function(w, h)
		if w == lastW and h == lastH then return end
		lastW, lastH = w, h
		local c = math.min(CORNER, w / 2, h / 2)
		local cols = { { 0, c, 0, SHARE }, { c, w - 2 * c, SHARE, 1 - SHARE }, { w - c, c, 1 - SHARE, 1 } }
		local rows = { { 0, c, 0, SHARE }, { c, h - 2 * c, SHARE, 1 - SHARE }, { h - c, c, 1 - SHARE, 1 } }
		for r = 1, 3 do
			for k = 1, 3 do
				local t, x, y = own[(r - 1) * 3 + k], cols[k], rows[r]
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", frame, "TOPLEFT", x[1], -y[1])
				t:SetSize(math.max(x[2], 0.01), math.max(y[2], 0.01))
				t:SetTexCoord(x[3], x[4], y[3], y[4])
			end
		end
	end, own
end

---------------------------------------------------------------------------------------------------------------------
-- Round pictures and stops
local function roundMask(owner, t)
	if not owner.CreateMaskTexture then return end
	local ok, m = pcall(owner.CreateMaskTexture, owner)
	if not ok or not m then return end
	m:SetTexture(TEX .. "CircleHD", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m:SetAllPoints(t)
	if t.AddMaskTexture then t:AddMaskTexture(m) end
	return m
end
-- the game's own item and spell pictures have a dark frame: cut it off; our see-through pictures are shown whole
local function isGameIcon(file)
	if type(file) == "number" then return true end
	return type(file) == "string" and file:lower():gsub("/", "\\"):find("^interface\\" .. "icons\\") ~= nil
end
T.isGameIcon = isGameIcon

local function placeIcon(t, owner, size, file)
	t:ClearAllPoints()
	t:SetPoint("CENTER", owner, "CENTER")
	if isGameIcon(file) then
		t:SetSize(size * 0.9, size * 0.9)
		t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	else
		t:SetSize(size * 0.58, size * 0.58)
		t:SetTexCoord(0, 1, 0, 1)
	end
	t:SetTexture(file)
end

function T.icon(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.disc = tex(f, "BACKGROUND", "CircleHD")
	f.disc:SetAllPoints()
	tint(f.disc, C.seal)
	f.pic = f:CreateTexture(nil, "ARTWORK")
	roundMask(f, f.pic)
	f.ring = tex(f, "OVERLAY", "TrailRing")
	f.ring:SetAllPoints()
	tint(f.ring, C.todo)
	function f:Set(file, color)
		local s = self:GetWidth() or size
		if self.ftpFile ~= file or self.ftpSize ~= s then
			self.ftpFile, self.ftpSize = file, s
			if file then placeIcon(self.pic, self, s, file) end
			self.pic:SetShown(file ~= nil)
		end
		tint(self.ring, color or C.todo)
	end
	return f
end

function T.node(parent, size)
	local f = T.icon(parent, size)
	f.base = size
	f.glow = tex(f, "BACKGROUND", "TrailGlow", -2)
	f.glow:SetPoint("CENTER")
	tint(f.glow, C.done)
	f.glow:Hide()
	f.check = tex(f, "OVERLAY", "TrailCheck", 2)
	f.check:Hide()
	f.lock = tex(f, "OVERLAY", "TrailLock", 2)
	f.lock:Hide()
	f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.text:SetPoint("CENTER")
	function f:Set(o)
		local s, state = o.size or self.base, o.state or "todo"
		self:SetSize(s, s)
		local color = o.color or (state == "done" and C.done) or (state == "next" and C.next) or C.todo
		-- a done stop with nothing to show is the check itself
		local plain = state == "done" and not o.icon and not o.text and not o.lock
		T.iconSet(self, o.icon, color)
		self.ring:SetShown(not plain)
		self.disc:SetShown(not plain)
		self.pic:SetAlpha(state == "todo" and 0.6 or 1)
		if self.pic.SetDesaturated then self.pic:SetDesaturated(state == "skip") end
		local badge = (state == "done") and (o.lock and self.lock or self.check) or nil
		self.check:SetShown(badge == self.check)
		self.lock:SetShown(badge == self.lock)
		if badge then
			badge:ClearAllPoints()
			if plain then badge:SetAllPoints(self) else
				local b = math.max(s * 0.42, 10)
				badge:SetSize(b, b)
				badge:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", b * 0.25, -b * 0.2)
			end
		end
		self.glow:SetSize(s * 1.5, s * 1.5)
		self.glow:SetShown(state == "next")
		tint(self.glow, o.color or C.done, 0.9)
		self.text:SetText((not o.icon and not plain) and o.text or "")
		local tc = state == "next" and C.big or state == "done" and C.label or C.quiet
		self.text:SetTextColor(tc[1], tc[2], tc[3])
		self.ftpState = state
	end
	return f
end
T.iconSet = function(f, file, color)
	local s = f:GetWidth() or f.base or 20
	if f.ftpFile ~= file or f.ftpSize ~= s then
		f.ftpFile, f.ftpSize = file, s
		if file then placeIcon(f.pic, f, s, file) end
		f.pic:SetShown(file ~= nil)
	end
	tint(f.ring, color or C.todo)
end

---------------------------------------------------------------------------------------------------------------------
-- A whole trail. The line's piece before a stop is orange when that stop is done or next
function T.row(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.nodes, f.lines = {}, {}
	function f:Set(list, length, o)
		o = o or {}
		local n, size = #list, o.size or 20
		local nextSize, thick = o.nextSize or size * 1.4, o.thick or 2
		local most = math.max(size, nextSize)
		local vertical = o.vertical
		self:SetSize(vertical and most or length, vertical and length or most)
		local step = n > 1 and (length - most) / (n - 1) or 0
		local function at(i) return n > 1 and most / 2 + (i - 1) * step or length / 2 end
		for i = 1, n do
			local node = self.nodes[i]
			if not node then node = T.node(self, size); self.nodes[i] = node end
			local s = list[i]
			node:Set({ state = s.state, icon = s.icon, text = s.text, color = s.color, lock = s.lock,
				size = s.size or (s.state == "next" and nextSize or size) })
			node:ClearAllPoints()
			if vertical then node:SetPoint("CENTER", self, "TOP", 0, -at(i)) else node:SetPoint("CENTER", self, "LEFT", at(i), 0) end
			node:Show()
			if i > 1 then
				local l = self.lines[i - 1]
				if not l then l = flat(self, "BACKGROUND", { 1, 1, 1 }); self.lines[i - 1] = l end
				local a, b = at(i - 1) + self.nodes[i - 1]:GetWidth() / 2, at(i) - node:GetWidth() / 2
				local on = s.state == "done" or s.state == "next"
				local c = on and C.done or C.line
				l:SetColorTexture(c[1], c[2], c[3], 1)
				l:ClearAllPoints()
				if vertical then l:SetPoint("TOP", self, "TOP", 0, -a); l:SetSize(thick, math.max(b - a, 0.01))
				else l:SetPoint("LEFT", self, "LEFT", a, 0); l:SetSize(math.max(b - a, 0.01), thick) end
				l:SetShown(b > a)
			end
		end
		for i = n + 1, #self.nodes do self.nodes[i]:Hide() end
		for i = math.max(n, 1), #self.lines do self.lines[i]:Hide() end
	end
	return f
end

function T.dots(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.dots = {}
	function f:Set(have, total, width, color)
		total = math.min(math.max(math.floor(tonumber(total) or 0), 0), 40)
		have = math.min(math.max(math.floor(tonumber(have) or 0), 0), total)
		local key = have .. "/" .. total .. "/" .. tostring(width) .. (color and color[1] or "")
		if self.ftpKey == key then return end
		self.ftpKey = key
		local size = math.min(8, total > 0 and width / total * 0.8 or 8)
		self:SetSize(math.max(width, 1), size)
		local step = total > 1 and (width - size) / (total - 1) or 0
		for i = 1, total do
			local d = self.dots[i]
			if not d then d = tex(self, "ARTWORK", "CircleHD"); self.dots[i] = d end
			d:SetSize(size, size)
			d:ClearAllPoints()
			d:SetPoint("LEFT", self, "LEFT", (i - 1) * step, 0)
			tint(d, i <= have and (color or C.done) or C.todo, i <= have and 1 or 0.6)
			d:Show()
		end
		for i = total + 1, #self.dots do self.dots[i]:Hide() end
	end
	return f
end

local function secret(v) return issecretvalue and issecretvalue(v) or false end
-- the fill for a bar whose width is secret (on a game tooltip it can be): no sums with that width, so the game's own
-- status bar sizes it
local function statusFill(f)
	if not f.live then
		local s = CreateFrame("StatusBar", nil, f)
		s:SetAllPoints()
		s:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
		s:SetMinMaxValues(0, 1)
		f.live = s
	end
	return f.live
end
local function sizeFill(f)
	local w, c = f:GetWidth(), f.color
	if secret(w) then
		local s = statusFill(f)
		s:SetStatusBarColor(c[1], c[2], c[3], 1)
		s:SetValue(f.share)
		s:Show()
		f.fill:Hide()
		return
	end
	if f.live then f.live:Hide() end
	f.fill:SetWidth(math.max((w or 0) * f.share, 0.01))
	f.fill:SetShown(f.share > 0)
end
function T.bar(parent, height)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(height or 4)
	f.live = false -- (the status bar, made when it is needed)
	f.back = flat(f, "BACKGROUND", { 1, 1, 1 }, 0.13)
	f.back:SetAllPoints()
	f.fill = flat(f, "ARTWORK", C.done)
	f.fill:SetPoint("TOPLEFT")
	f.fill:SetPoint("BOTTOMLEFT")
	function f:Set(share, color)
		share = clamp(share)
		color = color or C.done
		self.share, self.color = share, color
		self.fill:SetColorTexture(color[1], color[2], color[3], 1)
		sizeFill(self)
	end
	f:SetScript("OnSizeChanged", function(self) if self.share then sizeFill(self) end end)
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- A ring that fills. The game draws no arcs: a cooldown swipe with a ring picture does it; a paused one stands still.
-- Never give it a secret value (combat data on Forever can be secret): it is left as it was then
function T.arc(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.back = tex(f, "BACKGROUND", "TrailRing")
	f.back:SetAllPoints()
	tint(f.back, C.line)
	local ok, cd = pcall(CreateFrame, "Cooldown", nil, f, "CooldownFrameTemplate")
	if not ok then cd = CreateFrame("Cooldown", nil, f) end
	f.cd = cd
	cd:SetAllPoints()
	cd:SetSwipeTexture(TEX .. "TrailRing")
	cd:SetDrawEdge(false)
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
	cd.noCooldownCount = true -- (cooldown number addons leave it alone)
	if cd.SetReverse then cd:SetReverse(true) end
	if cd.EnableMouse then cd:EnableMouse(false) end
	function f:Color(c) c = c or C.done; self.cd:SetSwipeColor(c[1], c[2], c[3], 1) end
	function f:Set(share, color)
		if secret(share) then return end
		share = math.floor(clamp(share) * 200 + 0.5) / 200
		self:Color(color)
		if self.share == share then return end
		self.share = share
		if share <= 0 then self.cd:Hide() return end
		self.cd:Show()
		-- (a full swipe would end at once: a hair less than full)
		-- (paused first, then set: the order the game's own "show as percent" helper uses; again after, to be sure)
		if self.cd.Pause then self.cd:Pause() end
		self.cd:SetCooldown(GetTime() - math.min(share, 0.999) * 1000, 1000)
		if self.cd.Pause then self.cd:Pause() end
	end
	function f:Run(start, duration, color)
		if secret(start) or secret(duration) or not start or not duration or duration <= 0 then return end
		self:Color(color)
		self.share = nil
		self.cd:Show()
		if self.cd.Resume then self.cd:Resume() end
		self.cd:SetCooldown(start, duration)
	end
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- A place's picture, dark at the bottom so text on it stays readable
function T.picture(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.art = f:CreateTexture(nil, "BACKGROUND", nil, -6)
	f.art:SetAllPoints()
	f.fade = f:CreateTexture(nil, "BACKGROUND", nil, -5)
	f.fade:SetAllPoints()
	f.fade:SetColorTexture(1, 1, 1, 1)
	local c = C.card
	local ok = f.fade.SetGradient and CreateColor and pcall(f.fade.SetGradient, f.fade, "VERTICAL",
		CreateColor(c[1], c[2], c[3], 1), CreateColor(c[1], c[2], c[3], 0.25))
	if not ok then f.fade:SetColorTexture(c[1], c[2], c[3], 0.6) end
	function f:Set(file, coords)
		if not file then self:Hide() return false end
		if self.ftpFile ~= file then self.ftpFile = file; self.art:SetTexture(file) end
		-- the picture is 2:1: cut its top and bottom (or its sides) so it is not squeezed
		local l, r, t, b = 0, 1, 0, 1
		if coords then l, r, t, b = coords[1], coords[2], coords[3], coords[4] end
		local w, h = self:GetWidth() or 0, self:GetHeight() or 0
		if w > 0 and h > 0 then
			local want = w / h
			if want > 2 then
				local cut = (b - t) * (1 - 2 / want) / 2
				t, b = t + cut, b - cut
			else
				local cut = (r - l) * (1 - want / 2) / 2
				l, r = l + cut, r - cut
			end
		end
		self.art:SetTexCoord(l, r, t, b)
		self:Show()
		return true
	end
	-- key: a dungeon, raid or battleground of our loot data (LootWindow.lua api.placeArt; api.lootHere() gives yours)
	function f:SetPlace(key)
		self.ftpFile = nil
		local ok = key and api.placeArt and api.placeArt(self.art, key, self:GetWidth(), self:GetHeight()) or false
		self:SetShown(ok)
		return ok
	end
	return f
end

function T.big(fs, scale, color)
	local file, size, flags = fs:GetFont()
	if file and size then fs:SetFont(file, size * (scale or 2), flags or "") end
	color = color or C.big
	fs:SetTextColor(color[1], color[2], color[3])
	return fs
end
