-- /qt debug: the tracker's layout details in a window in the same look as the /qt settings window, the Prerequisite
-- Journal and "Why did guide skip?" (3.3.4: the frame our small windows share, Menu.lua api.tools), as plain text ready to copy into a bug report.
--
-- "Copy all and close": WoW does not let addons write to the clipboard (CopyToClipboard is restricted to Blizzard's
-- own code), so the button selects all of the text and waits for Ctrl+C; the window closes once it is copied.
-- Escape or the X closes it without copying.
local ADDON, root = ...; local ns = root.tracker
if ns.disabled then return end
local api = ns.api

local WIDTH, HEIGHT, PAD = 640, 460, 14
local frame, scroll, box, copyButton, hint, waitingForCopy, titleText

local HINT_IDLE = "Drag the title bar to move. Escape closes."
local HINT_COPY = "|cffffd100All text is selected: press Ctrl+C to copy it. The window then closes.|r"

local function stopWaiting()
	waitingForCopy = false
	if hint then hint:SetText(HINT_IDLE) end
end

local function selectAll()
	box:SetFocus()
	box:HighlightText()
	scroll:SetVerticalScroll(0)
end

local function copyAll()
	waitingForCopy = true
	selectAll()
	hint:SetText(HINT_COPY)
end

local function build()
	local tools, C = api.tools, api.themeKit.C
	local f = tools.window("ForeverTrackerPlusDebugFrame", WIDTH, HEIGHT, "Quest tracker debug", "Icons\\Scroll", true)
	frame, titleText = f, f.title
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)

	-- the text, in a dark field
	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT", PAD, -f.top)
	panel:SetPoint("BOTTOMRIGHT", -PAD, 50)
	tools.field(panel)

	scroll = CreateFrame("ScrollFrame", nil, panel)
	scroll:SetPoint("TOPLEFT", 10, -8)
	scroll:SetPoint("BOTTOMRIGHT", -10, 8)
	box = CreateFrame("EditBox", nil, scroll)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetFontObject(ChatFontNormal)
	box:SetWidth(WIDTH - 2 * PAD - 24)
	box:SetTextColor(C.value[1], C.value[2], C.value[3])
	scroll:SetScrollChild(box)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local max = math.max((box:GetHeight() or 0) - (self:GetHeight() or 0), 0)
		self:SetVerticalScroll(math.min(math.max((self:GetVerticalScroll() or 0) - delta * 40, 0), max))
	end)
	-- read only: typing puts the report back as it was
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput and self.qtsText then self:SetText(self.qtsText); self:HighlightText() end
	end)
	box:SetScript("OnEscapePressed", function() f:Hide() end)
	-- Ctrl+C while waiting: let the copy happen, then close
	box:SetScript("OnKeyDown", function(_, key)
		if waitingForCopy and key == "C" and IsControlKeyDown and IsControlKeyDown() then
			C_Timer.After(0, function()
				f:Hide()
				DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r debug details copied.")
			end)
		end
	end)
	box:SetScript("OnEditFocusLost", function() if waitingForCopy then stopWaiting() end end)

	copyButton = tools.button(f, "Copy all and close", 150, copyAll, true)
	copyButton:SetPoint("BOTTOMRIGHT", -PAD, 12)
	copyButton:Fit()
	hint = tools.text(f, 0.95, C.subLabel)
	hint:SetPoint("BOTTOMLEFT", PAD, 12)
	hint:SetPoint("BOTTOMRIGHT", copyButton, "BOTTOMLEFT", -10, 0)
	hint:SetHeight(26)

	f:SetScript("OnHide", function() stopWaiting(); box:ClearFocus() end)
end

-- 3.2: an optional title (the flight log uses this window too)
function api.showDebugWindow(lines, title)
	if not (api.themeKit and api.tools) then
		for _, text in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r " .. text) end
		return
	end
	if not frame then build() end
	-- plain text for a bug report: no colour codes
	local text = table.concat(lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	if titleText then titleText:SetText(title or "Quest tracker debug") end
	box.qtsText = text
	box:SetText(text)
	box:SetCursorPosition(0)
	stopWaiting()
	frame:Show()
	scroll:SetVerticalScroll(0)
end
