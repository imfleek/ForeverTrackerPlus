local _, root = ...; local ns = root.objectives
if not ns.rxp then return end

-- /qt why: "Why did guide skip?" in the same look as the /qt settings window and the Prerequisite Journal (the theme
-- kit from Tracker/Config.lua). On top the latest jump as a trail (3.3.4: each passed step, why, and what to change), the
-- skipped steps counted by reason and RestedXP's two skip settings in plain words; below, the
-- latest moves, newest first, each a sentence with who made it and why. A button turns the list into text to copy for
-- a bug report. The data comes from SkipBox.lua (ns.whySummary, ns.whyMoves, ns.describeMove, ns.whyText).

local WIDTH, HEIGHT, PAD, ROW_GAP = 460, 600, 14, 10
local frame, content, scroll, copyBox, lines, used, summaryLines, refreshButton, copyButton, clearButton, backButton
local WHO_US = { 0.45, 0.75, 1 }   -- moves you made with the tracker's buttons
local WHO_RXP = { 1, 0.82, 0.25 }  -- moves RestedXP made

local function kit()
	local api = root.tracker and root.tracker.api
	return api and api.themeKit
end

local function line(parent)
	used = used + 1
	local fs = lines[used]
	if not fs then
		fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		fs:SetJustifyH("LEFT")
		fs:SetJustifyV("TOP")
		if fs.SetWordWrap then fs:SetWordWrap(true) end
		lines[used] = fs
	end
	fs:SetJustifyH("LEFT")
	fs:Show()
	return fs
end

local function put(fs, text, template, color, x, y, width)
	fs:SetFontObject(template)
	fs:SetText(text)
	fs:SetTextColor(color[1], color[2], color[3])
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
	fs:SetWidth(width)
	return y + (fs:GetStringHeight() or 12)
end

local function onOff(on) return on and "|cff66dd77On|r" or "|cffff7766Off|r" end

-- 3.3.4, the Trail look: the stops, lines and count box behind the texts, used again on every redraw
local nodes, bars, nodesUsed, barsUsed, box = {}, {}, 0, 0, nil
local function hideParts()
	for _, node in ipairs(nodes) do node:Hide() end
	for _, bar in ipairs(bars) do bar:Hide() end
	if box then box:Hide() end
	nodesUsed, barsUsed = 0, 0
end
local AXIS, TEXT_X = 22, 50
local function stop(T, y, o)
	nodesUsed = nodesUsed + 1
	local node = nodes[nodesUsed]
	if not node then node = T.node(content, 26); nodes[nodesUsed] = node end
	node:Set(o)
	node:ClearAllPoints()
	node:SetPoint("CENTER", content, "TOPLEFT", AXIS, -(y + 13))
	node:Show()
end
local function piece(y, h, color)
	barsUsed = barsUsed + 1
	local bar = bars[barsUsed]
	if not bar then bar = content:CreateTexture(nil, "BACKGROUND"); bars[barsUsed] = bar end
	bar:SetColorTexture(color[1], color[2], color[3], 1)
	bar:ClearAllPoints()
	bar:SetPoint("TOP", content, "TOPLEFT", AXIS, -y)
	bar:SetSize(2, math.max(h, 0.01))
	bar:Show()
end
-- from one stop's lower edge to the next one's upper edge; dotted along the steps that were passed
local function join(T, y1, y2, dotted)
	if y2 <= y1 then return end
	if not dotted then piece(y1, y2 - y1, T.C.done) return end
	for y = y1 + 1, y2 - 2, 5 do piece(y, 2, T.C.quiet) end
end

