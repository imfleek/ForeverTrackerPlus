local _, root = ...; local ns = root.objectives
if not ns.rxp then return end

local RXP = ns.rxp
local L = ns.L
local db = ns.db

local SHOW_DELAY = 4
local frame, body, shownGuide, enteredAt

local function setOnboarded(state)
	local key = ns.playerGUID()
	if key then db.onboarded[key] = state end
end

local function isOnboarded()
	local key = ns.playerGUID()
	return key == nil or db.onboarded[key]
end

local function guideName()
	local guide = RXP.currentGuide
	if guide and not guide.empty then return RXP.GetGuideName(guide) end
end

local function highlight(text)
	return ns.paint(text, "RXP_FRIENDLY_")
end

local function bodyText(name)
	return table.concat({
		"1. " .. (name and "Active guide: " .. highlight(name) .. ". Pick another below if you prefer."
			or highlight("Choose a guide") .. " below. RestedXP does the quest work for you."),
		"2. Your steps appear in the " .. highlight("RXP Tracker") .. ", above your quests.",
		"3. The round " .. highlight("RestedXP icon") .. " at the top of that section shows or hides RestedXP's own windows.",
	}, "\n")
end

-- CONSTRAINT: OnHide also fires when UIParent hides (Alt-Z), so the dismissal is recorded here, not in OnHide.
local function dismiss()
	setOnboarded(true)
	frame:Hide()
end

local function browse() ns.showGuideMenu("cursor") end
local function import() RXP.guideImporter:Open() end

local function addButton(text, point, x, onClick)
	local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	button:SetSize(170, 24)
	button:SetPoint(point, x, 14)
	button:SetText(L(text))
	button:SetScript("OnClick", onClick)
end

-- 3.3.4: the look of our other windows (Tracker/Config.lua api.themeKit)
local function buildDark(kit)
	local C = kit.C
	frame = CreateFrame("Frame", nil, UIParent)
	frame:Hide()
	frame:EnableMouse(true)
	kit.solid(frame, "BACKGROUND", C.window, 0.98):SetAllPoints()
	kit.border(frame, C.edge, 2, "BORDER")
	local bar = CreateFrame("Frame", nil, frame)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("TOPRIGHT", -2, -2)
	bar:SetHeight(32)
	local barBg = bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	kit.gradient(barBg, C.titleTop, C.titleBottom)
	local title = kit.text(bar, "GameFontNormalLarge", 1, C.gold)
	title:SetPoint("CENTER")
	title:SetText(L("Welcome to RestedXP"))
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -3, -4)
	close:SetScript("OnClick", dismiss)

	body = kit.text(frame, "GameFontHighlight", 1.05, C.label)
	body:SetPoint("TOPLEFT", 20, -50)
	body:SetJustifyH("LEFT")
	body:SetWordWrap(true)
	body:SetSpacing(6)
	local importButton = kit.makeButton(frame, L("Import guide"), 130, import)
	importButton:SetPoint("BOTTOMLEFT", 20, 16)
	local browseButton = kit.makeButton(frame, L("Browse Guides"), 130, browse)
	browseButton:SetPoint("BOTTOMRIGHT", -20, 16)
	if browseButton.setGold then browseButton.setGold(true) end
	-- as high as its text, at every text size
	function frame.fit()
		local k = kit.ts and kit.ts() or 1
		if kit.refreshFonts then kit.refreshFonts() end
		frame:SetWidth(420 * k)
		body:SetWidth(420 * k - 40)
		frame:SetHeight(50 + (body:GetStringHeight() or 80) + 62)
	end
end

local function build()
	local kit = root.tracker and root.tracker.api and root.tracker.api.themeKit
	if kit then buildDark(kit) else
		frame = CreateFrame("Frame", nil, UIParent, "BasicFrameTemplate")
		frame:SetSize(380, 190)
		frame:Hide()
		frame.TitleText:SetText(L("Welcome to RestedXP"))
		frame.CloseButton:SetScript("OnClick", dismiss)

		body = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		body:SetPoint("TOPLEFT", 16, -36)
		body:SetPoint("TOPRIGHT", -16, -36)
		body:SetJustifyH("LEFT")
		body:SetSpacing(6)

		addButton("Browse Guides", "BOTTOMLEFT", 16, browse)
		addButton("Import guide", "BOTTOMRIGHT", -16, import)
	end
	frame:SetPoint("TOP", 0, -60)
	frame:SetFrameStrata("MEDIUM")
	frame:SetToplevel(true)
end

local function show()
	if not frame then build() end
	shownGuide = guideName()
	body:SetText(bodyText(shownGuide))
	if frame.fit then frame.fit() end
	frame:Show()
end

function ns.showWelcome()
	setOnboarded(nil)
	show()
	-- opened by hand: also above the setup window (its RestedXP step has a button for this)
	frame:SetFrameStrata("DIALOG")
	frame:Raise()
end

function ns.onboard()
	if frame and frame:IsShown() then
		if guideName() ~= shownGuide then dismiss() end
	elseif enteredAt and GetTime() - enteredAt >= SHOW_DELAY and not InCombatLockdown() and not isOnboarded() then
		show()
	end
end

ns.listen({
	PLAYER_ENTERING_WORLD = function()
		enteredAt = GetTime()
		C_Timer.After(SHOW_DELAY, ns.invalidate)
	end,
})
