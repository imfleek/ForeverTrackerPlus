-- ForeverTrackerPlus: our own tracker, phase 5 (OWN_TRACKER_PLAN.md): the Professions section (tracked recipes).
--
-- Blizzard's tracker is invisible with our own tracker, so its Professions section is too (user: "I don't see the
-- professions/tracked recipes"). This file reads the tracked recipes and their reagents; Frame.lua draws them under
-- the quests, with a "Professions" header as on Blizzard's tracker.
--
--   data      C_TradeSkillUI.GetRecipesTracked (recipes and recrafts) and GetRecipeSchematic: the recipe's name and
--             its basic reagents (each slot: the count you have of all its items, the count it needs).
--   clicks    left: open the recipe in its profession window. Shift+left: stop tracking it (as on Blizzard's tracker).
--             Right: a menu with both. Hover a reagent: its item tooltip.
--
-- RULE (tests/own_tracker_rules_test.lua): nothing here touches Blizzard's tracker; reads only.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

---------------------------------------------------------------------------------------------------------------------
-- The Trail look of the tracker's sections (3.3.4, the user picked the concept art): small shared helpers for this file,
-- Legacy.lua, Battleground.lua and Reputation.lua. A section draws itself:
--   api.sectionDrawers[block key] = function(host, width, top, entries) -> height, note, title
-- Frame.lua calls it with the block's entries: host = the block, top = the room its header takes; note = the small text
-- at the header's right, title = the header's name (nil: its own). It is called with nothing when the block is folded
-- or empty. No answer (or an error): Frame.lua draws the plain rows as before.
-- K.pool(frame): pictures and texts used again on each draw; K.ring: a round picture with a ring that fills
local K = {}
api.sectionKit = K
api.sectionDrawers = api.sectionDrawers or {}
K.PAD = 6 -- the plain rows' left edge
K.ICONS = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Icons\\"
K.TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local FALLBACK_FONT = "Fonts\\FRIZQT__.TTF"
function K.font(kind, scale)
	local file, size, flags
	if api.ownFontSpec then file, size, flags = api.ownFontSpec(kind) end
	return file or STANDARD_TEXT_FONT or FALLBACK_FONT, (tonumber(size) or 12) * (scale or 1), flags or ""
end
-- every length follows the text size (12: the size they were drawn for)
function K.unit() local _, size = K.font("line"); return size / 12 end
local function textWidth(fs)
	local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
	return tonumber(w) or 0
end
K.textWidth = textWidth
-- the text in its size; too wide for max: smaller, at most a third, and only then cut. Answers its width
function K.fit(fs, kind, scale, text, max)
	local file, size, flags = K.font(kind, scale)
	fs:SetWordWrap(false)
	fs:SetWidth(0)
	pcall(fs.SetFont, fs, file, size, flags)
	fs:SetText(text)
	local w = textWidth(fs)
	if max and w > max then
		pcall(fs.SetFont, fs, file, size * math.max(max / w * 0.98, 0.67), flags)
		w = textWidth(fs)
		if w > max then w = max; fs:SetWidth(max) end
	end
	return w
end
function K.color(fs, c) fs:SetTextColor(c[1], c[2], c[3], 1) end
function K.newText(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	pcall(fs.SetFont, fs, K.font("line")) -- (a text needs a font before it is set)
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 1)
	return fs
end
-- a round picture, its ring, a ring that fills over it, a glow behind it and a text in its middle
function K.ring(parent)
	local T = api.trail
	local f = T.icon(parent, 30)
	f.glow = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	f.glow:SetTexture(K.TEX .. "TrailGlow")
	f.glow:SetPoint("CENTER")
	f.arc = T.arc(f, 30)
	f.arc:SetPoint("CENTER")
	f.text = K.newText(f.arc)
	f.text:SetPoint("CENTER")
	-- o: size, icon, ring (its colour), share and color (the part that is filled), glow (a colour), alpha (the picture)
	function f:Look(o)
		self:SetSize(o.size, o.size)
		self.arc:SetSize(o.size, o.size)
		T.iconSet(self, o.icon, o.ring or T.C.line)
		self.pic:SetAlpha(o.alpha or 1)
		self.arc:SetShown(o.share ~= nil)
		if o.share then self.arc:Set(o.share, o.color) end
		self:Glow(o.glow)
	end
	function f:Glow(c)
		self.glow:SetShown(c and true or false)
		if not c then return end
		local s = (self:GetWidth() or 30) * 1.45
		self.glow:SetSize(s, s)
		self.glow:SetVertexColor(c[1], c[2], c[3], 0.8)
	end
	return f
end
function K.pool(frame)
	local p = { frame = frame, kinds = {} }
	function p:reset() for _, k in pairs(self.kinds) do k.used = 0 end end
	function p:take(kind, make)
		local k = self.kinds[kind]
		if not k then k = { used = 0 }; self.kinds[kind] = k end
		k.used = k.used + 1
		local o = k[k.used]
		if not o then o = make(self.frame); k[k.used] = o end
		o:ClearAllPoints()
		o:Show()
		return o
	end
	function p:done() for _, k in pairs(self.kinds) do for i = k.used + 1, #k do k[i]:Hide() end end end
	-- a text (at x, y from the top left when given); answers it and its width
	function p:text(kind, scale, text, color, max, x, y)
		local fs = self:take("text", K.newText)
		fs:SetJustifyH("LEFT")
		local w = K.fit(fs, kind, scale, text, max)
		K.color(fs, color)
		if x then fs:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y) end
		return fs, w
	end
	function p:rect(x, y, w, h, c, a, layer)
		local t = self:take(layer or "rect", function(f) return f:CreateTexture(nil, layer or "ARTWORK") end)
		t:SetColorTexture(c[1], c[2], c[3], a or 1)
		t:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
		t:SetSize(math.max(w, 0.01), h)
		return t
	end
	function p:picture(file, size, x, y)
		local t = self:take("picture", function(f) return f:CreateTexture(nil, "ARTWORK") end)
		t:SetTexture(file)
		t:SetSize(size, size)
		t:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
		return t
	end
	function p:ring(size, x, y)
		local r = self:take("ring", K.ring)
		r:SetSize(size, size)
		if x then r:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y) end
		return r
	end
	-- an empty frame over a part of the section: a click button takes its place
	function p:area(x, y, w, h)
		local f = self:take("area", function(par) return CreateFrame("Frame", nil, par) end)
		f:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
		f:SetSize(math.max(w, 1), math.max(h, 1))
		return f
	end
	return p
