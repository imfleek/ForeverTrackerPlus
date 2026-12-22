local _, root = ...; local ns = root.objectives
if not ns.rxp then return end

local RING, RING_PUSHED = "UI-QuestPoi-QuestNumber", "UI-QuestPoi-QuestNumber-Pressed"
local RING_GLOW = "UI-QuestPoi-InnerGlow"
local RING_SCALE, INNER = 1.6, 0.88
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local UNSEEN, POI_RING = "UI-QuestIcon-TurnIn-Normal", 32
local CROSS_TEXTURE, CROSS = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", 0.8
local ARMED_COLOR = {1, 0.25, 0.25}
local UNSEEN_FALLBACK_SIZE = 20
local unseenInfo = C_Texture.GetAtlasInfo(UNSEEN)
local UNSEEN_WIDTH, UNSEEN_HEIGHT = unseenInfo and unseenInfo.width or UNSEEN_FALLBACK_SIZE,
	unseenInfo and unseenInfo.height or UNSEEN_FALLBACK_SIZE

ns.roundMask = ROUND_MASK

-- CONSTRAINT: secure buttons hang on UIParent, never on a tracker frame, so protection cannot spread into the tracker.
function ns.newSecureButton(name)
	local button = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	button:RegisterForClicks("AnyUp", "AnyDown")
	return button
end

function ns.eachLiveUnit(visit, redraw)
	visit("target", redraw)
	visit("mouseover", redraw)
	for _, plate in ipairs(C_NamePlate.GetNamePlates()) do visit(plate:GetUnit(), redraw) end
end

-- CONSTRAINT: SetPortraitTexture needs the unit in sight and blanks until the engine has rendered it: draw on these
-- events only, never poll.
function ns.onUnitSighting(seen)
	ns.listen({
		PLAYER_TARGET_CHANGED = function() seen("target") end,
		UPDATE_MOUSEOVER_UNIT = function() seen("mouseover") end,
		NAME_PLATE_UNIT_ADDED = seen,
		UNIT_PORTRAIT_UPDATE = function(unit) seen(unit, true) end,
		PORTRAITS_UPDATED = function() ns.eachLiveUnit(seen, true) end,
	})
end

-- CONSTRAINT: one round portrait per unit name; a texture has one parent, so each set of circles keeps its own cache.
-- Past the limit the least recently seen portrait no circle shows is reused.
local Portraits = {}
Portraits.__index = Portraits

local shelf = CreateFrame("Frame", nil, UIParent)
shelf:Hide()

function ns.newPortraits(limit, unsnapped)
	return setmetatable({limit = limit, unsnapped = unsnapped, byName = {}, shelf = shelf}, Portraits)
end

function Portraits:get(name)
	return self.byName[name]
end

function Portraits:acquire(name)
	local portrait = self.byName[name]
	if portrait then return portrait, false end
	local count, oldest = 0, nil
	for _, other in pairs(self.byName) do
		count = count + 1
		local shown = other.button and other.button:IsShown()
		if not shown and (not oldest or other.seen < oldest.seen) then oldest = other end
	end
	if count >= self.limit and oldest then
		self.byName[oldest.unitName] = nil
		self:detach(oldest)
		portrait = oldest
	else
		portrait = self.shelf:CreateTexture(nil, "ARTWORK", nil, 1)
		portrait:SetMask(ROUND_MASK)
		if self.unsnapped then
			portrait:SetSnapToPixelGrid(false)
			portrait:SetTexelSnappingBias(0)
		end
	end
	portrait.unitName = name
	self.byName[name] = portrait
	return portrait, true
end

function Portraits:detach(portrait)
	local button = portrait.button
	if not button then return end
	portrait:SetParent(self.shelf)
	portrait.button, button.portrait = nil, nil
end

function Portraits:attach(button, portrait, parent)
	local current = button.portrait
	if current == portrait then return end
	if current then self:detach(current) end
	if not portrait then return end
	self:detach(portrait)
	portrait:SetParent(parent)
	portrait:SetAllPoints(button.icon)
	portrait.button, button.portrait = button, portrait
