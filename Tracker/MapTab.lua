-- ForeverTrackerPlus: a "Database" tab on the right of the world map's quest log (3.2.2, user: the map search bar was
-- hidden again on a dungeon map; "1, add that animation too").
-- The tab sits in the quest log's side tab column, so no map art can cover it. A click shows our panel in the quest
-- log's place: a search box and the matches of every kind (api.dbSearch, the /ftp db search). 3.2.3: it replaces the
-- search bar on the map (MapSearch.lua, removed: user "Get rid of the database searchbar now that we have tab").
-- Click a match: it goes on the map (api.dbShowOnMap). The last row: the database window with the text.
-- The bar with what is on the map is here too (api.dbBarPaint).
-- With ForeverCore loaded, the tab joins its shared column (ForeverCore.QuestLogTabs.Register), so it stacks with the
-- other Forever addons' tabs. Without it, our own tab does the same, the way of ForeverCore's UI/QuestLogTabs.lua
-- (GPL-3.0-or-later, cjber; adapted): a LargeSideTabButtonTemplate Button under the stock tabs; selecting it hides the
-- quest log's content frames, and going back shows them again as displayMode says. No OnShow or OnHide script under
-- the world map (it taints the gamepad's bindings): the panel manager's callbacks tell us when the map closes.
-- Switch: db.mapTab (Basics > Main), on by default. Animation: api.animMapTab (GENERAL > Animations > "maptab").
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api
local db

local KEY = "ForeverTrackerPlusDatabase"
local ROW_H, HEAD_H, DETAIL_H, TOP, MAX_ROWS = 38, 22, 17, 32, 18 -- (TOP: from the box to the list: the tabs)
local FALLBACK = { on = { 0.788, 0.635, 0.29 }, subLabel = { 0.6, 0.573, 0.522 }, rowLabel = { 0.95, 0.92, 0.85 },
	edge = { 0.29, 0.243, 0.184 } }
local function colours() return api.themeKit and api.themeKit.C or FALLBACK end

local tab, panel, box, note, allRow
local questsTab -- 3.2.5: our own Quests tab (no ForeverCore, and Forever hides the stock one)
local questsBaseY = -40 -- the client's Quests tab offset from the map's top
local rows = {}
local viaCore = false -- the tab is ForeverCore's (its column), else ours
local selected = false -- (our own tab only)
local made = false

local function on() return db and db.mapTab ~= false end
local function trim(t) return type(t) == "string" and t:match("^%s*(.-)%s*$") or "" end

-- ForeverCore's shared quest log tabs, when it is loaded
local function coreTabs()
	local fc = rawget(_G, "ForeverCore")
	local t = type(fc) == "table" and fc.QuestLogTabs
	return type(t) == "table" and type(t.Register) == "function" and t or nil
end
api.mapTabCore = coreTabs -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- the search (3.2.3, user: "Get rid of the database searchbar now that we have tab": moved here from MapSearch.lua)
---------------------------------------------------------------------------------------------------------------------
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
-- each kind's mark, as its pins on the map (api.dbTint): units orange, objects blue dots, quests a "!"
local function tintOf(key) return api.dbTint and api.dbTint[key] or key == "units" and { 1, 0.616, 0.27 } or { 0.35, 0.7, 1 } end
local KINDS = { { "units", "Unit", "Units" }, { "objects", "Object", "Objects" }, { "items", "Item", "Items" }, { "quests", "Quest", "Quests" } }
local ORDER = { 1, 3, 4, 2 } -- the groups in the list

-- every kind's matches: { [1..4] = ids, more = { }, note = "wait" (the names are read) | "short" (type more) | "empty" }
local function searchAll(text)
	local per = { more = {} }
	text = trim(text)
	for i, k in ipairs(KINDS) do
		local r = text ~= "" and api.dbSearch and api.dbSearch(k[1], text)
		per[i] = r and r.ids or {}
		per.more[i] = r and r.more or false
		if r and (r.mode == "wait" or r.mode == "short") then per.note = r.mode end
	end
	if text == "" or not api.dbSearch then per.note = "empty" end
	return per
end
-- the best of each kind in turn (1st unit, 1st object, 1st item, 1st quest, 2nd unit...) -> { { key, id, kind label } }
local function pick(per, max)
	local out = {}
	for n = 1, max do
		for i, k in ipairs(KINDS) do
			local id = per[i][n]
			if id and #out < max then out[#out + 1] = { k[1], id, k[2] } end
		end
		if #out >= max then break end
	end
	return out
end
api.mapTabMatches = function(text, max) -- (tests)
	local per = searchAll(text)
	return pick(per, max or MAX_ROWS), per.note
end

-- a row's mark: the item's own icon, an object's round icon (herbs, ores...), else the kind's dot or "!"
local function markOf(key, id)
	if key == "quests" then return "Interface\\GossipFrame\\AvailableQuestIcon", "plain" end
	local file, face
	if api.dbLook then file, face = api.dbLook(key, id) end
	if face then return face, "face" end
	if file then return file, "square" end
	return TEX .. "CircleHD", "dot", tintOf(key)
end
api.mapTabMark = markOf -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- the panel (3.3.4, the picture "Database and map tab"): the search box with the number found, a tab for each kind,
-- the matches in groups, each with a round picture, a second line and a + that puts it on the map. A clicked item
-- opens: where it comes from.
---------------------------------------------------------------------------------------------------------------------
local kindTabs, heads, details = {}, {}, {}
local onlyKind, offset, openKey = nil, 0, nil -- the kind of the open tab (nil: all), the scrolled rows, the open item
local last = nil -- the last search: { text =, per = }
local paint

local function line(parent, font, colour)
	local t = parent:CreateFontString(nil, "OVERLAY", font)
	t:SetJustifyH("LEFT")
	if t.SetWordWrap then t:SetWordWrap(false) end
	t:SetTextColor(colour[1], colour[2], colour[3])
	return t
end
local function boxed(f) -- the look of a small button
	if api.themeKit and api.themeKit.controlBg then api.themeKit.controlBg(f) return end
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.15, 0.12, 0.09, 1)
end

