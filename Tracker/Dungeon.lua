-- R106-84: the dungeon card at the top of the quest tracker, in the look of Blizzard's Delves card (user's reference):
--   a header "Dungeon" or "Raid" (Blizzard's tracker header, with its collapse button), then a dark card with the
--   instance's name, a banner at its top right with the number of players in the party, a skull with the party's
--   deaths in this instance, and under them the run's time and gold and the bosses' portraits.
-- Shown inside a dungeon or raid. Quest list > "Dungeon card at the top" (db.dungeonCard, on by default).
--
-- 3.2.6 (user: "No DJ, own loot window"): the bosses, time and gold are our own (DungeonBosses.lua, from our loot data
-- LootData.lua and our run in DungeonPlus.lua); before, DungeonJournal's run tracker window was moved into the card.
-- The book opens the Gear Finder (LootWindow.lua; the loot journal is gone), the reset button starts the run again; a click on the card hides the bosses.
--
-- The deaths: the card counts every party member's, from the units (dead or a ghost, not feigning) twice a second
-- while inside, kept per run (our run, else the instance) so a /reload keeps the count.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api
local db

local CARD = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\DelveCard"
local BANNER = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\DelveBanner"
local SKULL = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Skull"
-- 3.2.6 (user: "Replace the Skull icon for deaths with a Tombstone icon in the same style as the skull."): the deaths'
-- icon (the skull stays for other uses)
local TOMBSTONE = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Tombstone"
-- R106-98: the addon's own book (tests/make_book.py), in the look of DungeonJournal's icon (INV_Misc_Book_09) but on a
-- see-through background (user: the game icon's dark square showed around it)
local BOOK = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\Book"
local RESET = "Interface\\Buttons\\UI-RefreshButton"
local BANNER_W, BANNER_H = 24, 36            -- DelveBanner.tga is 32x48 (R106-88: shorter)
local ICON_SIZE = 18 -- R106-89: the book, the reset button and the eye, all the same size
local CARD_TEX, CARD_CORNER = 64, 16       -- DelveCard.tga's size and its nine-slice corner (tests/make_delve.py)
local PAD, ROW_GAP = 10, 6

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function enabled() return db and db.dungeonCard ~= false end

-- R106-93: the eye hides the bosses, time and gold (3.2.6: our own, db.dungeonBossesHidden)
local function bossesHidden() return db and db.dungeonBossesHidden == true end
local function setBossesHidden(on) db.dungeonBossesHidden = on and true or nil end

-- inside a dungeon or raid: its kind and name
local function instance()
	if not IsInInstance then return nil end
	local inside, kind = IsInInstance()
	if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
	local name, _, _, _, _, _, _, id = GetInstanceInfo()
	if isSecret(name) then name = nil end
	return kind, name, id
end
api.dungeonInstance = instance
local saidErrors = {}
function api.dungeonCardError(err)
	err = tostring(err)
	if saidErrors[err] then return false end
	saidErrors[err] = true
	DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r The dungeon card could not draw the bosses: " .. err)
	return true
end


-- deaths ---------------------------------------------------------------------------------------------------------
local deadNow = {} -- [name] = true while that member is dead
local function deathKey()
	local run = api.dungeonRunInfo and api.dungeonRunInfo()
	if run and run.wall then return "run:" .. tostring(run.key) .. ":" .. tostring(run.wall) end
	local kind, name, id = instance()
	return kind and ("instance:" .. tostring(id or name)) or nil
end
local function deathStore()
	db.dungeonDeaths = type(db.dungeonDeaths) == "table" and db.dungeonDeaths or {}
	return db.dungeonDeaths
end
local function groupUnits()
	local list = { "player" }
	if IsInRaid and IsInRaid() then
		list = {}
		for i = 1, 40 do list[#list + 1] = "raid" .. i end
	else
		for i = 1, 4 do list[#list + 1] = "party" .. i end
	end
	return list
end
local function countDeaths()
	local key = deathKey()
	if not key then wipe(deadNow) return end
	local store = deathStore()
	if store.key ~= key then store.key, store.count, store.list = key, 0, {}; wipe(deadNow) end
	store.list = type(store.list) == "table" and store.list or {}
	local changed = false
	for _, unit in ipairs(groupUnits()) do
		if UnitExists(unit) then
			local name = UnitName(unit)
			if type(name) == "string" and not isSecret(name) then
				local okD, dead = pcall(UnitIsDeadOrGhost, unit)
				local okF, feign = pcall(function() return UnitIsFeignDeath and UnitIsFeignDeath(unit) end)
				dead = okD and dead and not isSecret(dead) and not (okF and feign) and true or false
				if dead and not deadNow[name] then
					store.count = (store.count or 0) + 1; changed = true
					-- 3.2.6 (user: "The death counter should show who died and when"): each death, its name, class and time
					local okC, _, class = pcall(UnitClass, unit)
					class = okC and type(class) == "string" and not isSecret(class) and class or nil
					local list = store.list
					list[#list + 1] = { n = name, c = class, t = time and time() or nil }
					while #list > 100 do table.remove(list, 1) end
				end
				deadNow[name] = dead or nil
			end
		end
	end
	return changed
end
function api.dungeonDeaths()
	local store = db and type(db.dungeonDeaths) == "table" and db.dungeonDeaths
	return store and store.key == deathKey() and store.count or 0
end
-- this run's deaths, oldest first: { n = name, c = class file, t = time() }
function api.dungeonDeathList()
	local store = db and type(db.dungeonDeaths) == "table" and db.dungeonDeaths
	return store and store.key == deathKey() and type(store.list) == "table" and store.list or {}
end
-- the deaths' hover: the count, then who died and when (time into the run, else the clock)
local function deathTooltip(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip:SetText("Deaths in the group this run: " .. tostring(api.dungeonDeaths()))
	local list = api.dungeonDeathList()
	local run = api.dungeonRunInfo and api.dungeonRunInfo()
	local from = run and run.wall
	local first = math.max(#list - 14, 1)
	if first > 1 then GameTooltip:AddLine(("(%d earlier)"):format(first - 1), 0.6, 0.6, 0.6) end
	for i = first, #list do
		local x = list[i]
		local when = "?"
		if x.t and from and x.t >= from then
			local s = x.t - from
			when = s >= 3600 and ("%d:%02d:%02d"):format(math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60)
				or ("%d:%02d"):format(math.floor(s / 60), s % 60)
		elseif x.t and date then when = date("%H:%M", x.t) end
		local col = x.c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[x.c]
		GameTooltip:AddDoubleLine(tostring(x.n), when, col and col.r or 1, col and col.g or 1, col and col.b or 1, 0.75, 0.75, 0.75)
	end
	if #list == 0 and api.dungeonDeaths() == 0 then GameTooltip:AddLine("Nobody has died yet.", 0.6, 0.6, 0.6) end
	if #list > 0 and from then GameTooltip:AddLine("Times are from the start of the run.", 0.6, 0.6, 0.6) end
	GameTooltip:Show()
end

-- the card ---------------------------------------------------------------------------------------------------------
local card, header, body, title, banner, bannerText, skull, deathText, capText
local slices = {}

-- the card's art in nine slices: the corners keep their size, the edges and the middle stretch
local function layoutSlices(w, h)
	local c = math.min(CARD_CORNER, w / 2, h / 2)
	local t = CARD_CORNER / CARD_TEX
	local cols = { { 0, c, 0, t }, { c, w - 2 * c, t, 1 - t }, { w - c, c, 1 - t, 1 } }
	local rows = { { 0, c, 0, t }, { c, h - 2 * c, t, 1 - t }, { h - c, c, 1 - t, 1 } }
	for r = 1, 3 do
		for col = 1, 3 do
			local tex = slices[(r - 1) * 3 + col]
			local cx, cy = cols[col], rows[r]
			tex:ClearAllPoints()
			tex:SetPoint("TOPLEFT", body, "TOPLEFT", cx[1], -cy[1])
			tex:SetSize(math.max(cx[2], 0.01), math.max(cy[2], 0.01))
			tex:SetTexCoord(cx[3], cx[4], cy[3], cy[4])
		end
	end
end

local function fontOf(objectName, fallbackSize)
	local object = _G[objectName]
	if object and object.GetFont then
		local file, size, flags = object:GetFont()
		if file and size then return file, size, flags end
	end
	return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", fallbackSize, ""
end

-- The header in the look of the tracker's "Quests" header (Blizzard's section header): its background, text and
-- collapse button are copied from it (atlas or file, texture coordinates), not made from Blizzard's template (its
-- scripts expect a tracker section). Without the Quests header: a gold line under the text.
local function copyTexture(src, dst)
	if not (src and dst and src.GetAtlas) then return false end
	local atlas = src:GetAtlas()
	if atlas then dst:SetAtlas(atlas) return true end
	local file = src.GetTexture and src:GetTexture()
	if not file then return false end
	dst:SetTexture(file)
	if src.GetTexCoord then dst:SetTexCoord(src:GetTexCoord()) end
	return true
end
-- the button's art collapsed or not: Blizzard's atlases name it ("...collapse" / "...expand")
local function buttonArt(tex, collapsed)
	local atlas = tex and tex.GetAtlas and tex:GetAtlas()
	if not atlas then return end
	local want = collapsed and atlas:gsub("[Cc]ollapse", "expand") or atlas:gsub("[Ee]xpand", "collapse")
	if want ~= atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(want) then tex:SetAtlas(want) end
end

local function setCollapsed(on)
	db.dungeonCollapsed = on and true or nil
	if api.applyLayout then api.applyLayout() end
end

-- R106-97: the Quests header's art (its background and the line under it) copied piece by piece: each texture of the
-- header frame (not its Shine / Glow flashes), with its draw layer, size, points (moved from the Quests header to this
-- one), colour and opacity, so the line under "Dungeon" is the one under "Quests" (user: it was missing; only the
-- Background was copied, stretched over the whole header). Re-copied on each layout: Quest list > the line's colour
-- (Extras.lua applyQuestsHeaderLook) tints the Quests header's pieces, and this one follows.
local function mirrorHeaderArt(h)
	local quests = _G.QuestObjectiveTracker and _G.QuestObjectiveTracker.Header
	if not (quests and quests.GetRegions) then return false end
	h.art = type(h.art) == "table" and h.art or {}
	local sources, mine = {}, {}
	for _, r in ipairs({ quests:GetRegions() }) do
		if r.GetObjectType and r:GetObjectType() == "Texture" and r ~= quests.Shine and r ~= quests.Glow then
			sources[#sources + 1] = r
		end
	end
	for i, src in ipairs(sources) do
		local t = h.art[i] or h:CreateTexture(nil, "BACKGROUND")
		h.art[i] = t
		mine[src] = t
	end
	for i, src in ipairs(sources) do
		local t = h.art[i]
		local layer, sub = src:GetDrawLayer()
		if layer then pcall(t.SetDrawLayer, t, layer, sub) end
		if not copyTexture(src, t) then t:SetColorTexture(0, 0, 0, 0) end
		if src.GetVertexColor then t:SetVertexColor(src:GetVertexColor()) end
		t:SetAlpha(src:GetAlpha() or 1)
		if src.GetBlendMode and src:GetBlendMode() then pcall(t.SetBlendMode, t, src:GetBlendMode()) end
		t:ClearAllPoints()
		local n = src:GetNumPoints() or 0
		for p = 1, n do
			local point, rel, relPoint, x, y = src:GetPoint(p)
			if rel == quests or rel == nil or not mine[rel] then rel = h else rel = mine[rel] end
			t:SetPoint(point, rel, relPoint, x or 0, y or 0)
		end
		if n == 0 then t:SetAllPoints(h) end
		local w, ht = src:GetSize()
		if n < 2 and w and w > 0 then t:SetSize(w, ht) end
		t:SetShown(src:IsShown())
	end
	for i = #sources + 1, #h.art do h.art[i]:Hide() end
	return #sources > 0
end

local function createHeader(parent, toggle)
	toggle = toggle or function() setCollapsed(not db.dungeonCollapsed) end
	local h = CreateFrame("Frame", nil, parent)
	local quests = _G.QuestObjectiveTracker and _G.QuestObjectiveTracker.Header
	if not mirrorHeaderArt(h) then
		h.Background = h:CreateTexture(nil, "BACKGROUND")
		h.Background:SetColorTexture(0.75, 0.61, 0, 0.6)
		h.Background:SetHeight(1)
		h.Background:SetPoint("BOTTOMLEFT", 0, 0)
		h.Background:SetPoint("BOTTOMRIGHT", 0, 0)
	end
	h.Text = h:CreateFontString(nil, "OVERLAY")
	local qText = quests and quests.Text
	local file, size, flags = fontOf("ObjectiveTrackerHeaderFont", 14)
	if qText and qText.GetFont and qText:GetFont() then file, size, flags = qText:GetFont() end
	h.Text:SetFont(file, size, flags)
	if qText and qText.GetTextColor then h.Text:SetTextColor(qText:GetTextColor()) else h.Text:SetTextColor(1, 0.82, 0) end
	h.Text:SetShadowOffset(1, -1)
	h.Text:SetShadowColor(0, 0, 0, 1)
	h.Text:SetPoint("LEFT", h, "LEFT", 4, 1)
	-- the collapse button, as the Quests header's
	local qButton = quests and quests.MinimizeButton
	local b = CreateFrame("Button", nil, h)
	b:SetSize(16, 16)
	b:SetPoint("RIGHT", h, "RIGHT", -2, 0)
	b:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up") -- replaced below by the Quests button's art
	local copied = false
	if qButton then
		local w, bh = qButton:GetSize()
		if w and w > 0 then b:SetSize(w, bh) end
		copied = copyTexture(qButton.GetNormalTexture and qButton:GetNormalTexture(), b:GetNormalTexture())
		if qButton.GetPushedTexture and qButton:GetPushedTexture() then
			b:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
			copyTexture(qButton:GetPushedTexture(), b:GetPushedTexture())
		end
		if qButton.GetHighlightTexture and qButton:GetHighlightTexture() then
			b:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
			copyTexture(qButton:GetHighlightTexture(), b:GetHighlightTexture())
		end
	end
	if not copied then
		b:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
		b:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
		b:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
	end
	b:SetScript("OnClick", function() toggle() end)
	h.MinimizeButton = b
	h.SetCollapsed = function(self, collapsed)
		local nt, pt = b:GetNormalTexture(), b:GetPushedTexture()
		if copied then
			buttonArt(nt, collapsed); buttonArt(pt, collapsed)
		else
			local state = collapsed and "Plus" or "Minus"
			b:SetNormalTexture("Interface\\Buttons\\UI-" .. state .. "Button-Up")
			b:SetPushedTexture("Interface\\Buttons\\UI-" .. state .. "Button-Down")
		end
	end
	h:EnableMouse(true)
	h:SetScript("OnMouseUp", function(_, mouse) if mouse == "LeftButton" then toggle() end end)
	return h
end
-- 3.2.10 (GoldFarm.lua: the Gold per Hour card): the same header, art and fonts for other cards in the tracker's top slot
api.cardHeader = createHeader
api.cardMirrorHeaderArt = function(h) if type(h.art) == "table" then pcall(mirrorHeaderArt, h) end end
api.cardFontOf = function(name, size) return fontOf(name, size) end
api.cardArt = CARD
-- nine slices of the card art on a frame; returns a function(w, h) that places them
function api.cardSlices(frame)
	local own = {}
	for i = 1, 9 do
		local tex = frame:CreateTexture(nil, "BACKGROUND")
		tex:SetTexture(CARD)
		own[i] = tex
	end
	return function(w, h)
		local c = math.min(CARD_CORNER, w / 2, h / 2)
		local t = CARD_CORNER / CARD_TEX
		local cols = { { 0, c, 0, t }, { c, w - 2 * c, t, 1 - t }, { w - c, c, 1 - t, 1 } }
		local rows = { { 0, c, 0, t }, { c, h - 2 * c, t, 1 - t }, { h - c, c, 1 - t, 1 } }
		for r = 1, 3 do
			for col = 1, 3 do
				local tex, cx, cy = own[(r - 1) * 3 + col], cols[col], rows[r]
				tex:ClearAllPoints()
				tex:SetPoint("TOPLEFT", frame, "TOPLEFT", cx[1], -cy[1])
				tex:SetSize(math.max(cx[2], 0.01), math.max(cy[2], 0.01))
				tex:SetTexCoord(cx[3], cx[4], cy[3], cy[4])
			end
		end
	end
end

local function createCard()
	card = CreateFrame("Frame", "ForeverTrackerPlusDungeonCard", UIParent)
	header = createHeader(card)
	header:SetHeight(26)
	body = CreateFrame("Frame", nil, card)
	for i = 1, 9 do
		local tex = body:CreateTexture(nil, "BACKGROUND")
		tex:SetTexture(CARD)
		slices[i] = tex
	end
	-- 3.2.6 (user: "Remove the second square box border outline."): no gold edge of our own any more; the card's art
	-- has its own frame
	title = body:CreateFontString(nil, "OVERLAY")
	title:SetJustifyH("LEFT")
	title:SetWordWrap(false)
	title:SetTextColor(0.95, 0.92, 0.85)
	title:SetShadowOffset(1, -1)
	title:SetShadowColor(0, 0, 0, 1)
	banner = body:CreateTexture(nil, "ARTWORK")
	banner:SetTexture(BANNER)
	bannerText = body:CreateFontString(nil, "OVERLAY")
	bannerText:SetTextColor(1, 0.86, 0.45)
	bannerText:SetShadowOffset(0, 0)
	bannerText:SetShadowColor(0, 0, 0, 1)
	-- R106-88: the book after the name (3.2.6: our loot window), the reset button after the book
	body.book = CreateFrame("Button", nil, body)
	body.book:SetSize(ICON_SIZE, ICON_SIZE)
	body.book.icon = body.book:CreateTexture(nil, "ARTWORK")
	-- R106-91 / R106-98: the whole button; the book in Book.tga has its own margin (about 14 of the 18 px, as the
	-- reset button's and the eye's art)
	body.book.icon:SetAllPoints()
	body.book.icon:SetTexture(BOOK)
	body.book:SetScript("OnClick", function()
		if api.openLootWindow then api.openLootWindow() end
	end)
	body.book:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Gear Finder")
		GameTooltip:AddLine("Click: the best items for your spec, slot by slot, and where they drop.", 0.56, 0.75, 0.94, true)
		GameTooltip:Show()
	end)
	-- 3.2.6: the reset button: the run starts again (time, gold and kills from zero)
	body.reset = CreateFrame("Button", nil, body)
	body.reset:SetSize(ICON_SIZE, ICON_SIZE)
	body.reset.icon = body.reset:CreateTexture(nil, "ARTWORK")
	body.reset.icon:SetPoint("CENTER")
	body.reset.icon:SetSize(ICON_SIZE - 4, ICON_SIZE - 4)
	body.reset.icon:SetTexture(RESET)
	body.reset:SetHighlightTexture(RESET, "ADD")
	body.reset:SetScript("OnClick", function() if api.dungeonRunReset then api.dungeonRunReset() end end)
	body.reset:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Reset the run")
		GameTooltip:AddLine("Click: the time, gold and killed bosses start again from zero.", 0.56, 0.75, 0.94, true)
		GameTooltip:Show()
	end)
	body.reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- 3.2.6: a dungeon in wings that share one instance (Scarlet Monastery): click the name for the next wing
	body.nameHit = CreateFrame("Button", nil, body)
	-- 3.2.6 (user: Stratholme Live, Undead or Full Run): in Stratholme the click asks which run again
	body.nameHit:SetScript("OnClick", function()
		-- (Blackrock Spire too: LBRS, UBRS or Full Run)
		if api.dungeonAskRun and api.dungeonAskRun() then return end
		if api.lootNextWing then api.lootNextWing() end
	end)
	-- 3.2.6 (user: "Put Instances this hour x/5 in a tooltip when hovering the dungeon name."): the name's tooltip has the
	-- instance count and the saved lockout (InstanceCap.lua), no line on the card any more
	body.nameHit:SetScript("OnEnter", function(self)
		local key, e, list = (api.lootHere or function() end)()
		local _, iname = instance()
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(e and e.name or iname or "")
		local group = api.dungeonRunGroup and api.dungeonRunGroup(key)
		if (key == "Stratholme" or key == "Maraudon" or group) and api.dungeonStratSide then
			local side = api.dungeonStratSide()
			local SIDE = { live = "Live (main gate)", undead = "Undead (service gate)", lbrs = "Lower Blackrock Spire",
				ubrs = "Upper Blackrock Spire", dme = "Dire Maul East", dmw = "Dire Maul West", dmn = "Dire Maul North",
				smg = "Graveyard", sml = "Library", sma = "Armory", smc = "Cathedral",
				purple = "Purple (Foulspore Cavern)", orange = "Orange (Wicked Grotto)" }
			GameTooltip:AddLine(("Run: %s"):format(SIDE[side] or "Full Run"), 0.85, 0.85, 0.85)
		end
		if api.instanceCapOn and api.instanceCapOn() and api.instanceCapTooltip then
			local saved = api.savedLockout and api.savedLockout(iname)
			GameTooltip:AddLine(" ")
			api.instanceCapTooltip(GameTooltip)
			if saved and saved.total > 0 then
				GameTooltip:AddLine(("Saved: %d/%d bosses"):format(saved.progress, saved.total), 0.85, 0.85, 0.85)
			end
		end
		if key == "Stratholme" then GameTooltip:AddLine("Click: change the run (Live, Undead or Full Run).", 0.56, 0.75, 0.94)
		elseif group == "brs" then GameTooltip:AddLine("Click: change the run (LBRS, UBRS or Full Run).", 0.56, 0.75, 0.94)
		elseif key == "Maraudon" then GameTooltip:AddLine("Click: change the run (Purple, Orange or Full Run).", 0.56, 0.75, 0.94)
		elseif group == "sm" then GameTooltip:AddLine("Click: change the run (Graveyard, Library, Armory, Cathedral or Full Run).", 0.56, 0.75, 0.94)
		elseif group == "dm" then GameTooltip:AddLine("Click: change the run (East, West, North or Full Run).", 0.56, 0.75, 0.94)
		elseif list and #list > 1 then GameTooltip:AddLine("Click: the next wing.", 0.56, 0.75, 0.94) end
		GameTooltip:AddLine(bossesHidden() and "Click the card: show the bosses, time and gold."
			or "Click the card: hide the bosses, time and gold.", 0.56, 0.75, 0.94)
		GameTooltip:AddLine("Right-click the card: more", 0.56, 0.75, 0.94)
		GameTooltip:Show()
	end)
	body.nameHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	body.book:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- 3.2.6 (user: "Get rid of the eye visibility button. Instead, if background is clicked, hide or show the dungeon
	-- card."): no eye; a left click on the card's background hides or shows its bosses, time and gold (the name line
	-- stays, so a click there shows them again). Clicks on the name, the buttons, the deaths and the bosses are theirs
	body:EnableMouse(true)
	body:SetScript("OnMouseUp", function(self, mouse)
		-- 3.2.6 (user: right-click menu, "change run type, reset instance, 2d or 3d, card settings, wowhead url, hide
		-- card"): the card's menu, as the quests' right-click menu
		if mouse == "RightButton" then api.dungeonCardMenu(self); return end
		if mouse ~= "LeftButton" then return end
		db.dungeonJournalHidden = nil -- (R106-89's own setting, no longer used)
		setBossesHidden(not bossesHidden())
		if api.applyLayout then api.applyLayout() end
	end)
	skull = body:CreateTexture(nil, "ARTWORK")
	skull:SetTexture(TOMBSTONE)
	-- 3.2 (user): the run light, left of the skull: a small red dot that pulses while the run goes on
	body.runLight = body:CreateTexture(nil, "OVERLAY")
	body.runLight:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Textures\\MarkerGlow")
	body.runLight:SetVertexColor(1, 0.15, 0.1, 1)
	body.runLight:SetSize(12, 12)
	body.runLight:Hide()
	-- 3.2.6 (user: "Move the blinding red dot to left of timer, replacing the clock icon."): DungeonBosses.lua puts it
	-- left of the time
	api.dungeonRunDot = body.runLight
	deathText = body:CreateFontString(nil, "OVERLAY")
	deathText:SetTextColor(1, 1, 1)
	deathText:SetShadowOffset(1, -1)
	deathText:SetShadowColor(0, 0, 0, 1)
	-- the banner and the skull explain themselves on hover
	local function tip(owner, text)
		owner:SetScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			GameTooltip:SetText(text())
			GameTooltip:Show()
		end)
		owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	body.bannerHit = CreateFrame("Frame", nil, body)
	body.bannerHit:SetAllPoints(banner)
	body.bannerHit:EnableMouse(true)
	tip(body.bannerHit, function() return "Players in the group: " .. (bannerText:GetText() or "1") end)
	body.skullHit = CreateFrame("Frame", nil, body)
	body.skullHit:EnableMouse(true)
	-- 3.2.6: DungeonBosses.lua puts the tombstone and the deaths on the time line (where the kill count was)
	api.dungeonDeathMark = { icon = skull, text = deathText, hit = body.skullHit }
	body.skullHit:SetScript("OnEnter", function(self) self.ftpTip = true; deathTooltip(self) end)
	body.skullHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- R106-100: instances this hour and the saved lockout (InstanceCap.lua), under the name
	capText = body:CreateFontString(nil, "OVERLAY")
	capText:SetJustifyH("LEFT")
	capText:SetTextColor(0.8, 0.8, 0.8)
	capText:SetShadowOffset(1, -1)
	capText:SetShadowColor(0, 0, 0, 1)
	if capText.SetWordWrap then capText:SetWordWrap(false) end
	body.capHit = CreateFrame("Frame", nil, body)
	body.capHit:SetAllPoints(capText)
	body.capHit:EnableMouse(true)
	body.capHit:SetScript("OnEnter", function(self)
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		if api.instanceCapTooltip then api.instanceCapTooltip(GameTooltip) end
		GameTooltip:Show()
	end)
	body.capHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- the card's texts and fonts
local function fill(kind, name)
	local hFile, hSize, hFlags = fontOf("ObjectiveTrackerHeaderFont", 14)
	local lFile, lSize, lFlags = fontOf("ObjectiveTrackerLineFont", 12)
	if header.Text then
		header.Text:SetText(kind == "raid" and (_G.LFG_TYPE_RAID or RAID or "Raid") or (_G.LFG_TYPE_DUNGEON or "Dungeon"))
	end
	title:SetFont(hFile, hSize + 1, hFlags)
	title:SetText(name or "")
	local players = (GetNumGroupMembers and GetNumGroupMembers()) or 0
	bannerText:SetFont(hFile, hSize + 1, "OUTLINE")
	bannerText:SetText(tostring(math.max(players, 1)))
	deathText:SetFont(lFile, lSize + 1, lFlags)
	local deaths = api.dungeonDeaths()
	deathText:SetText(tostring(deaths))
	-- 3.2 (user): more deaths: the number shakes red; another number of players: it bumps (Animations.lua)
	if type(deaths) == "number" and type(body.qtsDeaths) == "number" and deaths > body.qtsDeaths and api.animDeath then
		api.animDeath(deathText)
		if api.animTombBump then api.animTombBump(skull) end
	end
	body.qtsDeaths = deaths
	local count = math.max(players, 1)
	if type(body.qtsPlayers) == "number" and body.qtsPlayers ~= count and api.animPartyBump then api.animPartyBump(bannerText) end
	body.qtsPlayers = count
	return hSize, lSize
end

-- 3.2.6: the card's right-click menu ----------------------------------------------------------------------------
-- "Hide card": hidden in this instance until you leave it (hiddenIn: its instance ID)
-- (3.2.6, user: "Remove the reset instance": no Reset instance line)
local hiddenIn
function api.dungeonCardMenu(owner)
	if not api.contextMenu then return end
	api.contextMenu(owner, function(_, root)
		local key, e = (api.lootHere or function() end)()
		local _, iname = instance()
		root:CreateTitle(e and e.name or iname or "Dungeon")
		if api.dungeonRunKind and api.dungeonRunKind() and api.dungeonAskRun then
			root:CreateButton("Change run type", function() api.dungeonAskRun() end)
		end
		local flat = db and db.bossPortrait2D == true
		root:CreateButton(flat and "3D boss portraits" or "2D boss portraits", function()
			db.bossPortrait2D = (not flat) or nil
			if api.dungeonBossesRepaint then api.dungeonBossesRepaint() end
		end)
		-- 3.2.10: the gold rows by hand (also in a group); hidden details come back with them
		if api.goldDungeonSet and instance() == "party" then
			local goldOn = api.goldDungeonOn() and not bossesHidden()
			root:CreateButton(goldOn and "Hide gold per hour" or "Show gold per hour", function()
				if not goldOn then setBossesHidden(false) end
				api.goldDungeonSet(not goldOn)
			end)
		end
		root:CreateButton("Card settings", function() if api.openConfigTab then api.openConfigTab("dungeonextras") end end)
		if e and e.area and api.showCopyURL then
			root:CreateButton("|cff33ff99Wowhead URL|r", function()
				api.showCopyURL(("https://www.wowhead.com/forever/zone=%d"):format(e.area), "Wowhead URL")
			end)
		end
		-- (user: "Add a divider above Hide card")
		root:CreateDivider()
		root:CreateButton("Hide card", function()
			local _, _, id = instance()
			hiddenIn = id or iname or true
			if api.applyLayout then api.applyLayout() end
		end)
	end)
end

-- 3.2.6 (user: "Put the prompt that asks what type of run it is into the Dungeon Card"): the run question (Stratholme,
-- Blackrock Spire, Maraudon, Dire Maul, Scarlet Monastery) on the card, under the name: a short line and one button
-- for each answer (two rows when there are more than 3). The bosses go under it. askQ: { text, choices = { { label,
-- answer } }, pick(answer) }. Only while the card can show; else DungeonPlus.lua asks in its own window
local askQ, askText
local askButtons = {}
local ASK_BTN_H, ASK_GAP = 20, 4
function api.dungeonCardAsk(q)
	if not (enabled() and q and type(q.choices) == "table" and #q.choices > 0 and CreateFrame) then return false end
	local kind, name, instID = instance()
	if not kind then return false end
	if hiddenIn ~= nil and hiddenIn == (instID or name or true) then return false end
	askQ = q
	if api.applyLayout then api.applyLayout() end
	return true
end
api.dungeonCardAskShown = function() return askQ end -- (tests)
local function askPick(answer)
	local q = askQ
	askQ = nil
	if q and q.pick then pcall(q.pick, answer) end
	if api.applyLayout then api.applyLayout() end
end
api.dungeonCardAskPick = askPick -- (tests)
-- the question's line and buttons from top (px under the body's top); its height (0: no question)
local function layoutAsk(top, width, lFile, lSize, lFlags)
	if not askQ then
		if askText then askText:Hide() end
		for _, b in ipairs(askButtons) do b:Hide() end
		return 0
	end
	if not askText then
		askText = body:CreateFontString(nil, "OVERLAY")
		askText:SetJustifyH("LEFT")
		askText:SetShadowOffset(1, -1)
		askText:SetShadowColor(0, 0, 0, 1)
		askText:SetTextColor(1, 0.82, 0)
	end
	if lFile then askText:SetFont(lFile, lSize, lFlags) end
	askText:SetText(askQ.text or "Which run are you doing?")
	askText:ClearAllPoints()
	askText:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -top)
	askText:SetWidth(width - 2 * PAD)
	askText:Show()
	local n = #askQ.choices
	local perRow = n <= 3 and n or math.ceil(n / 2)
	local rows = math.ceil(n / perRow)
	local inner = width - 2 * PAD
	local btnW = math.floor((inner - (perRow - 1) * ASK_GAP) / perRow)
	local y = top + lSize + 6
	for i = 1, math.max(n, #askButtons) do
		local c = askQ.choices[i]
		local b = askButtons[i]
		if c and not b then
			b = CreateFrame("Button", nil, body, "UIPanelButtonTemplate")
			b:SetScript("OnClick", function(self) askPick(self.ftpAnswer) end)
			askButtons[i] = b
		end
		if b then
			if c then
				local row, col = math.floor((i - 1) / perRow), (i - 1) % perRow
				b.ftpAnswer = c[2]
				b:SetText(c[1])
				b:SetSize(btnW, ASK_BTN_H)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", body, "TOPLEFT", PAD + col * (btnW + ASK_GAP), -(y + row * (ASK_BTN_H + ASK_GAP)))
				b:Show()
			else
				b:Hide()
			end
		end
	end
	return (lSize + 6) + rows * ASK_BTN_H + (rows - 1) * ASK_GAP + ROW_GAP
end

-- 3.2.10 (user: "Yes, add it"): the gold part slides open when you say Yes (Animations.lua animGoldOpen). Only the
-- card's art and the gold rows' height move; the room in the tracker is the full card's from the start
local goldPart = { k = 1, h = 0 } -- how far open (0-1); the last layout's width, card height without gold, gold height
local function placeGold(k)
	goldPart.k = k
	local rows = api.dungeonGoldFrame and api.dungeonGoldFrame()
	if not (rows and body and goldPart.h > 0) then return end
	if rows.SetClipsChildren then rows:SetClipsChildren(k < 1) end
	rows:SetHeight(math.max(goldPart.h * k, 1))
	rows:SetAlpha(k)
	local h = goldPart.base + (goldPart.h + PAD - 4) * k
	body:SetSize(goldPart.width, h)
	layoutSlices(goldPart.width, h)
end
function api.dungeonGoldOpen()
	if body and body:IsShown() and goldPart.h > 0 and api.animGoldOpen then api.animGoldOpen(placeGold) end
end

function api.layoutDungeonCard(anchor, base, alpha)
	local kind, name, instID = instance()
	-- (hidden with the menu's "Hide card" until you leave this instance)
	if not kind then hiddenIn = nil; askQ = nil
	elseif hiddenIn ~= nil and hiddenIn == (instID or name or true) then kind = nil end
	local on = enabled() and kind ~= nil and anchor ~= nil and anchor.IsShown and anchor:IsShown()
	if not on then
		if card then card:Hide() end
		if api.dungeonBossesHide then api.dungeonBossesHide() end
		if not kind and api.goldDungeonQuestion then api.goldDungeonQuestion() end -- (forgets the group you were in)
		return 0
	end
	if not card then createCard() end
	-- our tracker's top slot (Own/Frame.lua api.ownCardHost) and its Quests header: width, scale, left edge and header
	-- height come from them
	local module = anchor
	local ui = UIParent:GetEffectiveScale()
	local s = (module and module.GetEffectiveScale and module:GetEffectiveScale() or anchor:GetEffectiveScale()) / ui
	local width = module and module.GetWidth and module:GetWidth() or 260
	local mLeft, aLeft = module and module.GetLeft and module:GetLeft(), anchor:GetLeft()
	local dx = (mLeft and aLeft) and ((mLeft * module:GetEffectiveScale() - aLeft * anchor:GetEffectiveScale()) / ui) or 0
	card:SetScale(s)
	card:SetFrameStrata(anchor:GetFrameStrata())
	card:SetFrameLevel(anchor:GetFrameLevel() + 5)
	-- 3.2.6 (user: "Dungeon Card should not fade in combat. Only other parts."): the general opacity and the raid fade,
	-- never the combat fade (Core.lua api.cardAlpha)
	card:SetAlpha(api.cardAlpha and api.cardAlpha() or alpha or 1)
	card:ClearAllPoints()
	card:SetPoint("TOPLEFT", anchor, "TOPLEFT", dx / s, -base / s)
	-- R106-97: the Quests header's width, left edge, height and art (the line under it), so both lines match
	local questsHeader = api.ownQuestsHeaderFrame and api.ownQuestsHeaderFrame()
	local qw = questsHeader and questsHeader.GetWidth and questsHeader:GetWidth()
	local qLeft = questsHeader and questsHeader.GetLeft and questsHeader:GetLeft()
	header:ClearAllPoints()
	if qw and qw > 0 and qLeft and mLeft then
		local hx = (qLeft * questsHeader:GetEffectiveScale() - mLeft * module:GetEffectiveScale()) / ui / s
		header:SetPoint("TOPLEFT", card, "TOPLEFT", hx, 0)
		header:SetWidth(qw * questsHeader:GetEffectiveScale() / ui / s)
	else
		header:SetPoint("TOPLEFT", card, "TOPLEFT", 0, 0)
		header:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, 0)
	end
	-- R106-116: the "Dungeon" header and the line under it can be hidden (Dungeon card > "Dungeon header and its
	-- line", db.dungeonHeader). Hidden, its room stays (user: turning it off and on must not move the tracker): the card
	-- and all under it keep their places; the card is never collapsed then (its collapse button is in the header)
	local headerOn = db.dungeonHeader ~= false
	header:SetShown(headerOn)
	local qh = questsHeader and questsHeader.GetHeight and questsHeader:GetHeight()
	if qh and qh > 0 then header:SetHeight(qh * questsHeader:GetEffectiveScale() / ui / s) end
	if type(header.art) == "table" then pcall(mirrorHeaderArt, header) end
	if header.SetCollapsed then pcall(header.SetCollapsed, header, db.dungeonCollapsed and true or false) end
	local hSize, lSize = fill(kind, name)
	local headerH = header:GetHeight() or 26
	local height = headerH + 4
	local collapsed = headerOn and db.dungeonCollapsed
	if collapsed then
		if api.hideDungeonExtras then api.hideDungeonExtras() end
		-- (a question waiting on the collapsed card: asked again in its own window)
		if askQ then
			local q = askQ
			askQ = nil
			if q.fallback then pcall(q.fallback) end
		end
		if api.dungeonGoldHide then api.dungeonGoldHide() end
		body:Hide()
		if api.dungeonBossesHide then api.dungeonBossesHide() end
	else
		-- R106-89: one line: the name, the book, the reset button and the eye; then the skull and the deaths left of
		-- the banner, level with the name; under them the time, gold and bosses (DungeonBosses.lua), unless the eye
		-- hid them
		local nameH = hSize + 3
		-- R106-100: the instance line under the name (InstanceCap.lua), when on
		-- 3.2.6 (user: "Put Instances this hour x/5 in a tooltip when hovering the dungeon name."): no line; the name's
		-- tooltip has it. The hourly limit just reached: the name shakes (Animations.lua animCapShake)
		local capOn = false
		if api.instanceCapOn and api.instanceCapOn() and api.instanceCap then
			local okC, count, limit = pcall(api.instanceCap)
			local full = okC and type(count) == "number" and type(limit) == "number" and count >= limit or false
			if full and body.qtsCapFull == false and api.animCapShake then api.animCapShake(title) end
			body.qtsCapFull = full
		end
		local capH = capOn and (lSize + 4) or 0
		-- 3.2 (DungeonPlus.lua): splits, the party's quests here, share, boss abilities; lines under the instance line
		if api.layoutDungeonExtras then
			local okX, extraH = pcall(api.layoutDungeonExtras, body, PAD, PAD + nameH + capH + 2,
				width - 2 * PAD - BANNER_W - 6, lSize, name)
			if okX and type(extraH) == "number" then capH = capH + extraH end
		end
		local contentTop = math.max(PAD + nameH + capH + ROW_GAP, BANNER_H + 2)
		local cardH = math.max(PAD + nameH + capH + PAD, BANNER_H + 4)
		-- 3.2.6: the run question, when one waits for an answer; the bosses go under it
		-- 3.2.10: alone in a dungeon: "Solo gold farm?" (GoldFarm.lua), after the run question; none while the bosses,
		-- time and gold are hidden
		do
			local gq = api.goldDungeonQuestion and api.goldDungeonQuestion()
			if bossesHidden() then gq = nil end
			if askQ and askQ.gold and not gq then askQ = nil end
			askQ = askQ or gq or nil
			local aFile, _, aFlags = fontOf("ObjectiveTrackerLineFont", 12)
			local askH = layoutAsk(contentTop, width, aFile, lSize, aFlags)
			if askH > 0 then
				contentTop = contentTop + askH
				cardH = math.max(cardH, contentTop + PAD - ROW_GAP)
			end
		end
		if capOn then
			local lFile, _, lFlags = fontOf("ObjectiveTrackerLineFont", 12)
			capText:SetFont(lFile, lSize, lFlags)
			capText:SetText(api.instanceCapText(name))
			capText:ClearAllPoints()
			capText:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -(PAD + nameH + 2))
			-- 3.2 (user): the hourly limit just reached: the line shakes (Animations.lua animCapShake)
			local okC, count, limit = pcall(api.instanceCap)
			local full = okC and type(count) == "number" and type(limit) == "number" and count >= limit or false
			if full and body.qtsCapFull == false and api.animCapShake then api.animCapShake(capText) end
			body.qtsCapFull = full
			capText:SetWidth(width - 2 * PAD - BANNER_W - 6)
			capText:Show()
			body.capHit:Show()
		else
			capText:Hide()
			body.capHit:Hide()
		end
		-- 3.2.6: our bosses, time and gold under the lines (DungeonBosses.lua); none for an instance not in our data
		local bossesOn = false
		local skullSize = math.max(lSize + 2, 14)
		skull:SetSize(skullSize, skullSize)
		if not bossesHidden() and api.dungeonBossesLayout then
			local lFile, _, lFlags = fontOf("ObjectiveTrackerLineFont", 12)
			local okB, bh = pcall(api.dungeonBossesLayout, body, contentTop, width, lFile, lSize, lFlags)
			if okB and type(bh) == "number" and bh > 0 then cardH = contentTop + bh + 4; bossesOn = true end
			-- 3.3.3 (user: "Dungeon card stopped working ... what happened?"): an error no longer hides the bosses
			-- without a word: it is said once in the chat
			if not okB and api.dungeonCardError then api.dungeonCardError(bh) end
		elseif api.dungeonBossesHide then
			api.dungeonBossesHide()
		end
		-- 3.2.10: gold per hour at the bottom (GoldFarm.lua), when you said yes
		goldPart.h = 0
		if not bossesHidden() and api.dungeonGoldLayout then
			local okG, gh = pcall(api.dungeonGoldLayout, body, cardH, width)
			if okG and type(gh) == "number" and gh > 0 then
				goldPart.width, goldPart.base, goldPart.h = width, cardH, gh
				cardH = cardH + gh + PAD - 4
			end
		elseif api.dungeonGoldHide then
			api.dungeonGoldHide()
		end
		body:ClearAllPoints()
		body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
		body:SetSize(width, cardH)
		layoutSlices(width, cardH)
		if goldPart.k < 1 then placeGold(goldPart.k) end -- (laid out again while it slides open)
		banner:SetSize(BANNER_W, BANNER_H)
		banner:ClearAllPoints()
		banner:SetPoint("TOPRIGHT", body, "TOPRIGHT", -PAD, 1)
		-- the number in the middle of the banner's cloth (its notch left out: the cloth is the top 40 of the art's 48
		-- rows, so its middle is 3 px above the banner's at 36 px; digits sit 1 px high in their line, so 2 px)
		-- 3.2.6 (user: "Number of players in group should be centered in the banner properly."): as wide as the banner,
		-- centred, and no shadow (it pushed the number 1 px right and down; the outline is enough)
		bannerText:ClearAllPoints()
		bannerText:SetWidth(BANNER_W)
		bannerText:SetJustifyH("CENTER")
		bannerText:SetPoint("CENTER", banner, "CENTER", 0, math.floor(BANNER_H * 3 / 36 + 0.5) - 1)
		-- the deaths: on the time line right of the gold (DungeonBosses.lua places them); while the bosses are hidden,
		-- left of the banner on the name's line
		if not bossesOn then
			deathText:ClearAllPoints()
			deathText:SetPoint("RIGHT", banner, "LEFT", -6, 0)
			deathText:SetPoint("TOP", body, "TOP", 0, -(PAD + math.max(nameH - (lSize + 1), 0) / 2))
			skull:ClearAllPoints()
			skull:SetPoint("RIGHT", deathText, "LEFT", -3, skull.ftpBumpY or 0)
		end
		-- the run's red dot: left of the time line (DungeonBosses.lua places it); none while the bosses are hidden
		if api.animRunLight then
			api.animRunLight(body.runLight, bossesOn and api.dungeonRunActive and api.dungeonRunActive() or false)
		end
		if bossesOn and api.dungeonBossesTick then api.dungeonBossesTick() end
		body.skullHit:ClearAllPoints()
		body.skullHit:SetPoint("TOPLEFT", skull, "TOPLEFT")
		body.skullHit:SetPoint("BOTTOMRIGHT", deathText, "BOTTOMRIGHT")
		-- the name, then its buttons right after it; the name cut short only when they need the room
		local here = api.lootHere and api.lootHere()
		local resetShown = here ~= nil and api.dungeonRunInfo and api.dungeonRunInfo() ~= nil
		local buttonsW = (ICON_SIZE + 4) + (resetShown and (ICON_SIZE + 3) or 0) -- (3.2.6: no eye)
		local deathsW = bossesOn and 0 or (skullSize + 3 + (deathText:GetStringWidth() or 10) + 6)
		local room = width - 2 * PAD - BANNER_W - 6 - deathsW - buttonsW - 4
		title:ClearAllPoints()
		title:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -PAD)
		title:SetWidth(0)
		-- 3.2.6 (user: "Resize the dungeon name text to make it fit."): a long name gets a smaller font (down to 4
		-- points smaller, 9 at least) before it is cut short
		local function measure()
			return title.GetUnboundedStringWidth and title:GetUnboundedStringWidth() or title:GetStringWidth() or 0
		end
		local tFile, tSize, tFlags = title:GetFont()
		local full = measure()
		if type(tSize) == "number" and tFile then
			local base = math.floor(tSize + 0.5)
			local size = base
			while full > room and size > math.max(base - 4, 9) do
				size = size - 1
				title:SetFont(tFile, size, tFlags)
				full = measure()
			end
		end
		local titleW = math.max(math.min(full + 1, room), 20)
		title:SetWidth(titleW)
		-- 3.2.6 (user: "Book/reset/eye move over to right to fill that empty space now."): the buttons at the right,
		-- next to the banner (or the deaths, while the bosses are hidden): the eye, then the reset button, then the
		-- book; level with the name
		body.book:SetSize(ICON_SIZE, ICON_SIZE)
		body.book:SetShown(ns.lootData ~= nil)
		body.reset:SetShown(resetShown and true or false)
		body.book:ClearAllPoints()
		body.reset:ClearAllPoints()
		local rightX = width - PAD - BANNER_W - 6 - deathsW -- the buttons' right edge, from the body's left
		local prev
		for _, b in ipairs({ body.reset, body.book }) do
			if b == body.book or b:IsShown() then
				if prev then
					b:SetPoint("RIGHT", prev, "LEFT", -3, 0)
				else
					b:SetPoint("RIGHT", title, "RIGHT", rightX - (PAD + titleW), 0)
				end
				prev = b
			end
		end
		-- the name's click area (wings)
		body.nameHit:ClearAllPoints()
		body.nameHit:SetAllPoints(title)
		body.qtsBossesOn = bossesOn
		body:Show()
		height = height + cardH + 8
	end
	card:SetSize(width, height)
	card:Show()
	return height * s
end

-- 3.2 (user): a boss died faster than your best (DungeonPlus.lua): "NEW BEST" on the card
function api.dungeonCardNewBest(text)
	if body and body:IsShown() and api.animNewBest then api.animNewBest(body, text) end
end

-- 3.2 (user): a boss was killed (DungeonPlus.lua): its portrait turns over and shows a check (Animations.lua
-- animBossKill); the last boss (cleared): the card flashes and says CLEARED (animCleared)
function api.dungeonCardKill(bossName, cleared)
	if api.dungeonBossesKill then pcall(api.dungeonBossesKill, bossName) end
	if cleared and body and body:IsShown() and api.animCleared then api.animCleared(body) end
end

function api.setDungeonCard(on)
	db.dungeonCard = on and true or false
	if api.applyLayout then api.applyLayout() end
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local frame = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "PLAYER_DEAD",
		"PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
		pcall(frame.RegisterEvent, frame, e)
	end
	frame:SetScript("OnEvent", ftpTimed("Tracker/Dungeon", function(_, event)
		if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
			if api.applyLayout then api.applyLayout() end
		end
		if card and card:IsShown() then
			countDeaths()
			if event == "GROUP_ROSTER_UPDATE" and bannerText then
				bannerText:SetText(tostring(math.max((GetNumGroupMembers and GetNumGroupMembers()) or 0, 1)))
				-- 3.2.10: no longer alone: the gold question goes
				local gq = api.goldDungeonQuestion and api.goldDungeonQuestion()
				if askQ and askQ.gold and not gq and api.applyLayout then api.applyLayout() end
			end
			if deathText then deathText:SetText(tostring(api.dungeonDeaths())) end
		end
	end))
	-- twice a second while inside: the party's deaths
	local ticker = CreateFrame("Frame")
	local acc, capAcc = 0, 0
	ticker:SetScript("OnUpdate", function(_, elapsed)
		acc = acc + elapsed
		if acc < 0.5 then return end
		acc = 0
		if not (enabled() and instance()) then return end
		if countDeaths() and deathText then deathText:SetText(tostring(api.dungeonDeaths())) end
		-- R106-100: the instance line's times, every 30 s
		capAcc = capAcc + 0.5
		if capAcc >= 30 and capText and capText:IsShown() and api.instanceCapText then
			capAcc = 0
			local _, name = instance()
			capText:SetText(api.instanceCapText(name))
		end
	end)
end
