-- Fake frames that know where they are, for the tests of the guide in the Trail look (guidetrail_test.lua): anchors,
-- scales, text widths (half the font size a letter) and word wrap are worked out, so a test can ask whether two things
-- overlap. Blizzard's tracker block and module are copied as far as the guide uses them.
-- G.dump(path): writes what is drawn as an HTML page of plain boxes, to look at.
local G = { all = {} }
local M = {}
local floor, max, min = math.floor, math.max, math.min
-- an unknown method does nothing; an unknown field is nil, as in the game
local QUIET = {}
for name in ([[RegisterForClicks RegisterForDrag EnableMouse EnableMouseWheel SetMovable SetClampedToScreen SetToplevel
	SetFrameStrata SetHighlightTexture SetPushedTexture SetDisabledTexture SetJustifyV SetMaxLines SetShadowOffset SetShadowColor
	SetRotation SetBlendMode SetGradient SetDesaturated SetHyperlinksEnabled SetMultiLine SetAutoFocus
	ClearFocus SetFocus HighlightText AddMaskTexture SetVerticalScroll UpdateScrollChildRect RegisterEvent
	SetHitRectInsets StartMoving StopMovingOrSizing SetSnapToPixelGrid SetTexelSnappingBias SetNormalAtlas SetPushedAtlas
	SetHighlightAtlas SetDisabledAtlas SetIndentedWordWrap SetNonSpaceWrap]]):gmatch("%S+") do QUIET[name] = function() end end
local MT = { __index = function(_, k) return M[k] or QUIET[k] end }

local function new(kind, parent, layer, sub)
	local f = setmetatable({ kind = kind, parent = parent, layer = layer, sub = sub or 0, points = {}, shown = true, scripts = {},
		color = { 1, 1, 1, 1 }, coord = { 0, 1, 0, 1 }, alpha = 1, scale = 1 }, MT)
	f.level = parent and (kind == "Texture" or kind == "FontString") and parent.level or (parent and parent.level + 1 or 1)
	G.all[#G.all + 1] = f
	f.order = #G.all
	return f
end
G.new = new
function M:CreateTexture(_, layer, template, sub) assert(template == nil, "CreateTexture: no such template") return new("Texture", self, layer or "ARTWORK", sub) end
function M:CreateMaskTexture() return new("Mask", self) end
function M:CreateFontString(_, layer, font)
	local f = new("FontString", self, layer or "ARTWORK")
	f.fontSize, f.text, f.wrap = font and font:find("Large") and 16 or font and font:find("Small") and 10 or 12, "", true
	return f
end
function M:SetFontObject(font) self.fontSize = type(font) == "string" and (font:find("Large") and 16 or font:find("Small") and 10) or 12 end
function M:GetFontObject() return nil end
function M:SetFont(_, size) assert(type(size) == "number" and size > 0, "SetFont size") self.fontSize = size return true end
function M:GetFont() return "font", self.fontSize, "" end
function M:SetTextScale(s) self.textScale = s end
function M:SetText(t) self.text = t ~= nil and tostring(t) or "" end
function M:GetText() return self.text end
function M:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function M:GetTextColor() return unpack(self.color) end
function M:SetWordWrap(v) self.wrap = v end
function M:SetJustifyH(v) self.justify = v end
function M:SetTexture(v) self.file, self.flat = v, nil end
function M:GetTexture() return self.file end
function M:SetAtlas(v) self.file, self.flat = v, nil end
function M:GetAtlas() return nil end
function M:SetColorTexture(r, g, b, a) self.flat, self.file = { r, g, b, a or 1 }, nil end
function M:SetVertexColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function M:GetVertexColor() return unpack(self.color) end
function M:SetTexCoord(...) self.coord = { ... } end
function M:SetDrawLayer(layer, sub) self.layer, self.sub = layer, sub or 0 end
function M:SetAlpha(a) self.alpha = a end
function M:GetAlpha() return self.alpha end
function M:SetNormalTexture(v) self.normal = self.normal or self:CreateTexture(nil, "ARTWORK"); self.normal:SetAllPoints(); self.normal:SetTexture(v) end
function M:GetNormalTexture() return self.normal end
function M:GetPushedTexture() end
function M:GetHighlightTexture() self.high = self.high or self:CreateTexture(nil, "HIGHLIGHT") return self.high end
function M:GetBlendMode() return "ADD" end
function M:SetScript(n, f) self.scripts[n] = f end
function M:GetScript(n) return self.scripts[n] end
function M:HookScript(n, f)
	local old = self.scripts[n]
	self.scripts[n] = old and function(...) old(...) f(...) end or f
end
function M:Enable() self.off = nil; if self.scripts.OnEnable then self.scripts.OnEnable(self) end end
function M:Disable() self.off = true; if self.scripts.OnDisable then self.scripts.OnDisable(self) end end
function M:SetEnabled(v) if v then self:Enable() else self:Disable() end end
function M:IsEnabled() return not self.off end
function M:SetFrameLevel(v) self.level = v end
function M:GetFrameLevel() return self.level end
function M:GetFrameStrata() return "MEDIUM" end
function M:SetParent(p) self.parent = p end
function M:GetParent() return self.parent end
function M:SetScale(s) self.scale = s end
function M:GetScale() return self.scale end
function M:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
function M:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function M:Hide() self.shown = false end
function M:SetShown(v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self.shown end
function M:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function M:IsMouseOver() return false end
function M:IsProtected() return false end
function M:GetObjectType() return self.kind end
function M:GetRegions() end
function M:SetScrollChild(f) f:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) end
function M:GetVerticalScroll() return 0 end
function M:ClearAllPoints() self.points = {} end
function M:SetPoint(point, a, b, c, d)
	local rel, relPoint, x, y = self.parent, point, 0, 0
	if type(a) == "table" then
		rel = a
		if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
	elseif type(a) == "number" then x, y = a, b or 0 end
	for _, p in ipairs(self.points) do
		if p[1] == point then p[2], p[3], p[4], p[5] = rel, relPoint, x, y return end
	end
	self.points[#self.points + 1] = { point, rel, relPoint, x, y }
end
function M:SetAllPoints(to) self.points = {}; self:SetPoint("TOPLEFT", to or self.parent, "TOPLEFT", 0, 0); self:SetPoint("BOTTOMRIGHT", to or self.parent, "BOTTOMRIGHT", 0, 0) end
function M:GetNumPoints() return #self.points end
function M:GetPoint(i) local p = self.points[i or 1]; if p then return unpack(p) end end
function M:SetWidth(w) self.w = w end
function M:SetHeight(h) self.h = h end
function M:SetSize(w, h) self.w, self.h = w, h end

local function plain(text)
	return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "##"))