local function row(i)
	if rows[i] then return rows[i] end
	local C = colours()
	local r = CreateFrame("Button", nil, panel)
	r.back = r:CreateTexture(nil, "BACKGROUND") -- the open item
	r.back:SetAllPoints()
	r.back:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.12)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(C.on[1], C.on[2], C.on[3], 0.16)
	r.face = api.dbFace and api.dbFace(r, 30) or CreateFrame("Frame", nil, r)
	r.face:SetPoint("TOPLEFT", 4, -4)
	r.name = line(r, "GameFontHighlight", C.rowLabel)
	r.sub = line(r, "GameFontDisableSmall", C.subLabel)
	r.sub:SetPoint("TOPLEFT", 41, -20)
	r.sub:SetPoint("RIGHT", -34, 0)
	r.map = api.dbMapButton and api.dbMapButton(r, 24) or false
	if r.map then r.map:SetPoint("TOPRIGHT", -4, -7) end
	r:SetScript("OnClick", function(self)
		box:ClearFocus()
		if self.key and api.dbShowOnMap then
			openKey = self.key == "items" and "items" .. self.id or nil
			api.dbShowOnMap(self.key, self.id)
			paint(true)
		end
	end)
	if api.dbTip then
		r:SetScript("OnEnter", function(self)
			if not self.key then return end
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			api.dbTip(self.key, self.id)
			if self.key ~= "items" then GameTooltip:AddLine("Click: show on the map", 0.4, 0.8, 1) end
			GameTooltip:Show()
		end)
		r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	rows[i] = r
	return r
end
-- a kind's heading: its name, a thin line, "Show all 17" (opens its tab)
local function headOf(i)
	if heads[i] then return heads[i] end
	local C = colours()
	local h = CreateFrame("Button", nil, panel)
	h:SetHeight(HEAD_H)
	h.name = line(h, "GameFontNormal", C.on)
	h.name:SetPoint("LEFT", 6, 0)
	h.all = line(h, "GameFontHighlightSmall", { 0.561, 0.753, 0.941 })
	h.all:SetPoint("RIGHT", -4, 0)
	h.rule = h:CreateTexture(nil, "ARTWORK")
	h.rule:SetHeight(1)
	h.rule:SetPoint("LEFT", h.name, "RIGHT", 8, 0)
	h.rule:SetPoint("RIGHT", h.all, "LEFT", -8, 0)
	h.rule:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 0.9)
	h:SetScript("OnClick", function(self)
		onlyKind, offset = self.which, 0
		paint(true)
	end)
	heads[i] = h
	return h
end
-- one line of an open item: a small picture, "Looted from", who
local function detail(i)
	if details[i] then return details[i] end
	local C = colours()
	local d = CreateFrame("Frame", nil, panel)
	d:SetHeight(DETAIL_H)
	d.icon = d:CreateTexture(nil, "ARTWORK")
	d.icon:SetSize(13, 13)
	d.icon:SetPoint("LEFT", 41, 0)
	d.label = line(d, "GameFontHighlightSmall", C.subLabel)
	d.label:SetPoint("LEFT", d.icon, "RIGHT", 6, 0)
	d.name = line(d, "GameFontHighlightSmall", C.rowLabel)
	d.name:SetPoint("LEFT", d.label, "RIGHT", 6, 0)
	d.name:SetPoint("RIGHT", -6, 0)
	details[i] = d
	return d
end

-- the tabs over the list: each kind with its count, as wide as its words (no counts where they have no room)
local function paintTabs(per, total, more)
	local C = colours()
	local room = (panel:GetWidth() or 0) - 20
	for pass = 1, 2 do
		local x = 0
		for i = 1, 5 do
			local t = kindTabs[i]
			local n = i == 1 and "" or #per[i - 1] .. (per.more[i - 1] and "+" or "")
			local label = i == 1 and "All" or KINDS[i - 1][3]
			t.text:SetText(label .. ((pass == 1 and i > 1 and per.note == nil) and ("|cff8f8a80 " .. n .. "|r") or ""))
			local w = (t.text:GetStringWidth() or 40) + 10
			t:SetWidth(w)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6 + x, -6)
			x = x + w
			local on = (i == 1 and not onlyKind) or onlyKind == i - 1
			t.on:SetShown(on)
			local c = on and C.rowLabel or C.subLabel
			t.text:SetTextColor(c[1], c[2], c[3])
		end
		if x <= room then break end
	end
	box.ftpFound:SetText(per.note == nil and total > 0 and (total .. (more and "+" or "") .. " found") or "")
end

