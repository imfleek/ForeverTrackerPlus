local _, root = ...; local ns = root.objectives
if not ns.rxp then return end

local RXP = ns.rxp
local L = ns.L
local db = ns.db

local LOGO_SIZE, LOGO_INSET, BADGE_SIZE, HEADER_LIFT, BUTTON_GAP = 30, 6, 17, 2, 2
local LOGO_ICON = "rxp_logo-64"
local INDICATOR_TEXT = "Blizzard hides the tracker while it has nothing to show: your steps return with it. "
	.. "RestedXP's own window is not hidden meanwhile.\nClick: browse guides. Right-click: settings."

local logo, badge, title, subtitle, stepText, settingsButton, guidesButton, counter, indicator, logoToggle
-- Forever Style header buttons, right to left before the collapse button: > < ? !
local foreverButtons, nextButton, prevButton, restartButton, browseButton, helpButton, stepCount, nameButton, nameClicksPassed
-- the Prerequisite Journal's book, before the guide name in both styles (Tracker/Prereqs.lua)
-- Art: Forever's own journal button, the Adventure Guide (encounter journal) micro button, an open book
-- (Blizzard_MicroMenu Mainline EJMicroButtonMixin: LoadMicroButtonTextures(self, "AdventureGuide"):
-- UI-HUD-MicroMenu-AdventureGuide-Up/Down/Disabled/Mouseover; in Forever's micro menu, Camelot
-- MicroMenuContainerOverrides; forever source 1.60.1.70888), at the atlas's proportions. (The Questlog button's art
-- is a "!" scroll, not a book.) A client without those atlases gets a book icon.
local JOURNAL_ATLAS = "UI-HUD-MicroMenu-AdventureGuide-"
local JOURNAL_ICON, JOURNAL_SIZE, JOURNAL_GAP = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book", 16, 4
local JOURNAL_HEIGHT = 22
local journal, journalForeverPoint
local trailLook -- the header was built in the Trail look (SkipBox.lua ns.trail)
local BOOK = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Book"
local GEAR = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Gear"

local function showTooltip(owner, text, heading)
	local tooltip = ns.getTooltip()
	tooltip:SetOwner(owner, "ANCHOR_TOP")
	local fallbackTitle = "RestedXP Guides " .. ns.rxpRelease()
	GameTooltip_SetTitle(tooltip, heading or fallbackTitle)
	GameTooltip_AddNormalLine(tooltip, text, true)
	tooltip:Show()
end

local function showWindowsTooltip(owner)
	showTooltip(owner, ns.windowsTooltip())
end

local function openSettings()
	RXP.v2:ShowSettingsMenu()
end

local function openGuides()
	ns.showGuideMenu()
end

local function scaledText(parent, minLineHeight, fontObject)
	local text = Mixin(parent:CreateFontString(nil, "OVERLAY", fontObject), AutoScalingFontStringMixin)
	text.minLineHeight = minLineHeight
	text:SetWordWrap(false)
	text:SetMaxLines(1)
	return text
end

local guideModule

local function openJournal()
	local api = root.tracker and root.tracker.api
	if api and api.togglePrereqs then api.togglePrereqs() end
end

local function buildJournal(header)
	local button = CreateFrame("Button", nil, header)
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(JOURNAL_ATLAS .. "Up")
	if info and info.width and info.height and info.height > 0 then
		button:SetSize(math.floor(JOURNAL_HEIGHT * info.width / info.height + 0.5), JOURNAL_HEIGHT)
		button:SetNormalAtlas(JOURNAL_ATLAS .. "Up")
		button:SetPushedAtlas(JOURNAL_ATLAS .. "Down")
		button:SetDisabledAtlas(JOURNAL_ATLAS .. "Disabled")
		button:SetHighlightAtlas(JOURNAL_ATLAS .. "Mouseover")
	else
		button:SetSize(JOURNAL_SIZE, JOURNAL_SIZE)
		button:SetNormalTexture(JOURNAL_ICON)
		button:GetNormalTexture():SetTexCoord(0.08, 0.92, 0.08, 0.92)
		button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	end
	button:SetScript("OnClick", openJournal)
	button:SetScript("OnEnter", function(self)
		showTooltip(self, "Quests ahead in this guide that you can't take yet, and what to do first. Requires Questie.",
			"Prerequisite Journal")
	end)
	button:SetScript("OnLeave", ns.hideTooltip)
	journal = button
	-- Forever Style: where the game's header text starts; the book takes that spot and the text follows it
	local point, relative, relativePoint, x, y = header.Text:GetPoint(1)
	journalForeverPoint = {point or "LEFT", relative or header, relativePoint or "LEFT", x or 0, y or 0}
	-- the template's own text position, for the Upcoming Steps header's copy (Rows.lua): the guide's header text is
	-- anchored to the book from now on
	ns.headerTextPoint = {point or "LEFT", relativePoint or "LEFT", x or 0, y or 0}
