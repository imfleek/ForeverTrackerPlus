-- A small stand-in for the game's frames, for tests that check a drawing: texts, sizes, places (rect), what is shown.
-- usage: local ui = dofile("uimock.lua")(1365, 768); ui.env = globals for loadfile; ui.rect(x) -> left, top, right, bottom
-- (from the screen's top left, y down); ui.regions(frame) -> every shown texture and text in it; ui.cut(frame) -> texts
-- that leave it or are cut. A letter is half as wide as its size (the game's font is about that).
return function(W, H)
	local ui = { timers = {}, all = {} }
	local M = {}
	local function strip(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "##")) end
	ui.strip = strip
	local function new(kind, parent, layer, sub)
		local o = setmetatable({ kind = kind, parent = parent, points = {}, scripts = {}, shown = true, alpha = 1, scale = 1, kids = {},
			layer = layer or "ARTWORK", sub = sub or 0, level = parent and (parent.level + (kind == "FontString" and 0 or kind == "Texture" and 0 or 1)) or 0 }, M)
		if parent then parent.kids[#parent.kids + 1] = o end
		ui.all[#ui.all + 1] = o
		return o
	end
	M.__index = function(_, k) return M[k] or (type(k) == "string" and k:match("^%u") and not k:match("^Create") and function() end) or nil end
	function M:CreateTexture(_, layer, _, sub) return new("Texture", self, layer, sub) end
	function M:CreateFontString(_, layer) local f = new("FontString", self, layer); f.size = 12; return f end
	function M:CreateMaskTexture() return new("Mask", self) end
	function M:AddMaskTexture() self.masked = true end
	function M:CreateAnimationGroup() return setmetatable({}, { __index = function() return function() return setmetatable({}, { __index = function() return function() end end }) end end }) end
	function M:SetPoint(p, a, b, x, y)
		if type(a) == "number" then x, y, a, b = a, b, nil, nil
		elseif type(b) == "number" then x, y, b = b, x, nil end
		for i, q in ipairs(self.points) do if q[1] == p then table.remove(self.points, i) break end end
		self.points[#self.points + 1] = { p, a or self.parent, b or p, x or 0, y or 0 }
	end
	function M:SetAllPoints(o) o = o or self.parent; self.points = { { "TOPLEFT", o, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", o, "BOTTOMRIGHT", 0, 0 } } end
	function M:ClearAllPoints() self.points = {} end
	function M:SetSize(w, h) self.w, self.h = w, h end
	function M:SetWidth(w) self.w = w end
	function M:SetHeight(h) self.h = h end
	function M:SetScale(s) self.scale = s end
	function M:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
	function M:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
	function M:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
	function M:SetShown(v) if v then self:Show() else self:Hide() end end
	function M:IsShown() return self.shown end
	function M:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
	function M:SetAlpha(a) self.alpha = a end
	function M:SetScript(n, f) self.scripts[n] = f end
	function M:GetScript(n) return self.scripts[n] end
	function M:HookScript(n, f) local o = self.scripts[n]; self.scripts[n] = function(...) if o then o(...) end f(...) end end
	function M:SetFrameLevel(l) self.level = l end
	function M:GetFrameLevel() return self.level end
	function M:SetDrawLayer(l, s) self.layer, self.sub = l, s or 0 end
	function M:SetBlendMode(b) self.blend = b end
	function M:SetTexture(f) self.file, self.color = f, nil end
	function M:SetColorTexture(r, g, b, a) self.file, self.color = nil, { r, g, b, a or 1 } end
	function M:SetGradient(o, a, b) self.grad = { o, a, b } end
	function M:SetVertexColor(r, g, b, a) self.tint = { r, g, b, a or 1 } end
	function M:SetTexCoord(...) self.coords = { ... } end
	function M:SetFont(f, s) assert(type(f) == "string" and type(s) == "number" and s > 0, "bad font"); self.font, self.size = f, s end
	function M:GetFont() return self.font or "Fonts\\FRIZQT__.TTF", self.size, "" end
	function M:SetText(t) self.text = tostring(t or "") end
	function M:GetText() return self.text end
	function M:SetTextColor(r, g, b) self.color = { r, g, b, 1 } end
	function M:SetWordWrap(v) self.wrap = v end
	function M:SetJustifyH(j) self.justify = j end
	function M:GetStringWidth()
		local most = 0
		for line in (strip(self.text) .. "\n"):gmatch("(.-)\n") do most = math.max(most, #line * self.size * 0.5) end
		return most
	end
	function M:GetStringHeight()
		local lines = 0
		for line in (strip(self.text) .. "\n"):gmatch("(.-)\n") do
			local w = #line * self.size * 0.5
			lines = lines + (self.wrap and (self.w or 0) > 0 and math.max(1, math.ceil(w / self.w)) or 1)
		end
		return lines * self.size * 1.2
	end
	local function size(o)
		if o.kind == "FontString" then return (o.w or 0) > 0 and o.w or o:GetStringWidth(), o:GetStringHeight() end
		return o.w or 0, o.h or 0
	end
	-- left, top, right, bottom in screen pixels, y down
	function ui.rect(o)
		if o == ui.UIParent then return 0, 0, W, H end
		local s = o:GetEffectiveScale()
		local l, r, t, b, cx, cy
		for _, p in ipairs(o.points) do
			local L, T, R, B = ui.rect(p[2])
			local x = p[3]:find("LEFT") and L or p[3]:find("RIGHT") and R or (L + R) / 2
			local y = p[3]:find("TOP") and T or p[3]:find("BOTTOM") and B or (T + B) / 2
			x, y = x + p[4] * s, y - p[5] * s
			if p[1]:find("LEFT") then l = x elseif p[1]:find("RIGHT") then r = x else cx = x end
			if p[1]:find("TOP") then t = y elseif p[1]:find("BOTTOM") then b = y else cy = y end
		end
		local w, h = size(o)
		w, h = w * s, h * s
		if l and not r then r = l + w elseif r and not l then l = r - w elseif not l then l = (cx or 0) - w / 2; r = l + w end
		if t and not b then b = t + h elseif b and not t then t = b - h elseif not t then t = (cy or 0) - h / 2; b = t + h end
		return l, t, r, b
	end
	function M:GetWidth() local l, _, r = ui.rect(self); return (r - l) / self:GetEffectiveScale() end
	function M:GetHeight() local _, t, _, b = ui.rect(self); return (b - t) / self:GetEffectiveScale() end
	function M:GetLeft() return (ui.rect(self)) / self:GetEffectiveScale() end
	function M:GetRight() return (select(3, ui.rect(self))) / self:GetEffectiveScale() end
	function M:GetTop() return (H - select(2, ui.rect(self))) / self:GetEffectiveScale() end
	function M:GetBottom() return (H - select(4, ui.rect(self))) / self:GetEffectiveScale() end
	function M:GetName() return self.name end
	function M:GetParent() return self.parent end
	function ui.regions(f, out, alpha)
		out, alpha = out or {}, (alpha or 1) * f.alpha
		if not f.shown then return out end
		if f.kind == "Texture" or f.kind == "FontString" then if #f.points > 0 then f.seen = alpha; out[#out + 1] = f end return out end
		for _, k in ipairs(f.kids) do ui.regions(k, out, alpha) end
		return out
	end
	function ui.texts(f)
		local t = {}
		for _, r in ipairs(ui.regions(f)) do if r.kind == "FontString" and strip(r.text) ~= "" then t[#t + 1] = strip(r.text) end end
		return table.concat(t, "|")
	end
	-- texts that leave the frame, are cut, or cover each other: a list of words, empty when all is well
	function ui.cut(f)
		local L, T, R, B = ui.rect(f)
		local bad, list = {}, {}
		for _, r in ipairs(ui.regions(f)) do
			if r.kind == "FontString" and strip(r.text) ~= "" then
				local l, t, rr, b = ui.rect(r)
				local w = r:GetStringWidth() * r:GetEffectiveScale()
				if l < L - 0.5 or rr > R + 0.5 or b > B + 0.5 then bad[#bad + 1] = "outside: " .. strip(r.text) end
				if not r.wrap and rr - l < w - 0.5 then bad[#bad + 1] = "cut: " .. strip(r.text) end
				for _, o in ipairs(list) do
					if l < o[3] - 0.5 and rr > o[1] + 0.5 and t < o[4] - 1.5 and b > o[2] + 1.5 then bad[#bad + 1] = "over each other: " .. strip(r.text) .. " / " .. o[5] end
				end
				list[#list + 1] = { l, t, rr, b, strip(r.text) }
			end
		end
		return bad
	end
	function ui.run() local n = 0 while ui.timers[1] and n < 50 do n = n + 1; local t = ui.timers; ui.timers = {}; for _, f in ipairs(t) do f() end end end
	ui.UIParent = new("Frame")
	ui.clock = 100
	local env = setmetatable({
		UIParent = ui.UIParent,
		CreateFrame = function(kind, name, parent) local f = new(kind, parent or ui.UIParent); f.name = name; f.isFrame = true; if name then ui.env[name] = f end return f end,
		CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a or 1 } end,
		C_Timer = { After = function(_, fn) ui.timers[#ui.timers + 1] = fn end, NewTicker = function() return { Cancel = function() end } end },
		GetTime = function() return ui.clock end,
		InCombatLockdown = function() return false end,
		STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF",
	}, { __index = _G })
	env._G = env
	ui.env = env
	return ui
end
