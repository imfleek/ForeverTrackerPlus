-- ForeverTrackerPlus 3.3.4: the pictures of the settings window (Config.lua) and of the setup (Setup.lua).
--   api.configPreview(parent, opts)  a sample of the quest list, drawn from the saved settings. It is our own frame with
--     sample quests: the real tracker is never read, moved or changed here.
--       :Refresh(width, height)   draws it again (after a setting changed, or a new size)
--       :Light(part or nil)       a gold frame round everything that belongs to a part ("distance", "bars", ...)
--       :Regions(part)            what a part drew (the setup puts its numbers there)
--       opts.quests = n: only the first n sample quests; opts.click = fn(part): a click on a part
--   api.previewPart(key)          which part a saved setting changes (nil: none)
--   api.PREVIEW_PARTS[part]       the settings page and group a part's settings are in
--   api.configStage(parent)       the Animations page's stage; :Play(kind) plays an effect on sample things there
-- Nothing here runs on a timer: it draws when asked.
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"

---------------------------------------------------------------------------------------------------------------------
-- Which part of the sample a setting changes, and where a part's settings are
---------------------------------------------------------------------------------------------------------------------
local PARTS = {
	rep = { "titles", "Dungeon and reputation", { "repTrack" } },
	header = { "questlist", "\"Quests\" header", { "questsHeaderColor", "questsLineColor", "questsPadY" } },
	count = { "questlist", "Quest count", { "questCount", "questCountSize", "questCountCustom", "questCountColor" } },
	zones = { "zoneheaders", "Zone headers", { "zoneSort", "zoneFilter", "zoneOrder", "zoneHeaderOutline", "zoneHeaderColor", "zoneHairline",
		"zoneHeaderPadY", "zoneHeaderScale", "zoneHeaderX", "zoneHeaderY", "expandCurrentZone" } },
	titles = { "titles", "Text", { "titleOutline", "questTitleX", "spacing", "questOrder", "trackMode" } },
	objectives = { "titles", "Text", { "objectiveOutline", "objectiveX", "wordWrap" } },
	distance = { "titles", "Distance", { "questDistance", "distanceText", "distanceArrow", "distArrowScale", "distArrowAlpha",
		"distanceClosest", "distanceEta" } },
	card = { "titles", "Progress bars", { "nearCard" } },
	bars = { "titles", "Progress bars", { "progressBars", "progressBarBlue", "progressBarUnder", "hideDoneObjectives" } },
	rewards = { "titles", "Rewards", { "showXP", "xpColor", "xpOrb", "showGold", "goldCoins", "coinScale" } },
	check = { "titles", "Finished quests", { "completeCheck", "completeCheckScale", "completeCheckColor", "completeCheckOutline" } },
	icons = { "titles", "Icons", { "condense", "foreverIcon", "iconScale", "iconAlpha" } },
}
api.PREVIEW_PARTS = PARTS
local partOfKey = {}
for part, p in pairs(PARTS) do for _, key in ipairs(p[3]) do partOfKey[key] = part end end
function api.previewPart(key) return partOfKey[key] end

-- the sample quests: closest first, as the list sorts them. yards at a running speed (7 yards a second)
local SAMPLE = {
	{ zone = "Loch Modan", name = "Rat Catching", level = 14, xp = 850, money = 500, yards = 96, turn = -0.6, lines = { { "Tunnel Rat Ear", 8, 12 } } },
	{ zone = "Loch Modan", name = "Filthy Paws", level = 15, xp = 975, money = 700, yards = 210, turn = 1.05, done = true, lines = { { "Miners' Gear", 4, 4 } } },
	{ zone = "Loch Modan", name = "Mercenaries", level = 16, xp = 1350, money = 900, yards = 340, turn = -1.9,
		lines = { { "Mo'grosh Ogre", 3, 4 }, { "Mo'grosh Brute", 1, 4 }, { "Mo'grosh Enforcer", 0, 4 } } },
	{ zone = "Loch Modan", name = "WANTED: Chok'sul", level = 17, xp = 1450, money = 1200, yards = 520, turn = 2.4, icon = "elite", lines = { { "Chok'sul's Head", 0, 1 } } },
	{ zone = "Wetlands", name = "Claws from the Deep", level = 22, xp = 1650, money = 1500, yards = 980, turn = 0.3, icon = "new",
		lines = { { "Bluegill Murloc", 5, 12 }, { "Gobbler's Head", 0, 1 } } },
}
api.previewSample = SAMPLE -- (tests)