-- keep: only what is on the map or open changed, so the search is not run again
function paint(keep)
	if not panel then return end
	local C = colours()
	local text = trim(box:GetText() or "")
	if not (keep and last and last.text == text) then
		if not last or last.text ~= text then onlyKind, offset, openKey = nil, 0, nil end
		last = { text = text, per = searchAll(text) }
	end
	local per = last.per
	local total, more = 0, false
	for i = 1, 4 do total, more = total + #per[i], more or per.more[i] end
	paintTabs(per, total, more)

	local n, nHead, nDetail, y = 0, 0, 0, 0
	local function put(f, h)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -TOP - y)
		f:SetPoint("RIGHT", panel, "RIGHT", -8, 0)
		f:SetHeight(h)
		f:Show()
		y = y + h
	end
	local function add(key, id, words)
		n = n + 1
		local r = row(n)
		r.key, r.id, r.all = key or false, id or false, false
		r.face:SetShown(key and true or false)
		if r.map then r.map:SetShown(key and true or false) end
		r.back:Hide()
		r.name:ClearAllPoints()
		if key then
			r.name:SetPoint("TOPLEFT", 41, -5)
			r.name:SetPoint("RIGHT", -34, 0)
			r.name:SetText(api.dbRowText and api.dbRowText(key, id) or tostring(id))
			r.name:SetTextColor(C.rowLabel[1], C.rowLabel[2], C.rowLabel[3])
			r.sub:SetText(api.dbSubText and api.dbSubText(key, id) or "")
			if r.face.Look then r.face:Look(key, id) end
			if r.map then r.map.key, r.map.id = key, id; r.map.mark() end
		else
			r.name:SetPoint("LEFT", 8, 0)
			r.name:SetPoint("RIGHT", -8, 0)
			r.name:SetText(words)
			r.name:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
			r.sub:SetText("")
		end
		put(r, ROW_H)
		if key == "items" and openKey == "items" .. id and api.dbItemLines then
			r.back:Show()
			for _, l in ipairs(api.dbItemLines(id)) do
				nDetail = nDetail + 1
				local d = detail(nDetail)
				d.icon:SetTexture(l[1])
				d.label:SetText(l[2])
				d.name:SetText(l[3])
				put(d, DETAIL_H)
			end
			y = y + 4
		end
	end
	-- the room between the tabs and the button at the bottom (not known before the map was open once)
	local room = (panel:GetHeight() or 0) - 92 - 38
	if room < 150 then room = 400 end
	local function openLines(key, id)
		return key == "items" and openKey == "items" .. id and api.dbItemLines and #api.dbItemLines(id) * DETAIL_H + 4 or 0
	end
	if per.note == "empty" then
		note:SetText("Type a unit, object, item or quest (3 letters or more, or an ID). Click a match to show it on the map.")
		note:Show()
	else
		note:Hide()
		if per.note == "wait" then
			local building, progress = false, 0
			if api.dbIndexProgress then building, progress = api.dbIndexProgress() end
			add(nil, nil, building and ("Reading Questie's names... %d%%"):format(math.floor((progress or 0) * 100)) or "Needs Questie")
		elseif per.note == "short" and total == 0 then
			add(nil, nil, "Type 3 letters or more")
		elseif total == 0 then
			add(nil, nil, "Nothing found")
		elseif onlyKind then
			local key, ids = KINDS[onlyKind][1], per[onlyKind]
			local fit = math.max(math.floor(room / ROW_H), 1)
			offset = math.max(math.min(offset, #ids - fit), 0)
			if #ids == 0 then add(nil, nil, "Nothing found") end
			for i = offset + 1, #ids do
				if y + ROW_H + openLines(key, ids[i]) > room and i > offset + 1 then break end
				add(key, ids[i])
			end
		else
			-- as many as fit, shared fairly between the kinds
			local groups
			for max = MAX_ROWS, 1, -1 do
				groups = {}
				local h = 0
				for _, m in ipairs(pick(per, max)) do
					if not groups[m[1]] then groups[m[1]] = {}; h = h + HEAD_H end
					table.insert(groups[m[1]], m[2])
					h = h + ROW_H + openLines(m[1], m[2])
				end
				if h <= room then break end
			end
			for _, k in ipairs(ORDER) do
				local ids = groups[KINDS[k][1]]
				if ids then
					nHead = nHead + 1
					local h = headOf(nHead)
					h.which = k
					h.name:SetText(KINDS[k][3])
					h.all:SetText(#per[k] > #ids and ("Show all " .. #per[k] .. (per.more[k] and "+" or "")) or "")
					put(h, HEAD_H)
					for _, id in ipairs(ids) do add(KINDS[k][1], id) end
				end
			end
		end
	end
	-- the last row: the database window with the text (Enter does it too)
	local a = allRow
	a:SetShown(per.note ~= "empty" and not (per.note and total == 0))
	for i = n + 1, #rows do rows[i]:Hide() end
	for i = nHead + 1, #heads do heads[i]:Hide() end
	for i = nDetail + 1, #details do details[i]:Hide() end
end
api.mapTabPaint = paint -- (tests)
api.mapTabRows = function() return rows, allRow, heads, details end -- (tests)
api.mapTabKinds = function() return kindTabs end -- (tests)
-- something was put on the map or taken off, or a picture is known now
function api.mapTabMarks() if panel and panel:IsVisible() and last then paint(true) end end

local function buildPanel(map)
	local C = colours()
	panel = api.mapFrameUnder and api.mapFrameUnder("Frame", map) or CreateFrame("Frame", nil, map)
	local area = map.ContentsAnchor or map.QuestsFrame or map
	panel:SetAllPoints(area)
	panel:Hide()
	local bg = panel:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.078, 0.067, 0.055, 0.96)
	local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 12, -10)
	title:SetText("Database")
	title:SetTextColor(C.on[1], C.on[2], C.on[3])
	box = CreateFrame("EditBox", nil, panel, "SearchBoxTemplate")
	box:SetHeight(26)
	box:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 4, -8)
	box:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	box:SetAutoFocus(false)
	if box.Instructions then box.Instructions:SetText("Search database") end
	-- our dark box with a gold edge in place of the template's (its magnifier and its x stay)
	for _, k in ipairs({ "Left", "Middle", "Right" }) do
		if type(box[k]) == "table" and box[k].SetAlpha then box[k]:SetAlpha(0) end
	end
	local function edge(layer, sub, out, r, g, b)
		local t = box:CreateTexture(nil, layer, nil, sub)
		t:SetPoint("TOPLEFT", -6 - out, out)
		t:SetPoint("BOTTOMRIGHT", 4 + out, -out)
		t:SetColorTexture(r, g, b, 1)
	end
	edge("BACKGROUND", -8, 1, 0.541, 0.416, 0.184)
	edge("BACKGROUND", -7, 0, 0.045, 0.043, 0.047)
	box.ftpFound = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	box.ftpFound:SetPoint("RIGHT", -20, 0)
	if box.SetTextInsets then box:SetTextInsets(18, 84, 0, 0) end
	for i = 1, 5 do
		local t = CreateFrame("Button", nil, panel)
		t:SetHeight(20)
		t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		t.text:SetPoint("CENTER")
		t.on = t:CreateTexture(nil, "ARTWORK")
		t.on:SetColorTexture(1, 0.616, 0.27, 1)
		t.on:SetPoint("BOTTOMLEFT", 3, 0)
		t.on:SetPoint("BOTTOMRIGHT", -3, 0)
		t.on:SetHeight(2)
		t:SetScript("OnClick", function()
			onlyKind, offset = i > 1 and i - 1 or nil, 0
			paint(true)
		end)
		kindTabs[i] = t
	end
	allRow = CreateFrame("Button", nil, panel)
	allRow.all = true
	allRow:SetHeight(26)
	allRow:SetPoint("BOTTOMLEFT", 10, 8)
	allRow:SetPoint("BOTTOMRIGHT", -10, 8)
	boxed(allRow)
	allRow.name = allRow:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	allRow.name:SetPoint("CENTER")
	allRow.name:SetText("All results in the database")
	allRow:SetScript("OnClick", function()
		local text = trim(box:GetText())
		box:ClearFocus()
		if text ~= "" and api.openDatabase then api.openDatabase(text) end
	end)
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, delta)
		if not onlyKind then return end
		offset = offset - delta * 2
		paint(true)
	end)
	note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	note:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -TOP - 4)
	note:SetPoint("RIGHT", panel, "RIGHT", -12, 0)
	note:SetJustifyH("LEFT")
	local pending = false
	box:HookScript("OnTextChanged", function()
		if api.dbBuildIndex then api.dbBuildIndex() end
		if pending then return end
		pending = true
		C_Timer.After(0.15, function() pending = false; paint() end)
	end)
	box:HookScript("OnEditFocusGained", function()
		if api.dbBuildIndex then api.dbBuildIndex(function() if panel:IsShown() then paint() end end) end
	end)
	box:SetScript("OnEnterPressed", function(self)
		local text = trim(self:GetText())
		self:ClearFocus()
		if text ~= "" and api.openDatabase then api.openDatabase(text) end
	end)
	paint()