end

-- RXP Style: the book after the logo, the name after the book; Forever Style: the book where the header text began
local function placeJournal(header, forever)
	journal:ClearAllPoints()
	if forever and trailLook then
		-- left to right: book, the guide name, the arrow that opens the guide list, < restart >, settings, collapse
		local p = journalForeverPoint
		journal:SetPoint("LEFT", p[2], p[3], math.max(p[4], 4), p[5])
		header.Text:ClearAllPoints()
		header.Text:SetPoint("LEFT", journal, "RIGHT", JOURNAL_GAP, 0)
		header.Text:SetPoint("RIGHT", prevButton, "LEFT", -(browseButton:GetWidth() + 4), 0)
	elseif forever then
		-- left to right: ! ? book, the guide name (smaller, on two lines when long), 4/73, < > and the collapse button
		local p = journalForeverPoint
		browseButton:ClearAllPoints()
		browseButton:SetPoint("LEFT", p[2], p[3], p[4], p[5])
		helpButton:ClearAllPoints()
		helpButton:SetPoint("LEFT", browseButton, "RIGHT", BUTTON_GAP, 0)
		journal:SetPoint("LEFT", helpButton, "RIGHT", JOURNAL_GAP, 0)
		header.Text:ClearAllPoints()
		header.Text:SetPoint("LEFT", journal, "RIGHT", JOURNAL_GAP, 0)
		header.Text:SetPoint("RIGHT", stepCount, "LEFT", -6, 0)
	else
		journal:SetPoint("TOPLEFT", LOGO_INSET * 2 + LOGO_SIZE, HEADER_LIFT + (journal:GetHeight() - JOURNAL_SIZE) / 2)
		title:SetPoint("TOPLEFT", LOGO_INSET * 2 + LOGO_SIZE + journal:GetWidth() + JOURNAL_GAP, HEADER_LIFT)
	end
end

local function buildModuleHeader(module)
	guideModule = module
	local header = module.Header
	header.Text:Hide()
	logo = header:CreateTexture(nil, "ARTWORK")
	logo:SetPoint("BOTTOMLEFT", LOGO_INSET, HEADER_LIFT)
	logo:SetSize(LOGO_SIZE, LOGO_SIZE)
	badge = header:CreateTexture(nil, "OVERLAY")
	badge:SetPoint("BOTTOMRIGHT", logo, "BOTTOMRIGHT", 2, 1)
	badge:SetSize(BADGE_SIZE, BADGE_SIZE)
	-- "Step X of Y" on the guide name's line, at the right (before the collapse button); the name ends before it
	stepText = header:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	stepText:SetPoint("TOPRIGHT", header.MinimizeButton, "TOPLEFT", -4, HEADER_LIFT)
	stepText:SetJustifyH("RIGHT")
	stepText:SetWordWrap(false)
	title = scaledText(header, 8)
	title:SetPoint("TOPLEFT", LOGO_INSET * 2 + LOGO_SIZE, HEADER_LIFT)
	title:SetPoint("TOPRIGHT", stepText, "TOPLEFT", -6, 0)
	title:SetJustifyH("LEFT")
	title:SetTextColor(1, 0.82, 0)
	subtitle = scaledText(header, 9)
	subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
	subtitle:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT", 0, -2)
	subtitle:SetJustifyH("LEFT")

	buildJournal(header)
	local toggle = CreateFrame("Button", nil, header)
	logoToggle = toggle
	toggle:SetAllPoints(logo)
	local highlight = header.MinimizeButton:GetHighlightTexture()
	toggle:SetHighlightAtlas(highlight:GetAtlas(), highlight:GetBlendMode())
	toggle:SetScript("OnClick", function(self)
		ns.toggleHidden()
		showWindowsTooltip(self)
	end)
	toggle:SetScript("OnEnter", showWindowsTooltip)
	toggle:SetScript("OnLeave", ns.hideTooltip)
