-- ForeverTrackerPlus 3.3.4: the drawn Statistics pages (the user picked the concept art): Overview, Run analysis and
-- Level splits in the settings window. The numbers all come from Stats.lua (api.statsKit); this file only draws them.
--   one bar that is the whole run (or all gold): its parts add up, five groups with their lists under it
--   the trail to the level cap: a bar for each level, the compared run as a light line, stops at every tenth level
--   the facts under the picture, or in a column at the side when the window is wide (WIDE)
-- Config.lua shows the frame at the top of the page (api.pageDrawers) and asks it again about once a second while the
-- page is open: every texture and text is reused, and the trail is only laid out again when a number in it changed.
-- Without the trail toolkit (Trail.lua) nothing registers here and the pages keep their plain rows.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local T, S = api.trail, api.statsKit
if not (T and S) then return end

local ICON = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Icons\\"
local UP = "Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up"
local DOWN = "Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up"
local WIDE = 900 -- from this content width (at text size 100 %) the facts stand in a column at the side
local PICTURE = "MountHyjal"
local floor, max, min = math.floor, math.max, math.min

-- each state keeps its colour, whatever order the player gave the lines; a group has the colour of its first state here
local GROUP_COLORS = { fight = { 0.812, 0.310, 0.220 }, travel = { 0.890, 0.682, 0.235 }, windows = { 0.290, 0.561, 0.780 },
	actions = { 0.725, 0.816, 0.541 }, downtime = { 0.541, 0.510, 0.459 } }
local KIND_COLORS = {
	combat = GROUP_COLORS.fight, dead = { 0.557, 0.208, 0.153 },
	walk = GROUP_COLORS.travel, flight = { 0.753, 0.557, 0.165 }, mount = { 0.639, 0.467, 0.122 }, swim = { 0.525, 0.380, 0.094 },
	jump = { 0.450, 0.320, 0.090 }, fall = { 0.370, 0.265, 0.085 },
	npc = GROUP_COLORS.windows, map = { 0.200, 0.416, 0.592 },
	loot = GROUP_COLORS.actions, eat = { 0.580, 0.667, 0.408 }, craft = { 0.455, 0.529, 0.310 }, cast = { 0.360, 0.425, 0.245 },
	idle = GROUP_COLORS.downtime, afk = { 0.431, 0.404, 0.357 }, load = { 0.333, 0.310, 0.275 }, camp = { 0.260, 0.240, 0.210 },
}
local GOLD_COLORS = { quests = GROUP_COLORS.travel, mobs = GROUP_COLORS.fight, ah = GROUP_COLORS.windows, mail = GROUP_COLORS.actions,
	vendors = GROUP_COLORS.downtime, trades = { 0.620, 0.450, 0.700 } }
local LEVEL_BAR, LEVEL_NOW, RIVAL, RIVAL_FAR = { 0.663, 0.404, 0.173 }, T.C.big, { 0.949, 0.902, 0.784 }, { 0.49, 0.467, 0.424 }
local WHITE, DARK = { 1, 1, 1 }, { 0.082, 0.067, 0.055 }

