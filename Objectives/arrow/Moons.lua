local _, root = ...; local ns = root.objectives

local arrow = ns.arrow
if not arrow then return end

local moons = arrow.moons

local CIRCLE = {0.42, 0.40, 0.38, 0.36, 0.34, 0.32, 0.30, 0.28}
local MOON_INSET = 0.07
local SHRINK, DISC_MIN = 0.92, 0.14
local PIN_R, ARC_GAP, VISIBLE, PIN_GAP = 0.48, 0.06, 1.06, 2
local START, SWEEP = math.rad(-90), math.rad(140)
local WOBBLE = {{x = 0, y = 1, seconds = 2.2}, {x = 1, y = 0, seconds = 3.1}}
local WOBBLE_STAGGER = 0.4
local BADGE_ALPHA, BADGE_FONT = 0.96, 0.42
local RING_COLOR, GLOW_COLOR = {0.788, 0.635, 0.29}, {1, 0.75, 0.44}
local NAMED = 2 -- a unit's name stands under its circle while there are no more circles than this

local curve = {}

arrow.moonButtons = {}
arrow.maxMoons = #CIRCLE

-- CONSTRAINT: wobble amplitude (sizeMoon) is min(disc*VISIBLE*ARC_GAP*0.45, PIN_GAP/2), matching
-- the tag clearance: at full excursion the art stays clear of the neighbor ring, the pin nose and
-- the yards tag. Unsnapped keeps it smooth.
local function unsnap(textures)
	for _, texture in ipairs(textures) do
		texture:SetSnapToPixelGrid(false)
		texture:SetTexelSnappingBias(0)
	end
end

-- a dark disc with a thin gold ring; its light while it is pressed, its glow under the mouse
local function buildRound(owner)
	local art = owner.art
	art.disc = art:CreateTexture(nil, "BACKGROUND")
	art.disc:SetTexture(arrow.DISC)
	art.disc:SetVertexColor(unpack(arrow.WINDOW_BACK))
	art.disc:SetAlpha(BADGE_ALPHA)
	art.ring = art:CreateTexture(nil, "OVERLAY")
	art.ring:SetTexture(arrow.RING)
	art.ring:SetVertexColor(unpack(RING_COLOR))
	art.pushed = art:CreateTexture(nil, "OVERLAY", nil, 1)
	art.pushed:SetTexture(arrow.DISC)
	art.pushed:SetBlendMode("ADD")
	art.pushed:SetAlpha(0.25)
	art.pushed:Hide()
	art.glow = art:CreateTexture(nil, "BACKGROUND", nil, -1)
	art.glow:SetTexture(arrow.GLOW)
	art.glow:SetVertexColor(unpack(GLOW_COLOR))
	art.glow:Hide()
	owner.rim = {art.disc, art.ring, art.pushed, art.glow}
	for _, texture in ipairs(owner.rim) do texture:SetPoint("CENTER") end
end

local function sizeRound(owner, size)
	local art = owner.art
	art.disc:SetSize(size, size)
	art.ring:SetSize(size, size)
	art.pushed:SetSize(size * 0.88, size * 0.88)
	art.glow:SetSize(size * 1.5, size * 1.5)
end

local function moonEnter(self)
	self.art.glow:Show()
	ns.buttonEnter(self)
end

local function moonLeave(self)
	self.art.glow:Hide()
	self.art.pushed:Hide()
	ns.hideTooltip()
end

local function moonDown(self)
	self.art.pushed:Show()
end

local function moonUp(self)
	self.art.pushed:Hide()
end

function arrow.newMoon(index)
	local button = arrow.newButton(arrow.RING)
	local art = button.art
	buildRound(button)
	art.label = art:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	art.label:SetWordWrap(false)
	art.label:SetTextColor(0.949, 0.902, 0.784)
	art.label:SetShadowOffset(1, -1)
	art.label:Hide()
	button:HookScript("OnClick", ns.confirmClick)
	button:SetScript("OnEnter", moonEnter)
	button:SetScript("OnLeave", moonLeave)
	button:SetScript("OnMouseDown", moonDown)
	button:SetScript("OnMouseUp", moonUp)
	art.wobble = {}
	art.wobbleMove = {}
	for key, bounce in ipairs(WOBBLE) do
		local group = art:CreateAnimationGroup()
		local move = group:CreateAnimation("Translation")
		move:SetDuration(bounce.seconds + (index - 1) * WOBBLE_STAGGER)
		move:SetSmoothing("IN_OUT")
		group:SetLooping("BOUNCE")
		art.wobble[key] = group
		art.wobbleMove[key] = move
	end
	unsnap(button.rim)
	unsnap({button.armGlow, button.icon, button.mark, button.cross})
	return button
end