end

-- Forever Style ------------------------------------------------------------------------------------------------------
-- The game's own section header (the module template's Text, background and collapse button) with the guide name, and
-- four small buttons in the game's art: ! browse guides, ? help and settings, < back a step, > next step.
local FOREVER_HELP = "Left-click: RXP Tracker settings (/ftp).\nRight-click: RestedXP's own settings.\n"
	.. "Right-click the steps: change guide.\n"
	.. "Click the i beside an upcoming step: its quest in the log, or a waypoint."

local function openTrackerSettings()
	local api = root.tracker and root.tracker.api
	if api and api.openConfigTab then api.openConfigTab("guide") end
end

local function foreverButton(header, size, normal, onClick, tip, heading)
	local button = CreateFrame("Button", nil, header)
	button:SetSize(size, size)
	button:SetNormalTexture(normal)
	-- 3.2.2: the game's "?" and "!" centred in the button
	local nt = button.GetNormalTexture and button:GetNormalTexture()
	if nt and root.iconShift then
		local dx, dy = root.iconShift(normal)
		nt:SetTexCoord(dx, 1 + dx, dy, 1 + dy)
	end
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnClick", onClick)
	button:SetScript("OnEnter", function(self) showTooltip(self, type(tip) == "function" and tip() or tip, heading) end)
	button:SetScript("OnLeave", ns.hideTooltip)
	return button
end

-- The restart button: the game's square button (UI-SquareButton, the frame the spellbook page arrows are drawn in; the
-- quest tracker's own find-group button uses it the same way) with a circular arrow in the < > arrows' gold.
local SQUARE = "Interface\\Buttons\\UI-SquareButton-"
local RESTART_ICON = "Interface\\Buttons\\UI-RefreshButton"
local ARROW_GOLD = { 1, 0.82, 0 }
local function restartIconLook(button)
	local icon = button.icon
	-- a way back waiting: the arrow turns the other way
	if button.pending then icon:SetTexCoord(1, 0, 0, 1) else icon:SetTexCoord(0, 1, 0, 1) end
	local on = button:IsEnabled()
	icon:SetVertexColor(on and ARROW_GOLD[1] or 0.5, on and ARROW_GOLD[2] or 0.5, on and ARROW_GOLD[3] or 0.5)
	icon:SetDesaturated(not on)
end
local function restartButtonFor(header, size, onClick, tip)
	local button = foreverButton(header, size, SQUARE .. "Up", onClick, tip, "RestedXP Guides")
	button:SetPushedTexture(SQUARE .. "Down")
	button:SetDisabledTexture(SQUARE .. "Disabled")
	local icon = button:CreateTexture(nil, "ARTWORK", nil, 5)
	icon:SetTexture(RESTART_ICON)
	icon:SetSize(math.floor(size * 0.5 + 0.5), math.floor(size * 0.5 + 0.5))
	icon:SetPoint("CENTER", button, "CENTER", 0, 0)
	button.icon = icon
	-- pressed in, as the template's icon moves (QuestObjectiveFindGroupButton / SquareIconButtonTemplate)
	button:SetScript("OnMouseDown", function(self) if self:IsEnabled() then icon:SetPoint("CENTER", self, "CENTER", -1, -1) end end)
	button:SetScript("OnMouseUp", function(self) icon:SetPoint("CENTER", self, "CENTER", 0, 0) end)
	return button
end

local function pageButton(header, size, page, onClick, tip)
	local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. page .. "Page-"
	local button = foreverButton(header, size, base .. "Up", onClick, tip, "RestedXP Guides")
	button:SetPushedTexture(base .. "Down")
	button:SetDisabledTexture(base .. "Disabled")
	return button
end

-- The whole guide name in the room between the book and the step count, never cut with "...": on one line, or on two
-- lines, whichever can be larger, and smaller when needed. Widths are measured at full size by a text of its own.
-- CONSTRAINT: the size changes by SetTextScale, not SetFont: the step count and the Upcoming Steps header copy this
-- text's font (header.Text:GetFont()).
local NAME_LINE, NAME_MARGIN = 1.2, 0.95 -- a line's height to its font size; room kept for rounding
local nameMeasure
local nameFit = {}