---------------------------------------------------------------------------------------------------------------------
-- Sums (no frames here)
---------------------------------------------------------------------------------------------------------------------
-- values as whole numbers that add up to exactly "whole", each at least "least" (when it has a value at all): the
-- widths of a bar's parts and the percents over it
local function wholeShares(values, whole, least)
	local total, out, rest, used = 0, {}, {}, 0
	least = least or 0
	for _, v in ipairs(values) do total = total + max(v, 0) end
	if total <= 0 then for i in ipairs(values) do out[i] = 0 end return out end
	for i, v in ipairs(values) do
		local exact = max(v, 0) / total * whole
		out[i] = max(floor(exact), v > 0 and least or 0)
		rest[#rest + 1] = { i, exact - floor(exact) }
		used = used + out[i]
	end
	table.sort(rest, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	for _, r in ipairs(rest) do
		if used >= whole then break end
		out[r[1]] = out[r[1]] + 1
		used = used + 1
	end
	-- the small parts were made wider: the widest one gives that back
	while used > whole do
		local big = 1
		for i, v in ipairs(out) do if v > out[big] then big = i end end
		local give = min(used - whole, max(out[big] - max(least, 1), 0))
		if give <= 0 then break end
		local second = 0
		for i, v in ipairs(out) do if i ~= big and v > second then second = v end end
		give = min(give, max(out[big] - second, 1))
		out[big], used = out[big] - give, used - give
	end
	return out
end
-- the lines of the chart: the step (seconds) between them, at most five
local STEPS = { 60, 300, 600, 1800, 3600, 7200, 10800, 21600, 43200, 86400, 172800, 432000 }
local function timeStep(most)
	for _, s in ipairs(STEPS) do if most / s <= 5.5 then return s end end
	return math.ceil(most / 5 / 86400) * 86400
end
local function stepText(sec) return sec >= 3600 and ("%dh"):format(floor(sec / 3600 + 0.5)) or ("%dm"):format(floor(sec / 60 + 0.5)) end
-- the stops: every tenth level up to the cap, and the level now; one that would touch the level now is left out
local function trailStops(top, cap, slot, size, nowSize)
	local out = {}
	for l = 10, cap, 10 do
		if l ~= top and math.abs(l - top) * slot >= (size + nowSize) / 2 + 2 then out[#out + 1] = l end
	end
	if cap % 10 ~= 0 and cap ~= top and (cap - top) * slot >= (size + nowSize) / 2 + 2 and (cap % 10) * slot >= size + 2 then out[#out + 1] = cap end
	return out
end
api.statsWholeShares, api.statsTimeStep, api.statsTrailStops = wholeShares, timeStep, trailStops -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- Parts
---------------------------------------------------------------------------------------------------------------------
local kit, C -- Config.lua's look, taken when the first page opens
local made = false -- new texts since the last draw: they still need the player's font and text size
local function px(n) return floor(n * kit.ts() + 0.5) end
local function label(parent, template, scale, color, align)
	local fs = kit.text(parent, template, scale, color)
	fs:SetJustifyH(align or "LEFT")
	fs:SetWordWrap(false)
	made = true
	return fs
end
local function setColor(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
local function at(o, parent, x, y, point) o:ClearAllPoints(); o:SetPoint(point or "TOPLEFT", parent, "TOPLEFT", x, -y) end
local function textW(fs) return math.ceil(fs:GetStringWidth() or 0) end

-- reused things: start(), get() as often as needed, finish() hides the rest
local function pool(make)
	local p, n = { list = {} }, 0
	function p.start() n = 0 end
	function p.get()
		n = n + 1
		local o = p.list[n]
		if not o then o = make(); p.list[n] = o end
		o:Show()
		return o
	end
	function p.finish() for i = n + 1, #p.list do p.list[i]:Hide() end end
	return p
end

-- a tooltip: a title, its value on the right, then lines ("text" or { left, right })
local function showTip(owner, title, value, rows)
	if not GameTooltip then return end
	owner.ftpTip = true
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	local g, v, l = T.C.big, C.headText, C.label
	GameTooltip:AddDoubleLine(title, value or "", g[1], g[2], g[3], v[1], v[2], v[3])
	for _, r in ipairs(rows or {}) do
		if type(r) == "table" then GameTooltip:AddDoubleLine(r[1], r[2], l[1], l[2], l[3], v[1], v[2], v[3])
		else GameTooltip:AddLine(r, l[1], l[2], l[3], true) end
	end
	GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
-- frame.tip() -> title, value, rows: read when the mouse comes, so a redraw need not build it
local function hoverable(f)
	f:EnableMouse(true)
	f:SetScript("OnEnter", function(self) if self.tip then showTip(self, self.tip()) end end)
	f:SetScript("OnLeave", hideTip)
	return f
end
local function click()
	if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
		local _ = (root.playSound or pcall)(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	end
end

-- a text to click, in the hint blue
local function link(parent, onClick)
	local b = CreateFrame("Button", nil, parent)
	b.text = label(b, "GameFontHighlight", 1.05, C.hint)
	b.text:SetPoint("LEFT")
	b:SetScript("OnClick", function() click(); onClick(); S.refresh() end)
	b:SetScript("OnEnter", function(self) setColor(self.text, C.headText) end)
	b:SetScript("OnLeave", function(self) setColor(self.text, C.hint) end)
	function b:Set(t) self.text:SetText(t); self:SetSize(max(textW(self.text), 10), px(18)) end
	return b
end

-- a picker: options() -> { { value, label }, ... }; the list is our own menu (Menu.lua)
local function picker(parent, options, get, set)
	local b = CreateFrame("Button", nil, parent)
	kit.controlBg(b)
	b.text = label(b, "GameFontHighlight", 1.05, C.headText)
	b.text:SetPoint("LEFT", 9, 0)
	b.arrow = kit.arrow(b, false, 12)
	b.arrow:SetPoint("RIGHT", -7, 0)
	if b.arrow.SetRotation then pcall(b.arrow.SetRotation, b.arrow, -math.pi / 2) end
	local function choose(v) click(); set(v); S.refresh() end
	b:SetScript("OnClick", function(self)
		if not api.contextMenu then return end
		api.contextMenu(self, function(_, list)
			for _, o in ipairs(options()) do
				local v = o[1]
				list:CreateButton((v == get() and "|cfff4c654" or "|cffdbd4c4") .. o[2] .. "|r", function() choose(v) end)
			end
		end)
	end)
	function b:Set(most)
		local now, text = get(), nil
		for _, o in ipairs(options()) do if o[1] == now then text = o[2] end end
		self.text:SetWidth(0)
		self.text:SetText(text or "None")
		local w = min(textW(self.text) + 34, most)
		self.text:SetWidth(max(w - 32, 10))
		self:SetSize(w, px(26))
		return w
	end
	return b
end

-- a section's name, its grey line (left out when there is no room for it)
local function heading(parent)
	local h = { title = label(parent, "GameFontNormalLarge", 1.15, C.gold), hint = label(parent, "GameFontHighlightSmall", 1.1, C.subLabel) }
	setColor(h.hint, T.C.quiet)
	-- room: how far the line may go; returns true when the hint is shown beside the name
	function h.Set(title, hint, x, y, room)
		h.title:SetText(title)
		at(h.title, parent, x, y)
		h.hint:SetText(hint or "")
		h.hint:ClearAllPoints()
		h.hint:SetPoint("BOTTOMLEFT", h.title, "BOTTOMRIGHT", px(12), px(1))
		local fits = (hint or "") ~= "" and textW(h.title) + px(12) + textW(h.hint) <= room
		h.hint:SetShown(fits)
		return fits
	end
	return h
end

---------------------------------------------------------------------------------------------------------------------
-- The bar whose parts add up. groups: { { name, value, color, parts = { { name, value, color, tip }, ... }, tip }, ... }
---------------------------------------------------------------------------------------------------------------------
local GAP, PART_GAP = 4, 2
local function shareBar(parent)
	local b = { over = pool(function() return label(parent, "GameFontNormalLarge", 1, C.headText) end) }
	b.big = pool(function() return label(parent, "GameFontNormalLarge", 1.6, C.headText) end)
	b.parts = pool(function()
		local s = hoverable(CreateFrame("Frame", nil, parent))
		s.fill = s:CreateTexture(nil, "BACKGROUND")
		s.fill:SetAllPoints()
		s.shine = s:CreateTexture(nil, "BORDER")
		s.shine:SetPoint("TOPLEFT")
		s.shine:SetPoint("BOTTOMRIGHT", s, "RIGHT")
		kit.gradient(s.shine, WHITE, WHITE, 0.16, 0)
		s.top = kit.solid(s, "ARTWORK", WHITE, 0.25)
		s.top:SetPoint("TOPLEFT")
		s.top:SetPoint("TOPRIGHT")
		s.top:SetHeight(1)
		local hl = s:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.16)
		s.text = label(s, "GameFontHighlight", 1.1, DARK)
		s.text:SetPoint("LEFT", 8, 0)
		if s.text.SetShadowColor then s.text:SetShadowColor(0, 0, 0, 0) end
		return s
	end)
	function b.Draw(groups, x, y, width)
		b.over.start(); b.big.start(); b.parts.start()
		local values, percents = {}, nil
		for i, g in ipairs(groups) do values[i] = g[2] end
		percents = wholeShares(values, 100)
		local topH, barH = px(28), px(34)
		-- the parts of every group share the width left by the gaps, so the bar is always exactly full
		local all, gaps = {}, max(#groups - 1, 0) * GAP
		for _, g in ipairs(groups) do
			gaps = gaps + (#g.parts - 1) * PART_GAP
			for _, p in ipairs(g.parts) do all[#all + 1] = p[2] end
		end
		local widths, n, left = wholeShares(all, max(floor(width - gaps), 1), 1), 0, x
		for i, g in ipairs(groups) do
			local from = left
			for j, p in ipairs(g.parts) do
				n = n + 1
				local s, w = b.parts.get(), widths[n]
				at(s, parent, left, y + topH)
				s:SetSize(max(w, 1), barH)
				s.fill:SetColorTexture(p[3][1], p[3][2], p[3][3], 1)
				s.tip = p.tip
				s.text:SetText(p[1])
				setColor(s.text, (p[3] == GROUP_COLORS.fight) and WHITE or DARK)
				s.text:SetShown(textW(s.text) + 14 <= w)
				left = left + w + (j < #g.parts and PART_GAP or 0)
			end
			local wide = percents[i] >= 25
			local fs = (wide and b.big or b.over).get()
			fs:SetText(percents[i] > 0 and percents[i] .. "%" or "<1%")
			fs:ClearAllPoints()
			fs:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", from, -(y + topH - 3))
			fs:SetShown(textW(fs) <= left - from + 1)
			left = left + GAP
		end
		b.over.finish(); b.big.finish(); b.parts.finish()
		return #groups > 0 and topH + barH or 0
	end
	return b
end

-- the lists under the bar, a cell for each group. cell: { name, value, color or nil, move = fn(dir), tip,
-- lines = { { name, value, color or nil, move = fn(dir), tip }, ... } }
local function cells(parent)
	local function mover(row, dir, tex)
		local m = CreateFrame("Button", nil, row)
		if tex then
			m:SetNormalTexture(tex)
			m:SetHighlightTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Highlight", "ADD")
		else
			m.arrow = kit.arrow(m, dir < 0, 12)
			m.arrow:SetPoint("CENTER")
		end
		m:SetScript("OnClick", function() if row.move then click(); row.move(dir); S.refresh() end end)
		m:SetScript("OnEnter", function(self)
			if not GameTooltip then return end
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(tex and (dir < 0 and "Move up" or "Move down") or (dir < 0 and "Move left" or "Move right"))
			GameTooltip:Show()
		end)
		m:SetScript("OnLeave", hideTip)
		return m
	end
	local function maker(head)
		return function()
			local r = hoverable(CreateFrame("Frame", nil, parent))
			r.dot = r:CreateTexture(nil, "ARTWORK")
			r.name = label(r, "GameFontHighlight", head and 1.1 or 1.02, head and C.headText or C.label)
			r.value = label(r, "GameFontHighlight", head and 1.1 or 1.02, head and C.headText or C.label, "RIGHT")
			r.value:SetPoint("RIGHT")
			local hl = r:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.9, 0.6, 0.07)
			if head then
				r.line = kit.solid(r, "BORDER", C.panelEdge)
				r.line:SetPoint("BOTTOMLEFT")
				r.line:SetPoint("BOTTOMRIGHT")
				r.line:SetHeight(1)
			end
			r.head = head
			return r
		end
	end
	local g = { heads = pool(maker(true)), rows = pool(maker(false)) }
	local function put(r, d, x, y, w, h, moving)
		at(r, parent, x, y)
		r:SetSize(w, h)
		r.tip, r.move = d.tip, d.move
		r.name:SetText(d[1])
		r.value:SetText(d[2])
		local tx = 0
		if d[3] then
			local s = px(10)
			r.dot:SetColorTexture(d[3][1], d[3][2], d[3][3], 1)
			r.dot:SetSize(s, r.head and s or px(4))
			r.dot:ClearAllPoints()
			r.dot:SetPoint("LEFT")
			tx = s + px(6)
		end
		r.dot:SetShown(d[3] ~= nil)
		local moves = moving and d.move ~= nil
		if moves and not r.moves then r.moves = { mover(r, -1, not r.head and UP or nil), mover(r, 1, not r.head and DOWN or nil) } end
		for i, m in ipairs(r.moves or {}) do
			m:SetShown(moves)
			m:SetSize(px(16), px(16))
			m:ClearAllPoints()
			m:SetPoint("RIGHT", (i - 2) * px(18), 0)
		end
		r.value:SetShown(not moves)
		r.name:ClearAllPoints()
		r.name:SetPoint("LEFT", tx, 0)
		r.name:SetWidth(max(w - tx - (moves and px(38) or textW(r.value) + px(6)), 10))
	end
	-- a cell is never narrower than its longest line: that decides how many stand side by side
	local measure = label(parent, "GameFontHighlight", 1.1, C.headText)
	measure:Hide()
	local function need(d)
		measure:SetText(d[1]); local w = textW(measure)
		measure:SetText(d[2]); return w + textW(measure) + px(10 + 6 + 8)
	end
	function g.Columns(list, width)
		local most = px(120)
		for _, c in ipairs(list) do
			most = max(most, need(c))
			for _, l in ipairs(c.lines) do most = max(most, need(l)) end
		end
		return max(min(floor((width + px(16)) / (most + px(16))), #list), 1)
	end
	function g.Draw(list, x, y, width, cols, moving)
		g.heads.start(); g.rows.start()
		local gap, headH, rowH = px(16), px(24), px(18)
		local w, top = floor((width - (cols - 1) * gap) / cols), y
		local tall = 0
		for i, c in ipairs(list) do
			local col = (i - 1) % cols
			if col == 0 and i > 1 then top, tall = top + tall + px(12), 0 end
			local cx = x + col * (w + gap)
			put(g.heads.get(), c, cx, top, w, headH, moving)
			for j, l in ipairs(c.lines) do put(g.rows.get(), l, cx, top + headH + px(4) + (j - 1) * rowH, w, rowH, moving) end
			tall = max(tall, headH + (#c.lines > 0 and px(4) + #c.lines * rowH or 0))
		end
		g.heads.finish(); g.rows.finish()
		return #list > 0 and top + tall - y or 0
	end
	return g
end

---------------------------------------------------------------------------------------------------------------------
-- The top: the pickers, the picture with the big number, the facts
---------------------------------------------------------------------------------------------------------------------
local function className(token)
	if type(token) ~= "string" then return "" end
	local names = LOCALIZED_CLASS_NAMES_MALE
	return type(names) == "table" and type(names[token]) == "string" and names[token] or (token:lower():gsub("^%l", string.upper))
end
local function whoLine(page)
	if page and S.allOf(page) then return "All characters" end
	local r, key = api.statsViewed(), api.statsViewKey()
	if not (r and key) then return "" end
	local level = S.isMe() and UnitLevel("player") or S.topLevel(r)
	return ("%s, level %d %s"):format(S.keyName(key), tonumber(level) or 0, className(r.class))
end

-- period: "overview" or "run", nil on Level splits (it has no periods); numbers() -> big, sub, facts (tiles rows)
local function topPart(f, period, numbers)
	local top = {}
	local function current()
		if period and S.allOf(period) then return "all" end
		return S.isMe() and "me" or api.statsViewKey()
	end
	local who = picker(f, function()
		local list = api.statsViewOptions()
		if period then list[#list + 1] = { "all", "All characters" } end
		return list
	end, current, function(v)
		if period then S.setAll(period, v == "all") end
		if v ~= "all" then S.setView(v) end
	end)
	local stepBox = period and CreateFrame("Frame", nil, f)
	local stepper = stepBox and S.periodSwitch(period, function() S.refresh() end)(stepBox, kit)
	made = true

	local side = kit.solid(f, "BACKGROUND", C.panel, 1)
	local picture = T.picture(f)
	local name = label(picture, "GameFontHighlight", 1.1, C.headText)
	local big = label(picture, "GameFontNormalLarge", 2.3, T.C.big)
	local sub = label(picture, "GameFontHighlight", 1.05, C.label)
	local facts = pool(function()
		local t = CreateFrame("Frame", nil, f)
		t.icon = t:CreateTexture(nil, "ARTWORK")
		t.icon:SetPoint("LEFT")
		t.value = label(t, "GameFontNormalLarge", 1.05, C.headText)
		t.label = label(t, "GameFontHighlightSmall", 1.05, T.C.quiet)
		return t
	end)
	local fresh = true
	if f.HookScript then f:HookScript("OnShow", function() fresh = true end) end
	-- the numbers count up from 0 when the page opens (Animations.lua "countup", as the tiles did); returns the width of
	-- the whole number, so nothing moves while it counts
	local function number(fs, text, countUp)
		fs:SetText(text)
		local w = textW(fs)
		if api.animCountUp then api.animCountUp(fs, text, countUp) end
		return w
	end

	-- button: a frame for the picture's right end (narrow) or the column's foot (wide). Returns where the page's body
	-- goes (x, y, width) and how low the top part reaches
	function top.Draw(width, button)
		local countUp = fresh
		fresh = false
		local wide = width >= WIDE * kit.ts()
		local stepW = stepper and px(170) or 0
		who:Set(max(width - stepW - 12, 80))
		at(who, f, 0, 0)
		if stepper then
			at(stepBox, f, width - stepW, 0)
			stepBox:SetSize(stepW, stepper.draw(stepW))
		end
		local y = px(26) + px(10)
		local bigText, subText, list = numbers()
		local colW = wide and px(230) or width
		local picH = wide and px(150) or px(92)
		at(picture, f, 0, y)
		picture:SetSize(colW, picH)
		if top.picW ~= colW or top.picH ~= picH then
			top.picW, top.picH = colW, picH
			-- (no picture: the texts still show, on the card's dark colour)
			if not picture:SetPlace(PICTURE) then picture.art:SetColorTexture(T.C.card[1], T.C.card[2], T.C.card[3], 1); picture:Show() end
		end
		local pad = px(14)
		local room = colW - 2 * pad - ((button and not wide) and button:GetWidth() + px(12) or 0)
		name:SetText(whoLine(period))
		number(big, bigText, countUp)
		sub:SetText(subText)
		for _, fs in ipairs({ name, big, sub }) do fs:SetWidth(max(room, 40)); fs:ClearAllPoints() end
		sub:SetPoint("BOTTOMLEFT", pad, px(9))
		big:SetPoint("BOTTOMLEFT", sub, "TOPLEFT", 0, px(1))
		name:SetPoint("BOTTOMLEFT", big, "TOPLEFT", 0, px(1))
		y = y + picH + px(12)

		-- the facts: in a column at the side, else as many beside each other as fit whole
		facts.start()
		local iconW, factH = px(26), px(34)
		local shown, most = {}, 0
		for i, d in ipairs(list) do
			local t = facts.get()
			shown[i] = t
			t.icon:SetTexture(d[1])
			t.icon:SetSize(iconW, iconW)
			t.label:SetText(d[3])
			most = max(most, textW(t.label), number(t.value, d[2], countUp))
			t.value:ClearAllPoints(); t.value:SetPoint("TOPLEFT", iconW + px(8), 0)
			t.label:ClearAllPoints(); t.label:SetPoint("BOTTOMLEFT", iconW + px(8), 0)
		end
		facts.finish()
		local cellW = iconW + px(8) + most + px(8)
		local cols = wide and 1 or max(min(floor(width / cellW), #shown), 1)
		local w = wide and colW - 2 * pad or floor(width / cols)
		for i, t in ipairs(shown) do
			local row = floor((i - 1) / cols)
			t:SetSize(w, factH)
			at(t, f, (wide and pad or 0) + ((i - 1) % cols) * w, y + row * (factH + px(wide and 14 or 8)))
		end
		local rows = math.ceil(#shown / cols)
		y = y + rows * factH + max(rows - 1, 0) * px(wide and 14 or 8) + px(14)
		if button then
			button:ClearAllPoints()
			if wide then
				at(button, f, pad, y)
				y = y + button:GetHeight() + px(14)
			else button:SetPoint("BOTTOMRIGHT", picture, "BOTTOMRIGHT", -pad, px(12)) end
		end
		side:SetShown(wide)
		top.side = wide and side or nil
		if wide then return colW + px(20), px(26) + px(12), width - colW - px(20), y end
		return 0, y, width, y
	end
	-- the column's ground goes down as far as the page
	function top.Finish(h)
		if not top.side then return end
		local from = px(26) + px(10)
		at(side, f, 0, from)
		side:SetSize(px(230), max(h - from, 1))
	end
	return top
end

---------------------------------------------------------------------------------------------------------------------
-- The trail to the level cap
---------------------------------------------------------------------------------------------------------------------
local function trailPart(parent)
	local t = { head = heading(parent) }
	local ahead = label(parent, "GameFontNormalLarge", 1, T.C.good, "RIGHT")
	local versus = label(parent, "GameFontHighlight", 1.05, C.label)
	local swatch = kit.solid(parent, "ARTWORK", RIVAL)
	local other = picker(parent, function() return api.statsCompareOptions() end,
		function() return api.statsCompareRun() and ns.db.statsCompare or "none" end, S.setCompare)
	local empty = label(parent, "GameFontHighlight", 1.08, C.label)
	local area = CreateFrame("Frame", nil, parent)
	local grid = pool(function() return kit.solid(area, "BACKGROUND", WHITE, 0.07) end)
	local scale = pool(function() return label(area, "GameFontHighlightSmall", 1, T.C.quiet, "RIGHT") end)
	local under = pool(function() return label(area, "GameFontHighlightSmall", 1.05, T.C.quiet, "CENTER") end)
	local line = pool(function() return kit.solid(area, "OVERLAY", RIVAL) end)
	local track, done = kit.solid(area, "BACKGROUND", T.C.line), kit.solid(area, "BORDER", T.C.done)
	local start = kit.circle(area, "ARTWORK")
	kit.paint(start, T.C.done)
	local rivalName = label(area, "GameFontHighlightSmall", 1.05, T.C.quiet)
	local columns = pool(function()
		local c = hoverable(CreateFrame("Frame", nil, area))
		c.bar = c:CreateTexture(nil, "ARTWORK")
		c.bar:SetPoint("BOTTOM")
		local hl = c:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.9, 0.6, 0.10)
		return c
	end)
	local nodes = pool(function()
		local n = T.node(area, 22)
		n.level = label(n, "GameFontNormal", 1, C.headText, "CENTER")
		n.level:SetPoint("CENTER")
		return n
	end)

	local function levelTip(d, s, rival)
		return function()
			local rows, value = {}, d.took and S.clock(d.took) or "-"
			if d.now then rows[#rows + 1] = S.isMe() and "You are on this level now" or "This character's last level so far"
			elseif s.done > 1 and s.slow and s.slow[1] == d.level then rows[#rows + 1] = "The slowest level so far"
			elseif s.done > 1 and s.fast and s.fast[1] == d.level then rows[#rows + 1] = "The fastest level so far" end
			if d.diff then
				rows[#rows + 1] = ("%s %s %s"):format(S.clock(math.abs(d.diff)), d.diff > 0 and "behind" or "ahead of", rival)
			end
			if d.other then rows[#rows + 1] = { rival, S.clock(d.other) .. (d.otherNow and " so far" or "") } end
			local reached = s.run and tonumber(s.run.reached[d.level])
			if reached and reached > 0 then rows[#rows + 1] = { "Play time when it began", S.clock(reached) } end
			local rec = s.run and s.run.levels[d.level]
			local states = type(rec) == "table" and S.topStates(rec.t, 3) or ""
			if states ~= "" then rows[#rows + 1] = (states:gsub("  ", ", ")) end
			return ("Level %d"):format(d.level), value, rows
		end
	end

	-- the chart itself; only when something in it changed
	local function chart(s, byLevel, cap, width, height, rival)
		grid.start(); scale.start(); under.start(); line.start(); columns.start(); nodes.start()
		local axis = px(30)
		-- (half of the cap's stop stands past its bar)
		local slot = (width - axis - px(s.top >= cap and 17 or 12)) / (cap - 0.5)
		local function mid(l) return axis + (l - 0.5) * slot end
		local most = 60
		for _, d in pairs(byLevel) do most = max(most, d.took or 0, d.other or 0) end
		local perSec = (height - 4) / most
		local step = timeStep(most)
		for i = 1, floor(most / step) do
			local y = height - i * step * perSec
			local g, n = grid.get(), scale.get()
			at(g, area, axis, y)
			g:SetSize(width - axis, 1)
			n:SetText(stepText(i * step))
			n:SetWidth(axis - px(6))
			n:ClearAllPoints()
			n:SetPoint("RIGHT", area, "TOPLEFT", axis - px(6), -y)
		end
		local barW = max(floor(slot * 0.68), 2)
		local lastEnd, lastY, lastLevel
		for l = 1, cap do
			local d = byLevel[l]
			if d then
				local c = columns.get()
				at(c, area, axis + (l - 1) * slot, 0)
				c:SetSize(slot, height)
				c.tip = levelTip(d, s, rival)
				local color = d.now and LEVEL_NOW or (s.done > 1 and s.slow and s.slow[1] == l) and T.C.done or LEVEL_BAR
				c.bar:SetColorTexture(color[1], color[2], color[3], 1)
				c.bar:SetSize(barW, max((d.took or 0) * perSec, 1))
				c.bar:SetShown(d.took ~= nil)
			end
			if d and d.other and not d.otherNow then
				-- (not its last level: that one is not finished, the line would fall there) the compared run: a light line in steps, grey past your level
				local y, color = height - d.other * perSec, l <= s.top and RIVAL or RIVAL_FAR
				local h = line.get()
				h:SetColorTexture(color[1], color[2], color[3], 1)
				at(h, area, axis + (l - 1) * slot, y)
				h:SetSize(slot, 2)
				if lastEnd == l - 1 and math.abs(lastY - y) >= 1 then
					local v = line.get()
					v:SetColorTexture(color[1], color[2], color[3], 1)
					at(v, area, axis + (l - 1) * slot - 1, min(y, lastY))
					v:SetSize(2, math.abs(lastY - y) + 2)
				end
				lastEnd, lastY, lastLevel = l, y, l
			end
		end
		-- its name at the end of the line, where no bar of yours stands
		rivalName:SetShown(lastLevel ~= nil and lastLevel > s.top)
		if lastLevel and lastLevel > s.top then
			rivalName:SetText(rival)
			local x = axis + lastLevel * slot + px(6)
			rivalName:ClearAllPoints()
			if x + textW(rivalName) <= width then rivalName:SetPoint("LEFT", area, "TOPLEFT", x, -lastY)
			else
				-- no room behind it: under the lowest step above the name, left out when that is not free
				local from, low = axis + lastLevel * slot - textW(rivalName), 0
				for l = max(floor((from - axis) / slot) + 1, 1), lastLevel do
					local d = byLevel[l]
					if d and d.other then low = max(low, height - d.other * perSec) end
				end
				rivalName:SetPoint("TOPRIGHT", area, "TOPLEFT", axis + lastLevel * slot, -(low + 5))
				rivalName:SetShown(from >= axis + s.top * slot and low + px(18) <= height)
			end
		end

		-- the stops
		local size, nowSize = px(22), px(32)
		local y = height + px(4) + nowSize / 2
		local top = min(s.top, cap)
		track:SetSize(max(mid(cap) - axis, 1), 3)
		at(track, area, axis, y - 1.5)
		done:SetSize(max(mid(top) - axis, 1), 3)
		at(done, area, axis, y - 1.5)
		start:SetSize(px(10), px(10))
		start:ClearAllPoints()
		start:SetPoint("CENTER", area, "TOPLEFT", axis, -y)
		start:SetShown(mid(top) - axis > nowSize / 2 + px(6))
		local used = {}
		local function stop(l, state, text)
			local n, now = nodes.get(), l == top
			local color = now and T.C.big or state == "done" and T.C.done or T.C.todo
			n:Set({ state = state, text = " ", size = now and nowSize or size, color = color })
			n.check:Hide() -- (the orange ring says it; the check would cover the number)
			n:ClearAllPoints()
			n:SetPoint("CENTER", area, "TOPLEFT", mid(l), -y)
			n.level:SetText(l)
			setColor(n.level, state == "todo" and T.C.quiet or color)
			if text then
				local fs = under.get()
				fs:SetText(text)
				local half, x = textW(fs) / 2, mid(l)
				x = min(x, width - half) -- (the cap's stop is at the edge)
				local clear = true
				for _, u in ipairs(used) do if x - half < u[2] + 4 and x + half > u[1] - 4 then clear = false end end
				if clear then used[#used + 1] = { x - half, x + half } end
				fs:SetShown(clear)
				fs:ClearAllPoints()
				fs:SetPoint("TOP", area, "TOPLEFT", x, -(y + nowSize / 2 + px(2)))
				setColor(fs, now and T.C.big or T.C.quiet)
			end
		end
		local reached = s.run and s.run.reached or {}
		local function when(l) local v = tonumber(reached[l]); return v and v > 0 and S.clock(v) or nil end
		stop(top, "next", top >= cap and when(cap) or S.isMe() and "now" or when(top))
		for _, l in ipairs(trailStops(top, cap, slot, size, nowSize)) do stop(l, l < top and "done" or "todo", l < top and when(l) or nil) end
		grid.finish(); scale.finish(); under.finish(); line.finish(); columns.finish(); nodes.finish()
	end

	local lastKey
	function t.Draw(x, y, width, chartH, redraw)
		local s = S.splitData()
		local cap = max(S.maxLevel(), s.top or 1)
		local run = s.other
		local rival = run and S.keyName(ns.db.statsCompare) or nil
		local byLevel, any = {}, false
		for _, d in ipairs(s.rows) do byLevel[d.level] = d; any = true end
		-- the compared run past your level
		for l = (s.top or 1) + 1, run and cap or 0 do
			local took, now = api.statsLevelTime(run, l)
			if took and not now then byLevel[l] = { level = l, other = took }; any = true end
		end
		-- the name, then on the right: Compare with [picker] 5h 22m ahead (on a line of its own when it does not fit)
		local right, wOther = 0, other:Set(px(210))
		versus:SetText("Compare with")
		ahead:SetText(s.ahead and s.ahead ~= 0 and S.clock(math.abs(s.ahead)) .. (s.ahead > 0 and " behind" or " ahead") or "")
		setColor(ahead, (s.ahead or 0) > 0 and T.C.bad or T.C.good)
		local wAhead = s.ahead and s.ahead ~= 0 and textW(ahead) + px(10) or 0
		right = wAhead + wOther + px(8) + textW(versus) + px(20)
		local title = S.isMe() and ("Your trail to %d"):format(cap) or ("%s: the trail to %d"):format(S.keyName(api.statsViewKey()), cap)
		local hint = "Time for each level; under a stop, play time so far"
		t.head.title:SetText(title)
		local oneLine = textW(t.head.title) + px(16) + right <= width
		local h = px(28)
		t.head.Set(title, hint, x, y + px(4), oneLine and width - right - px(12) or width)
		local cy = oneLine and y or y + h
		ahead:ClearAllPoints()
		ahead:SetPoint("RIGHT", parent, "TOPLEFT", x + width, -(cy + px(13)))
		at(other, parent, x + width - wAhead - wOther, cy)
		versus:ClearAllPoints()
		versus:SetPoint("RIGHT", other, "LEFT", -px(8), 0)
		swatch:ClearAllPoints()
		swatch:SetPoint("RIGHT", versus, "LEFT", -px(6), 0)
		swatch:SetSize(px(14), 2)
		swatch:SetShown(run ~= nil)
		local top = cy + h + px(10)
		area:SetShown(any)
		empty:SetShown(not any)
		if not any then
			empty:SetText("Play a little: each level's time shows here.")
			at(empty, parent, x, top)
			return top + px(20) - y
		end
		at(area, parent, x, top)
		local areaH = chartH + px(4) + px(32) + px(2) + px(16)
		area:SetSize(width, areaH)
		local key = { width, chartH, kit.ts(), cap, tostring(s.top), tostring(rival), tostring(api.statsViewKey()), tostring(s.done) }
		for l = 1, cap do
			local d = byLevel[l]
			key[#key + 1] = d and floor(d.took or -1) .. "/" .. floor(d.other or -1) or "-"
		end
		key = table.concat(key, ",")
		if key ~= lastKey or redraw then
			lastKey = key
			chart(s, byLevel, cap, width, chartH, rival)
		end
		return top + areaH - y
	end
	return t
end

---------------------------------------------------------------------------------------------------------------------
-- Copy for Discord: the gold button, and a box with the text selected (addons cannot write to the clipboard)
---------------------------------------------------------------------------------------------------------------------
local function copyPart(f)
	local p = {}
	local b = CreateFrame("Button", nil, f)
	p.button = b
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	kit.gradient(bg, C.on, C.edge)
	kit.border(b, C.gold, 1, "BORDER")
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.18)
	b.text = label(b, "GameFontHighlight", 1.1, C.onKnob, "CENTER")
	b.text:SetPoint("CENTER")
	if b.text.SetShadowColor then b.text:SetShadowColor(0, 0, 0, 0) end
	b.text:SetText("Copy for Discord")
	if b.SetFrameLevel then b:SetFrameLevel((f:GetFrameLevel() or 1) + 6) end -- (over the picture)

	local hint = label(f, "GameFontHighlight", 1.05, T.C.big)
	hint:SetText("All text is selected: press Ctrl+C to copy it. Escape closes this.")
	local holder = CreateFrame("Frame", nil, f)
	kit.solid(holder, "BACKGROUND", { 0, 0, 0 }, 0.45):SetAllPoints()
	kit.border(holder, C.trackEdge, 1, "BORDER")
	local scroll = CreateFrame("ScrollFrame", nil, holder)
	scroll:SetPoint("TOPLEFT", 2, -2)
	scroll:SetPoint("BOTTOMRIGHT", -2, 2)
	local box = CreateFrame("EditBox", nil, scroll)
	box:SetAutoFocus(false)
	box:SetMultiLine(true)
	box:SetFontObject("ChatFontNormal")
	box:SetMaxLetters(0)
	box:SetTextInsets(6, 6, 4, 4)
	scroll:SetScrollChild(box)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		self:SetVerticalScroll(min(max((self:GetVerticalScroll() or 0) - delta * 30, 0), self:GetVerticalScrollRange() or 0))
	end)
	local text
	local function close()
		text = nil
		box:ClearFocus()
		S.refresh()
	end
	box:SetScript("OnEscapePressed", close)
	-- it is there to be copied, not changed
	box:SetScript("OnTextChanged", function(self, user) if user and text then self:SetText(text); self:HighlightText() end end)
	box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	b:SetScript("OnClick", function()
		click()
		if text then close() return end
		text = api.statsDiscordText()
		holder:Show()
		box:SetText(text)
		box:SetFocus()
		box:HighlightText()
		scroll:SetVerticalScroll(0)
		S.refresh()
	end)
	if f.HookScript then f:HookScript("OnHide", function() text = nil; box:ClearFocus() end) end
	function p.Size() b:SetSize(textW(b.text) + px(32), px(28)) end
	function p.Draw(x, y, width)
		hint:SetShown(text ~= nil)
		holder:SetShown(text ~= nil)
		if not text then return 0 end
		at(hint, f, x, y)
		hint:SetWidth(width)
		at(holder, f, x, y + px(20))
		holder:SetSize(width, px(130))
		box:SetWidth(max(width - 8, 40))
		return px(20) + px(130) + px(16)
	end
	return p
end

---------------------------------------------------------------------------------------------------------------------
-- The pages
---------------------------------------------------------------------------------------------------------------------
-- one of Stats.lua's row widgets, as it is, under a heading
local function listPart(parent, title, make)
	local head, holder = heading(parent), CreateFrame("Frame", nil, parent)
	local widget = make(holder, kit)
	made = true
	return function(x, y, width)
		head.Set(title, nil, x, y, width)
		at(holder, parent, x, y + px(28))
		local h = widget.draw(width)
		holder:SetSize(width, max(h, 1))
		return px(28) + h
	end
end
local function periodSub(what, page)
	local id = api.statsPeriodOf(page)
	return id == "all" and what or ("%s, %s"):format(what, api.statsPeriodName(id):lower())
end
local function rest(list, from, to)
	local out = {}
	for i = from, min(to or #list, #list) do out[#out + 1] = list[i] end
	return out
end
local function percent(v, total) return total > 0 and floor(v / total * 100 + 0.5) or 0 end

-- a page: draw(width, redraw) -> height. New texts get the player's font and size, then it is drawn once more with
-- their true widths
local function page(build)
	return function(parent)
		kit = api.themeKit
		C = kit.C
		local f = CreateFrame("Frame", nil, parent)
		local draw = build(f)
		function f:Refresh(width)
			width = max(floor(tonumber(width) or 0), 200)
			self:SetWidth(width)
			local h = draw(width, made)
			if made then
				made = false
				kit.refreshFonts()
				h = draw(width, true)
				made = false
			end
			return h
		end
		return f
	end
end

local function overviewPage(f)
	local top = topPart(f, "overview", function()
		local list, facts = api.statsOverviewTiles(), {}
		-- (short names, as on Run analysis: all of them fit in one line)
		for i, d in ipairs(rest(list, 2)) do facts[i] = { d[1], d[2], (d[3]:gsub("^Experience", "XP")) } end
		return list[1] and list[1][2] or "0", periodSub("completed quests", "overview"), facts
	end)
	local goldHead, spent = heading(f), label(f, "GameFontHighlight", 1.05, C.label, "RIGHT")
	local bar, grid = shareBar(f), cells(f)
	local noGold = label(f, "GameFontHighlight", 1.08, C.label)
	local levelHead = heading(f)
	local node, nextNode = T.node(f, 30), T.node(f, 22)
	for _, n in ipairs({ node, nextNode }) do
		n.level = label(n, "GameFontNormal", 1, C.headText, "CENTER")
		n.level:SetPoint("CENTER")
	end
	local xpBar, xpText = T.bar(f, 6), label(f, "GameFontHighlight", 1.05, C.label)
	local zoneHead, noZone = heading(f), label(f, "GameFontHighlight", 1.08, C.label)
	local zones = pool(function()
		local z = CreateFrame("Frame", nil, f)
		z.name = label(z, "GameFontHighlight", 1.05, C.value)
		z.name:SetPoint("LEFT")
		z.count = label(z, "GameFontHighlight", 1.05, C.headText, "RIGHT")
		z.count:SetPoint("RIGHT")
		z.bar = T.bar(z, 6)
		return z
	end)
	return function(width)
		local x, y, w, low = top.Draw(width)
		-- the gold: one bar, a part for each source
		local parts, total, out = S.goldParts()
		local groups, list = {}, {}
		for _, p in ipairs(parts) do
			local id, name, v = p[1], p[2], p[3]
			local function tip() return "Gold from " .. (id == "ah" and "the auction house" or name:lower()), S.money(v), { ("%d%% of your gold"):format(percent(v, total)) } end
			if v > 0 then groups[#groups + 1] = { name, v, GOLD_COLORS[id], parts = { { name, v, GOLD_COLORS[id], tip = tip } } } end
			list[#list + 1] = { name, S.money(v), GOLD_COLORS[id], tip = tip, lines = {} }
		end
		spent:SetText("Spent: " .. S.money(out))
		spent:ClearAllPoints()
		spent:SetPoint("TOPRIGHT", f, "TOPLEFT", x + w, -(y + px(3)))
		goldHead.Set("Where the gold came from", total > 0 and "The full bar is " .. S.money(total) .. "." or nil, x, y, w - textW(spent) - px(12))
		y = y + px(30)
		noGold:SetShown(total <= 0)
		if total <= 0 then
			noGold:SetText("No gold in this period yet.")
			at(noGold, f, x, y + px(4))
			y = y + px(24)
			list = {}
		end
		y = y + bar.Draw(groups, x, y, w)
		if #list > 0 then y = y + px(10) end
		y = y + grid.Draw(list, x, y, w, grid.Columns(list, w)) + px(20)

		-- the level: two stops and the way between them (experience is only known for the character you play)
		local l = api.statsLevelBar()[1]
		local level = tonumber(l[1]:match("%d+")) or 1
		local known, atMax = S.isMe() and l[2]:find("/", 1, true) ~= nil, level >= S.maxLevel()
		levelHead.Set("Level progress", nil, x, y, w)
		y = y + px(28)
		local big, small = px(30), px(22)
		node:Set({ state = "next", text = " ", size = big, color = T.C.big })
		at(node, f, x, y)
		node.level:SetText(level)
		setColor(node.level, T.C.big)
		nextNode:SetShown(known)
		xpBar:SetShown(known)
		xpText:ClearAllPoints()
		if known then
			nextNode:Set({ state = "todo", text = " ", size = small })
			at(nextNode, f, x + w - small, y + (big - small) / 2)
			nextNode.level:SetText(level + 1)
			setColor(nextNode.level, T.C.quiet)
			at(xpBar, f, x + big + px(4), y + big / 2 - 3)
			xpBar:SetWidth(max(w - big - small - px(8), 1))
			xpBar:Set(l[3])
			xpText:SetText(("%s experience, %d%%"):format(l[2], floor(l[3] * 100 + 0.5)))
			xpText:SetPoint("TOP", xpBar, "BOTTOM", 0, -px(5))
		else
			xpText:SetText(atMax and "The highest level" or S.isMe() and l[1] or ("%s is level %d"):format(S.keyName(api.statsViewKey()), level))
			xpText:SetPoint("LEFT", node, "RIGHT", px(10), 0)
		end
		y = y + big + px(24)

		-- the zones
		local found = S.zoneBars()
		zoneHead.Set("Top quest zones", nil, x, y, w)
		y = y + px(28)
		noZone:SetShown(#found == 0)
		if #found == 0 then
			noZone:SetText("Hand in a quest in this period and its zone shows here.")
			at(noZone, f, x, y)
			y = y + px(20)
		end
		zones.start()
		local nameW, rowH, countW = 0, px(22), 0
		local rows = {}
		for i, d in ipairs(found) do
			local z = zones.get()
			rows[i] = z
			z.name:SetWidth(0)
			z.name:SetText(i .. ". " .. d[1])
			z.count:SetText(d[2])
			nameW, countW = max(nameW, textW(z.name)), max(countW, textW(z.count))
		end
		nameW = min(nameW, floor(w * 0.45))
		for i, z in ipairs(rows) do
			at(z, f, x, y + (i - 1) * rowH)
			z:SetSize(w, rowH)
			z.name:SetWidth(nameW)
			z.bar:ClearAllPoints()
			z.bar:SetPoint("LEFT", nameW + px(12), 0)
			z.bar:SetWidth(max(w - nameW - countW - px(24), 1))
			z.bar:Set(found[i][3])
		end
		zones.finish()
		y = max(y + #rows * rowH, low) + px(8)
		top.Finish(y)
		return y
	end
end

local function runPage(f)
	local top = topPart(f, "run", function()
		local list = api.statsRunTiles()
		return list[1] and list[1][2] or "0s", periodSub("recorded", "run"), rest(list, 2, 6)
	end)
	local copy = copyPart(f)
	local head, none = heading(f), label(f, "GameFontHighlight", 1.08, C.label)
	local reorder = link(f, function() S.setReorder(not S.reordering()) end)
	local reset = link(f, S.resetOrder)
	local bar, grid = shareBar(f), cells(f)
	local gate, inside = f:CreateTexture(nil, "ARTWORK"), label(f, "GameFontHighlight", 1.02, C.label)
	gate:SetTexture(ICON .. "Gate")
	local trail = trailPart(f)
	local look = listPart(f, "Worth a look", S.lines(S.worthALook, "Nothing stands out yet.", 6))
	return function(width, redraw)
		copy.Size()
		local x, y, w, low = top.Draw(width, copy.button)
		local copyH = copy.Draw(x, y, w)
		y = y + copyH

		local _, total, sums = api.statsPeriodTotals(api.statsPeriodOf("run"), S.allOf("run"))
		local moving = S.reordering()
		local groups, list, within = {}, {}, {}
		for _, row in ipairs(api.statsTimeBars()) do
			local color = GROUP_COLORS[row.id]
			if color and (row.secs or 0) >= 1 then
				local group = { row[1], row.secs, color, parts = {} }
				local cell = { row[1], S.clock(row.secs), color, move = row.move, lines = {} }
				cell.tip = function()
					local rows = { ("%d%% of the time"):format(percent(row.secs, total)) }
					for _, k in ipairs(row.kids) do if k.secs then rows[#rows + 1] = { k[1], k[2] } end end
					return row[1], S.clock(row.secs), rows
				end
				for _, k in ipairs(row.kids) do
					if k.secs then
						local function tip()
							local rows = { ("%d%% of the time, part of %s"):format(percent(k.secs, total), row[1]) }
							-- the NPC time by window (it was a fold under NPCs)
							for _, n in ipairs(k.kids or {}) do rows[#rows + 1] = { n[1], n[2] } end
							return k[1], S.clock(k.secs), rows
						end
						local c = KIND_COLORS[k.id] or color
						group.parts[#group.parts + 1] = { k[1], k.secs, c, tip = tip }
						cell.lines[#cell.lines + 1] = { k[1], S.clock(k.secs), c, move = k.move, tip = tip }
					end
				end
				groups[#groups + 1], list[#list + 1] = group, cell
			end
		end
		-- time that is also in the parts above: it is never in the bar
		for _, d in ipairs({ { "In dungeons", sums and sums.dungeon }, { "In raids", sums and sums.raid },
			{ "In battlegrounds", sums and sums.pvp }, { "Well Rested", sums and sums.rested } }) do
			if (tonumber(d[2]) or 0) >= 1 then within[#within + 1] = { d[1], S.clock(d[2]), nil } end
		end

		reorder:Set(moving and "Done" or "Change the order")
		reorder:ClearAllPoints()
		reorder:SetPoint("TOPRIGHT", f, "TOPLEFT", x + w, -(y + px(1)))
		reorder:SetShown(#list > 0)
		reset:Set("Reset the order")
		reset:ClearAllPoints()
		reset:SetPoint("RIGHT", reorder, "LEFT", -px(16), 0)
		reset:SetShown(moving and #list > 0)
		local links = reorder:GetWidth() + (moving and reset:GetWidth() + px(16) or 0) + px(12)
		head.Set("Where the time went", total >= 1 and ("The full bar is %s. Every second is in one part."):format(S.clock(total)) or nil, x, y, w - links)
		y = y + px(30)
		none:SetShown(#groups == 0)
		if #groups == 0 then
			none:SetText(api.statsPeriodOf("run") == "all" and "Nothing recorded yet" or "Nothing recorded in this period yet")
			at(none, f, x, y + px(4))
			y = y + px(24)
		end
		y = y + bar.Draw(groups, x, y, w) + px(10)
		-- "Inside these parts": a cell in the row's free place, or a line under full rows
		local tipInside = function() return "Inside these parts", "", { "This time is also in the parts of the bar: you fight and run in there too." } end
		local cell = { "Inside these parts", "", nil, tip = tipInside, lines = within }
		for _, l in ipairs(within) do l.tip = tipInside end
		local cols = grid.Columns(list, w)
		local asLine = #within > 0 and #list % cols == 0
		if #within > 0 and not asLine then list[#list + 1] = cell end
		if #list > 0 then y = y + grid.Draw(list, x, y, w, cols, moving) else grid.Draw({}, x, y, w, 1) end
		gate:SetShown(asLine)
		inside:SetShown(asLine)
		if asLine then
			local parts = {}
			for _, l in ipairs(within) do parts[#parts + 1] = l[2] .. " " .. (l[1]:gsub("^In ", "in ")) end
			gate:SetSize(px(18), px(18))
			at(gate, f, x, y + px(10))
			inside:SetText("|cffa39a89Inside these parts:|r " .. table.concat(parts, ", "))
			inside:SetWidth(w - px(24))
			at(inside, f, x + px(24), y + px(12))
			y = y + px(30)
		end
		y = y + px(20)
		y = y + trail.Draw(x, y, w, px(130), redraw) + px(16)
		y = max(y + look(x, y, w), low) + px(8)
		top.Finish(y)
		return y
	end
end

local function splitsPage(f)
	local top = topPart(f, nil, function()
		local list = api.statsSplitTiles()
		return list[1][2], "played", rest(list, 2, 4) -- (ahead or behind stands at the trail)
	end)
	local trail = trailPart(f)
	-- each level on a line: its bar in the trail's colours, a light mark where the compared run stands
	local eachHead, empty = heading(f), label(f, "GameFontHighlight", 1.08, C.label)
	local levels = pool(function()
		local r = CreateFrame("Frame", nil, f)
		r.name = label(r, "GameFontHighlight", 1.05, C.value)
		r.name:SetPoint("LEFT")
		r.value = label(r, "GameFontHighlight", 1.05, C.headText, "RIGHT")
		r.value:SetPoint("RIGHT")
		r.bar = T.bar(r, 6)
		r.mark = kit.solid(r, "OVERLAY", RIVAL)
		return r
	end)
	local function each(x, y, width)
		local data, s = api.statsSplitRows(), S.splitData()
		local slowest = s.done > 1 and s.slow and "Level " .. s.slow[1]
		eachHead.Set("Each level", nil, x, y, width)
		local top, rowH = y + px(28), px(20)
		empty:SetShown(#data == 0)
		empty:SetText("Level up once and the first split shows here.")
		at(empty, f, x, top)
		levels.start()
		local nameW, valueW, rows = 0, 0, {}
		for i, d in ipairs(data) do
			local r = levels.get()
			rows[i] = r
			r.name:SetText(d[1])
			r.value:SetText(d[2])
			nameW, valueW = max(nameW, textW(r.name)), max(valueW, textW(r.value))
		end
		levels.finish()
		-- two columns when each still has room for a bar
		local gap = px(28)
		local cols = (width - gap) / 2 >= nameW + valueW + px(140) and #data > 10 and 2 or 1
		local w, per = floor((width - (cols - 1) * gap) / cols), math.ceil(#data / cols)
		local left, barW = nameW + px(12), max(w - nameW - valueW - px(24), 1)
		for i, r in ipairs(rows) do
			local d = data[i]
			at(r, f, x + floor((i - 1) / per) * (w + gap), top + ((i - 1) % per) * rowH)
			r:SetSize(w, rowH)
			r.bar:ClearAllPoints()
			r.bar:SetPoint("LEFT", left, 0)
			r.bar:SetWidth(barW)
			r.bar:Set(d[3], d[6] and LEVEL_NOW or d[1] == slowest and T.C.done or LEVEL_BAR)
			r.mark:SetShown((d[4] or 0) > 0)
			r.mark:SetSize(2, 12)
			r.mark:ClearAllPoints()
			r.mark:SetPoint("CENTER", r, "LEFT", left + barW * min(d[4] or 0, 1), 0)
		end
		return px(28) + (#data > 0 and per * rowH or rowH)
	end
	return function(width, redraw)
		local x, y, w, low = top.Draw(width)
		y = y + trail.Draw(x, y, w, px(170), redraw) + px(16)
		y = max(y + each(x, y, w), low) + px(8)
		top.Finish(y)
		return y
	end
end

api.pageDrawers = api.pageDrawers or {}
api.pageDrawers.statsoverview = page(overviewPage)
api.pageDrawers.statsrun = page(runPage)
api.pageDrawers.statssplits = page(splitsPage)