end
-- a section's own frame in its block, across its width
function K.view(host)
	local v = CreateFrame("Frame", nil, host)
	v.pool = K.pool(v)
	function v:Place(parent, w, top)
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
		self:SetWidth(w)
		self:Show()
		self.pool:reset()
	end
	return v
end
-- a name that wraps (when the player lets lines wrap), at x, y; answers its height
function K.name(p, text, color, max, x, y, scale)
	local fs, w = p:text("title", scale or 1, text, color, nil, x, y)
	local _, size = K.font("title", scale or 1)
	if w > max then
		if (ns.db or {}).wordWrap ~= false then
			fs:SetWordWrap(true)
			fs:SetWidth(max)
			return math.max(tonumber(fs:GetStringHeight()) or 0, size), fs
		end
		K.fit(fs, "title", scale or 1, text, max)
	end
	return size, fs
end
-- items { w =, h =, place = fn(x, y) } side by side, on the next line when there is no room; answers the new y
function K.flow(items, x, y, width, gapX, gapY)
	local cx, high = 0, 0
	for _, it in ipairs(items) do
		if cx > 0 and cx + it.w > width then y = y + high + gapY; cx, high = 0, 0 end
		it.place(x + cx, y)
		cx = cx + it.w + gapX
		if it.h > high then high = it.h end
	end
	return y + high
end
function K.number(n)
	n = math.floor((tonumber(n) or 0) + 0.5)
	return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

local function itemName(id)
	local name
	if C_Item and C_Item.GetItemNameByID then
		local ok, n = pcall(C_Item.GetItemNameByID, id)
		if ok then name = n end
	end
	if not name and GetItemInfo then
		local ok, n = pcall(GetItemInfo, id)
		if ok then name = n end
	end
	if C_Item and C_Item.RequestLoadItemDataByID and not name then pcall(C_Item.RequestLoadItemDataByID, id) end
	return name
end