end

---------------------------------------------------------------------------------------------------------------------
-- 3.3.4 the bar under the map: everything you put on it, with its number of spots; click: the map opens on it; the x
-- takes it off. The farm route's switch and Clean Map stand at its end. It shows only while something is on the map.
-- MapSafe.lua's rules: plain frames, no click, show or hide scripts. No timer: painted when the pins are drawn.
---------------------------------------------------------------------------------------------------------------------
local BAR_H, NAME_W, END_W = 44, 124, 156
local bar, chips = nil, {}
local barKey, barW, barUnder
local function plain(parent, onClick, tipOf)
	local f = api.mapFrameUnder and api.mapFrameUnder("Frame", parent) or CreateFrame("Frame", nil, parent)
	local function enter(self)
		if self.ftpHover then self.ftpHover:Show() end
		local title, words = tipOf(self)
		if not title then return end
		self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(title, 1, 0.82, 0)
		if words then GameTooltip:AddLine(words, 1, 1, 1, true) end
		GameTooltip:Show()
	end
	local function leave(self)
		if self.ftpHover then self.ftpHover:Hide() end
		GameTooltip:Hide()
	end
	f.ftpHover = f:CreateTexture(nil, "ARTWORK", nil, -8)
	f.ftpHover:SetAllPoints()
	f.ftpHover:SetColorTexture(1, 0.9, 0.6, 0.08)
	f.ftpHover:Hide()
	f.ftpClick = function(self, button) if button == "LeftButton" then onClick(self) end end -- (tests)
	if api.mapPinClicks then api.mapPinClicks(f, f.ftpClick, enter, leave) end
	return f
end
local PART = { npc = "Looted from", object = "Found in", vendor = "Sold by" } -- (one source of an item, from the window)
local function spotsText(e)
	local n = #e.points
	local text = n == 1 and "1 spot" or n .. " spots"
	local part = PART[e.key:match(":(%a+)$") or ""]
	if part then return part .. ", " .. text end
	if e.key == "quests" then
		for _, d in ipairs(e.points) do if d[4] == "start" then return "Quest start" end end
	end
	return e.points[1] and e.points[1].rare and e.key == "units" and ("Rare, " .. text) or text
end
api.dbSpotsText = spotsText -- (tests)
local function chip(i)
	if chips[i] then return chips[i] end
	local C = colours()
	local c = plain(bar, function(self) if self.entry and api.dbOpenEntry then api.dbOpenEntry(self.entry) end end,
		function(self) return self.entry and self.entry.title or nil, "Click: open the map on it" end)
	c:SetHeight(BAR_H - 6)
	c.face = api.dbFace(c, 30)
	c.face:SetPoint("LEFT", 4, 0)
	c.name = line(c, "GameFontHighlight", C.rowLabel)
	c.name:SetPoint("TOPLEFT", 40, -5)
	c.sub = line(c, "GameFontDisableSmall", C.subLabel)
	c.sub:SetPoint("TOPLEFT", 40, -21)
	c.x = plain(c, function() if c.entry then api.dbUntrackEntry(c.entry) end end, function() return "Take it off the map" end)
	c.x:SetSize(18, 18)
	c.x:SetPoint("RIGHT", -2, 0)
	c.x:SetFrameLevel((c:GetFrameLevel() or 1) + 2)
	c.x.text = line(c.x, "GameFontHighlight", C.subLabel)
	c.x.text:SetPoint("CENTER")
	c.x.text:SetText("\195\151")
	chips[i] = c
	return c