local function measureName(text)
	nameMeasure:SetText(text)
	return math.max(nameMeasure:GetStringWidth() or 0, 1)
end

local function fitName(header)
	local text, name = header.Text, guideModule.headerText or ""
	local font, size, flags = text:GetFont()
	local width, height = text:GetWidth() or 0, header:GetHeight() or 0
	-- no room known yet: the header's OnSizeChanged comes back here
	if not font or width <= 1 then
		if text:GetText() ~= name then text:SetText(name) end
		nameFit.name = nil
		return
	end
	if nameFit.name == name and nameFit.font == font and nameFit.size == size and nameFit.flags == flags
		and math.abs(nameFit.width - width) < 0.5 and nameFit.height == height then return end
	nameFit.name, nameFit.font, nameFit.size, nameFit.flags, nameFit.width, nameFit.height = name, font, size, flags, width, height
	if not nameMeasure then
		nameMeasure = header:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		nameMeasure:Hide()
	end
	nameMeasure:SetFont(font, size, flags)
	local room = width * NAME_MARGIN
	local shown, scale = name, room / measureName(name)
	if scale < 1 and not name:find("|[TA]") then
		local lineRoom = height / (2 * size * NAME_LINE)
		for at in name:gmatch("()[ /]") do
			-- a space goes away at the break, a slash stays on the first line
			local first = name:sub(1, name:sub(at, at) == "/" and at or at - 1)
			local second = name:sub(at + 1)
			if first ~= "" and second ~= "" then
				local both = math.min(room / math.max(measureName(first), measureName(second)), lineRoom)
				if both > scale then shown, scale = first .. "\n" .. second, both end
			end
		end
	end
	text:SetText(shown)
	text:SetTextScale(math.min(scale, 1))
end

-- 3.3.4, the Trail look: round dark buttons with a gold edge. The same actions and tooltips as before: the arrow after
-- the name was "!", the gear was "?".
local function trailButton(header, size, sign, onClick, tip, heading)
	local button = CreateFrame("Button", nil, header)
	button:SetSize(size, size)
	if sign then ns.dressRound(button, size, sign) end
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:SetScript("OnClick", onClick)
	button:SetScript("OnEnter", function(self) showTooltip(self, type(tip) == "function" and tip() or tip, heading) end)
	button:SetScript("OnLeave", ns.hideTooltip)
	return button
end

-- the game's collapse button keeps its click; its art gives way to a round - or + (showForeverHeader sets the sign)
local function dressMinimize(header)
	local button = header.MinimizeButton
	for _, kind in ipairs({ "Normal", "Pushed", "Highlight" }) do
		local texture = button["Get" .. kind .. "Texture"](button)
		if texture then texture:SetAlpha(0) end
	end
	header.ftpFold = CreateFrame("Frame", nil, header)
	header.ftpFold:SetAllPoints(button)
	header.ftpFold:SetFrameLevel(button:GetFrameLevel() + 1)
	local size = math.max(14, math.floor(button:GetHeight() + 0.5))
	local host = header.ftpFold
	host.back = CreateFrame("Button", nil, host)
	host.back:SetPoint("CENTER")
	host.back:SetSize(size, size)
	host.back:EnableMouse(false)
	ns.dressRound(host.back, size, "minus")
end