local function num(v, default) return tonumber(v) or default end
local function clamp(v, lo, hi) return math.min(math.max(v, lo), hi) end
-- the quests the settings let through, in their order
local function pickQuests(db, most)
	local out = {}
	for _, q in ipairs(SAMPLE) do
		if (not db.zoneFilter or q.zone == "Loch Modan") and (not most or #out < most) then out[#out + 1] = q end
	end
	local function part(q)
		local have, need = 0, 0
		for _, l in ipairs(q.lines) do have, need = have + l[2], need + l[3] end
		return need > 0 and have / need or 0
	end
	local order = db.questOrder or "distance"
	local value = {}
	for i, q in ipairs(out) do value[q] = order == "level" and q.level or order == "progress" and -part(q) or i end
	table.sort(out, function(a, b)
		if db.zoneSort and a.zone ~= b.zone then
			if db.zoneOrder == "alpha" then return a.zone < b.zone end
			return a.zone == "Loch Modan"
		end
		if value[a] ~= value[b] then return value[a] < value[b] end
		return a.yards < b.yards
	end)
	return out
end
api.previewQuests = pickQuests -- (tests)
local function walk(yards)
	local s = math.floor(yards / 7 + 0.5)
	return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end
-- the ring after a title: the yards in it ("" when they are off), its pointer, the time to arrive; nil: no ring.
-- The nearest quest's card always has its ring
function api.previewDistance(db, q, place)
	if db.questDistance == false or (db.distanceText == false and db.distanceArrow == false) then return nil end
	local most = num(db.distanceClosest, 3)
	if most > 0 and place > most and not (place == 1 and db.nearCard ~= false) then return nil end
	local yards = db.distanceText ~= false
	return yards and tostring(q.yards) or "", db.distanceArrow ~= false, yards and db.distanceEta == true and walk(q.yards) or nil
end
local function hex(c, default)
	c = type(c) == "table" and c or default
	local function b(v) return math.floor(clamp(num(v, 1), 0, 1) * 255 + 0.5) end
	return ("|c%02x%02x%02x%02x"):format(b(c[4]), b(c[1]), b(c[2]), b(c[3]))
end
local function rewards(db, q)
	local out = {}
	if db.showXP then
		out[1] = hex(db.xpColor, { 0.69, 0.53, 1 }) .. q.xp .. (db.xpOrb and ("|r|T" .. TEX .. "XPOrb:0:0:1:0|t") or "xp") .. "|r"
	end
	if db.showGold then
		local silver = math.floor(q.money / 100)
		if db.goldCoins then
			out[#out + 1] = ("|cffffffff%d|r|T%sIcons\\CoinSilver:%d:%d|t"):format(silver, TEX, 12 * num(db.coinScale, 1), 12 * num(db.coinScale, 1))
		else out[#out + 1] = ("|cffffffff%d|r|cffc7c7cfs|r"):format(silver) end
	end
	return table.concat(out, "  ")
end
api.previewRewards = rewards -- (tests)
---------------------------------------------------------------------------------------------------------------------
-- The sample list
---------------------------------------------------------------------------------------------------------------------
function api.configPreview(parent, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	if f.SetClipsChildren then f:SetClipsChildren(true) end
	local inner = CreateFrame("Frame", nil, f) -- (the tracker's scale and opacity are on this one)
	inner:SetPoint("TOPLEFT")
	inner:SetSize(200, 10)
	f.inner = inner
	local back = inner:CreateTexture(nil, "BACKGROUND", nil, -4)
	back:Hide()
	local texts, pics, bars, usedT, usedP, usedB = {}, {}, {}, 0, 0, 0
	local regions = {} -- part -> what it drew
	local function belongs(part, r)
		if not part then return end
		if not regions[part] then regions[part] = {} end
		regions[part][#regions[part] + 1] = r
	end
	local function font()
		local file = api.fontPath and api.fontPath()
		if file then return file end
		return GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT
	end
	local function write(part, str, size, c, outline)
		usedT = usedT + 1
		local fs = texts[usedT]
		if not fs then
			fs = inner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			fs:SetWordWrap(false)
			fs:SetShadowColor(0, 0, 0, 1)
			fs:SetShadowOffset(1, -1)
			texts[usedT] = fs
		end
		local file = font()
		if file then fs:SetFont(file, size, outline and "OUTLINE" or "") end
		fs:SetText(str)
		fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
		fs:ClearAllPoints()
		fs:Show()
		belongs(part, fs)
		return fs, math.ceil(num(fs:GetStringWidth(), 40)), math.ceil(num(fs:GetStringHeight(), size))
	end
	local function draw(part, file, w, h)
		usedP = usedP + 1
		local t = pics[usedP]
		if not t then t = inner:CreateTexture(nil, "ARTWORK"); pics[usedP] = t end
		if t.SetRotation then t:SetRotation(0) end
		if file then t:SetTexture(file); t:SetVertexColor(1, 1, 1, 1) end
		t:SetTexCoord(0, 1, 0, 1)
		t:SetAlpha(1)
		t:SetSize(w, h)
		t:ClearAllPoints()
		t:Show()
		belongs(part, t)
		return t
	end
	local function bar(part, file, share, w, h, label)
		usedB = usedB + 1
		local b = bars[usedB]
		if not b then
			b = CreateFrame("Frame", nil, inner)
			b.back = b:CreateTexture(nil, "BACKGROUND")
			b.back:SetAllPoints()
			b.back:SetColorTexture(0, 0, 0, 0.75)
			b.fill = b:CreateTexture(nil, "ARTWORK")
			b.fill:SetPoint("TOPLEFT", 1, -1)
			b.fill:SetPoint("BOTTOMLEFT", 1, 1)
			b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			b.text:SetPoint("CENTER")
			b.text:SetShadowColor(0, 0, 0, 1)
			b.text:SetShadowOffset(1, -1)
			bars[usedB] = b
		end
		b:SetSize(w, h)
		b:ClearAllPoints()
		b.fill:SetTexture(TEX .. file)
		b.fill:SetTexCoord(0, clamp(share, 0.01, 1), 0, 1)
		b.fill:SetWidth(math.max((w - 2) * share, 0.01))
		b.fill:SetShown(share > 0)
		local ff = font()
		if ff then b.text:SetFont(ff, 10, "") end
		b.text:SetText(label)
		b:Show()
		belongs(part, b)
		return b
	end

	-- the nearest quest's card: the toolkit's rounded one, with a gold edge
	local nearest
	local function cardFrame()
		if not nearest then
			nearest = CreateFrame("Frame", nil, inner)
			nearest:SetFrameLevel(math.max((inner:GetFrameLevel() or 1) - 1, 0))
			local T = api.trail
			local back, edge, edges
			if T then
				back = T.card(nearest)
				edge, edges = T.card(nearest)
				for _, t in ipairs(edges) do t:SetTexture(TEX .. "TrailEdge"); t:SetDrawLayer("BACKGROUND", -7); t:SetVertexColor(0.54, 0.42, 0.18, 1) end
			end
			function nearest:Fit(w, h)
				self:SetSize(w, h)
				if back then back(w, h); edge(w, h) end
			end
		end
		nearest:ClearAllPoints()
		nearest:Show()
		return nearest
	end

	local lastW, lastH
	function f:Refresh(width, height)
		width, height = width or lastW or 260, height or lastH
		lastW, lastH = width, height
		local db = ns.db or {}
		self:SetWidth(width)
		usedT, usedP, usedB = 0, 0, 0
		if nearest then nearest:Hide() end
		for _, list in pairs(regions) do wipe(list) end
		local scale = clamp(num(db.scale, 1) * num(db.questScale, 1), 0.5, 1.6)
		inner:SetScale(scale)
		inner:SetAlpha(clamp(num(db.trackerAlpha, 1) * num(db.questAlpha, 1), 0.1, 1))
		local LEFT = 16 -- (the checks stand left of the titles)
		local W = width / scale
		local y = 4
		-- the reputation you watch
		if db.repTrack ~= false then
			local a, _, h = write("rep", "Ironforge", 12, { 0.86, 0.83, 0.77 })
			a:SetPoint("TOPLEFT", LEFT, -y)
			local b = write("rep", "Friendly 2450 / 6000", 12, { 0.86, 0.83, 0.77 })
			b:SetPoint("TOPRIGHT", inner, "TOPLEFT", W - 4, -y)
			y = y + h + 3
			local r = bar("rep", "BarFillGreen", 2450 / 6000, W - LEFT - 4, 9, "")
			r:SetPoint("TOPLEFT", LEFT, -y)
			y = y + 9 + 12
		end
		-- the "Quests" header, its count and its line
		local hc = type(db.questsHeaderColor) == "table" and db.questsHeaderColor or { 1, 0.82, 0, 1 }
		y = y + clamp(num(db.questsPadY, 0), -10, 40)
		local head, _, hh = write("header", "Quests", 16, hc)
		head:SetPoint("TOPLEFT", LEFT, -y)
		if db.questCount ~= false then
			local size = num(db.questCountSize, 0)
			local c = db.questCountCustom and type(db.questCountColor) == "table" and db.questCountColor or { 0.45, 0.95, 0.45, 1 }
			local n = write("count", "17/40", size > 0 and size or 13, c)
			n:SetPoint("BOTTOMRIGHT", inner, "TOPLEFT", W - 4, -(y + hh))
		end
		y = y + hh + 3
		local line = draw("header", nil, W - LEFT - 4, 1)
		local lc = type(db.questsLineColor) == "table" and db.questsLineColor or { 1, 1, 1, 0.55 }
		line:SetColorTexture(lc[1], lc[2], lc[3], lc[4] or 1)
		line:SetPoint("TOPLEFT", LEFT, -y)
		y = y + 6
		-- the quests
		local zone
		for place, q in ipairs(pickQuests(db, opts.quests)) do
			if db.zoneSort and q.zone ~= zone then
				zone = q.zone
				local zs = clamp(num(db.zoneHeaderScale, 1), 0.7, 2)
				y = y + math.max(num(db.zoneHeaderPadY, 6), -4)
				local z, _, zh = write("zones", zone, 13 * zs, type(db.zoneHeaderColor) == "table" and db.zoneHeaderColor or { 0.94, 0.75, 0.38 }, db.zoneHeaderOutline)
				z:SetPoint("TOPLEFT", LEFT - 4 + num(db.zoneHeaderX, 4), -y + num(db.zoneHeaderY, 0))
				y = y + zh + 2
				if db.zoneHairline ~= false then
					local t = draw("zones", nil, W - LEFT - 4, 1)
					t:SetColorTexture(0.94, 0.75, 0.38, 0.35)
					t:SetPoint("TOPLEFT", LEFT, -y)
				end
				y = y + 5
			end
			-- the closest quest stands on a card: its goals with bars, a big ring, its rewards at the foot
			local onCard = place == 1 and db.nearCard ~= false
			local x = LEFT + 14 + num(db.questTitleX, 0)
			local right = W - 6
			local card
			if onCard then
				card = cardFrame()
				belongs("card", card)
				card:SetPoint("TOPLEFT", LEFT - 4, -y)
				x, right, y = LEFT + 6, W - 12, y + 9
			end
			local top = y
			-- the ring, in one column at the right
			local yards, arrow, eta = api.previewDistance(db, q, place)
			local textRight = right
			local ringS = math.floor(13 * clamp(num(db.distArrowScale, 1), 0.5, 2) * (onCard and 5.2 or eta and 4.4 or 3.4) + 0.5)
			if yards then textRight = right - math.ceil(ringS * 0.92) - 4 end
			local tx = x
			-- icons and checks: in the column left of a row, before the title on the card
			local function sign(part, file, s, c, alpha)
				local t = draw(part, file, s, s)
				if c then t:SetVertexColor(c[1], c[2], c[3], 1) end
				t:SetAlpha(alpha)
				if onCard then t:SetPoint("TOPLEFT", tx, -y); tx = tx + s + 4 else t:SetPoint("CENTER", inner, "TOPLEFT", x - 14, -y - 9) end
				return t
			end
			if q.done and db.completeCheck ~= false then
				local own = type(db.completeCheckColor) == "table" and db.completeCheckColor or nil
				local s = math.floor((own and 14 or 18) * num(db.completeCheckScale, 1) + 0.5)
				if own and db.completeCheckOutline then
					local e = draw("check", "Interface\\RaidFrame\\ReadyCheck-Ready", s + 3, s + 3)
					e:SetVertexColor(0, 0, 0, 1)
					e:SetPoint("CENTER", inner, "TOPLEFT", x - 14, -y - 9)
				end
				sign("check", own and "Interface\\RaidFrame\\ReadyCheck-Ready" or TEX .. "TrailCheck", s, own, own and num(own[4], 1) or 1)
			elseif q.icon and db.condense and (q.icon ~= "new" or db.foreverIcon ~= false) then
				sign("icons", TEX .. (q.icon == "new" and "ForeverW" or "Skull"), math.floor(16 * num(db.iconScale, 1) + 0.5), nil, clamp(num(db.iconAlpha, 1), 0.1, 1))
			end
			local title, tw, th = write("titles", ("[%d] %s"):format(q.level, q.name), onCard and 14 or 13, q.done and { 0.45, 0.95, 0.45 } or { 1, 0.82, 0 }, db.titleOutline)
			title:SetPoint("TOPLEFT", tx, -y)
			local rew = rewards(db, q)
			local rewAt
			if rew ~= "" then
				local r, rw = write("rewards", rew, 12, { 1, 1, 1 })
				if onCard then rewAt = r
				elseif tx + tw + 6 + rw > textRight then -- no room beside the title: under it
					y = y + th + 2
					r:SetPoint("TOPLEFT", tx, -y)
				else r:SetPoint("LEFT", title, "RIGHT", 6, 0) end
			end
			y = y + th + 4
			for _, l in ipairs(q.done and { { "Ready for turn-in" } } or q.lines) do
				local done = l[2] and l[2] >= l[3]
				if not (done and db.hideDoneObjectives == true) then
					local c = done and { 0.45, 0.95, 0.45 } or { 0.86, 0.83, 0.77 }
					local ox = onCard and x or x + num(db.objectiveX, 0)
					local o, _, oh = write("objectives", (onCard or not l[2]) and l[1] or ("%s: %d/%d"):format(l[1], l[2], l[3]), 12, c, db.objectiveOutline)
					o:SetPoint("TOPLEFT", ox, -y)
					if onCard and l[2] then
						local n = write("objectives", l[2] .. "/" .. l[3], 12, c, db.objectiveOutline)
						n:SetPoint("TOPRIGHT", inner, "TOPLEFT", textRight, -y)
					end
					y = y + oh + 3
					if l[2] and db.progressBars ~= false and (onCard or db.progressBarUnder) then
						local w = math.max(textRight - ox, 20)
						local b, fill = draw("bars", nil, w, 3), nil
						b:SetColorTexture(1, 1, 1, 0.13)
						b:SetPoint("TOPLEFT", ox, -y)
						if l[2] > 0 then
							local bc = db.progressBarBlue and { 0.3, 0.6, 1 } or done and { 0.45, 0.95, 0.45 } or { 0.957, 0.776, 0.329 }
							fill = draw(nil, nil, w * l[2] / l[3], 3)
							fill:SetColorTexture(bc[1], bc[2], bc[3], 1)
							fill:SetPoint("TOPLEFT", ox, -y)
						end
						y = y + 7
					end
				end
			end
			if rewAt then
				rewAt:SetPoint("TOPLEFT", x, -y - 2)
				y = y + 18
			end
			if yards then
				local middle = onCard and (top + math.max(y - top, ringS * 0.8) / 2) or top + 11
				if onCard then y = math.max(y, top + ringS * 0.8) end
				local cx = right - ringS * 0.46
				local ring = draw("distance", TEX .. (arrow and "arrow_gold" or "TrailRing"), arrow and ringS or ringS * 0.53, arrow and ringS or ringS * 0.53)
				if not arrow then ring:SetVertexColor(0.78, 0.65, 0.34, 1) end
				if arrow and ring.SetRotation then ring:SetRotation(q.turn) end
				ring:SetAlpha(clamp(num(db.distArrowAlpha, 1), 0.1, 1))
				ring:SetPoint("CENTER", inner, "TOPLEFT", cx, -middle)
				local under = eta or onCard and "yds" or nil
				if yards ~= "" then
					local d = write("distance", yards, onCard and 15 or 11, { 0.957, 0.776, 0.329 })
					d:SetPoint("CENTER", inner, "TOPLEFT", cx, -middle + (under and 5 or 0))
					if under then write("distance", under, 9, { 0.86, 0.83, 0.77 }):SetPoint("CENTER", inner, "TOPLEFT", cx, -middle - 7) end
				end
			end
			if card then
				y = y + 8
				card:Fit(W - LEFT, y - top + 9)
				y = y + 4
			end
			y = y + 6 + clamp(num(db.spacing, 0), -6, 30)
		end
		for i = usedT + 1, #texts do texts[i]:Hide() end
		for i = usedP + 1, #pics do pics[i]:Hide() end
		for i = usedB + 1, #bars do bars[i]:Hide() end
		inner:SetSize(W, y)
		back:SetShown(db.background and true or false)
		if db.background then
			local c, pad = type(db.backgroundColor) == "table" and db.backgroundColor or { 0, 0, 0, 0.4 }, num(db.backgroundPad, 6)
			back:SetColorTexture(c[1], c[2], c[3], c[4] or 0.4)
			back:ClearAllPoints()
			back:SetPoint("TOPLEFT", inner, "TOPLEFT", LEFT - pad, 0)
			back:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", 0, 0)
		end
		local h = y * scale
		self:SetHeight(height and math.min(h, height) or h)
		self:Places()
		if self.lit then self:Light(self.lit) end
		return h
	end
	function f:Regions(part) return regions[part] or {} end

	-- the gold frames round a part
	local boxes = {}
	function f:Light(part)
		self.lit = part
		local list = part and regions[part] or {}
		for i, r in ipairs(list) do
			local b = boxes[i]
			if not b then
				b = CreateFrame("Frame", nil, inner)
				b.fill = b:CreateTexture(nil, "BACKGROUND")
				b.fill:SetAllPoints()
				b.fill:SetColorTexture(0.94, 0.75, 0.38, 0.16)
				if api.themeKit then api.themeKit.border(b, { 0.94, 0.75, 0.38 }, 1, "OVERLAY") end
				boxes[i] = b
			end
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", r, "TOPLEFT", -3, 2)
			b:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 3, -2)
			b:Show()
		end
		for i = #list + 1, #boxes do boxes[i]:Hide() end
	end

	-- a click on a part opens its settings: one see-through button over each thing a part drew
	local places = {}
	function f:Places()
		if not opts.click then return end
		local n = 0
		for part, list in pairs(regions) do
			for _, r in ipairs(list) do
				n = n + 1
				local b = places[n]
				if not b then
					b = CreateFrame("Button", nil, inner)
					b:SetScript("OnClick", function(me) opts.click(me.part) end)
					b:SetScript("OnEnter", function(me) f:Light(me.part) end)
					b:SetScript("OnLeave", function() f:Light(nil) end)
					places[n] = b
				end
				b.part = part
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", r, "TOPLEFT", -2, 2)
				b:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 2, -2)
				b:Show()
			end
		end
		for i = n + 1, #places do places[i]:Hide() end
	end
	return f
end

---------------------------------------------------------------------------------------------------------------------
-- The Animations page's stage: point at an effect and it plays here, on sample things. Only effects that may run on any
-- frame are in this list (the others belong to one real frame). Each goes through its own switch (Animations.lua on()),
-- and one that plays for real at this moment is left alone (they share a name)
---------------------------------------------------------------------------------------------------------------------
local CHECK_AFTER = 0.3
local DEMOS = {
	-- the boss portraits
	bosskill = { "bosses", function(s)
		api.animBossKill(s.nodes[2])
		C_Timer.After(CHECK_AFTER, function() s:Bosses(2) end)
	end },
	bossrows = { "bosses", function(s) api.animDropIn(s.nodes) end },
	stratfade = { "bosses", function(s)
		api.animStratFade({ s.nodes[1], s.nodes[2] }, function()
			C_Timer.After(0.6, function() for i = 1, 2 do s.nodes[i]:SetAlpha(1) end end)
		end)
	end },
	cleared = { "bosses", function(s) s:Bosses(3); api.animCleared(s) end, "cleared" },
	newbest = { "bosses", function(s) s:Bosses(2); api.animNewBest(s, "0:12 faster") end, "newbest" },
	-- a number or a line of text
	deaths = { "text", function(s) api.animDeath(s.text) end, "deaths", "3 deaths" },
	cap = { "text", function(s) api.animCapShake(s.text) end, "cap", "5/5 instances this hour" },
	party = { "text", function(s) api.animPartyBump(s.text) end, "party", "5 players" },
	count = { "text", function(s) api.animTint("demo:count", s.text) end, nil, "Tunnel Rat Ear: 9/12" },
	countup = { "text", function(s) api.animCountUp(s.text, "1,250 quests", true) end, nil, "1,250 quests" },
	search = { "text", function(s) api.animSearchGlow(s.text) end, nil, "Arrow size" },
	strike = { "text", function(s) api.animStrike(s) end, nil, "Next: Bazzalan" },
	repfloat = { "text", function(s) api.animFloat(s, s.text, "+250") end, "repfloat", "Ironforge" },
	questtimer = { "text", function(s)
		api.animTimerPulse(s.text, true)
		C_Timer.After(2, function() api.animTimerPulse(s.text, false) end)
	end, nil, "0:14 left" },
	-- a row
	skip = { "row", function(s) api.animSwipe(s.row, function() s.row:SetAlpha(1) end, "skip") end, nil, "Turn in Rat Catching" },
	trainskip = { "row", function(s) api.animSwipe(s.row, function() s.row:SetAlpha(1) end, "trainskip") end, nil, "Frost Armor" },
	sweep = { "row", function(s) api.animSweep(s.row) end, nil, "Kill Tunnel Rat Vermin" },
	saved = { "row", function(s) api.animSaved(s.row) end, nil, "Show arrow" },
	dropdown = { "row", function(s) api.animUnfold(s.row, false) end, nil, "Closest first" },
	maptab = { "row", function(s) api.animMapTab(s.row) end, nil, "Database" },
	-- a picture
	tombstone = { "icon", function(s) api.animTombBump(s.icon) end, "tombstone", "Tombstone" },
	tilt = { "icon", function(s) api.animTilt(s.icon) end, nil, "Icons\\Gear" },
	arrive = { "icon", function(s) api.animArrive(s, s.icon, 34) end, "arrive", "MarkerDiamond" },
	sparkle = { "icon", function(s) api.animSparkle(s.iconBox) end, nil, "Icons\\Key" },
	slotglow = { "icon", function(s) api.animSlotGlow(s, s.icon) end, nil, "Icons\\Armor" },
	writbag = { "icon", function(s) api.animWritBag(s.icon) end, nil, "Icons\\Bag" },
}
api.animDemos = DEMOS
-- may it play now? false, and why
function api.animDemoState(kind)
	local d = DEMOS[kind]
	if not d then return false, "This one plays only in the game." end
	if not (api.animOn and api.animOn(kind)) then
		if InCombatLockdown and InCombatLockdown() then return false, "Effects wait until the fight is over." end
		return false, "This effect is off."
	end
	if d[3] and api.animEffects and api.animEffects()[d[3]] then return false, "It plays in the game right now." end
	return true
end

function api.configStage(parent)
	local T, kit = api.trail, api.themeKit
	if not (T and kit) then return nil end
	local s = CreateFrame("Frame", nil, parent)
	s:SetHeight(104)
	local bg = kit.solid(s, "BACKGROUND", T.C.card, 1, -7)
	bg:SetAllPoints()
	s.picture = T.picture(s)
	s.picture:SetAllPoints()
	s.picture:SetAlpha(0.45)
	for _, side in ipairs({ "TOP", "BOTTOM" }) do
		local l = kit.solid(s, "BORDER", kit.C.titleLine)
		l:SetPoint(side .. "LEFT"); l:SetPoint(side .. "RIGHT"); l:SetHeight(1)
	end
	-- everything else stands above the picture's own frame
	local over = CreateFrame("Frame", nil, s)
	over:SetAllPoints()
	over:SetFrameLevel((s:GetFrameLevel() or 1) + 4)
	s.say = kit.text(over, "GameFontHighlightSmall", 1.1, T.C.label)
	s.say:SetPoint("BOTTOM", 0, 7)
	-- three sample bosses on a trail
	s.nodes, s.lines = {}, {}
	for i = 1, 3 do
		local n = T.node(over, 40)
		n:SetPoint("CENTER", (i - 2) * 92, 8)
		s.nodes[i] = n
		if i > 1 then
			local l = kit.solid(over, "ARTWORK", T.C.line)
			l:SetPoint("LEFT", s.nodes[i - 1], "RIGHT", 2, 0)
			l:SetPoint("RIGHT", n, "LEFT", -2, 0)
			l:SetHeight(3)
			s.lines[i] = l
		end
	end
	function s:Bosses(killed)
		for i, n in ipairs(self.nodes) do
			local state = i <= killed and "done" or (i == killed + 1 and "next" or "todo")
			n:Set({ state = state, icon = state ~= "done" and TEX .. "Skull" or nil, size = 40 })
			if self.lines[i] then
				local c = i <= killed + 1 and T.C.done or T.C.line
				self.lines[i]:SetColorTexture(c[1], c[2], c[3], 1)
			end
		end
	end
	s.text = kit.text(over, "GameFontHighlightLarge", 1.2, { 1, 1, 1 })
	s.row = CreateFrame("Frame", nil, over)
	s.row:SetSize(190, 30)
	s.row:SetPoint("CENTER", 0, 8)
	local rbg = s.row:CreateTexture(nil, "BACKGROUND")
	rbg:SetAllPoints()
	kit.gradient(rbg, kit.C.ctrlTop, kit.C.ctrlBottom)
	kit.border(s.row, kit.C.ctrlEdge)
	s.row.text = kit.text(s.row, "GameFontHighlight", 1.1, kit.C.rowLabel)
	s.row.text:SetPoint("CENTER")
	s.iconBox = CreateFrame("Frame", nil, over)
	s.iconBox:SetSize(40, 40)
	s.iconBox:SetPoint("CENTER", 0, 8)
	s.icon = over:CreateTexture(nil, "ARTWORK")
	s.icon:SetSize(40, 40)
	-- shows only what a demo needs, at rest
	local function set(what, word)
		local bosses = what == "bosses"
		for i, n in ipairs(s.nodes) do n:SetShown(bosses); n:SetAlpha(1); if s.lines[i] then s.lines[i]:SetShown(bosses) end end
		if bosses then s:Bosses(1) end
		s.text:SetShown(what == "text")
		s.row:SetShown(what == "row")
		s.row:SetAlpha(1)
		s.icon:SetShown(what == "icon")
		if api.animStrikeClear then api.animStrikeClear(s) end
		for _, stamp in ipairs({ "qtsCleared", "qtsNewBest" }) do if type(s[stamp]) == "table" then s[stamp]:Hide() end end
		if what == "text" then
			s.text:SetText(word or "")
			s.text:ClearAllPoints()
			s.text:SetPoint("CENTER", 0, 8)
		elseif what == "row" then s.row.text:SetText(word or "")
		elseif what == "icon" then
			s.icon:SetTexture(TEX .. (word or "Skull"))
			s.icon:ClearAllPoints()
			s.icon:SetPoint("CENTER", s, "CENTER", 0, 8)
		end
	end
	function s:Rest()
		self.demo = nil
		set("bosses")
		self.say:SetText("Point at an effect to see it play.")
	end
	-- an effect that just started is not started over by the mouse going to and fro
	local lastKind, lastAt = nil, 0
	function s:Play(kind, label)
		local now = GetTime and GetTime() or 0
		if kind == lastKind and now - lastAt < 1 then return false end
		lastKind, lastAt = kind, now
		local d = DEMOS[kind]
		local ok, why = api.animDemoState(kind)
		if d then
			if self.demo ~= kind or d[1] == "bosses" then set(d[1], d[4]) end
			self.demo = kind
		end
		self.say:SetText(ok and (label or "") or why)
		if not ok then return false end
		local fine, err = pcall(d[2], self)
		if not fine then geterrorhandler()(err) end
		return fine
	end
	s:SetScript("OnSizeChanged", function(me) if me.picture.SetPlace then me.picture:SetPlace("MountHyjal") end end)
	s:Rest()
	return s
end