end

-- CONSTRAINT: `cooldownParent` must not be the protected button; the swipe is a sibling or the art frame's child.
function ns.buildCircleArt(button, host, cooldownParent, armTexture)
	local icon = host:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("CENTER")
	icon:SetMask(ROUND_MASK)
	button.icon = icon
	-- the creature's flat portrait until the unit is seen (Models.lua); made here, as a secure button takes no new
	-- texture in combat
	local face = host:CreateTexture(nil, "ARTWORK", nil, 1)
	face:SetAllPoints(icon)
	face:SetMask(ROUND_MASK)
	if host ~= button then
		face:SetSnapToPixelGrid(false)
		face:SetTexelSnappingBias(0)
	end
	face:Hide()
	button.face = face
	local mark = host:CreateTexture(nil, "ARTWORK", nil, 2)
	mark:SetPoint("CENTER")
	mark:SetAtlas(UNSEEN)
	button.mark = mark
	local cross = host:CreateTexture(nil, "OVERLAY", nil, 2)
	cross:SetPoint("CENTER")
	cross:SetTexture(CROSS_TEXTURE)
	cross:Hide()
	button.cross = cross
	local armGlow = host:CreateTexture(nil, "OVERLAY", nil, 1)
	armGlow:SetPoint("CENTER")
	if armTexture then armGlow:SetTexture(armTexture) else armGlow:SetAtlas(RING_GLOW) end
	armGlow:SetBlendMode("ADD")
	armGlow:SetVertexColor(unpack(ARMED_COLOR))
	armGlow:Hide()
	button.armGlow = armGlow
	local cooldown = CreateFrame("Cooldown", nil, cooldownParent, "CooldownFrameTemplate")
	cooldown:SetAllPoints(icon)
	cooldown:SetSwipeTexture(ROUND_MASK)
	cooldown:SetUseCircularEdge(true)
	cooldown:EnableMouse(false)
	button.cooldown = cooldown
end

-- 3.3.4, the Trail look: a dark disc, a coloured ring and a soft glow. CONSTRAINT as below: the ring, its pressed look
-- and the hover are the button's own state textures, so the engine draws them in combat too.
local TRAIL = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\"
local function buildTrailRing(button)
	button.trailDisc = button:CreateTexture(nil, "BACKGROUND", nil, -1)
	button.trailDisc:SetTexture(TRAIL .. "CircleHD")
	button.trailDisc:SetVertexColor(0.13, 0.11, 0.09, 1)
	button.trailGlow = button:CreateTexture(nil, "BACKGROUND", nil, -2)
	button.trailGlow:SetTexture(TRAIL .. "TrailGlow")
	button:SetNormalTexture(TRAIL .. "TrailRing")
	button:SetPushedTexture(TRAIL .. "TrailRing")
	button:SetHighlightTexture(TRAIL .. "CircleHD", "ADD")
	local rim = {button:GetNormalTexture(), button:GetPushedTexture(), button:GetHighlightTexture()}
	for _, texture in ipairs(rim) do
		texture:ClearAllPoints()
		texture:SetPoint("CENTER")
	end
	button.trailDisc:SetPoint("CENTER")
	button.trailGlow:SetPoint("CENTER")
	rim[2]:SetVertexColor(1, 1, 1, 1)
	rim[3]:SetVertexColor(1, 0.9, 0.6, 0.18)
	button.rim = rim
end
-- the ring says what a click does: gold uses, green or orange targets, red throws away or leaves
function ns.tintCircle(button, use)
	if not button.trailDisc then return end
	local C = ns.trail().C
	local c = C.gold
	if use.type == "destroy" or use.type == "abandon" then c = C.bad
	elseif use.type == "unit" then c = use.kind == "friendly" and C.good or C.done end
	button.rim[1]:SetVertexColor(c[1], c[2], c[3], 1)
	button.trailGlow:SetVertexColor(c[1], c[2], c[3], 0.8)
end