-- "71 to 74", who did it and when, and each step on the way with its reason and what to change
local MANY = 12 -- passed steps shown one by one; the list below has them all
local function drawWay(T, C, way, y, width)
	if not way then return y end
	local passed = #way.passed
	local big = line(content)
	put(big, way.from and ("%d |cffa39a89to|r %d"):format(way.from, way.to) or ("Step %d"):format(way.to), "GameFontNormalLarge",
		T.C.big, 0, y, width)
	big:SetWidth(0)
	T.big(big, 1.9)
	local bigW, bigH = big:GetStringWidth() or 0, big:GetStringHeight() or 24
	local at = way.time and way.time:match("^%d+:%d+") or nil
	at = at and (", at " .. at .. ".") or "."
	local said
	if passed > 0 then
		said = ("RestedXP passed %d step%s by itself"):format(passed, passed == 1 and "" or "s") .. at
	else
		said = (way.byUs and "You moved the guide with the tracker's buttons" or "RestedXP moved on, no step was passed") .. at
	end
	local text = line(content)
	put(text, said, "GameFontHighlight", C.headText, bigW + 12, y, math.max(width - bigW - 12, 80))
	local textH = text:GetStringHeight() or 12
	if textH < bigH then
		text:ClearAllPoints()
		text:SetPoint("TOPLEFT", content, "TOPLEFT", bigW + 12, -(y + (bigH - textH) / 2))
	end
	y = y + math.max(bigH, textH) + 12
	local before -- the lower edge of the stop above
	local function entry(state, number, size, head, lines, dotted)
		stop(T, y, { state = state, text = state ~= "done" and tostring(number) or nil, size = size,
			color = state == "next" and T.C.big or state == "skip" and T.C.label or nil })
		if before then join(T, before, y + 13 - size / 2, dotted) end
		before = y + 13 + size / 2
		local bottom = put(line(content), head, "GameFontNormal", C.headText, TEXT_X, y, width - TEXT_X) + 1
		for _, l in ipairs(lines) do
			bottom = put(line(content), l[1], "GameFontHighlight", l[2], TEXT_X, bottom, width - TEXT_X) + 1
		end
		y = math.max(bottom + 10, y + size + 8)
	end
	if way.finished then
		local words = ns.wordsOf and ns.wordsOf(way.from, way.guide)
		entry("done", way.from, 24, ("Step %d was finished"):format(way.from), words and { { words, C.label } } or {})
	end
	for i, p in ipairs(way.passed) do
		if i > MANY then
			y = put(line(content), ("and %d more, in the list below"):format(passed - MANY), "GameFontHighlight", C.subLabel, TEXT_X,
				y, width - TEXT_X) + 10
			break
		end
		local lines = { { p.why, C.label } }
		if p.fix then lines[2] = { p.fix, T.C.hint } end
		entry("skip", p.step, 26, ("Passed step %d"):format(p.step), lines, i > 1)
	end
	local s = ns.whySummary()
	entry("next", way.to, 32, ((s.step == way.to and s.guide == way.guide) and "Now on step %d" or "Went to step %d"):format(way.to),
		{ { way.byUs and "Moved there by you" or "Moved there by RestedXP", C.label } }, passed > 0)
	return y + 4
end