local function buildTrailButtons(header)
	trailLook = true
	local size = math.max(14, math.floor(header.MinimizeButton:GetHeight() + 0.5))
	if header.Background then header.Background:SetAlpha(0) end
	dressMinimize(header)
	helpButton = trailButton(header, size, nil, function(_, mouseButton)
		if mouseButton == "RightButton" then openSettings() else openTrackerSettings() end
	end, FOREVER_HELP, "RXP Tracker")
	helpButton:SetNormalTexture(GEAR)
	helpButton:SetHighlightTexture(GEAR, "ADD")
	helpButton:SetPoint("RIGHT", header.MinimizeButton, "LEFT", -BUTTON_GAP, 0)
	nextButton = trailButton(header, size + 2, "next", function() ns.stepForward() end, function() return ns.stepForwardTip() end, "RestedXP Guides")
	nextButton:SetPoint("RIGHT", helpButton, "LEFT", -BUTTON_GAP - 1, 0)
	restartButton = trailButton(header, size + 2, "restart", function() ns.restartToggle() end, function() return ns.restartTip() end, "RestedXP Guides")
	restartButton:SetPoint("RIGHT", nextButton, "LEFT", -BUTTON_GAP, 0)
	prevButton = trailButton(header, size + 2, "prev", function() ns.stepBack() end, function() return ns.stepBackTip() end, "RestedXP Guides")
	prevButton:SetPoint("RIGHT", restartButton, "LEFT", -BUTTON_GAP, 0)
	browseButton = trailButton(header, size - 2, nil, function() openGuides() end, "Left-click: " .. L("Browse Guides"), "RestedXP Guides")
	local down = browseButton:CreateTexture(nil, "ARTWORK")
	down:SetAllPoints()
	ns.guideSign(down, "down")
	local gold = ns.trail().C.gold
	down:SetVertexColor(gold[1], gold[2], gold[3], 1)
	local light = browseButton:CreateTexture(nil, "HIGHLIGHT")
	light:SetAllPoints()
	ns.guideSign(light, "down")
	journal:SetSize(size + 2, size + 2)
	journal:SetNormalTexture(BOOK)
	journal:SetPushedTexture(BOOK)
	journal:SetHighlightTexture(BOOK, "ADD")
	for _, kind in ipairs({ "Normal", "Pushed", "Highlight" }) do
		local texture = journal["Get" .. kind .. "Texture"](journal)
		if texture then texture:SetTexCoord(0, 1, 0, 1) end
	end
end

-- The arrow stands right after the name, and stays in the room kept for it
local function placeBrowse(header)
	local text = header.Text
	local shown = text.GetStringWidth and text:GetStringWidth() or 0
	browseButton:ClearAllPoints()
	browseButton:SetPoint("LEFT", text, "LEFT", math.min(shown, text:GetWidth() or shown) + 2, 0)
end