-- CONSTRAINT: ring on the button's own textures, so the engine draws press and hover in combat too.
function ns.buildButtonRing(button)
	if ns.trail and ns.trail() then return buildTrailRing(button) end
	button:SetNormalAtlas(RING)
	button:SetPushedAtlas(RING_PUSHED)
	button:SetHighlightAtlas(RING_GLOW, "ADD")
	local rim = {button:GetNormalTexture(), button:GetPushedTexture(), button:GetHighlightTexture()}
	for _, texture in ipairs(rim) do
		texture:ClearAllPoints()
		texture:SetPoint("CENTER")
	end
	-- CONSTRAINT: the POI disc is opaque and normal and pushed art default to ARTWORK, where they hide the icon.
	rim[1]:SetDrawLayer("BACKGROUND")
	rim[2]:SetDrawLayer("BACKGROUND")
	button.rim = rim
end

-- CONSTRAINT: the bare secure button has no ring textures, so button.art holds ring, pushed and glow.
function ns.buildArtRing(button)
	local art = button.art
	art.ring = art:CreateTexture(nil, "BACKGROUND")
	art.ring:SetAtlas(RING)
	art.pushed = art:CreateTexture(nil, "BACKGROUND", nil, 1)
	art.pushed:SetAtlas(RING_PUSHED)
	art.pushed:Hide()
	art.glow = art:CreateTexture(nil, "OVERLAY")
	art.glow:SetAtlas(RING_GLOW)
	art.glow:SetBlendMode("ADD")
	art.glow:Hide()
	button.rim = {art.ring, art.pushed, art.glow}
	for _, texture in ipairs(button.rim) do texture:SetPoint("CENTER") end
end

function ns.sizeUnseenMark(button, disc)
	local scale = disc * RING_SCALE / POI_RING
	button.mark:SetSize(UNSEEN_WIDTH * scale, UNSEEN_HEIGHT * scale)
end

function ns.sizeRing(button, disc)
	local ringSize = disc * RING_SCALE
	for _, texture in ipairs(button.rim) do texture:SetSize(ringSize, ringSize) end
	return ringSize
end

function ns.sizeCircle(button, disc)
	if button.trailDisc then
		for _, texture in ipairs(button.rim) do texture:SetSize(disc, disc) end
		button.trailDisc:SetSize(disc, disc)
		button.trailGlow:SetSize(disc * 1.5, disc * 1.5)
		button.armGlow:SetSize(disc * RING_SCALE, disc * RING_SCALE)
		local inside = disc * INNER
		button.icon:SetSize(inside, inside)
		button.cross:SetSize(inside * CROSS, inside * CROSS)
		ns.sizeUnseenMark(button, disc)
		return
	end
	local ringSize = ns.sizeRing(button, disc)
	button.armGlow:SetSize(ringSize, ringSize)
	local inner = disc * INNER
	button.icon:SetSize(inner, inner)
	button.cross:SetSize(inner * CROSS, inner * CROSS)
	ns.sizeUnseenMark(button, disc)
end

function ns.drawsIcon(use)
	return use.type ~= "unit" and use.type ~= "abandon"
end

-- the unseen mark: a unit circle with neither a portrait of its own nor its creature's (Models.lua)
function ns.setMark(button, use, portrait)
	local pictured = portrait ~= nil or button.faceDisplay ~= nil
	button.mark:SetShown(use ~= nil and (use.type == "abandon" or (use.type == "unit" and not pictured)))
end

function ns.paintArmed(button, armed)
	if not armed then button.armedAt = nil end
	button.armGlow:SetShown(armed)
	if armed then
		button.cross:SetVertexColor(unpack(ARMED_COLOR))
	else
		button.cross:SetVertexColor(1, 1, 1)
	end
end

function ns.hideCircle(button, companion)
	if not button:IsShown() then return false end
	button.cooldownStart, button.cooldownDuration = nil, nil
	-- CONSTRAINT: a circle that hides comes back not armed, also with the same use: a step that returns within the
	-- arming time must not find the second click waiting.
	ns.paintArmed(button, false)
	ns.releaseOwnTooltip(button)
	button:Hide()
	companion:Hide()
	return true
end