-- what you carry, with the reagent bank (as Blizzard's tracker counts it)
local function itemCount(id)
	if ItemUtil and ItemUtil.GetCraftingReagentCount then
		local ok, n = pcall(ItemUtil.GetCraftingReagentCount, id)
		if ok and type(n) == "number" then return n end
	end
	if C_Item and C_Item.GetItemCount then
		local ok, n = pcall(C_Item.GetItemCount, id, false, false, true)
		if ok and type(n) == "number" then return n end
	end
	if GetItemCount then
		local ok, n = pcall(GetItemCount, id)
		if ok and type(n) == "number" then return n end
	end
	return 0
end

local function basicType()
	return Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
end

---------------------------------------------------------------------------------------------------------------------
-- 3.2.2 (user picked idea 6): the recipe's colour for your skill (orange, yellow, green, grey; red: too high), as the
-- profession window shows it, and the chance of a skill point. The bands are SkillUpForever's (when it is loaded, its
-- live API; else our copy, Tracker/RecipeBands.lua, GPL-3.0-or-later, cjber). The chance is SkillUpForever's Model.Chance
-- way: certain below yellow, then (grey - skill) / (grey - yellow), none from grey.
-- (speed) a recipe's bands are found once (string.find) and kept; your skills are read once and kept until
-- SKILL_LINES_CHANGED. Nothing runs with no tracked recipe.
local COLORS = { red = { 1, 0.1, 0.1 }, orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 },
	grey = { 0.5, 0.5, 0.5 } }
local bandCache = {}
local function bandsOf(id)
	local b = bandCache[id]
	if b ~= nil then return b or nil end
	b = false
	local data = ns.recipeBands
	if type(id) == "number" and type(data) == "string" then
		local sl, o, y, g, gr = data:match(";" .. id .. ":(%d+),(%d+),(%d+),(%d+),(%d+);")
		if sl then b = { line = tonumber(sl), tonumber(o), tonumber(y), tonumber(g), tonumber(gr) } end
	end
	local su = rawget(_G, "SkillUpForever")
	local fn = type(su) == "table" and type(su.API) == "table" and su.API.RecipeSkill
	if b and type(fn) == "function" then
		local ok, live = pcall(fn, id)
		if ok and type(live) == "table" and type(live.grey) == "number" and type(live.yellow) == "number" then
			b = { line = b.line, live.orange or b[1], live.yellow, live.green or b[3], live.grey }
		end
	end
	bandCache[id] = b
	return b or nil
end
local skills -- [skillLine] = your skill with its bonus
local function skillFor(line)
	if not skills then
		skills = {}
		local names = ns.recipeSkillLines or {}
		if GetProfessions and GetProfessionInfo then
			local list = { pcall(GetProfessions) }
			for i = 2, #list + 1 do
				local index = list[i]
				if type(index) == "number" then
					local ok, name, _, rank, _, _, _, _, modifier = pcall(GetProfessionInfo, index)
					if ok and names[name] and type(rank) == "number" then
						skills[names[name]] = rank + (type(modifier) == "number" and modifier or 0)
					end
				end
			end
		end
	end
	return skills[line]
end
api.recipeSkillsChanged = function() skills = nil end
local function colorOf(b, skill)
	if skill < b[1] then return "red" end
	if skill < b[2] then return "orange" end
	if skill < b[3] then return "yellow" end
	if skill < b[4] then return "green" end
	return "grey"
end
-- { band, color = { r, g, b }, chance (0..1), skill } or nil
function api.recipeDifficulty(id)
	local b = bandsOf(id)
	if not b then return nil end
	local skill = skillFor(b.line)
	if not skill then return nil end
	local band = colorOf(b, skill)
	local chance = 0
	if band == "orange" then chance = 1
	elseif (band == "yellow" or band == "green") and b[4] > b[2] then chance = math.min(1, (b[4] - skill) / (b[4] - b[2])) end
	return { band = band, color = COLORS[band], chance = chance, skill = skill, bands = b }
end
ns.onLogin[#ns.onLogin + 1] = function()
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "SKILL_LINES_CHANGED")
	f:SetScript("OnEvent", ftpTimed("Tracker/Own/Recipes", function() skills = nil end))
end

