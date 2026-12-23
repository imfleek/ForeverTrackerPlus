-- ForeverTrackerPlus 3.3.4: a small window with tabs and a list of rows, in our look (WhatNext.lua, Characters.lua).
--   local w = api.listWindow({ name, title, icon, tabs = { { key, label, rows = fn, empty = text, foot = text or fn,
--       button = { label, fn } } }, events = { ... } })
--   w.open(key)   w.toggle(key)   w.refresh()   w.frame()
-- rows(): { { head = text } or { place = our dungeon key | icon = picture, title, sub, right, rightSub, color = the ring,
--   rightColor, click = fn, tip = { lines } } }
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local W, H, ROW_H, HEAD_H, RIGHT_W = 520, 500, 46, 26, 150

function api.listWindow(o)
	local w, f, offset, tab = {}, nil, 0, o.tabs[1].key
	local rows, list = {}, {}
	local function tabOf(key) for _, t in ipairs(o.tabs) do if t.key == key then return t end end return o.tabs[1] end
	local function row(i)
		local r = rows[i]
		if r then return r end
		local kit, T = api.themeKit, api.trail
		r = CreateFrame("Button", nil, f.body)
		r:SetWidth(W - 20)
		r.over = r:CreateTexture(nil, "HIGHLIGHT")
		r.over:SetAllPoints()
		r.over:SetColorTexture(1, 0.9, 0.6, 0.08)
		local function text(template, scale, colour, justify)
			local t = kit.text(r, template, scale, colour)
			t:SetWordWrap(false)
			t:SetJustifyH(justify or "LEFT")
			return t
		end
		r.head = text("GameFontNormal", 1.1, kit.C.gold)
		r.head:SetPoint("BOTTOMLEFT", 6, 5)
		r.icon = T.icon(r, 36)
		r.icon:SetPoint("LEFT", 6, 0)
		r.title = text("GameFontHighlight", 1.05)
		r.title:SetPoint("TOPLEFT", 50, -7)
		r.sub = text("GameFontHighlightSmall", 1, kit.C.subLabel)
		r.sub:SetPoint("TOPLEFT", 50, -25)
		r.right = text("GameFontNormal", 1.05, nil, "RIGHT")
		r.right:SetPoint("TOPRIGHT", -8, -7)
		r.rightSub = text("GameFontHighlightSmall", 1, kit.C.subLabel, "RIGHT")
		r.rightSub:SetPoint("TOPRIGHT", -8, -25)
		r:SetScript("OnClick", function(self) if self.d and self.d.click then pcall(self.d.click); w.refresh() end end)
		r:SetScript("OnEnter", function(self)
			local d = self.d
			if not (d and d.tip and #d.tip > 0) then return end
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			for n, t in ipairs(d.tip) do
				if n == 1 then GameTooltip:SetText(t, 1, 0.82, 0) else GameTooltip:AddLine(t, 0.85, 0.85, 0.85, true) end
			end
			GameTooltip:Show()
		end)
		r:SetScript("OnLeave", function() GameTooltip:Hide() end)
		rows[i] = r
		return r
	end
	local function picture(r, d)
		local pic, key = r.icon.pic, d.place and "place:" .. d.place or d.icon or TEX .. "Icons\\Question"
		if r.ftpKey ~= key then
			r.ftpKey = key
			if d.place then
				r.icon.ftpFile = nil
				pic:ClearAllPoints()
				pic:SetPoint("CENTER")
				pic:Show()
				local ok = api.placeArt and api.placeArt(pic, d.place, 1, 1)
				pic:SetSize(ok and 32 or 20, ok and 32 or 20)
				if not ok then pic:SetTexCoord(0, 1, 0, 1); pic:SetTexture(TEX .. "Icons\\Gate") end
			else r.icon:Set(key) end
		end
		local c = d.color or api.trail.C.todo
		r.icon.ring:SetVertexColor(c[1], c[2], c[3], 1)
	end
	local function draw()
		if not (f and f:IsShown()) then return end
		local t = tabOf(tab)
		local ok, got = pcall(t.rows)
		list = ok and type(got) == "table" and got or {}
		local room = H - f.top - 32 - 40
		local function heightOf(d) return d.head and HEAD_H or ROW_H end
		-- the furthest the list scrolls: the last row stands at the bottom
		local most, h = #list, 0
		while most > 0 and h + heightOf(list[most]) <= room do h = h + heightOf(list[most]); most = most - 1 end
		offset = math.max(math.min(offset, most), 0)
		local y, n = 0, 0
		while list[offset + n + 1] do
			local d = list[offset + n + 1]
			local rh = heightOf(d)
			if y + rh > room then break end
			n = n + 1
			local r = row(n)
			r.d = d
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y)
			r:SetHeight(rh)
			y = y + rh
			r.head:SetText(d.head or "")
			r.icon:SetShown(not d.head)
			r.over:SetAlpha(d.click and 1 or 0)
			local right = (d.right or d.rightSub) and RIGHT_W or 0
			r.title:SetWidth(W - 20 - 58 - right)
			r.sub:SetWidth(W - 20 - 58 - right)
			r.right:SetWidth(RIGHT_W)
			r.rightSub:SetWidth(RIGHT_W)
			r.title:SetText(d.title or "")
			r.sub:SetText(d.sub or "")
			r.right:SetText(d.right or "")
			r.rightSub:SetText(d.rightSub or "")
			local c = d.rightColor or api.trail.C.big
			r.right:SetTextColor(c[1], c[2], c[3])
			if not d.head then picture(r, d) end
			r:Show()
		end
		for i = n + 1, #rows do rows[i]:Hide() end
		for _, b in ipairs(f.tabs) do if rawget(b, "setGold") then b.setGold(b.ftpTab == t.key) end end
		f.empty:SetText(t.empty or "")
		f.empty:SetShown(#list == 0)
		local foot = t.foot
		if type(foot) == "function" then foot = foot(list) end
		f.foot:SetText(foot or "")
		for key, b in pairs(f.actions) do b:SetShown(key == t.key and #list > 0) end
	end
	local function make()
		if f then return f end
		local kit = api.themeKit
		if not (kit and api.tools and api.trail) then return nil end
		f = api.tools.window(o.name, W, H, o.title, o.icon, true)
		f:SetPoint("CENTER")
		f.tabs, f.actions = {}, {}
		local before
		for _, t in ipairs(o.tabs) do
			local b = kit.makeButton(f, t.label, t.width or 110, function() tab, offset = t.key, 0; draw() end)
			b.ftpTab = t.key
			if before then b:SetPoint("LEFT", before, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 12, -f.top) end
			before = b
			f.tabs[#f.tabs + 1] = b
			if t.button then
				local a = kit.makeButton(f, t.button[1], t.button[3] or 170, function() pcall(t.button[2]) end)
				a:SetPoint("BOTTOMRIGHT", -12, 10)
				f.actions[t.key] = a
			end
		end
		f.body = CreateFrame("Frame", nil, f)
		f.body:SetPoint("TOPLEFT", 10, -f.top - 32)
		f.body:SetPoint("BOTTOMRIGHT", -10, 40)
		f.body:EnableMouseWheel(true)
		f.body:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 2; draw() end)
		f.empty = kit.text(f.body, "GameFontHighlight", 1, kit.C.label)
		f.empty:SetPoint("CENTER")
		f.empty:SetWidth(W - 80)
		f.foot = kit.text(f, "GameFontHighlightSmall", 1, kit.C.label)
		f.foot:SetPoint("BOTTOMLEFT", 14, 15)
		f.foot:SetWidth(W - 210)
		f.foot:SetJustifyH("LEFT")
		-- drawn again when what it shows changes, at most twice a second; the events only while it is open
		local waiting = false
		f:SetScript("OnEvent", ftpTimed("Tracker/ListWindow", function()
			if waiting or not C_Timer then return end
			waiting = true
			C_Timer.After(0.5, function() waiting = false; draw() end)
		end))
		f:SetScript("OnShow", function(self) for _, e in ipairs(o.events or {}) do pcall(self.RegisterEvent, self, e) end end)
		f:SetScript("OnHide", function(self) for _, e in ipairs(o.events or {}) do pcall(self.UnregisterEvent, self, e) end end)
		return f
	end
	function w.refresh() draw() end
	function w.frame() return f end
	function w.open(key)
		if not make() then return end
		if key then tab = key end
		offset = 0
		f:Show()
		draw()
		if api.animWindowOpen then pcall(api.animWindowOpen, f) end
	end
	function w.toggle(key)
		if f and f:IsShown() and (key == nil or key == tab) then f:Hide() else w.open(key) end
	end
	return w
end