end
local function makeBar(map)
	local C = colours()
	bar = api.mapFrameUnder("Frame", map)
	bar:SetHeight(BAR_H)
	bar:SetFrameStrata("HIGH")
	bar:EnableMouse(true) -- (a click between two things does not reach the map)
	local edge = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
	edge:SetAllPoints()
	edge:SetColorTexture(0.541, 0.416, 0.184, 1)
	local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	bg:SetColorTexture(0.045, 0.055, 0.07, 0.97)
	bar.more = plain(bar, function() end, function(self) return "Also on the map", self.names end)
	bar.more:SetSize(58, BAR_H - 6)
	bar.more.text = line(bar.more, "GameFontHighlightSmall", C.subLabel)
	bar.more.text:SetPoint("CENTER")
	local rule = bar:CreateTexture(nil, "ARTWORK")
	rule:SetSize(1, BAR_H - 14)
	rule:SetPoint("RIGHT", -END_W, 0)
	rule:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], 1)
	-- the route's switch
	local r = plain(bar, function() if api.setFarmRoute then api.setFarmRoute(not api.farmRouteOn()) end end,
		function() return "Farm route", "A gold line on the world map: the shortest loop through all units and objects you show there." end)
	r:SetSize(52, BAR_H - 6)
	r:SetPoint("RIGHT", -98, 0)
	r.text = line(r, "GameFontHighlightSmall", C.rowLabel)
	r.text:SetPoint("TOP", 0, -4)
	r.text:SetText("Route")
	local function round(size, layer)
		local t = r:CreateTexture(nil, layer)
		t:SetTexture(TEX .. "CircleHD")
		t:SetSize(size, size)
		return t
	end
	r.left, r.right, r.mid, r.knob = round(14, "BORDER"), round(14, "BORDER"), r:CreateTexture(nil, "BORDER"), round(10, "OVERLAY")
	r.left:SetPoint("BOTTOM", -8, 4)
	r.right:SetPoint("BOTTOM", 8, 4)
	r.mid:SetPoint("BOTTOM", 0, 4)
	r.mid:SetSize(16, 14)
	bar.route = r
	local clean = plain(bar, function() if api.dbCleanMap then api.dbCleanMap() end end, function() return "Clean Map", "Take everything off the map." end)
	clean:SetSize(84, 24)
	clean:SetPoint("RIGHT", -8, 0)
	boxed(clean)
	clean.text = line(clean, "GameFontHighlightSmall", C.rowLabel)
	clean.text:SetPoint("CENTER")
	clean.text:SetText("Clean Map")
	bar.clean = clean
end
local function paintRoute()
	local on = api.farmRouteOn and api.farmRouteOn() or false
	local r = bar.route
	r:SetShown(api.setFarmRoute ~= nil)
	for _, t in ipairs({ r.left, r.right }) do
		if on then t:SetVertexColor(0.788, 0.635, 0.29, 1) else t:SetVertexColor(0.3, 0.31, 0.34, 1) end
	end
	if on then r.mid:SetColorTexture(0.788, 0.635, 0.29, 1) else r.mid:SetColorTexture(0.3, 0.31, 0.34, 1) end
	r.knob:ClearAllPoints()
	r.knob:SetPoint("CENTER", on and r.right or r.left, "CENTER")
	if on then r.knob:SetVertexColor(0.07, 0.07, 0.08, 1) else r.knob:SetVertexColor(0.86, 0.83, 0.77, 1) end
end
-- under the map's window where the screen has room for it (nothing is covered), else over the map's lower edge
function api.dbBarPlace()
	local map = _G.WorldMapFrame
	local sc = map and map.ScrollContainer
	if not (bar and bar:IsShown() and sc) then return end
	local function read(f, k)
		local ok, v = pcall(f[k], f)
		return ok and not (issecretvalue and issecretvalue(v)) and type(v) == "number" and v or 0
	end
	local w, under = read(sc, "GetWidth"), read(map, "GetBottom") >= BAR_H + 4
	if w < 1 then w = 700 end
	if w == barW and under == barUnder then return end
	barW, barUnder = w, under
	bar:ClearAllPoints()
	bar:SetWidth(w)
	if under then bar:SetPoint("TOP", map, "BOTTOM", 0, -2); bar:SetPoint("LEFT", sc, "LEFT", 0, 0)
	else bar:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 0, 0) end
	api.dbBarPaint()
