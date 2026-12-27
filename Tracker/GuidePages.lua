-- ForeverTrackerPlus 3.3.4: the guide pages in the "Trail" look (the user picked the concept art for every module).
-- Guides.lua and Chains.lua say what a guide's rows are; this file draws them:
--   api.guideTrailList(parent, rows, o)  a list of rows as trails: a chain's steps are stops on a line (orange behind
--       you, the next one glows, grey ahead), its long done part is one stop ("11 steps done", click to open it), the
--       next step has a card with its tip and a Waypoint button. Rows with no order have a round picture instead, and
--       a thin bar when they have a goal. o = { empty =, max =, look = { trail =, cards = } }
--   api.pageDrawers[page]  the pages themselves (Config.lua shows them on top of the page): "Carry on" (your next step in
--       each guide), Legacy Challenges, Library books (with the line to the rewards), Writs, Secrets, and Chains.lua's
--       Attunements and Dungeon quests (the 0.5 chain: Chains.lua).
-- No timer and no event here: Config.lua calls Refresh, and a list with nothing new is not laid out again.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local ICONS = TEX .. "Icons\\"
local PIC = { Book = TEX .. "Book", StarBig = TEX .. "Star", MapPin = TEX .. "MapPin" }
local function pic(name) return PIC[name] or (ICONS .. name) end

local ICON_DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"
local ICON_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local ICON_OPEN = "Interface\\GossipFrame\\AvailableQuestIcon"
local ICON_LOG = "Interface\\GossipFrame\\ActiveQuestIcon"
local ICON_BAG = ICONS .. "Bag"
local GENERIC = { [ICON_DONE] = true, [ICON_NO] = true, [ICON_OPEN] = true, [ICON_LOG] = true }
local FOLD_FROM = 4 -- this many done steps in a row become one stop

local function floor(v) return math.floor(v + 0.5) end
local function kitOf() return api.themeKit end

---------------------------------------------------------------------------------------------------------------------
-- What the list shows: the rows, with each chain's done part folded
---------------------------------------------------------------------------------------------------------------------
local function stateOf(d)
	if d.state then return d.state end
	local icon = d[1]
	if icon == ICON_DONE then return "done" end
	if icon == ICON_LOG or icon == ICON_BAG then return "next" end
	if icon == ICON_NO then return "skip" end
	if type(d[3]) == "string" and d[3]:find("next: ", 1, true) then return "next" end
	return "todo"
end
local function isHead(d) return d.header == true or d.big == true end