-- "Skipped in this guide so far": big numbers, three in a row, in a dark box
local function drawCounts(T, C, skipped, y, width)
	if not T then
		y = put(line(content), "Skipped in this guide so far", "GameFontNormal", C.pageTitle, 0, y, width) + 4
		for _, r in ipairs(skipped) do
			y = put(line(content), ("%d step%s: %s"):format(r[2], r[2] == 1 and "" or "s", r[1]), "GameFontHighlight",
				C.label, 10, y, width - 10) + 2
		end
		return y - 2
	end
	local top = y
	y = put(line(content), "Skipped in this guide so far", "GameFontHighlight", C.subLabel, 10, y + 8, width - 20) + 6
	for first = 1, #skipped, 3 do
		local count = math.min(#skipped - first + 1, 3)
		local cell, bottom = (width - 20) / count, y
		for i = 0, count - 1 do
			local r = skipped[first + i]
			local number, label = line(content), line(content)
			put(number, tostring(r[2]), "GameFontNormalLarge", T.C.big, 10 + i * cell, y, cell)
			T.big(number, 1.5)
			number:SetJustifyH("CENTER")
			local under = put(label, (r[1]:gsub("^you are ", "")), "GameFontHighlightSmall", C.label, 14 + i * cell,
				y + (number:GetStringHeight() or 20) + 1, cell - 8)
			label:SetJustifyH("CENTER")
			bottom = math.max(bottom, under)
		end
		y = bottom + 8
	end
	if not box then
		box = CreateFrame("Frame", nil, content)
		box:SetFrameLevel(math.max(content:GetFrameLevel() - 1, 0))
		kit().solid(box, "BACKGROUND", C.window, 1):SetAllPoints()
		kit().border(box, C.panelEdge, 1, "BORDER")
	end
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
	box:SetSize(width, y - top)
	box:Show()
	return y
end

-- one RestedXP setting: its name, On or Off at the right, and what that does
local function setting(C, name, on, says, y, width)
	local state = line(content)
	put(state, onOff(on), "GameFontNormal", C.value, width - 40, y, 40)
	state:SetJustifyH("RIGHT")
	y = put(line(content), name, "GameFontHighlight", C.label, 0, y, width - 44) + 1
	return put(line(content), says, "GameFontHighlightSmall", C.subLabel, 0, y, width) + 5
end

local function render()
	if not frame then return end
	local C = kit().C
	used = 0
	local width = (scroll:GetWidth() or (WIDTH - 2 * PAD)) - 4
	content:SetWidth(width)
	local y = 4
	local s = ns.whySummary()
	local T = root.tracker.api.trail
	hideParts()
	if T and ns.whyWay then y = drawWay(T, C, ns.whyWay(), y, width) end
	-- where you are
	if s.guide then
		y = put(line(content), ("|cffffd100%s|r  -  step %d of %d"):format(s.guide, s.step, s.total), T and "GameFontNormal"
			or "GameFontNormalLarge", C.headText, 0, y, width) + 4
	else
		y = put(line(content), "No RestedXP guide is loaded.", "GameFontNormalLarge", C.headText, 0, y, width) + 4
	end
	y = put(line(content), ("Your level: %d"):format(s.level), "GameFontHighlight", C.value, 0, y, width) + ROW_GAP
	-- what RestedXP skipped in this guide
	if #s.skipped > 0 then y = drawCounts(T, C, s.skipped, y, width) + ROW_GAP end
	-- RestedXP's settings that skip steps on their own
	y = put(line(content), "RestedXP's own settings that skip steps by themselves", "GameFontNormal", C.pageTitle, 0, y, width) + 4
	y = setting(C, "Skip overleveled steps:", s.skipOver, ("Steps for a level you are past %s."):format(
		s.skipOver and "are skipped by themselves" or "are kept"), y, width)
	y = setting(C, "Step skips:", s.autoSkip, ("Steps for quests you cannot get yet, already did, or are not offered %s."):format(
		s.autoSkip and "are skipped by themselves" or "are kept"), y, width)
	y = put(line(content), "Change these in RestedXP's settings (\"Skip overleveled steps\", \"Disable step skips\").",
		"GameFontHighlightSmall", C.subLabel, 0, y, width) + ROW_GAP
	-- the latest moves, newest first
	y = put(line(content), "What moved your guide (newest first)", "GameFontNormal", C.pageTitle, 0, y, width) + 2
	y = put(line(content), "|cff73bfffBlue|r: you, with the tracker's buttons.  |cffffd140Gold|r: RestedXP on its own (or its own window).",
		"GameFontHighlightSmall", C.subLabel, 0, y, width) + 6
	local moves = ns.whyMoves()
	if #moves == 0 then
		y = put(line(content), "Nothing yet this session. Moves are listed here as they happen.", "GameFontHighlight", C.label,
			10, y, width - 10) + 2
	end
	for i = #moves, 1, -1 do
		local m = moves[i]
		local head, detail = ns.describeMove(m)
		local who = m.byUs and WHO_US or WHO_RXP
		local t = line(content)
		put(t, m.time, "GameFontHighlightSmall", C.subLabel, 0, y + 1, 60)
		y = put(line(content), head, "GameFontHighlight", who, 62, y, width - 62) + 1
		if detail then
			y = put(line(content), detail, "GameFontHighlightSmall", C.label, 62, y, width - 62) + 1
		end
		y = y + 5
	end
	for i = used + 1, #lines do lines[i]:Hide() end
	content:SetHeight(y + 6)
	if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
end

local function showList()
	copyBox:Hide(); copyBox:ClearFocus()
	scroll:Show()
	backButton:Hide(); copyButton:Show(); clearButton:Show(); refreshButton:Show()
	render()
end

local function showCopy()
	scroll:Hide()
	copyBox:SetText(ns.whyText())
	copyBox:Show()
	copyBox:SetFocus()
	copyBox:HighlightText()
	backButton:Show(); copyButton:Hide(); clearButton:Hide(); refreshButton:Hide()
end

local function build()
	local k = kit()
	local C = k.C
	local f = k.create("Frame", "ForeverTrackerPlusWhyFrame", UIParent)
	frame = f
	lines, used = {}, 0
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if UISpecialFrames then tinsert(UISpecialFrames, "ForeverTrackerPlusWhyFrame") end

	k.solid(f, "BACKGROUND", C.window, 0.98, -7):SetAllPoints()
	k.border(f, C.edge, 2, "BORDER")
	local inner = CreateFrame("Frame", nil, f)
	inner:SetPoint("TOPLEFT", 2, -2)
	inner:SetPoint("BOTTOMRIGHT", -2, 2)
	k.border(inner, { 0, 0, 0 }, 1, "BORDER")

	-- title bar
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(32)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	k.gradient(barBg, C.titleTop, C.titleBottom)
	local barLine = k.solid(bar, "BORDER", C.titleLine)
	barLine:SetPoint("BOTTOMLEFT")
	barLine:SetPoint("BOTTOMRIGHT")
	barLine:SetHeight(1)
	local title = bar:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("LEFT", PAD, 0)
	title:SetText("Why did guide skip?")
	local close = k.create("Button", nil, f, "UIPanelCloseButton")
	close:SetSize(28, 28)
	close:SetPoint("TOPRIGHT", -3, -4)
	close:SetFrameLevel(bar:GetFrameLevel() + 5)
	close:HookScript("OnClick", function() f:Hide() end)

	-- the page: a dark panel like the settings window's
	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT", PAD, -40)
	panel:SetPoint("BOTTOMRIGHT", -PAD, 46)
	k.solid(panel, "BACKGROUND", C.panel, 1):SetAllPoints()
	k.border(panel, C.panelEdge, 1, "BORDER")

	scroll = CreateFrame("ScrollFrame", nil, panel)
	scroll:SetPoint("TOPLEFT", 10, -8)
	scroll:SetPoint("BOTTOMRIGHT", -10, 8)
	content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 2 * PAD - 24, 1)
	scroll:SetScrollChild(content)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max((content:GetHeight() or 0) - (self:GetHeight() or 0), 0)
		self:SetVerticalScroll(math.min(math.max((self:GetVerticalScroll() or 0) - delta * 40, 0), max))
	end)

	-- the same as text, selected, to copy (Ctrl+C) into a bug report
	copyBox = CreateFrame("EditBox", nil, panel)
	copyBox:SetPoint("TOPLEFT", 10, -8)
	copyBox:SetPoint("BOTTOMRIGHT", -10, 8)
	copyBox:SetMultiLine(true)
	copyBox:SetAutoFocus(false)
	copyBox:SetFontObject(ChatFontNormal)
	copyBox:SetTextColor(C.value[1], C.value[2], C.value[3])
	copyBox:SetScript("OnEscapePressed", function() showList() end)
	copyBox:Hide()

	-- footer buttons, in the settings window's style
	copyButton = k.makeButton(f, "Copy for a bug report", 170, showCopy)
	copyButton:SetPoint("BOTTOMLEFT", PAD, 12)
	clearButton = k.makeButton(f, "Clear the list", 120, function() ns.clearMoves() end)
	clearButton:SetPoint("LEFT", copyButton, "RIGHT", 8, 0)
	refreshButton = k.makeButton(f, "Refresh", 90, render)
	refreshButton:SetPoint("BOTTOMRIGHT", -PAD, 12)
	backButton = k.makeButton(f, "Back to the list", 140, showList)
	backButton:SetPoint("BOTTOMLEFT", PAD, 12)
	backButton:Hide()
	local hint = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("RIGHT", bar, "RIGHT", -38, 0)
	hint:SetTextColor(C.subLabel[1], C.subLabel[2], C.subLabel[3])
	hint:SetText("/ftp why")

	f:SetScript("OnShow", function() showList() end)
	f:Hide() -- new frames start shown; the first Show below lays it out
end

-- a new move while the window is open: list it
function ns.whyChanged()
	if frame and frame:IsShown() and scroll:IsShown() then render() end
end

function ns.showWhyWindow()
	if not kit() then error("the settings window's look is not available") end
	if not frame then build() end
	if frame:IsShown() then render() else frame:Show() end
end