end
function api.dbBarPaint()
	local list = api.dbTracked and api.dbTracked() or {}
	local map = _G.WorldMapFrame
	if #list == 0 or not (map and map.ScrollContainer and api.mapFrameUnder and api.dbFace) then
		if bar then bar:Hide() end
		barKey = nil
		return
	end
	if not bar then makeBar(map) end
	bar:Show()
	api.dbBarPlace()
	local parts = { tostring(barW), tostring(api.farmRouteOn and api.farmRouteOn()) }
	for _, e in ipairs(list) do
		parts[#parts + 1] = e.key .. ":" .. e.id .. ":" .. tostring(select(2, api.dbLook(e.key:match("^%a+"), e.id)))
	end
	local key = table.concat(parts, "|")
	if key == barKey then return end
	barKey = key
	paintRoute()
	-- the newest first; what has no room is counted at the end
	local x, room, n, rest = 6, barW - END_W - 6, 0, {}
	for i = #list, 1, -1 do
		local e = list[i]
		local c = #rest == 0 and chip(n + 1)
		if c then
			c.entry = e
			c.face:Look(e.key:match("^%a+"), e.id)
			c.name:SetWidth(0)
			c.sub:SetWidth(0)
			c.name:SetText(e.title or ("#" .. e.id))
			c.sub:SetText(spotsText(e))
			local w = math.min(math.max(c.name:GetStringWidth() or 0, c.sub:GetStringWidth() or 0) + 2, NAME_W)
			c.name:SetWidth(w)
			c.sub:SetWidth(w)
			local full = 40 + w + 20
			if x + full <= room - (i > 1 and 60 or 0) then
				n = n + 1
				c:SetWidth(full)
				c:ClearAllPoints()
				c:SetPoint("LEFT", bar, "LEFT", x, 0)
				c:Show()
				x = x + full + 3
			else
				c = nil
			end
		end
		if not c then rest[#rest + 1] = e.title or ("#" .. e.id) end
	end
	for i = n + 1, #chips do chips[i]:Hide(); chips[i].entry = false end
	bar.more:SetShown(#rest > 0)
	if #rest > 0 then
		bar.more.text:SetText(("+%d more"):format(#rest))
		bar.more.names = table.concat(rest, ", ")
		bar.more:ClearAllPoints()
		bar.more:SetPoint("LEFT", bar, "LEFT", x, 0)
	end
end
api.dbBar = function() return bar, chips end -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- the tab
---------------------------------------------------------------------------------------------------------------------
-- (user, image: Forever's own side tabs are full square icons in a bronze frame) a square spyglass icon (the stock
-- quest atlases are set so the template's SetChecked has atlases to use)
-- (user: the tab still had no icon) INV_Misc_Spyglass_03 may not be in Forever's files; the book is (the settings
-- window's Profiles icon, What's new's Database heading)
local ICON = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book"
local function dressTab(t)
	if t.ftpIcon then return end
	t.tooltipText = "Database"
	t.activeAtlas, t.inactiveAtlas = "questlog-tab-icon-quest", "questlog-tab-icon-quest-inactive"
	local w = t.GetWidth and tonumber(t:GetWidth()) or 0
	local size = w > 20 and math.min(32, math.floor(w - 12)) or 28
	api.mapTabIconSize = size -- (tests)
	-- (user, image: the tab showed the quest "!" and no spyglass) our own texture sat under the tab's art, and each
	-- SetChecked put the template's atlas back. So the template's own icon shows the spyglass, set again after every
	-- SetChecked (its layer is the right one; its alpha stays the template's, so an unselected tab dims as the others)
	if type(t.Icon) == "table" and t.Icon.SetTexture then
		local function apply(self)
			local ic = type(self) == "table" and self.Icon
			if type(ic) ~= "table" then return end
			ic:SetTexture(ICON)
			if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
			ic:SetSize(size, size)
		end
		if t.SetChecked then hooksecurefunc(t, "SetChecked", apply) end
		apply(t)
		t.ftpIcon = t.Icon
		return
	end
	-- no template icon (a plain button): our own, on top, with its own size (user: no icon until the first select)
	local icon = t:CreateTexture(nil, "OVERLAY", nil, 7)
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetSize(size, size)
	icon:SetPoint("CENTER", t, "CENTER", -1, 0)
	t.ftpIcon = icon
end
api.mapTabIcon = ICON -- (tests)

-- the panel is seen (true) or not: the box lets go of the keyboard when it is not, and the tab glows when it is
local function shown(visible)
	if visible then
		if api.animMapTab then api.animMapTab(tab) end
		if box then paint() end
	elseif box then
		box:ClearFocus()
	end
end
api.mapTabShown = shown -- (tests)

-- our own tab (no ForeverCore): select, and back to the quest log
local function stockTabs(map)
	local out = {}
	for _, k in ipairs({ "QuestsTab", "MapLegendTab" }) do
		local t = map[k]
		if type(t) == "table" then out[#out + 1] = t end
	end
	return out
end
local function showQuests()
	local map = _G.QuestMapFrame
	if not (map and selected) then return end
	selected = false
	panel:Hide()
	pcall(tab.SetChecked, tab, false)
	for _, f in ipairs(type(map.ContentFrames) == "table" and map.ContentFrames or {}) do
		f:SetShown(f.displayMode == map.displayMode)
	end
	for _, t in ipairs(stockTabs(map)) do
		if t.displayMode ~= nil and t.SetChecked then pcall(t.SetChecked, t, t.displayMode == map.displayMode) end
	end
	if questsTab then pcall(questsTab.SetChecked, questsTab, true) end
	shown(false)
end
api.mapTabShowQuests = showQuests -- (tests)
local function openTab()
	local map = _G.QuestMapFrame
	if not map then return end
	selected = true
	for _, f in ipairs(type(map.ContentFrames) == "table" and map.ContentFrames or {}) do f:Hide() end
	for _, t in ipairs(stockTabs(map)) do if t.SetChecked then pcall(t.SetChecked, t, false) end end
	pcall(tab.SetChecked, tab, true)
	if questsTab then pcall(questsTab.SetChecked, questsTab, false) end
	panel:Show()
	shown(true)
end
api.mapTabSelect = openTab -- (tests)

-- 3.2.5 (a player's screenshot: no Quests tab, so no way back to the quest list): without ForeverCore, Forever hides
-- the stock Quests tab. We make our own, the way of ForeverCore's UI/QuestLogTabs.lua (GPL-3.0-or-later, cjber):
-- a LargeSideTabButtonTemplate with the quest atlases, at the client's Quests tab offset, flush to the map's edge.
local function stockQuestsHidden(map)
	local o = rawget(_G, "QuestMapFrameOverrides")
	if type(o) == "table" and o.questTabHidden then return true end
	local qt = map.QuestsTab
	return not (type(qt) == "table" and qt.IsShown and qt:IsShown())
end
local function makeQuestsTab(map)
	if questsTab or not stockQuestsHidden(map) then return end
	local ok, t = pcall(CreateFrame, "Button", "ForeverTrackerPlusQuestsTab", map, "LargeSideTabButtonTemplate")
	if not ok or not t then return end
	questsTab = t
	t.tooltipText = rawget(_G, "QUESTS_LABEL") or "Quests"
	t.activeAtlas = "questlog-tab-icon-quest"
	t.inactiveAtlas = "questlog-tab-icon-quest-inactive"
	local o = rawget(_G, "QuestMapFrameOverrides")
	if type(o) == "table" and type(o.GetQuestsTabAnchorOffset) == "function" then
		local ok2, _, y = pcall(o.GetQuestsTabAnchorOffset)
		if ok2 and type(y) == "number" then questsBaseY = y end
	end
	pcall(t.SetChecked, t, not selected)
	if not t:GetScript("OnEnter") and t.SetScript then
		t:SetScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.tooltipText or "Quests", 1, 0.82, 0)
			GameTooltip:Show()
		end)
		t:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
end
api.mapTabQuestsTab = function() return questsTab end -- (tests)

-- 3.2.5 (user: "Make the tabs draggable without ForeverCore"): drag our tabs up or down the map's edge, as
-- ForeverCore's column does (UI/QuestLogTabs.lua, GPL-3.0-or-later, cjber). db.mapTabOffsetY keeps the place; it is
-- kept inside the map; a right-click puts the tabs back.
local TAB_GAP = 3
local function savedOffset() return db and tonumber(db.mapTabOffsetY) or 0 end
local function num(v) return type(v) == "number" and v or nil end
-- the top of our column, from the map's top, with no drag
local function defaultTop(map, stock)
	if questsTab and questsTab:IsShown() then return questsBaseY end
	local top, bottom = num(map.GetTop and map:GetTop()), stock and num(stock.GetBottom and stock:GetBottom())
	if top and bottom then return bottom - top - TAB_GAP end
	if stock then return nil end
	return -40
end
local function clampOffset(map, stock, offset)
	local base = defaultTop(map, stock)
	local mapH = num(map.GetHeight and map:GetHeight())
	if not base or not mapH then return offset end
	local h = num(tab.GetHeight and tab:GetHeight()) or 0
	if questsTab and questsTab:IsShown() then h = h + (num(questsTab:GetHeight()) or 0) + TAB_GAP end
	return math.max(math.min(0, h - mapH), math.min(0, base + offset)) - base
end
local appliedOffset = 0
local function placeOwnTab(map, dragOffset)
	local stock = map.MapLegendTab and map.MapLegendTab.IsShown and map.MapLegendTab:IsShown() and map.MapLegendTab
		or map.QuestsTab
	if type(stock) ~= "table" then stock = nil end
	local ownQuests = questsTab and questsTab:IsShown()
	appliedOffset = dragOffset or savedOffset()
	if appliedOffset ~= 0 then appliedOffset = clampOffset(map, (not ownQuests) and stock or nil, appliedOffset) end
	tab:ClearAllPoints()
	if ownQuests then
		questsTab:ClearAllPoints()
		questsTab:SetPoint("TOPLEFT", map, "TOPRIGHT", 0, questsBaseY + appliedOffset)
		tab:SetPoint("TOP", questsTab, "BOTTOM", 0, -TAB_GAP)
	elseif stock then
		tab:SetPoint("TOP", stock, "BOTTOM", 0, -TAB_GAP + appliedOffset)
	else
		tab:SetPoint("TOPLEFT", map, "TOPRIGHT", 0, -40 + appliedOffset)
	end
end
api.mapTabOffset = function() return appliedOffset end -- (tests)

-- a click (not a drag) runs onClick; a right-click puts the tabs back; the tooltip says they can be dragged
local function inCombat() return InCombatLockdown and InCombatLockdown() or false end
local function dragTab(t, onClick)
	local dragged, cursorStart, offsetStart, lastY = false, nil, 0, nil
	local function cursorY() local _, y = GetCursorPosition(); return y end
	local function move()
		local y = cursorY()
		if y ~= lastY then
			lastY = y
			local scale = num(t.GetEffectiveScale and t:GetEffectiveScale()) or 1
			placeOwnTab(_G.QuestMapFrame, offsetStart + (y - cursorStart) / scale)
		end
	end
	local function stop()
		if cursorStart and not inCombat() then move() end
		if cursorStart and db then db.mapTabOffsetY = appliedOffset ~= 0 and appliedOffset or nil end
		cursorStart = nil
		t:SetScript("OnUpdate", nil)
	end
	if t.RegisterForDrag then t:RegisterForDrag("LeftButton") end
	if t.HookScript then
		t:HookScript("OnMouseDown", function(_, button) if button == "LeftButton" then dragged = false end end)
	end
	t:SetScript("OnDragStart", function()
		dragged = true
		if inCombat() or not GetCursorPosition then return end
		cursorStart, offsetStart, lastY = cursorY(), appliedOffset, nil
		t:SetScript("OnUpdate", function()
			-- the map closed or combat came while the button was held: stop here
			if inCombat() or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then stop() else move() end
		end)
	end)
	t:SetScript("OnDragStop", stop)
	local function up(button)
		if button == "LeftButton" and not dragged then
			onClick()
		elseif button == "RightButton" and savedOffset() ~= 0 and not inCombat() then
			if db then db.mapTabOffsetY = nil end
			placeOwnTab(_G.QuestMapFrame)
		end
	end
	if not (t.SetCustomOnMouseUpHandler and pcall(t.SetCustomOnMouseUpHandler, t, function(_, button, upInside)
		if upInside ~= false then up(button) end
	end)) then
		if t.RegisterForClicks then t:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
		t:SetScript("OnClick", function(_, button) up(button or "LeftButton") end)
	end
	if t.HookScript then
		t:HookScript("OnEnter", function(self)
			if GameTooltip.IsOwned and not GameTooltip:IsOwned(self) then return end
			GameTooltip:AddLine("Drag to move the tabs.", 0.5, 0.5, 0.5)
			if savedOffset() ~= 0 then GameTooltip:AddLine("Right-click to put them back.", 0.5, 0.5, 0.5) end
			GameTooltip:Show()
		end)
	end
end

local function make()
	if made then return true end
	local map = _G.QuestMapFrame
	if not map or (InCombatLockdown and InCombatLockdown()) then return false end
	made = true
	buildPanel(map)
	local core = coreTabs()
	if core then
		local ok, t = pcall(core.Register, KEY, { name = "ForeverTrackerPlusMapTab", tooltip = "Database", panel = panel,
			order = 50, shown = shown })
		if ok and t then tab, viaCore = t, true end
	end
	if not tab then
		-- a Button, so the gamepad's SmartNavigation never reads its mouse scripts (ForeverCore's note)
		local ok, t = pcall(CreateFrame, "Button", "ForeverTrackerPlusMapTab", map, "LargeSideTabButtonTemplate")
		if not ok or not t then t = CreateFrame("Button", "ForeverTrackerPlusMapTab", map); t:SetSize(43, 55) end
		tab = t
		dressTab(tab)
		makeQuestsTab(map)
		placeOwnTab(map)
		pcall(tab.SetChecked, tab, false)
		-- the game switches the quest log (a stock tab, a quest's details): back to it
		local reg = rawget(_G, "EventRegistry")
		if type(reg) == "table" and reg.RegisterCallback then
			pcall(reg.RegisterCallback, reg, "QuestLog.SetDisplayMode", function() showQuests() end, api)
		end
		if rawget(_G, "QuestMapFrame_ShowQuestDetails") then hooksecurefunc("QuestMapFrame_ShowQuestDetails", showQuests) end
		-- a click on the stock tab of the mode already shown sends no SetDisplayMode
		for _, t2 in ipairs(stockTabs(map)) do if t2.HookScript then t2:HookScript("OnMouseUp", showQuests) end end
		if api.mapOnClose then api.mapOnClose(function() if box then box:ClearFocus() end end) end
	end
	dressTab(tab)
	if not tab:GetScript("OnEnter") and tab.SetScript then
		tab:SetScript("OnEnter", function(self)
			self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText("Database", 1, 0.82, 0)
			GameTooltip:Show()
		end)
		tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	-- our own tabs (after their tooltips, so the drag line comes under the name)
	if not viaCore then
		dragTab(tab, function() if selected then showQuests() else openTab() end end)
		if questsTab then dragTab(questsTab, showQuests) end
	end
	-- 3.2.3 (user: "Add the same animation when selecting the quests tab"): the Quests tab glows too when clicked:
	-- ForeverCore's own Quests tab (it makes one when Forever hides the stock one), else ours (3.2.5), else the stock one
	local function glowOnClick(qt)
		if type(qt) ~= "table" or not qt.HookScript or qt.ftpGlowHooked then return end
		qt.ftpGlowHooked = true
		qt:HookScript("OnMouseUp", function(self, button)
			if button ~= "LeftButton" then return end
			if self.IsMouseOver and not self:IsMouseOver() then return end -- let go somewhere else: no click
			if api.animMapTab then api.animMapTab(self) end
		end)
	end
	glowOnClick(rawget(_G, "ForeverQuestLogQuestsTab"))
	glowOnClick(map.QuestsTab)
	glowOnClick(questsTab)
	return true
end

local function refresh()
	if not made and not on() then return end
	if not make() then return end
	local want = on()
	if viaCore then
		local core = coreTabs()
		if core and core.SetTabShown then pcall(core.SetTabShown, KEY, want) end
		if not want and core and core.Selected and core.Selected() == KEY and core.ShowQuests then pcall(core.ShowQuests) end
	else
		if not want then showQuests() end
		tab:SetShown(want)
		if questsTab then questsTab:SetShown(want) end
		if want then placeOwnTab(_G.QuestMapFrame) end
	end
end
api.applyMapTab = refresh
api.mapTab = function() return tab end -- (tests)
api.mapTabPanel = function() return panel end -- (tests)
api.mapTabBox = function() return box end -- (tests)

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_REGEN_ENABLED")
	f:RegisterEvent("ADDON_LOADED")
	pcall(f.RegisterEvent, f, "GET_ITEM_INFO_RECEIVED")
	local waiting = false
	f:SetScript("OnEvent", ftpTimed("Tracker/MapTab", function(_, event)
		if event == "GET_ITEM_INFO_RECEIVED" then -- (an item's name colour and slot arrive later)
			if waiting or not (panel and panel:IsVisible()) then return end
			waiting = true
			C_Timer.After(0.2, function() waiting = false; api.mapTabMarks() end)
			return
		end
		if not made then refresh() end
	end))
	-- after the other addons' login (ForeverCore's column is made when its first tab registers)
	if C_Timer and C_Timer.After then C_Timer.After(0, refresh) else refresh() end
end