-- Under the header (Rows.lua placeHead): "74 of 132", the way through the guide as a line, and the next guide where it
-- fits whole. Returns its height. The step counter settings (shown, size, colour) are for the number.
local strip
function ns.placeStepStrip(parent, width, snapshot)
	local T = ns.trail and ns.trail()
	local progress, total = snapshot and snapshot.progress, snapshot and snapshot.total
	if not (T and progress and total and total > 0) then
		if strip then strip:Hide() end
		return 0
	end
	if not strip then
		strip = CreateFrame("Frame", nil, parent)
		strip.number = strip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		strip.of = strip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		strip.next = strip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		for _, fs in ipairs({ strip.number, strip.of, strip.next }) do fs:SetWordWrap(false) end
		strip.next:SetWordWrap(true)
		strip.next:SetJustifyH("RIGHT")
		strip.number:SetPoint("LEFT", 6, 0)
		strip.of:SetPoint("BOTTOMLEFT", strip.number, "BOTTOMRIGHT", 3, 2)
		strip.next:SetPoint("RIGHT", -4, 0)
		strip.bar = T.bar(strip, 3)
		strip.goal = T.node(strip.bar, 8)
		strip.goal:SetPoint("CENTER", strip.bar, "RIGHT")
		strip.at = T.node(strip.bar, 12)
	end
	strip:SetParent(parent)
	strip:ClearAllPoints()
	strip:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	local font, size, flags = guideModule.Header.Text:GetFont()
	local wanted = tonumber(db.stepCountSize) or 0
	local big = wanted > 0 and wanted or size * 1.8
	local shown = db.stepCountShown ~= false
	local c = type(db.stepCountColor) == "table" and db.stepCountColor or T.C.big
	local label, quiet = T.C.label, T.C.quiet
	strip.number:SetFont(font, big, flags)
	strip.of:SetFont(font, size * 0.9, flags)
	strip.next:SetFont(font, size * 0.8, flags)
	strip.number:SetTextColor(c[1], c[2], c[3], c[4] or 1)
	strip.of:SetTextColor(label[1], label[2], label[3])
	strip.next:SetTextColor(quiet[1], quiet[2], quiet[3])
	strip.number:SetText(shown and tostring(progress) or "")
	strip.of:SetText(shown and ("of " .. total) or "")
	local left = shown and 6 + strip.number:GetStringWidth() + 3 + strip.of:GetStringWidth() + 12 or 12
	local name = ns.nextGuideName and ns.nextGuideName()
	local right = 12
	strip.next:SetText(name and ("Next guide\n|cffdbd4c4" .. name .. "|r") or "")
	if name then
		local need = strip.next:GetStringWidth() + 16
		-- (no room for the whole name: the > button's tooltip names it)
		if width - left - need >= 50 then right = need else strip.next:SetText("") end
	end
	local length = math.max(width - left - right, 10)
	local height = math.max(big, size * 1.7) + 4
	strip:SetSize(width, height)
	strip.bar:ClearAllPoints()
	strip.bar:SetPoint("LEFT", strip, "LEFT", left, 0)
	strip.bar:SetWidth(length)
	local share = math.min(math.max(progress / total, 0), 1)
	strip.bar:Set(share)
	strip.at:Set({ state = "next", color = T.C.big })
	strip.at:ClearAllPoints()
	strip.at:SetPoint("CENTER", strip.bar, "LEFT", length * share, 0)
	strip.goal:Set({ state = "todo", color = T.C.quiet })
	strip.goal:SetShown(share < 1)
	strip:Show()
	return height
end

local function buildForeverButtons(header)
	local trail = ns.trail and ns.trail() and true or false
	local size = math.max(14, math.floor(header.MinimizeButton:GetHeight() + 0.5))
	if trail then
		buildTrailButtons(header)
	else
		nextButton = pageButton(header, size + 4, "Next", function() ns.stepForward() end, function() return ns.stepForwardTip() end)
		prevButton = pageButton(header, size + 4, "Prev", function() ns.stepBack() end, function() return ns.stepBackTip() end)
		local help = foreverButton(header, size, "Interface\\GossipFrame\\ActiveQuestIcon", function(_, mouseButton)
			if mouseButton == "RightButton" then openSettings() else openTrackerSettings() end
		end, FOREVER_HELP, "RXP Tracker")
		local browse = foreverButton(header, size, "Interface\\GossipFrame\\AvailableQuestIcon", function() openGuides() end,
			"Left-click: " .. L("Browse Guides"), "RestedXP Guides")
		-- between < and >: the guide's first step, and back again
		restartButton = restartButtonFor(header, size + 4, function() ns.restartToggle() end, function() return ns.restartTip() end)
		nextButton:SetPoint("RIGHT", header.MinimizeButton, "LEFT", -BUTTON_GAP, 0)
		restartButton:SetPoint("RIGHT", nextButton, "LEFT", 2, 0)
		prevButton:SetPoint("RIGHT", restartButton, "LEFT", 2, 0)
		-- ! and ? go to the left end, before the journal book (placed in placeJournal)
		browseButton, helpButton = browse, help
	end
	-- "4/73" (current step of the guide's steps) before the arrows, as RXP Style's "Step X of Y"
	stepCount = header:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	stepCount:SetFontObject(header.Text:GetFontObject() or "ObjectiveTrackerHeaderFont")
	stepCount:SetJustifyH("RIGHT")
	stepCount:SetWordWrap(false)
	stepCount:SetPoint("RIGHT", prevButton, "LEFT", -4, 0)
	-- clicking the guide name opens or closes RestedXP's own guide window, as the logo does in RXP Style
	local nameToggle = CreateFrame("Button", nil, header)
	nameToggle:SetPoint("TOPLEFT", header.Text, "TOPLEFT", -2, 3)
	nameToggle:SetPoint("BOTTOMRIGHT", header.Text, "BOTTOMRIGHT", 2, -3)
	local glow = nameToggle:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetColorTexture(1, 0.82, 0, 0.08)
	nameToggle:SetScript("OnClick", function(self)
		ns.toggleHidden()
		showWindowsTooltip(self)
	end)
	nameToggle:SetScript("OnEnter", showWindowsTooltip)
	nameToggle:SetScript("OnLeave", ns.hideTooltip)
	-- right-clicks (guide menu, Shift: /qt, Ctrl: Prerequisite Journal) still reach the guide underneath
	nameToggle:RegisterForClicks("LeftButtonUp")
	nameButton = nameToggle
	foreverButtons = {browseButton, helpButton, prevButton, restartButton, nextButton, stepCount, nameToggle}
	-- two lines need wrapping on and no fixed height (fitName picks the break and the size)
	header.Text:SetWordWrap(true)
	header.Text:SetMaxLines(2)
	header.Text:SetHeight(0)
	header.Text:SetJustifyH("LEFT")
	header:HookScript("OnSizeChanged", function()
		fitName(header)
		if trailLook then placeBrowse(header) end
	end)
end

local function showForeverHeader(module, snapshot, forever)
	local header = module.Header
	if forever and not foreverButtons then buildForeverButtons(header) end
	for _, region in ipairs({logo, badge, title, subtitle, stepText, logoToggle}) do region:SetShown(not forever) end
	if foreverButtons then
		for _, button in ipairs(foreverButtons) do button:SetShown(forever) end
	end
	header.Text:SetShown(forever)
	-- CONSTRAINT: SetPropagateMouseClicks is protected (Forever API: IsProtectedFunction): out of combat only; a header
	-- first built in combat gets it on the next update after combat.
	if nameButton and not nameClicksPassed and not InCombatLockdown() and nameButton.SetPropagateMouseClicks then
		nameClicksPassed = pcall(nameButton.SetPropagateMouseClicks, nameButton, true)
	end
	placeJournal(header, forever)
	if not forever then return end
	-- the guide's own name (e.g. "46-47 Feralas/Azshara"), not its group ("Dungeon Guide"): RestedXP puts the group in
	-- title and the guide's name in subtitle when the guide has a group (UI/V2/Core.lua BuildGuideStepsSnapshot)
	local sub = snapshot and snapshot.subtitle
	local name = (sub and sub ~= "") and sub or snapshot and snapshot.title or ""
	module.headerText = (name:gsub("\\n", " "):gsub("%s+", " "))
	local progress, total = snapshot and snapshot.progress, snapshot and snapshot.total
	-- Tracker settings > Step counter: shown, size (0 = the header's), colour (false = the default light grey)
	local db = ns.db
	local font, size, flags = header.Text:GetFont()
	local wantSize = tonumber(db.stepCountSize) or 0
	if wantSize > 0 then size = wantSize end
	local c = type(db.stepCountColor) == "table" and db.stepCountColor or nil
	-- compared as numbers (no table or string built on every redraw)
	local cr, cg, cb, ca = c and c[1], c and c[2], c and c[3], c and (c[4] or 1)
	if font and (stepCount.font ~= font or stepCount.size ~= size or stepCount.flags ~= flags or stepCount.cr ~= cr
		or stepCount.cg ~= cg or stepCount.cb ~= cb or stepCount.ca ~= ca or stepCount.customColor ~= (c ~= nil)) then
		stepCount:SetFont(font, size, flags)
		stepCount.font, stepCount.size, stepCount.flags = font, size, flags
		stepCount.cr, stepCount.cg, stepCount.cb, stepCount.ca, stepCount.customColor = cr, cg, cb, ca, c ~= nil
		if c then stepCount:SetTextColor(c[1], c[2], c[3], c[4] or 1) else stepCount:SetTextColor(0.85, 0.85, 0.85) end
	end
	-- hidden: no text, so the guide name gets the room
	local count = (not trailLook and db.stepCountShown ~= false and progress and total and total > 0) and (progress .. "/" .. total) or ""
	if stepCount:GetText() ~= count then stepCount:SetText(count) end
	fitName(header) -- after the step count: its width decides the room
	if trailLook then
		placeBrowse(header)
		ns.guideSign(header.ftpFold.back.icon, db.currentCollapsed and "plus" or "minus")
	end
	prevButton:SetEnabled(ns.canStepBack())
	nextButton:SetEnabled(ns.canStepForward())
	if restartButton then
		local pending = ns.restartPending and ns.restartPending() or false
		local can = ns.canRestart and ns.canRestart() or false
		if restartButton.pending ~= pending or restartButton.can ~= can then
			restartButton.pending, restartButton.can = pending, can
			restartButton:SetEnabled(can)
			restartIconLook(restartButton)
		end
	end
end

-- the settings window changed the counter: redraw now
function ns.applyStepCount()
	if stepCount then stepCount.font = nil end
	ns.refresh(true)
end

local function iconButton(parent, onClick, onEnter)
	local button = CreateFrame("Button", nil, parent, "ObjectiveTrackerContainerMinimizeButtonTemplate")
	button:SetScript("OnClick", onClick)
	button:SetScript("OnEnter", onEnter)
	button:SetScript("OnLeave", ns.hideTooltip)
	return button
end

-- The header the guide's buttons sit on: our tracker's main header (Tracker/Own/Frame.lua api.ownMainHeader): frame,
-- its text and its collapse button.
local function containerHeader()
	local api = root.tracker and root.tracker.api
	local own = api and api.ownMainHeader and api.ownMainHeader()
	if own then return own.frame, own.Text, own.MinimizeButton end
end

local function headerButton(labelKey, onClick)
	return iconButton((containerHeader()), onClick, function(self) showTooltip(self, L(labelKey)) end)
end

local function buildContainerWidgets()
	settingsButton = headerButton("Open Settings", openSettings)
	guidesButton = headerButton("Browse Guides", openGuides)
	counter = scaledText((containerHeader()), 12, "ObjectiveTrackerHeaderFont")
	counter:SetJustifyH("CENTER")
end

-- CONSTRAINT: ScaleTextToFit caches baseLineHeight on its first call: a new font size needs scale 1 and a new cache.
local function resetScaling(text)
	text:SetTextScale(1)
	text.baseLineHeight = nil
end

local function setScaledFont(text, font, size)
	text:SetFont(font, size, "")
	resetScaling(text)
end

local function updateModuleHeader(snapshot)
	local font, color = ns.textStyle()
	local size = ns.guideFontSize()
	setScaledFont(title, font, size)
	setScaledFont(subtitle, font, size + 2)
	subtitle:SetTextColor(unpack(color))
	stepText:SetFont(font, size, "")
	stepText:SetTextColor(0.85, 0.85, 0.85)
	local progress, total = snapshot and snapshot.progress, snapshot and snapshot.total
	stepText:SetText((progress and total and total > 0) and ("Step %d of %d"):format(progress, total) or "")
	title:SetText(snapshot and snapshot.title or "")
	subtitle:SetText(snapshot and snapshot.subtitle or "")
	logo:SetTexture(ns.texture(LOGO_ICON))
	badge:SetTexture(ns.texture(ns.playerClass()))
	showForeverHeader(guideModule, snapshot, ns.forever())
end

local function setButtonIcon(button, icon, enabled)
	local texture = ns.texture(icon)
	button:SetNormalTexture(texture)
	button:SetPushedTexture(texture)
	button:SetShown(enabled)
end

local function updateContainerWidgets(snapshot)
	local _, headerText, minimize = containerHeader()
	local enabled = db.enabled
	settingsButton:SetPoint("RIGHT", minimize, "LEFT", -BUTTON_GAP, 0)
	guidesButton:SetPoint("RIGHT", settingsButton, "LEFT", -BUTTON_GAP, 0)
	-- CONSTRAINT: the counter starts at the ink edge of the header text, not the edge of its box
	counter:SetPoint("LEFT", headerText, "LEFT", headerText:GetStringWidth() + BUTTON_GAP, 0)
	counter:SetPoint("RIGHT", guidesButton, "LEFT", -BUTTON_GAP, 0)
	-- Forever Style: these two live on the guide's own header as ? and !
	local shown = enabled and not ns.forever()
	setButtonIcon(settingsButton, "rxp_cog-32", shown)
	setButtonIcon(guidesButton, LOGO_ICON, shown)
	resetScaling(counter)
	counter:SetText("") -- the step counter now sits beside the guide name (updateModuleHeader)
end

function ns.buildHeaders(module)
	buildModuleHeader(module)
	buildContainerWidgets()
end

function ns.updateHeaders(snapshot)
	updateModuleHeader(snapshot)
	updateContainerWidgets(snapshot)
end

local function showIndicatorTooltip(owner)
	showTooltip(owner, INDICATOR_TEXT, "ForeverTrackerPlus")
end

local function clickIndicator(_, mouseButton)
	if mouseButton == "RightButton" then openSettings() else openGuides() end
end

local function buildIndicator()
	local button = iconButton(UIParent, clickIndicator, showIndicatorTooltip)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local _, _, minimize = containerHeader()
	button:SetPoint("CENTER", minimize)
	return button
end

function ns.updateIndicator(paused)
	local _, _, minimize = containerHeader()
	local shown = paused and db.enabled and minimize ~= nil -- (on our main header's collapse button)
	if not (shown or indicator) then return end
	indicator = indicator or buildIndicator()
	setButtonIcon(indicator, LOGO_ICON, shown)
	if not shown then ns.releaseOwnTooltip(indicator) end
end