-- -> { { d = row, kind = "head"|"note"|"row", trail = bool, state =, card = } }; opened[key] = true: a done part shown
local function prepare(rows, look, opened, toggle)
	look = look or {}
	local out, i = {}, 1
	local trail, key, carded = look.trail == true, "", false
	while i <= #rows do
		local d = rows[i]
		if d.note then
			out[#out + 1] = { d = d, kind = "note" }
			i = i + 1
		elseif isHead(d) then
			-- a chain: the row says so, or its name counts its steps ("The Test (3 steps)")
			trail = d.trail
			if trail == nil then trail = look.trail == true or tostring(d[2]):find(" steps?%)") ~= nil end
			-- (one quest out of several is no chain: Naxxramas)
			if type(d[3]) == "string" and d[3]:find("one of", 1, true) then trail = false end
			key, carded = tostring(d[2]), false
			out[#out + 1] = { d = d, kind = "head" }
			i = i + 1
		else
			local n = 0
			while rows[i + n] and not rows[i + n].note and not isHead(rows[i + n]) do n = n + 1 end
			local first = i
			if trail then
				local run = 0
				while run < n and stateOf(rows[i + run]) == "done" do run = run + 1 end
				if run >= FOLD_FROM and run < n then
					local names, k, open = {}, key, opened[key] == true
					for j = i, i + run - 1 do names[#names + 1] = (tostring(rows[j][2]):gsub("^%s+", "")) end
					out[#out + 1] = { kind = "row", trail = true, state = "done", start = true, d = { nil, ("%d steps done"):format(run),
						tip = names, clickHint = open and "Click: hide them" or "Click: show them", onClick = function() toggle(k) end } }
					if not open then first = i + run end
				end
			end
			for j = first, i + n - 1 do
				local r = rows[j]
				local it = { kind = "row", d = r, trail = trail, state = stateOf(r), start = trail and j == i and out[#out].kind == "head" }
				if r.card then it.card = r.card
				elseif look.cards and trail and it.state == "next" and not carded and r.onClick and r.tip and type(r.tip[1]) == "string" then
					it.card = { title = r.tip[1], onClick = r.onClick }
				end
				if it.card then carded = true end
				out[#out + 1] = it
			end
			i = i + n
		end
	end
	return out
end
api.guideTrailItems = prepare -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------------------------------------------------
-- the brown button with the map pin
local function waypointButton(parent)
	local kit = kitOf()
	local b = CreateFrame("Button", nil, parent)
	kit.controlBg(b)
	b.pin = b:CreateTexture(nil, "ARTWORK")
	b.pin:SetTexture(pic("MapPin"))
	b.pin:SetPoint("LEFT", 8, 0)
	b.label = kit.text(b, "GameFontHighlight", 1.05, api.trail.C.head)
	b.label:SetText("Waypoint")
	b.label:SetPoint("LEFT", b.pin, "RIGHT", 6, 0)
	b:SetScript("OnClick", function(self) if self.run then pcall(self.run) end end)
	function b:Fit(k)
		local s = floor(16 * k)
		self.pin:SetSize(s, s)
		self:SetSize(math.ceil((self.label:GetStringWidth() or 60) + s + 24), floor(26 * k))
	end
	return b
end
-- the card under the next step: a title, what to do, the button
local function stepCard(parent)
	local kit, T = kitOf(), api.trail
	local f = CreateFrame("Frame", nil, parent)
	f.size = T.card(f)
	f.title = kit.text(f, "GameFontNormal", 1.05, T.C.big)
	f.title:SetJustifyH("LEFT")
	f.title:SetWordWrap(true)
	f.body = kit.text(f, "GameFontHighlight", 1.0, T.C.label)
	f.body:SetJustifyH("LEFT")
	f.body:SetWordWrap(true)
	f.button = waypointButton(f)
	function f:Set(card, width, k)
		local pad = floor(9 * k)
		self.button.run = card.onClick
		self.button:SetShown(card.onClick ~= nil)
		self.button:Fit(k)
		local bw = card.onClick and (self.button:GetWidth() or 0) + pad or 0
		local w = math.max(width - 2 * pad - bw, 60)
		self.title:ClearAllPoints()
		self.title:SetPoint("TOPLEFT", self, "TOPLEFT", pad, -pad)
		self.title:SetWidth(w)
		self.title:SetText(card.title or "")
		self.body:ClearAllPoints()
		self.body:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -3)
		self.body:SetWidth(w)
		self.body:SetText(card.text or "")
		self.button:ClearAllPoints()
		self.button:SetPoint("RIGHT", self, "RIGHT", -pad, 0)
		local h = (tonumber(self.title:GetStringHeight()) or 12) + 2 * pad
		if card.text and card.text ~= "" then h = h + 3 + (tonumber(self.body:GetStringHeight()) or 12) end
		h = math.ceil(math.max(h, floor(26 * k) + pad))
		self:SetSize(width, h)
		self.size(width, h)
		return h
	end
	return f
end

-- what a row shows, as text: the same text means nothing to lay out again
local function signature(items, width, k)
	local t = { tostring(width), tostring(k), tostring(api.fontPath and api.fontPath() or "") }
	for _, it in ipairs(items) do
		local d = it.d
		t[#t + 1] = table.concat({ it.kind, tostring(it.trail), tostring(it.state), tostring(d[1]), tostring(d[2]), tostring(d[3]),
			tostring(d.sub), tostring(d.fold), tostring(d.have), tostring(d.need), tostring(d.dots), tostring(d.below), it.card and tostring(it.card.title) .. tostring(it.card.text) or "" }, "\1")
	end
	return table.concat(t, "\2")
end

function api.guideTrailList(parent, rowsOf, o)
	local kit, T = kitOf(), api.trail
	local C = T.C
	o = o or {}
	local f = CreateFrame("Frame", nil, parent)
	local list, lines, cards = {}, {}, {}
	local opened = {}
	local lastSig, lastH, settled
	local function toggle(key)
		opened[key] = not opened[key] or nil
		if api.guideRefreshPage then api.guideRefreshPage() end
	end
	local function row(i)
		if list[i] then return list[i], false end
		local r = CreateFrame("Button", nil, f)
		r.text = kit.text(r, "GameFontHighlight", 1.08, C.label)
		r.text:SetJustifyH("LEFT")
		r.right = kit.text(r, "GameFontHighlight", 1.0, C.quiet)
		r.right:SetJustifyH("RIGHT")
		r.right:SetWordWrap(false)
		r.head = kit.text(r, "GameFontNormalLarge", 1.0, C.gold)
		r.head:SetJustifyH("LEFT")
		r.head:SetWordWrap(false)
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.9, 0.6, 0.06)
		r:SetScript("OnClick", function(self) if self.data and self.data.onClick then pcall(self.data.onClick) end end)
		r:SetScript("OnEnter", function(self) if api.guideRowTip then api.guideRowTip(self) end end)
		r:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
		list[i] = r
		return r, true
	end
	local function line(n, y1, y2, x, on)
		if y2 - y1 < 1 then return n end
		n = n + 1
		local l = lines[n]
		if not l then l = f:CreateTexture(nil, "BACKGROUND"); lines[n] = l end
		local c = on and C.done or C.line
		l:SetColorTexture(c[1], c[2], c[3], 1)
		l:ClearAllPoints()
		l:SetPoint("TOP", f, "TOPLEFT", x, -y1)
		l:SetSize(2, y2 - y1)
		l:Show()
		return n
	end
	local function goalOf(d) return type(d.have) == "number" and type(d.need) == "number" and d.need > 0 end

	-- one row; -> its height, and for a stop: its node's middle and half size
	local function place(r, it, width, k)
		local d = it.d
		local head, note = it.kind == "head", it.kind == "note"
		local goal = goalOf(d)
		local h = floor((head and (d.big and 34 or 28) or d.below and 38 or d.free and 32 or goal and 30 or 24) * k)
		local fs = head and r.head or r.text
		r.head:SetShown(head)
		r.text:SetShown(not head)
		r.right:ClearAllPoints()
		fs:ClearAllPoints()
		local left = 2
		-- the arrow of a row that folds
		if d.fold ~= nil and not r.arrow and kit.arrow then r.arrow = kit.arrow(r, false, 12) end
		if r.arrow then
			r.arrow:SetShown(d.fold ~= nil)
			r.arrow:ClearAllPoints()
			r.arrow:SetPoint("CENTER", r, "LEFT", floor(8 * k), 0)
			if r.arrow.SetRotation then pcall(r.arrow.SetRotation, r.arrow, d.fold and 0 or -math.pi / 2) end
		end
		if d.fold ~= nil then left = floor(18 * k) end
		local mid, half
		-- the stop or the round picture
		local own = d[1]
		if own ~= nil and GENERIC[own] then own = nil end
		local wants = not note and (not head and (d[1] ~= nil or it.trail) or head and own ~= nil)
		if wants and not r.node then r.node = T.node(r, 14) end
		if r.node then r.node:SetShown(wants and true or false) end
		if wants then
			local s, set
			if it.trail and not head then
				s = floor((it.state == "next" and 22 or it.state == "done" and 15 or 12) * k)
				set = { state = it.state, size = s, icon = it.state == "next" and (own or pic("Map")) or own }
				if own and it.state ~= "next" then set.size = floor(18 * k); s = set.size end
				left = floor(28 * k)
			else
				local done = it.state == "done"
				s = floor((d.free and 34 or head and 24 or done and 15 or 20) * k)
				local icon = own or (not done and d.look and pic(d.look)) or nil
				-- (no order here: no glow; what you can act on now has a gold ring)
				set = { state = done and "done" or it.state == "skip" and "skip" or "todo", size = s, icon = icon,
					color = d.ring or (head and C.gold) or (it.state == "next" and C.big) or nil }
				left = left + floor((head and 32 or 28) * k)
			end
			r.node:Set(set)
			if set.icon and r.node.pic then r.node.pic:SetAlpha(1) end
			-- (a guide's own picture stands free: no disc, no ring)
			if d.free then r.node.ring:Hide(); r.node.disc:Hide() end
			r.node:ClearAllPoints()
			r.node:SetPoint("CENTER", r, "LEFT", left - floor((head and 18 or 16) * k), 0)
			mid, half = h / 2, s / 2
		end
		-- the words
		local right = d.sub and it.state ~= "done" and not d.header and d[1] ~= ICON_BAG and d[3] ~= "unsolved" and d.sub or d[3] or ""
		right = tostring(right):gsub("next: ", "")
		if it.trail and it.state == "done" and right == "done" then right = "" end
		r.right:SetWidth(0) -- (its full width, not the one it was cut to)
		r.right:SetText(d.below or right)
		local up = (goal or d.dots) and floor(3 * k) or 0
		if note then
			r.text:SetWordWrap(true)
			r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 2, -3)
			r.text:SetWidth(math.max(width - 6, 40))
		else
			fs:SetWordWrap(false)
			r.right:SetJustifyH(d.below and "LEFT" or "RIGHT")
			if d.below then r.right:SetPoint("TOPLEFT", r, "LEFT", left, -1) else r.right:SetPoint("RIGHT", r, "RIGHT", -4, up) end
			-- (the right side takes what its words need, at most half)
			local rw = math.min(math.ceil(tonumber(r.right:GetStringWidth()) or 0) + 4, floor(width * 0.55))
			if d.below then
				-- (its words on a second line of their own)
				rw, up = 0, floor(9 * k)
				r.right:SetWidth(math.max(width - left - 4, 30))
			else
				r.right:SetWidth(math.max(rw, 1))
			end
			fs:SetWidth(math.max(width - left - rw - 14, 30))
			fs:SetPoint("LEFT", r, "LEFT", left, up)
		end
		fs:SetText((tostring(d[2] or ""):gsub("^%s+", "")))
		local c = head and (d.big and d[4] or C.gold) or note and C.label or it.state == "next" and it.trail and C.big
			or it.state == "done" and C.quiet or d[4] or C.label
		fs:SetTextColor(c[1], c[2], c[3])
		if note then h = math.max(h, math.ceil(tonumber(r.text:GetStringHeight()) or 0) + 8) end
		r:SetSize(width, h)
		-- the way to its goal: a thin bar, or dots for a chain's own line
		local dots = d.dots or (d.big and goal and d.need <= 20)
		local bar = goal and not dots
		if bar and not r.bar then r.bar = T.bar(r, 3) end
		if r.bar then r.bar:SetShown(bar and true or false) end
		if bar then
			r.bar:ClearAllPoints()
			r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", left, 2)
			r.bar:SetWidth(math.max(width - left - 4, 1))
			r.bar:Set(d.have / d.need, d.barColor)
		end
		if dots and not r.dots then r.dots = T.dots(r) end
		if r.dots then r.dots:SetShown(dots and true or false) end
		if dots then
			r.dots:ClearAllPoints()
			r.dots:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", left, 3)
			r.dots:Set(d.have, d.need, math.min(width - left - 8, d.need * floor(13 * k)))
		end
		r:EnableMouse(d.onClick ~= nil or d.tip ~= nil)
		return h, mid, half
	end

	function f:Refresh(width)
		width = math.max(floor(tonumber(width) or 0), 60)
		local k = kit.ts and kit.ts() or 1
		local rows = (type(rowsOf) == "function" and rowsOf() or rowsOf) or {}
		if #rows == 0 then rows = { { nil, o.empty or "Nothing here.", note = true } } end
		if #rows > (o.max or 160) then
			local cut = {}
			for i = 1, o.max or 160 do cut[i] = rows[i] end
			rows = cut
		end
		local items = prepare(rows, o.look, opened, toggle)
		local sig = signature(items, width, k)
		local same = sig == lastSig
		if not (same and settled) then
			settled = same -- (twice: a wrapped text's height is sure once it had its width)
			lastSig = sig
			local made = false
			for i = 1, #items do local _, new = row(i); made = made or new end
			local usedCards = 0
			for _, it in ipairs(items) do
				if it.card then
					usedCards = usedCards + 1
					if not cards[usedCards] then cards[usedCards] = stepCard(f); made = true end
				end
			end
			if made and kit.refreshFonts then kit.refreshFonts() end
			local y, n, c, bottom = 0, 0, 0, nil
			for i, it in ipairs(items) do
				local r = list[i]
				if it.kind == "head" and i > 1 then y = y + floor((it.d.split and 8 or 10) * k) end
				local h, mid, half = place(r, it, width, k)
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
				r:Show()
				if it.trail and it.kind == "row" and mid then
					if bottom and not it.start then n = line(n, bottom, y + mid - half, floor(12 * k), it.state == "done" or it.state == "next") end
					bottom = y + mid + half
				else
					bottom = nil
				end
				y = y + h
				if it.card then
					c = c + 1
					local x = it.trail and floor(28 * k) or 0
					cards[c]:ClearAllPoints()
					cards[c]:SetPoint("TOPLEFT", f, "TOPLEFT", x, -(y + 2))
					y = y + 2 + cards[c]:Set(it.card, math.max(width - x - 4, 60), k) + floor(6 * k)
					cards[c]:Show()
				end
			end
			for i = #items + 1, #list do list[i]:Hide(); list[i].data = nil end
			for i = n + 1, #lines do lines[i]:Hide() end
			for i = c + 1, #cards do cards[i]:Hide() end
			lastH = math.max(y, 1)
			self:SetSize(width, lastH)
		end
		-- the clicks and tooltips are always the newest ones
		local c = 0
		for i, it in ipairs(items) do
			local r = list[i]
			r.data = it.d
			if it.card then c = c + 1; cards[c].button.run = it.card.onClick end
			-- (3.2.10: a writ that came into your bags pulses once)
			if it.d.pulse and r.node and r.node.pic then pcall(it.d.pulse, r.node.pic); it.d.pulse = nil end
		end
		return lastH
	end
	f.ftpRows = list -- (tests)
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- The parts of the pages
---------------------------------------------------------------------------------------------------------------------
-- one big number, two short lines beside it, a bar under it
local function bigHead(parent)
	local kit, T = kitOf(), api.trail
	local C = T.C
	local f = CreateFrame("Frame", nil, parent)
	f.num = kit.text(f, "GameFontNormalLarge", 2.1, C.big)
	f.num:SetPoint("TOPLEFT", 2, 0)
	f.one = kit.text(f, "GameFontHighlight", 1.1, C.label)
	f.two = kit.text(f, "GameFontHighlight", 1.1, C.head)
	for _, fs in ipairs({ f.one, f.two }) do fs:SetJustifyH("LEFT"); fs:SetWordWrap(false) end
	f.bar = T.bar(f, 4)
	-- share: nil for no bar
	function f:Set(num, one, two, share, width)
		local k = kit.ts and kit.ts() or 1
		local h = floor(38 * k)
		self.num:SetText(tostring(num))
		self.one:SetText(one or "")
		self.two:SetText(two or "")
		local x = math.ceil(tonumber(self.num:GetStringWidth()) or 30) + floor(12 * k)
		local w = math.max(width - x - 4, 30)
		self.one:ClearAllPoints(); self.two:ClearAllPoints()
		if two and two ~= "" then
			self.one:SetPoint("BOTTOMLEFT", self, "TOPLEFT", x, -h / 2 + 1)
			self.two:SetPoint("TOPLEFT", self, "TOPLEFT", x, -h / 2 - 1)
		else
			self.one:SetPoint("LEFT", self, "TOPLEFT", x, -h / 2)
		end
		self.one:SetWidth(w); self.two:SetWidth(w)
		self.bar:SetShown(share ~= nil)
		if share then
			self.bar:ClearAllPoints()
			self.bar:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -h - 2)
			self.bar:SetWidth(math.max(width - 6, 1))
			self.bar:Set(share)
			h = h + 8
		end
		self:SetSize(width, h)
		return h
	end
	return f
end

-- the books' line to the rewards: a stop at 10, 20, 25 and 35 books, and where you are
local function milestones(parent)
	local kit, T = kitOf(), api.trail
	local C = T.C
	local f = CreateFrame("Frame", nil, parent)
	f.back = f:CreateTexture(nil, "BACKGROUND", nil, 0)
	f.fill = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	f.back:SetColorTexture(C.todo[1], C.todo[2], C.todo[3], 1)
	f.fill:SetColorTexture(C.done[1], C.done[2], C.done[3], 1)
	f.stops = {}
	f.me = T.node(f, 10)
	f.me.disc:SetVertexColor(C.next[1], C.next[2], C.next[3], 1)
	function f:Set(state, width)
		local k = kit.ts and kit.ts() or 1
		local size, y = floor(20 * k), floor(16 * k)
		local last = state.steps[#state.steps]
		local most = last and last.need or 1
		local len = math.max(width - size - 4, 10)
		local x0 = 2
		local function at(n) return x0 + len * math.min(n / most, 1) end
		self.back:ClearAllPoints(); self.back:SetPoint("LEFT", self, "TOPLEFT", x0, -y); self.back:SetSize(len, 2)
		local mine = at(state.done)
		self.fill:ClearAllPoints(); self.fill:SetPoint("LEFT", self, "TOPLEFT", x0, -y)
		self.fill:SetSize(math.max(mine - x0, 0.01), 3)
		self.fill:SetShown(state.done > 0)
		local onStop = false
		for i, s in ipairs(state.steps) do
			local b = self.stops[i]
			if not b then
				b = T.node(self, size)
				b.count = kit.text(self, "GameFontNormal", 1.1, C.head)
				b.count:SetPoint("TOP", b, "BOTTOM", 0, -2)
				b.level = kit.text(self, "GameFontHighlightSmall", 1.0, C.quiet)
				b.level:SetPoint("TOP", b.count, "BOTTOM", 0, -1)
				self.stops[i] = b
			end
			local ready = not s.done and state.done >= s.need
			-- (enough books, the reward not taken yet: that is the next stop)
			b:Set({ state = s.done and "done" or ready and "next" or "todo", size = size, icon = not s.done and (ready or s == state.next) and pic("Gift") or nil,
				color = s == state.next and C.big or nil })
			b:ClearAllPoints()
			b:SetPoint("CENTER", self, "TOPLEFT", at(s.need), -y)
			b.count:SetText(tostring(s.need))
			b.level:SetText(s == state.next and s.level and ("level " .. s.level) or "")
			if math.abs(at(s.need) - mine) < size * 0.7 then onStop = true end
		end
		self.me:Set({ state = "next", size = floor(10 * k) })
		self.me:ClearAllPoints()
		self.me:SetPoint("CENTER", self, "TOPLEFT", mine, -y)
		self.me:SetShown(not onStop and state.done > 0)
		local h = floor(54 * k)
		self:SetSize(width, h)
		return h
	end
	return f
end
local function booksText(state)
	local n = state.next
	if not n then return "books turned in", "Every library reward is yours" end
	local left = n.need - state.done
	if left <= 0 then return "books turned in. Your reward is ready:", n.name end
	return ("books turned in. %d more for"):format(left), n.name
end

-- a trail that fits: at most max stops. The done part is one stop, then the next step, some more, and the goal
local function fit(steps, max)
	local main, at = {}, nil
	for i, s in ipairs(steps) do
		if not s.optional then
			main[#main + 1] = s
			s.number = #main
			if s.state == "next" and not at then at = #main end
		end
	end
	if #main <= max then return main end
	max = math.max(max, 4)
	local out, done = {}, 0
	local last = main[#main]
	at = at or #main
	for i = 1, at - 1 do if main[i].state == "done" then done = done + 1 end end
	if at == 2 then out[1] = main[1]
	elseif at > 2 then out[1] = { state = "done", name = ("%d steps done"):format(done), fold = true } end
	if at < #main then
		out[#out + 1] = main[at]
		local between = #main - at - 1
		local room = max - #out - 1
		if between <= room then
			for i = at + 1, #main - 1 do out[#out + 1] = main[i] end
		else
			for i = at + 1, at + room - 1 do out[#out + 1] = main[i] end
			if room > 0 then out[#out + 1] = { state = "todo", name = ("%d more steps"):format(between - math.max(room - 1, 0)), more = true } end
		end
	end
	out[#out + 1] = last
	return out
end
api.guideTrailFit = fit -- (tests)

-- the big trail on "Carry on": the secret you are on
local HERO_ART = { alcaz = "TheAlcazPrison", banner = "ScarletMonasteryLibrary", symbols = "BlackrockDepths", quelshalla = "BarrowDeepsRaid",
	dawn = "DireMaulNorth", taldramir = "MountHyjal" }
local function hero(parent)
	local kit, T = kitOf(), api.trail
	local C = T.C
	local f = CreateFrame("Frame", nil, parent)
	f.art = T.picture(f)
	f.art:SetPoint("TOPLEFT")
	pcall(f.art.SetFrameLevel, f.art, f:GetFrameLevel()) -- (under the words, which are this frame's own)
	f.rule = f:CreateTexture(nil, "BORDER")
	f.rule:SetColorTexture(0.541, 0.416, 0.184, 1)
	f.rule:SetPoint("BOTTOMLEFT")
	f.rule:SetPoint("BOTTOMRIGHT")
	f.rule:SetHeight(1)
	f.name = kit.text(f, "GameFontNormalLarge", 1.5, C.head)
	f.name:SetJustifyH("LEFT")
	f.name:SetWordWrap(false)
	f.about = kit.text(f, "GameFontHighlight", 1.05, C.label)
	f.about:SetJustifyH("LEFT")
	f.about:SetWordWrap(true)
	f.num = kit.text(f, "GameFontNormalLarge", 2.4, C.big)
	f.of = kit.text(f, "GameFontNormalLarge", 1.05, C.head)
	f.of:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -20)
	f.num:SetPoint("BOTTOMRIGHT", f.of, "BOTTOMLEFT", -5, -4)
	f.trail = T.row(f)
	f.labels = {}
	f.card = stepCard(f)
	f.more = kit.text(f, "GameFontHighlight", 1.0, C.quiet)
	f.more:SetJustifyH("LEFT")
	f.more:SetWordWrap(false)
	local key, settled, lastH
	function f:Set(e, width)
		local k = kit.ts and kit.ts() or 1
		local states = {}
		for i, s in ipairs(e.steps) do states[i] = s.state .. tostring(s.place) end
		local sig = table.concat({ e.id, width, k, tostring(api.fontPath and api.fontPath() or ""), table.concat(states, ",") }, "|")
		self.card.button.run = e.card and e.card.onClick
		if sig == key and settled then return lastH end
		settled, key = sig == key, sig
		local pad = floor(14 * k)
		local labelW = floor(96 * k)
		local stops = fit(e.steps, math.max(math.floor((width - pad) / labelW), 4))
		labelW = math.min((width - pad) / math.max(#stops, 1), floor(150 * k))
		-- the top: name, what it is, how far
		self.num:SetText(tostring(e.have))
		self.of:SetText(("of %d steps"):format(e.need))
		local numW = (tonumber(self.num:GetStringWidth()) or 20) + (tonumber(self.of:GetStringWidth()) or 60) + 30
		self.name:SetText(e.name)
		self.name:ClearAllPoints()
		self.name:SetPoint("TOPLEFT", self, "TOPLEFT", pad, -pad)
		self.name:SetWidth(math.max(width - pad - numW, 60))
		self.about:SetText(e.about or "")
		self.about:ClearAllPoints()
		self.about:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -3)
		self.about:SetWidth(math.max(width - pad - numW, 60))
		local y = pad + (tonumber(self.name:GetStringHeight()) or 20) + 3 + (tonumber(self.about:GetStringHeight()) or 12)
		y = math.max(y, floor(48 * k)) + floor(12 * k)
		-- the trail
		local size, nextSize = floor(26 * k), floor(42 * k)
		local list = {}
		for i, s in ipairs(stops) do
			local goal = i == #stops
			local icon = s.state == "next" and (goal and e.icon or pic("Map")) or (goal and s.state ~= "done" and e.icon) or nil
			list[i] = { state = s.state, icon = icon, text = s.state ~= "done" and (s.more and "..." or tostring(s.number or "")) or nil,
				color = goal and s.state == "todo" and C.big or nil, size = goal and s.state == "todo" and floor(32 * k) or nil }
		end
		local length = nextSize + (#stops - 1) * labelW
		self.trail:Set(list, length, { size = size, nextSize = nextSize, thick = 3 })
		self.trail:ClearAllPoints()
		self.trail:SetPoint("TOP", self, "TOP", 0, -y)
		for i = 1, #stops do if self.trail.nodes[i].pic and list[i].icon then self.trail.nodes[i].pic:SetAlpha(1) end end
		y = y + nextSize + 4
		local deep = 0
		for i, s in ipairs(stops) do
			local l = self.labels[i]
			if not l then
				l = { name = kit.text(f, "GameFontHighlight", 1.0, C.label), place = kit.text(f, "GameFontHighlightSmall", 1.0, C.quiet) }
				l.name:SetWordWrap(true)
				if l.name.SetMaxLines then pcall(l.name.SetMaxLines, l.name, 2) end
				l.place:SetWordWrap(true)
				if l.place.SetMaxLines then pcall(l.place.SetMaxLines, l.place, 2) end
				self.labels[i] = l
				self.newText = true
			end
			local w = math.max(labelW - 6, 30)
			local c = s.state == "next" and C.big or C.label
			l.name:SetTextColor(c[1], c[2], c[3])
			l.name:SetText(s.name); l.place:SetText(s.place or "")
			l.name:SetWidth(w); l.place:SetWidth(w)
			l.name:ClearAllPoints(); l.place:ClearAllPoints()
			l.name:SetPoint("TOP", self.trail, "LEFT", nextSize / 2 + (i - 1) * (#stops > 1 and labelW or 0), -nextSize / 2 - 4)
			l.place:SetPoint("TOP", l.name, "BOTTOM", 0, -1)
			l.name:Show(); l.place:Show()
			local h = (tonumber(l.name:GetStringHeight()) or 12) + (s.place and 1 + (tonumber(l.place:GetStringHeight()) or 10) or 0)
			if h > deep then deep = h end
		end
		for i = #stops + 1, #self.labels do self.labels[i].name:Hide(); self.labels[i].place:Hide() end
		if self.newText then self.newText = nil; settled = false; if kit.refreshFonts then kit.refreshFonts() end end
		y = y + deep + floor(12 * k)
		-- what to do at the next stop
		self.card:SetShown(e.card ~= nil)
		if e.card then
			self.card:ClearAllPoints()
			self.card:SetPoint("TOPLEFT", self, "TOPLEFT", pad, -y)
			y = y + self.card:Set(e.card, width - 2 * pad, k) + floor(8 * k)
		end
		local optional = {}
		for _, s in ipairs(e.steps) do if s.optional and s.state ~= "done" then optional[#optional + 1] = s.name end end
		self.more:SetShown(#optional > 0)
		if #optional > 0 then
			self.more:SetText("Optional: " .. table.concat(optional, ", "))
			self.more:ClearAllPoints()
			self.more:SetPoint("TOPLEFT", self, "TOPLEFT", pad, -y)
			self.more:SetWidth(width - 2 * pad)
			y = y + (tonumber(self.more:GetStringHeight()) or 12) + floor(8 * k)
		end
		lastH = math.ceil(y + 4)
		self:SetSize(width, lastH)
		self.art:SetSize(width, lastH)
		-- the place's own picture where there is one, else one of ours
		if not self.art:SetPlace(HERO_ART[e.id]) then self.art:Set(TEX .. "Dungeons\\BlackmawHold") end
		return lastH
	end
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- "Carry on": what each guide is at
---------------------------------------------------------------------------------------------------------------------
local function openPage(key) return function() if api.openConfigTab then api.openConfigTab(key) end end end
local function secrets() return api.guideSecretList and api.guideSecretList() or {} end
local picked -- the secret you clicked: it is the big trail
-- the secret to go on with: the one you picked, else the one you are furthest in, else the first one you can start
local function currentSecret(list)
	local best, share
	for _, e in ipairs(list) do
		if not e.found and e.next then
			if e.id == picked then return e end
			-- (not solved yet, or no order: only when there is nothing else)
			local s = (e.unsolved or e.unordered) and -1 or e.need > 0 and e.have / e.need or 0
			if not share or s > share then best, share = e, s end
		end
	end
	return best
end
api.guideCurrentSecret = currentSecret -- (tests)
local function questDone(id) return api.guideQuestDone and api.guideQuestDone(id) or false end
-- the raids' attunements of your faction: { { name, have, need, quests } }, and all their steps together
local function attunements()
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local out, have, need = {}, 0, 0
	for _, a in ipairs(api.chainsAttunements or {}) do
		local live = not a.phase or not api.contentLive or api.contentLive(a.phase)
		if live and (not a.faction or a.faction == faction) then
			local x = { name = a.name, have = 0, need = a.any and 1 or #a.quests, quests = a.quests }
			for _, id in ipairs(a.any or a.quests) do if questDone(id) then x.have = x.have + 1 end end
			x.have = math.min(x.have, x.need)
			out[#out + 1] = x
			have, need = have + x.have, need + x.need
		end
	end
	return out, have, need
end
local function currentAttunement(list)
	local best, share
	for _, a in ipairs(list) do
		if a.quests and a.have < a.need then
			local s = a.have / a.need
			if not share or s > share then best, share = a, s end
		end
	end
	return best
end

-- each guide, with how much of it is done
local function guideRows()
	local rows = {}
	local function add(icon, name, page, have, need)
		if need and need <= 0 then return end
		rows[#rows + 1] = { pic(icon), name, need and ("%d / %d"):format(have, need) or "open", have = need and have or nil, need = need, free = true,
			onClick = openPage(page), clickHint = "Click: open this guide", tip = {} }
	end
	if api.guideLegacyData then local d = api.guideLegacyData(); add("StarBig", "Legacy Challenges", "legacy", d.done, d.total) end
	if api.guideBookState then local b = api.guideBookState(); add("Book", "Library books", "books", b.done, b.total + b.total60) end
	if api.guideWritCount then local d, t = api.guideWritCount(); add("Letter", "Craftsman's Writs", "writs", d, t) end
	if api.guideSecretsCount then local d, t = api.guideSecretsCount(); add("Question", "Secrets", "secrets", d, t) end
	local _, have, need = attunements()
	add("Key", "Attunements", "attunements", have, need)
	-- (these read Questie's quests: a number only when Chains.lua has it already)
	if api.chainsClassCount then local d, t = api.chainsClassCount(); add("Swords", "Class quests", "classquests", d, t) else add("Swords", "Class quests", "classquests") end
	if api.chainsProfCount then local d, t = api.chainsProfCount(); add("Anvil", "Profession quests", "profquests", d, t) else add("Anvil", "Profession quests", "profquests") end
	return rows
end
local function bookOpenRows()
	local rows, bags, open = {}, {}, {}
	for _, r in ipairs(api.guideBookRows and api.guideBookRows() or {}) do
		if r.look == "Book" and r[1] ~= ICON_DONE then
			if r.bag then bags[#bags + 1] = r else open[#open + 1] = r end
		end
	end
	for _, l in ipairs({ bags, open }) do for _, r in ipairs(l) do if #rows < 3 then rows[#rows + 1] = r end end end
	return rows
end
local function attunementTrail()
	local a = currentAttunement((attunements()))
	if not a then return {} end
	local steps, nextFound = {}, false
	for _, id in ipairs(a.quests) do
		local s = { id = id, state = questDone(id) and "done" or "todo" }
		if s.state == "todo" and not nextFound then s.state, nextFound = "next", true end
		steps[#steps + 1] = s
	end
	local rows = { { nil, a.name, ("%d of %d"):format(a.have, a.need), header = true, trail = true,
		onClick = openPage("attunements"), clickHint = "Click: open this guide", tip = {} } }
	for _, s in ipairs(fit(steps, 6)) do
		if s.id then
			local q = api.dungeonQuestInfo and api.dungeonQuestInfo(s.id) or { name = "Quest " .. s.id }
			local go = s.state ~= "done" and q.map and api.guideWaypoint and function() api.guideWaypoint(q.map, q.x, q.y, q.giver or q.name) end or nil
			local where = q.giver and (q.giver .. (q.zone and (", " .. q.zone) or "")) or nil
			rows[#rows + 1] = { nil, q.name, q.inLog and "in your log" or "", state = s.state, onClick = go, tip = where and { "Starts at: " .. where } or nil,
				card = s.state == "next" and where and { title = where, onClick = go } or nil }
		else
			rows[#rows + 1] = { nil, s.name, "", state = s.state }
		end
	end
	return rows
end
local function secretRows()
	local list = secrets()
	local now, found = currentSecret(list), api.guideSecretsCount and api.guideSecretsCount() or 0
	local rows = { { nil, "Secrets", ("%d found"):format(found), header = true, onClick = openPage("secrets"),
		clickHint = "Click: open this guide", tip = {} } }
	local open = {}
	for _, e in ipairs(list) do if not e.found and e ~= now then open[#open + 1] = e end end
	table.sort(open, function(a, b)
		local x, y = a.need > 0 and a.have / a.need or 0, b.need > 0 and b.have / b.need or 0
		if x ~= y then return x > y end
		return a.name < b.name
	end)
	for i = 1, math.min(#open, 4) do
		local e = open[i]
		rows[#rows + 1] = { e.icon, e.name, ("%d / %d"):format(e.have, e.need), have = e.have, need = e.need, dots = true,
			tip = { e.about }, clickHint = e.next and "Click: show its trail above" or nil, onClick = e.next and function()
				picked = e.id
				if api.guideRefreshPage then api.guideRefreshPage() end
			end or nil }
	end
	if #open == 0 and not now then rows[2] = { ICON_DONE, "Every secret is found." } end
	return rows
end
-- Legacy Challenges that miss only a little
local function almostRows()
	local list = {}
	for _, cat in ipairs(api.guideLegacyData and api.guideLegacyData().categories or {}) do
		for _, a in ipairs(cat.list) do
			if not a.done and a.need > 0 and a.have > 0 and #a.blocked == 0 and #a.needs == 0 then list[#list + 1] = a end
		end
	end
	if #list == 0 then return {} end
	table.sort(list, function(a, b)
		local x, y = a.have / a.need, b.have / b.need
		if x ~= y then return x > y end
		return tostring(a.name) < tostring(b.name)
	end)
	local rows = { { nil, "Almost done", "Legacy", header = true, onClick = openPage("legacy"), clickHint = "Click: open this guide", tip = {} } }
	for i = 1, math.min(#list, 3) do
		local a = list[i]
		local tracked = api.legacyIsTracked and api.legacyIsTracked(a.id)
		local tip = { a.desc and a.desc ~= "" and a.desc or nil }
		if #a.open > 0 then
			tip[#tip + 1] = "Still to do:"
			for j = 1, math.min(#a.open, 15) do tip[#tip + 1] = "  " .. a.open[j] end
		end
		rows[#rows + 1] = { nil, a.name, (tracked and "|cff8fc0f0tracked|r  " or "") .. ("%d / %d"):format(a.have, a.need), have = a.have, need = a.need,
			barColor = api.trail and api.trail.C.big, tip = tip, clickHint = tracked and "Click: stop tracking" or "Click: track in the tracker",
			onClick = api.legacySetTracked and function()
				api.legacySetTracked(a.id, not api.legacyIsTracked(a.id))
				if api.guideRefreshPage then api.guideRefreshPage() end
			end or nil }
	end
	return rows
end
local function faireRows()
	if not api.faireWhen then return {} end
	local ok, open, when = pcall(api.faireWhen)
	if not ok or type(when) ~= "string" then return {} end
	return { { pic("BannerBlue"), "Darkmoon Faire", nil, free = true, below = when, state = open and "next" or "todo" } }
end
-- the same page as plain rows (when the drawing is not there)
function api.guideCarryRows()
	local rows = { { nil, "Your guides", nil, header = true } }
	for _, r in ipairs(guideRows()) do rows[#rows + 1] = r end
	local e = currentSecret(secrets())
	if e then
		rows[#rows + 1] = { nil, e.name, ("%d of %d steps"):format(e.have, e.need), header = true }
		for _, s in ipairs(e.steps) do
			if s.state == "next" then
				rows[#rows + 1] = { ICON_LOG, s.name, s.place or "", onClick = s.onClick, tip = s.tip and { s.tip } or nil }
			end
		end
	end
	for _, make in ipairs({ attunementTrail, bookOpenRows, secretRows, almostRows, faireRows }) do
		for _, r in ipairs(make()) do rows[#rows + 1] = r end
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- The pages
---------------------------------------------------------------------------------------------------------------------
-- a block of a page: a list that hides when it has nothing to say
local function listBlock(parent, rows, look)
	local got
	local l = api.guideTrailList(parent, function() return got end, { look = look, max = 60 })
	return { frame = l, layout = function(w)
		got = rows()
		if not got or #got == 0 then l:Hide() return nil end
		l:Show()
		return l:Refresh(w)
	end }
end
local function booksBlock(parent)
	local f = CreateFrame("Frame", nil, parent)
	local title = api.guideTrailList(f, { { nil, "Library books", nil, header = true, onClick = openPage("books"), clickHint = "Click: open this guide", tip = {} } })
	local head, line = bigHead(f), milestones(f)
	local l = listBlock(f, bookOpenRows)
	return { frame = f, layout = function(w)
		local k = kitOf().ts and kitOf().ts() or 1
		local state = api.guideBookState()
		title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
		local y = title:Refresh(w) + 4
		local one, two = booksText(state)
		head:ClearAllPoints(); head:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
		y = y + head:Set(state.done, one, two, nil, w) + 4
		line:ClearAllPoints(); line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
		y = y + line:Set(state, w) + floor(4 * k)
		l.frame:ClearAllPoints(); l.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
		y = y + (l.layout(w) or 0)
		f:SetSize(w, y)
		return y
	end }
end

local WIDE, NARROW = 820, 430 -- (content widths: the list of guides on the left; one column)
local function carryOn(parent)
	local kit = kitOf()
	local f = CreateFrame("Frame", nil, parent)
	local top = hero(f)
	local half = 1
	-- (narrow windows show the guides in two columns: two lists)
	local function part(n) return function()
		local all, out = guideRows(), {}
		local cut = half == 1 and #all or math.ceil(#all / 2)
		for i, r in ipairs(all) do if (n == 1) == (i <= cut) then out[#out + 1] = r end end
		return out
	end end
	local guides = { listBlock(f, part(1)), listBlock(f, part(2)) }
	local blocks = { booksBlock(f), listBlock(f, attunementTrail, { trail = true }), listBlock(f, secretRows), listBlock(f, almostRows) }
	local faire = listBlock(f, faireRows)
	local rule = f:CreateTexture(nil, "BORDER")
	rule:SetColorTexture(0.231, 0.192, 0.157, 1)
	local function put(b, x, y, w)
		local h = b.layout(w)
		if not h then return 0 end
		b.frame:ClearAllPoints()
		b.frame:SetPoint("TOPLEFT", f, "TOPLEFT", x, -y)
		return h
	end
	function f:Refresh(width)
		width = math.max(floor(tonumber(width) or 0), 200)
		local k = kit.ts and kit.ts() or 1
		local gap = floor(20 * k)
		local wide = width >= WIDE * k
		local side = wide and floor(220 * k) or 0
		local x, y = wide and side + gap or 0, 0
		local right = width - x
		local e = currentSecret(secrets())
		top:SetShown(e ~= nil)
		if e then
			local h = top:Set(e, right)
			top:ClearAllPoints()
			top:SetPoint("TOPLEFT", f, "TOPLEFT", x, 0)
			y = h + gap
		end
		local sideH = 0
		rule:SetShown(wide)
		if wide then
			half = 1
			sideH = put(guides[1], 0, 0, side)
			guides[2].frame:Hide()
			sideH = sideH + gap + put(faire, 0, sideH + gap, side)
		else
			half = width >= NARROW * k and 2 or 1
			local w = half == 2 and floor((width - gap) / 2) or width
			local h = put(guides[1], 0, y, w)
			if half == 2 then h = math.max(h, put(guides[2], w + gap, y, w)) else guides[2].frame:Hide() end
			y = y + h + gap
		end
		-- the rest: each block under the shortest column
		local cols = wide and 3 or width >= NARROW * k and 2 or 1
		local cw = floor((right - gap * (cols - 1)) / cols)
		local deep = {}
		for i = 1, cols do deep[i] = y end
		local list = { blocks[1], blocks[2], blocks[3], blocks[4] }
		if not wide then list[5] = faire end
		for _, b in ipairs(list) do
			local at = 1
			for i = 2, cols do if deep[i] < deep[at] then at = i end end
			local h = put(b, x + (at - 1) * (cw + gap), deep[at], cw)
			if h > 0 then deep[at] = deep[at] + h + gap end
		end
		local all = sideH
		for i = 1, cols do all = math.max(all, deep[i] - gap) end
		if wide then
			rule:ClearAllPoints()
			rule:SetPoint("TOPLEFT", f, "TOPLEFT", side + gap / 2, 0)
			rule:SetSize(1, math.max(all, 1))
		end
		self:SetSize(width, math.max(all, 1))
		return math.max(all, 1)
	end
	return f
end

-- a page that is one list, with a big number on top. head() -> number, line, second line, share
local function listPage(rows, look, max, head, extra)
	return function(parent)
		assert(api.trail and kitOf() and type(rows()) == "function") -- (else the page's plain rows)
		local kit = kitOf()
		local f = CreateFrame("Frame", nil, parent)
		local top = head and bigHead(f)
		local more = extra and extra(f)
		local list = api.guideTrailList(f, function() return rows()() end, { look = look, max = max })
		function f:Refresh(width)
			local k = kit.ts and kit.ts() or 1
			width = math.max(floor(tonumber(width) or 0), 60)
			local y = 0
			if top then
				local a, b, c, share = head()
				top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
				y = top:Set(a, b, c, share, width) + floor(8 * k)
			end
			if more then
				more:ClearAllPoints()
				more:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
				y = y + more:Set(api.guideBookState(), math.min(width, floor(560 * k))) + floor(8 * k)
			end
			list:ClearAllPoints()
			list:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
			y = y + list:Refresh(width)
			self:SetSize(width, y)
			return y
		end
		if kit.refreshFonts then kit.refreshFonts() end
		return f
	end
end
local function share(a, b) return b > 0 and a / b or 0 end

api.pageDrawers = api.pageDrawers or {}
local D = api.pageDrawers
D.carryon = function(parent)
	assert(api.trail and kitOf())
	local f = carryOn(parent)
	if kitOf().refreshFonts then kitOf().refreshFonts() end -- (the player's font and text size, before anything is measured)
	return f
end
D.legacy = listPage(function() return api.guideLegacyRows end, nil, 160, function()
	local d = api.guideLegacyData()
	return d.done, ("of %d Legacy Challenges done"):format(d.total), nil, share(d.done, d.total)
end)
D.books = listPage(function() return api.guideBookRows end, nil, 60, function()
	local s = api.guideBookState()
	local one, two = booksText(s)
	return s.done, one, two
end, milestones)
D.writs = listPage(function() return api.guideWritRows end, nil, 160, function()
	local d, t, bag = api.guideWritCount()
	return d, ("of %d writs done"):format(t), bag and ("In your bags: " .. tostring(bag[3])) or nil, share(d, t)
end)
D.secrets = listPage(function() return api.guideSecretRows end, { cards = true }, 120)
D.attunements = listPage(function() return api.chainsAttunementRows end, { trail = true, cards = true }, 60)
D.dungeonquests = listPage(function() return api.chainsDungeonQuestRows end, nil, 400)