function arrow.sizeMoon(button, disc)
	if button.size == disc then return end
	button.size = disc
	button:SetSize(disc, disc)
	local inset = disc * MOON_INSET
	button:SetHitRectInsets(inset, inset, inset, inset)
	button.art:SetSize(disc, disc)
	local amp = math.min(disc * VISIBLE * ARC_GAP * 0.45, PIN_GAP / 2)
	for key, bounce in ipairs(WOBBLE) do
		button.art.wobbleMove[key]:SetOffset(bounce.x * amp, bounce.y * amp)
	end
	ns.sizeCircle(button, disc)
	sizeRound(button, disc * VISIBLE)
	button.armGlow:SetSize(disc * VISIBLE, disc * VISIBLE)
end

-- The name of the first unit under its circle. The bottom circle has it in its middle; the next one, up the side, ends
-- it at its own inner edge, clear of the bottom one.
function arrow.labelMoons(count)
	local named = false
	for index, button in ipairs(arrow.moonButtons) do
		local label, use = button.art.label, button.use
		local show = not named and count <= NAMED and index <= count and use ~= nil and use.type == "unit"
		if show then
			named = true
			if label.name ~= use.name then
				label.name = use.name
				label:SetText(use.name)
			end
			local edge = index == 1 and "" or moons.side < 0 and "RIGHT" or "LEFT"
			if label.edge ~= edge then
				label.edge = edge
				label:ClearAllPoints()
				label:SetPoint("TOP" .. edge, button.art, "BOTTOM" .. edge, 0, -2)
			end
		end
		label:SetShown(show)
	end
end

local function arcAt(disc, mirrored)
	local ring = disc * VISIBLE / 2
	local radius = curve.pin * PIN_R + PIN_GAP + ring
	local step = 2 * math.asin(ring * (1 + ARC_GAP) / radius)
	local fits = (curve.count - 1) * step <= SWEEP
	for index = 1, curve.count do
		local angle = START - (index - 1) * step
		if mirrored then angle = math.pi - angle end
		local spot = moons[index] or {}
		moons[index] = spot
		spot.x, spot.y = curve.x + radius * math.cos(angle), curve.y + radius * math.sin(angle)
		if spot.x < ring or spot.x > curve.width - ring or spot.y < ring or spot.y > curve.height - ring then
			fits = false
		end
	end
	return ring, fits
end

-- CONSTRAINT: with neither side fitting, `moons` must end holding the left curve.
local function fitSide(disc)
	local ring, fits = arcAt(disc, false)
	if fits then return ring, true, false end
	local mirroredRing, mirroredFits = arcAt(disc, true)
	if mirroredFits then return mirroredRing, true, true end
	return (arcAt(disc, false)), false, false
end

function arrow.layout(count, x, y, pin)
	moons.visible = count
	if count == 0 then return end
	curve.count, curve.x, curve.y, curve.pin = count, x, y, pin
	curve.width, curve.height = UIParent:GetWidth(), UIParent:GetHeight()
	-- CONSTRAINT: sticky fit: the last accepted (disc, side) is retried first and kept while it fits, so a pin that
	-- wobbles across a fit boundary cannot flip-flop the arc between shrink steps or sides.
	local fresh = pin * CIRCLE[count]
	local sticky = moons.fitCount == count and moons.fitDisc
	local disc, ring, fits, mirrored
	if sticky then
		ring, fits, mirrored = arcAt(sticky, moons.fitMirrored)
	end
	if not fits then
		disc, ring, fits, mirrored = fresh, fitSide(fresh)
	else
		disc = sticky
	end
	while not fits and disc > pin * DISC_MIN do
		disc = math.max(disc * SHRINK, pin * DISC_MIN)
		ring, fits, mirrored = fitSide(disc)
	end
	moons.fitCount, moons.fitDisc, moons.fitMirrored = count, disc, mirrored
	moons.side, moons.centerX, moons.centerY, moons.ring = mirrored and 1 or -1, x, y, ring
	moons.hover = ring * 1.5
	for index = 1, count do
		local spot = moons[index]
		spot.x = Clamp(spot.x, ring, curve.width - ring)
		spot.y = Clamp(spot.y, ring, curve.height - ring)
	end
	return disc
end

function arrow.buildBadge(onEnter)
	local badge = CreateFrame("Frame", nil, UIParent)
	badge:EnableMouse(true)
	badge.art = badge
	buildRound(badge)
	badge.text = badge:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	badge.text:SetPoint("CENTER")
	badge.text:SetTextColor(unpack(arrow.GOLD_TEXT))
	badge:SetScript("OnEnter", onEnter)
	badge:Hide()
	return badge
end

function arrow.sizeBadge(badge, disc, count)
	local size = disc * VISIBLE
	if badge.size ~= size then
		badge.size = size
		badge:SetSize(size, size)
		sizeRound(badge, size)
		arrow.setFont(badge.text, (GameFontNormal:GetFont()), size * BADGE_FONT)
	end
	if badge.count ~= count then
		badge.count = count
		badge.text:SetText("+" .. count)
	end
end