end
G.plain = plain
local function letter(f) return f.fontSize * (f.textScale or 1) * 0.5 end
-- the lines a text is drawn on, in w (its own units; nil: one line)
local function wrapped(f, w)
	local out, per = {}, letter(f)
	for part in (plain(f.text) .. "\n"):gmatch("(.-)\n") do
		if not w or not f.wrap then out[#out + 1] = part else
			local now = ""
			for word in part:gmatch("%S+") do
				local try = now == "" and word or now .. " " .. word
				if #try * per > w + 0.01 and now ~= "" then out[#out + 1] = now; now = word else now = try end
			end
			out[#out + 1] = now
		end
	end
	return out
end
local function side(point, which)
	if which == "h" then return point:find("LEFT") and "l" or point:find("RIGHT") and "r" or "c" end
	return point:find("TOP") and "t" or point:find("BOTTOM") and "b" or "m"
end
local depth = 0
-- left, top, right, bottom on the screen (y up)
local function rect(f)
	if not f then return 0, 0, 0, 0 end
	depth = depth + 1
	assert(depth < 90, "anchors in a circle")
	local e = f:GetEffectiveScale()
	local have = {}
	for _, p in ipairs(f.points) do
		local l, t, r, b = rect(p[2])
		local rh, rv = side(p[3], "h"), side(p[3], "v")
		have[side(p[1], "h")] = (rh == "l" and l or rh == "r" and r or (l + r) / 2) + p[4] * e
		have[side(p[1], "v")] = (rv == "t" and t or rv == "b" and b or (t + b) / 2) + p[5] * e
	end
	depth = depth - 1
	local w, h
	if have.l and have.r then w = have.r - have.l elseif f.w and f.w > 0 then w = f.w * e end
	if f.kind == "FontString" then
		local lines = wrapped(f, w and w / e)
		if not w then
			w = 0
			for _, s in ipairs(lines) do w = max(w, #s * letter(f) * e) end
		end
		h = plain(f.text) == "" and 0 or #lines * f.fontSize * (f.textScale or 1) * e
		if f.h and f.h > 0 then h = f.h * e end
	else
		w = w or 0
		h = have.t and have.b and have.t - have.b or (f.h or 0) * e
	end
	if #f.points == 0 then return 0, 0, w, -h end
	local l = have.l or have.r and have.r - w or (have.c or 0) - w / 2
	local t = have.t or have.b and have.b + h or (have.m or 0) + h / 2
	return l, t, l + w, t - h
end
G.rect = rect
function M:GetWidth() local l, _, r = rect(self); return (r - l) / self:GetEffectiveScale() end
function M:GetHeight() local _, t, _, b = rect(self); return (t - b) / self:GetEffectiveScale() end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetLeft() return (rect(self)) / self:GetEffectiveScale() end
function M:GetRight() return select(3, rect(self)) / self:GetEffectiveScale() end
function M:GetTop() return select(2, rect(self)) / self:GetEffectiveScale() end
function M:GetBottom() return select(4, rect(self)) / self:GetEffectiveScale() end
function M:GetStringHeight() return self:GetHeight() end
function M:GetStringWidth()
	local bounded = (self.w or 0) > 0 or #self.points > 1
	local width = 0
	for _, s in ipairs(wrapped(self, bounded and self:GetWidth() or nil)) do width = max(width, #s * letter(self)) end
	return bounded and min(width, self:GetWidth()) or width
end
function G.width(f) return #plain(f.text) * letter(f) end -- the whole text on one line

-- the ink of a text: what its letters cover, not its box
function G.ink(f)
	local l, t, r, b = rect(f)
	if f.kind ~= "FontString" then return l, t, r, b end
	local w = f:GetStringWidth() * f:GetEffectiveScale()
	if f.justify == "RIGHT" then l = r - w elseif f.justify == "CENTER" then l = (l + r - w) / 2; r = l + w else r = l + w end
	return l, t, r, b
end
function G.overlap(a, b)
	local l1, t1, r1, b1 = G.ink(a)
	local l2, t2, r2, b2 = G.ink(b)
	return min(r1, r2) - max(l1, l2) > 0.5 and min(t1, t2) - max(b1, b2) > 0.5
end

---------------------------------------------------------------------------------------------------------------------
-- Blizzard's block and module, as far as the guide uses them
local block = {}
function block:Init() self.usedLines = {}; self.HeaderText = self:CreateFontString(nil, "ARTWORK"); self.HeaderText:SetPoint("TOPLEFT", 0, 0) end
function block:Reset() self.height, self.rightEdgeOffset, self.lastRegion = 0, 0, nil end
function block:AdjustRightEdgeOffset(v) assert(not self.lastRegion, "AdjustRightEdgeOffset after a line") self.rightEdgeOffset = self.rightEdgeOffset + v end
function block:SetHeader(text)
	local fs = self.HeaderText
	fs:SetPoint("RIGHT", self, "RIGHT", self.rightEdgeOffset, 0)
	fs:SetText(text)
	if fs.colorStyle ~= G.headColor then fs.colorStyle = G.headColor; fs:SetTextColor(0.75, 0.61, 0) end
	self.height = fs:GetStringHeight()
end
function block:AddObjective(key, text, _, _, dash, color)
	local line = assert(self.usedLines[key])
	line.Dash.alpha = dash == 2 and 0 or 1
	line.Text:SetText(text)
	line.Text:SetTextColor(color.r, color.g, color.b)
	local gap = self.parentModule.lineSpacing
	line.points = {}
	line:SetPoint("TOPLEFT", self.lastRegion or self.HeaderText, "BOTTOMLEFT", 0, -gap)
	-- (RIGHT fixes the right edge only: it would not set the line's height)
	line.rightAt = { self, self.rightEdgeOffset }
	line:SetPoint("TOPRIGHT", self, "TOPRIGHT", self.rightEdgeOffset, 0)
	line.points[2][5] = 0
	line.h = nil
	local h = line.Text:GetStringHeight()
	line:SetHeight(h)
	self.height = self.height + h + gap
	self.lastRegion = line
end

local function linePart(self)
	self.Dash = self:CreateFontString(nil, "ARTWORK")
	self.Dash:SetText("- ")
	self.Dash:SetPoint("TOPLEFT", 0, 1)
	self.Text = self:CreateFontString(nil, "ARTWORK")
	self.Text:SetPoint("TOP")
	self.Text:SetPoint("LEFT", self.Dash, "RIGHT")
	self.Text:SetPoint("RIGHT")
end
-- a line's box: left and right from its block, its top from what is above it
local plainRect = rect
rect = function(f)
	if f and f.rightAt then
		local p = f.points[1]
		local l, t, _, b = rect(p[2])
		local e = f:GetEffectiveScale()
		local y = (p[3]:find("BOTTOM") and b or t) + p[5] * e
		local _, _, r = rect(f.rightAt[1])
		return l + p[4] * e, y, r + f.rightAt[2] * e, y - (f.h or 0) * e
	end
	return plainRect(f)
end
G.rect = function(f) return rect(f) end

function _G.CreateFrame(kind, _, parent) return new(kind, parent) end
function _G.CreateFramePool(_, parent, template)
	local free, active = {}, {}
	local p = {}
	function p:Acquire()
		local f = table.remove(free)
		local isNew = not f
		if isNew then
			f = new("Frame", parent)
			if template == "LINE" then linePart(f) else for k, v in pairs(block) do f[k] = v end end
		end
		f.points, f.rightAt, f.shown = {}, nil, template ~= "LINE"
		active[f] = true
		return f, isNew
	end
	function p:Release(f) active[f] = nil; f:Hide(); f.points = {}; free[#free + 1] = f end
	function p:ReleaseAll() local list = {} for f in pairs(active) do list[#list + 1] = f end
		table.sort(list, function(a, b) return a.order > b.order end)
		for _, f in ipairs(list) do self:Release(f) end end
	function p:EnumerateActive() return pairs(active) end
	return p
end

function G.module(width)
	local m = new("Frame", G.screen)
	m.w = width
	m:SetPoint("TOPLEFT", G.screen, "TOPLEFT", 0, 0)
	m.blockOffsetX, m.fromBlockOffsetY, m.fromHeaderOffsetY, m.headerHeight, m.lineSpacing, m.lineTemplate = 20, -10, -10, 25, 4, "LINE"
	m.Header = new("Frame", m)
	m.Header.h = 26
	m.Header:SetPoint("TOPLEFT"); m.Header:SetPoint("TOPRIGHT")
	m.Header.Background = m.Header:CreateTexture(nil, "BACKGROUND")
	m.Header.Text = m.Header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	m.Header.Text.fontSize = 14
	m.Header.Text:SetPoint("LEFT", 7, 0)
	m.Header.MinimizeButton = new("Button", m.Header)
	m.Header.MinimizeButton:SetSize(16, 16)
	m.Header.MinimizeButton:SetPoint("RIGHT", 0, 0)
	m.ContentsFrame = new("Frame", m)
	m.ContentsFrame:SetPoint("TOPLEFT"); m.ContentsFrame:SetPoint("BOTTOMRIGHT")
	function m:IsCollapsed() return false end
	function m:AnchorBlock(b)
		local last = self.lastBlock
		b.points = {}
		if last then b:SetPoint("TOP", last, "BOTTOM", 0, self.fromBlockOffsetY) else b:SetPoint("TOP", self.Header, "BOTTOM", 0, self.fromHeaderOffsetY) end
		b.leftAt = b.offsetX or self.blockOffsetX
		b:SetPoint("LEFT", self.ContentsFrame, "LEFT", b.leftAt, 0)
		if not b.fixedWidth then b.w = nil; b:SetPoint("RIGHT", self.ContentsFrame, "RIGHT", 0, 0) end
	end
	function m:LayoutBlock(b)
		b:SetHeight(b.height)
		if self.availableHeight and self.contentsHeight + b.height + 10 > self.availableHeight then b.points = {}; return false end
		b:Show()
		self.lastBlock = b
		self.contentsHeight = self.contentsHeight + b.height + 10
		return true
	end
	function m:draw(room)
		self.lastBlock, self.contentsHeight, self.availableHeight = nil, self.headerHeight, room
		self:LayoutContents()
		self.h = self.contentsHeight + (self.bottomSpacing or 0)
	end
	return m
end

---------------------------------------------------------------------------------------------------------------------
function G.start()
	_G.unpack = _G.unpack or table.unpack
	G.screen = new("Frame", nil)
	G.screen.w, G.screen.h = 1200, 900
	_G.UIParent = G.screen
	_G.PixelUtil = { ConvertPixelsToUIForRegion = function(v) return v end }
	local color = function(r, g, b) return { r = r, g = g, b = b } end
	G.headColor = color(0.75, 0.61, 0)
	_G.OBJECTIVE_TRACKER_COLOR = { Normal = color(0.8, 0.8, 0.8), NormalHighlight = color(1, 1, 1), Complete = color(0.6, 0.6, 0.6),
		Header = G.headColor, HeaderHighlight = color(1, 0.82, 0) }
	_G.ObjectiveTrackerModuleMixin = { lineSpacing = 4 }
	_G.QUEST_DASH, _G.OBJECTIVE_DASH_STYLE_SHOW, _G.OBJECTIVE_DASH_STYLE_HIDE = "- ", 1, 2
	_G.GameTooltip = setmetatable({}, { __index = function() return function() end end })
	_G.SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 1 }
	_G.PlaySound = function() end
	_G.UnitLevel = function() return 30 end
	_G.GetTime = function() return 0 end
	_G.date = os.date
	_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	_G.Mixin = function(t, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
	_G.AutoScalingFontStringMixin, _G.ObjectiveTrackerManager = {}, {}
	_G.InCombatLockdown = function() return G.combat or false end
	_G.IsShiftKeyDown = function() return false end
	_G.hooksecurefunc = function(t, n, f) local old = t[n]; t[n] = function(...) old(...) f(...) end end
	_G.geterrorhandler = function() return error end
	_G.CreateColor = function(...) return { ... } end
	return G
end

-- what is drawn, back to front, as an HTML page
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
function G.dump(path, w, h)
	local list = {}
	for _, f in ipairs(G.all) do
		if (f.kind == "Texture" or f.kind == "FontString") and f.layer ~= "HIGHLIGHT" and f:IsVisible() and #f.points > 0 then list[#list + 1] = f end
	end
	local function key(f) return f.parent.level * 1e4 + (LAYER[f.layer] or 3) * 100 + (f.kind == "FontString" and 50 or f.sub) end
	table.sort(list, function(a, b) local x, y = key(a), key(b); if x ~= y then return x < y end return a.order < b.order end)
	local out = { ("<body style='margin:0;background:#4a5a48'><div style='position:relative;width:%dpx;height:%dpx;font-family:Georgia'>"):format(w, h) }
	for _, f in ipairs(list) do
		local l, t, r, b = rect(f)
		local alpha, p = f.alpha, f.parent
		while p do alpha = alpha * p.alpha; p = p.parent end
		local c = f.flat or f.color
		local box = ("position:absolute;left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;opacity:%.2f;"):format(l, 0 - t, max(r - l, 0), max(t - b, 0), alpha * (c[4] or 1))
		local rgb = ("rgb(%d,%d,%d)"):format(floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255))
		if f.kind == "FontString" then
			local size = f.fontSize * (f.textScale or 1) * f:GetEffectiveScale()
			for i, s in ipairs(wrapped(f, #f.points > 1 and f:GetWidth() or (f.w or 0) > 0 and f.w or nil)) do
				out[#out + 1] = ("<svg style='position:absolute;overflow:visible;left:%.1fpx;top:%.1fpx;opacity:%.2f' width='%.1f' height='%.1f'><text x='%s' y='%.1f' %s font-size='%.1f' fill='%s'%s>%s</text></svg>"):format(
					l, 0 - t + (i - 1) * size, alpha, max(r - l, 1), size, f.justify == "RIGHT" and "100%" or f.justify == "CENTER" and "50%" or "0",
					size * 0.82, f.justify == "RIGHT" and "text-anchor='end'" or f.justify == "CENTER" and "text-anchor='middle'" or "", size, rgb,
					#s > 0 and (" textLength='%.1f' lengthAdjust='spacingAndGlyphs'"):format(#s * size * 0.5) or "", (s:gsub("<", "&lt;")))
			end
		elseif f.flat then
			out[#out + 1] = ("<div style='%sbackground:%s'></div>"):format(box, rgb)
		elseif type(f.file) == "string" and f.file:find("Textures\\") then
			local file = f.file:match("Textures\\(.+)$"):gsub("\\", "_")
			local q = f.coord
			local cw, ch = q[2] - q[1], q[4] - q[3]
			out[#out + 1] = ("<div style='%sbackground:%s;background-blend-mode:multiply;-webkit-mask:url(tex/%s.png);-webkit-mask-size:%.2f%% %.2f%%;-webkit-mask-position:%.2f%% %.2f%%;background-image:url(tex/%s.png);background-size:%.2f%% %.2f%%;background-position:%.2f%% %.2f%%'></div>"):format(
				box, rgb, file, 100 / cw, 100 / ch, cw < 1 and q[1] / (1 - cw) * 100 or 0, ch < 1 and q[3] / (1 - ch) * 100 or 0,
				file, 100 / cw, 100 / ch, cw < 1 and q[1] / (1 - cw) * 100 or 0, ch < 1 and q[3] / (1 - ch) * 100 or 0)
		elseif f.file then
			out[#out + 1] = ("<div style='%sborder-radius:50%%;background:#567'></div>"):format(box)
		end
	end
	out[#out + 1] = "</div></body>"
	local file = assert(io.open(path, "w"))
	file:write(table.concat(out, "\n"))
	file:close()
end
return G