-- { { id, recraft, name, icon, difficulty, reagents = { { itemID, name, have, need } } } }
function api.ownRecipes()
	local out = {}
	local ui = C_TradeSkillUI
	if not (ui and ui.GetRecipesTracked and ui.GetRecipeSchematic) then return out end
	for _, recraft in ipairs({ false, true }) do
		local ok, ids = pcall(ui.GetRecipesTracked, recraft)
		for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
			local okS, s = pcall(ui.GetRecipeSchematic, id, recraft)
			if okS and type(s) == "table" then
				local r = { id = id, recraft = recraft, name = s.name or ("Recipe " .. id), icon = s.icon, reagents = {},
					difficulty = api.recipeDifficulty(id) }
				for _, slot in ipairs(s.reagentSlotSchematics or {}) do
					if slot.reagentType == basicType() and type(slot.reagents) == "table" and slot.reagents[1] then
						local have, first = 0, nil
						for _, reagent in ipairs(slot.reagents) do
							if reagent.itemID then
								first = first or reagent.itemID
								have = have + itemCount(reagent.itemID)
							end
						end
						if first then
							r.reagents[#r.reagents + 1] = { itemID = first, name = itemName(first) or "...", have = have,
								need = tonumber(slot.quantityRequired) or 1 }
						end
					end
				end
				out[#out + 1] = r
			end
		end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Clicks and tooltips
local function untrack(self)
	if C_TradeSkillUI and C_TradeSkillUI.SetRecipeTracked then
		pcall(C_TradeSkillUI.SetRecipeTracked, self.recipeID, false, self.recraft and true or false)
	end
end
local function open(self)
	if C_TradeSkillUI and C_TradeSkillUI.OpenRecipe then pcall(C_TradeSkillUI.OpenRecipe, self.recipeID) end
end
local function onClick(self, button)
	if not self.recipeID then return end
	if button == "LeftButton" then
		if IsShiftKeyDown and IsShiftKeyDown() then untrack(self) else open(self) end
		return
	end
	if button == "RightButton" and api.contextMenu then
		api.contextMenu(self, function(_, root) -- our own menu (Menu.lua)
			root:CreateTitle(self.title or "")
			root:CreateButton(PROFESSIONS_OPEN_RECIPE or "Open recipe", function() open(self) end)
			root:CreateButton(PROFESSIONS_UNTRACK_RECIPE or "Stop tracking", function() untrack(self) end)
		end)
	end
end
api.ownRecipeClick = onClick -- for tests
local function onEnter(self)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	if self.itemID and GameTooltip.SetItemByID then
		GameTooltip:SetItemByID(self.itemID)
	else
		GameTooltip:SetText(self.title or "", 1, 1, 1, 1, true)
		local d = self.difficulty
		if d then
			local c = d.color
			GameTooltip:AddLine(("Your skill %d: %s (%d / %d / %d / %d)"):format(d.skill, d.band, d.bands[1], d.bands[2], d.bands[3],
				d.bands[4]), c[1], c[2], c[3])
			GameTooltip:AddLine(("Skill point chance: %d%%"):format(math.floor(d.chance * 100 + 0.5)), c[1], c[2], c[3])
		end
		GameTooltip:AddLine("Click: open the recipe. Shift-click: stop tracking. Right-click: its menu.", 0.6, 0.6, 0.6, true)
	end
	GameTooltip:Show()
end
local function onLeave(self)
	if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local clickers, used = {}, 0
-- a hover button over fs (a recipe title or a reagent line)
function api.ownRecipeClicker(parent, fs, recipe, itemID)
	used = used + 1
	local b = clickers[used]
	if not b then
		b = CreateFrame("Button", nil, parent)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", onClick)
		b:SetScript("OnEnter", onEnter)
		b:SetScript("OnLeave", onLeave)
		clickers[used] = b
	end
	if b.ftpParent ~= parent then b.ftpParent = parent; b:SetParent(parent) end -- (the section's own frame, or its block)
	b.recipeID, b.recraft, b.title, b.itemID, b.difficulty = recipe.id, recipe.recraft, recipe.name, itemID, recipe.difficulty
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", fs, "TOPLEFT")
	b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT")
	b:Show()
	return b
end
function api.ownRecipeClickersReset() used = 0 end
function api.ownRecipeClickersDone() for i = used + 1, #clickers do clickers[i]:Hide() end end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4: the Professions section as in the concept art: the recipe's picture in a ring that fills with the reagents you
-- have, "4 of 5", the skill bar (orange, yellow, green: the recipe's bands, a mark at your skill) with the chance of a
-- skill point, and the reagents, the missing ones first
local view
local WHITE = { 1, 1, 1 }
local function lineName(line)
	for name, id in pairs(ns.recipeSkillLines or {}) do if id == line then return name end end
end
api.sectionDrawers.ownProfCollapsed = function(host, width, top, entries)
	local T = api.trail
	if not host or not T or not entries or #entries == 0 then if view then view:Hide() end return nil end
	view = view or K.view(host)
	view:Place(host, width, top)
	local p, u, C = view.pool, K.unit(), T.C
	local x, w = K.PAD, width - 2 * K.PAD
	local gap = api.ownQuestGap and api.ownQuestGap() or 10
	local y, note = 4 * u, nil
	for i, e in ipairs(entries) do
		local r = e.item
		if i > 1 then y = y + gap end
		local have, total = 0, #r.reagents
		for _, g in ipairs(r.reagents) do if g.have >= g.need then have = have + 1 end end
		local size, start = 42 * u, y
		local all = total > 0 and have == total
		p:ring(size, x, y):Look({ size = size, icon = r.icon, share = total > 0 and have / total or 0,
			color = all and C.good or C.done })
		local tx, right = x + size + 8 * u, x + w
		local countW = 0
		if total > 0 then
			local fs
			fs, countW = p:text("title", 1.25, ("%d of %d"):format(have, total), all and C.good or C.big)
			fs:SetPoint("TOPRIGHT", view, "TOPLEFT", right, -y)
			countW = countW + 8 * u
		end
		local h = K.name(p, e.title, e.color or { 1, 0.82, 0 }, right - tx - countW, tx, y + u)
		local ty = y + u + math.max(h, 14 * u) + 5 * u
		local d = r.difficulty
		if d then
			local b, bw = d.bands, right - tx
			local span = b[4] - b[1]
			local function at(skill) return span > 0 and math.min(math.max((skill - b[1]) / span, 0), 1) * bw or 0 end
			for k, band in ipairs({ "orange", "yellow", "green" }) do
				local from, to = at(b[k]), at(b[k + 1])
				if to - from > 1 then p:rect(tx + from, ty, to - from - (k < 3 and 1 or 0), 5 * u, COLORS[band]) end
			end
			local mx = tx + math.min(math.max(at(d.skill) - 1.5 * u, 0), bw - 3 * u)
			p:rect(mx - 1, ty - 3 * u - 1, 3 * u + 2, 11 * u + 2, { 0, 0, 0 }, 0.8, "OVERLAY")
			p:rect(mx, ty - 3 * u, 3 * u, 11 * u, WHITE, 1, "OVERLAY")
			ty = ty + 11 * u
			local text = d.band == "red" and ("Needs skill %d"):format(b[1])
				or ("Skill point chance: |cffffffff%d%%|r"):format(math.floor(d.chance * 100 + 0.5))
			p:text("line", 0.92, text, d.band == "red" and C.bad or C.label, bw, tx, ty)
			ty = ty + 12 * u
			-- the header's right: your skill, when every tracked recipe is of one profession
			local name = lineName(b.line)
			local mine = name and (name .. " " .. d.skill) or false
			if note == nil then note = mine elseif note ~= mine then note = false end
		else
			note = false
		end
		y = math.max(y + size, ty)
		if api.ownRecipeClicker then api.ownRecipeClicker(view, p:area(x, start, w, y - start), r) end
		-- the reagents: what is missing first
		local items = {}
		for pass = 1, 2 do
			for _, g in ipairs(r.reagents) do
				local ok = g.have >= g.need
				if ok == (pass == 2) then
					local dot, dots = 12 * u, 12 * u + 4 * u
					local count = ("%d/%d"):format(math.min(g.have, g.need), g.need)
					local fs, tw = p:text("line", 0.95, (ok and count or ("|cffff9d45" .. count .. "|r")) .. " " .. g.name,
						ok and C.quiet or C.head, w - dots)
					items[#items + 1] = { w = dots + tw, h = 14 * u, place = function(ix, iy)
						if ok then p:picture(K.TEX .. "TrailCheck", dot, ix, iy + u)
						else p:ring(dot, ix, iy + u):Look({ size = dot, share = g.need > 0 and g.have / g.need or 0, color = C.done }) end
						fs:SetPoint("LEFT", view, "TOPLEFT", ix + dots, -(iy + 7 * u))
						if api.ownRecipeClicker then api.ownRecipeClicker(view, p:area(ix, iy, dots + tw, 14 * u), r, g.itemID) end
					end }
				end
			end
		end
		if #items > 0 then y = K.flow(items, x, y + 6 * u, w, 12 * u, 3 * u) end
	end
	p:done()
	view:SetHeight(y + 2 * u)
	return y + 2 * u, note or nil
end
