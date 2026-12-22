local ADDON, root = ...; local ns = root.objectives
if not ns.rxp then return end

local RXP = ns.rxp
local af = RXP.arrowFrame
if not af then return end

local db = ns.db
local RXP_TEXTURES = "Interface\\AddOns\\RXPGuides\\Textures\\"

local arrow = {
	FONT_MIN = 8,
	DISC = RXP_TEXTURES .. "white_circle",
	RING = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\TrailRing",
	GLOW = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\TrailGlow", -- drawn 1.5 times the ring's size
	PIN_SCALE = 1.75, -- the round pin, in RestedXP's arrow sizes
	REACH = 0.75, -- from its middle to the arrow's point, in pins
	WINDOW_BACK = { 0.055, 0.059, 0.071 },
	GOLD_TEXT = { 0.93, 0.78, 0.4 },
	moons = { visible = 0, side = -1, centerX = 0, centerY = 0, ring = 0 },
}
ns.arrow = arrow

function arrow.enabled()
	return db.enabled and db.arrowButton
end

-- CONSTRAINT: shown and drawing (alpha 0 while the client has no position), and not "~" on the wrong continent. The
-- "Hide waypoint arrow" setting stops DrawArrow before the frame hides.
function arrow.points()
	return af:IsShown() and af:GetAlpha() > 0 and not af.wrongContinent
end

-- the toolkit of the Trail look (Tracker/Trail.lua loads after this file): nil when the quest tracker is off
function arrow.trail()
	local api = root.tracker and root.tracker.api
	return api and api.trail or nil
end

-- the pin is bigger than RestedXP's arrow: near the screen's edge it stays whole
function arrow.geometry()
	local x, y = af:GetCenter()
	if not x then return end
	local scale = ns.relativeScale(af)
	x, y = x * scale, y * scale
	local size = af:GetWidth() * scale
	local reach = size * arrow.PIN_SCALE * arrow.REACH
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	if width > 2 * reach and height > 2 * reach then
		x, y = Clamp(x, reach, width - reach), Clamp(y, reach, height - reach)
	end
	return x, y, size
end

function arrow.fontSize(size)
	return math.max(arrow.FONT_MIN, Round(size))
end

function arrow.setFont(fontString, font, size)
	size = arrow.fontSize(size)
	fontString:SetFont(font, size, "OUTLINE")
	return size
end

-- CONSTRAINT: the secure button is a bare hit rect; its art is a plain frame so it can wobble and fade in combat.
function arrow.newButton(armTexture)
	local button = ns.newSecureButton()
	local art = CreateFrame("Frame", nil, UIParent)
	art:EnableMouse(false)
	art:SetPoint("CENTER", button, "CENTER")
	button.art = art
	ns.buildCircleArt(button, art, art, armTexture)
	button:Hide()
	art:Hide()
	return button
end

function arrow.showButton(button, strata, level, artLevel)
	local art = button.art
	button:SetFrameStrata(strata)
	button:SetFrameLevel(level)
	art:SetFrameStrata(strata)
	art:SetFrameLevel(artLevel or level + 1)
	art:SetAlpha(button.look or 1)
	button:Show()
	art:Show()
	if art.wobble then
		for _, group in ipairs(art.wobble) do
			-- CONSTRAINT: camelot 16001 ships no AnimationGroup resume method; groups are never paused or stopped, so
			-- progress survives hide/show and Play only starts a never-played group. Wobble runs while hidden (accepted).
			if not group:IsPlaying() then group:Play() end
		end
	end
	if button.use then ns.updateCooldown(button) end
end

function arrow.hideButton(button)
	if not ns.hideCircle(button, button.art) then return end
end

-- CONSTRAINT: the arrow keeps its own portraits (the tracker's are parented to its circles); a portrait follows its
-- unit across buttons. The art is a plain frame, so portraits draw in combat.
local portraits = ns.newPortraits(16, true)

function arrow.drawPortrait(button, token, redraw)
	local portrait, new = portraits:acquire(button.use.name)
	if redraw or new then SetPortraitTexture(portrait, token) end
	portrait.seen = GetTime()
	portraits:attach(button, portrait, button.art)
	if ns.hideCircleFace then ns.hideCircleFace(button) end
	button.mark:Hide()
end

function arrow.setArt(button, use)
	local name = use and use.type == "unit" and use.name or nil
	local portrait = name and portraits:get(name) or nil
	portraits:attach(button, portrait, button.art)
	-- not seen yet: the creature's flat portrait (Models.lua)
	if ns.showCircleFace then
		if portrait or not name then ns.hideCircleFace(button) else ns.showCircleFace(button, name) end
	end
	button.icon:SetShown(use ~= nil and ns.drawsIcon(use))
	ns.setMark(button, use, portrait)
end
