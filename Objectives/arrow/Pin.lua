-- The waypoint arrow in the Trail look: a round pin with what the step uses in it, a ring that fills as you come closer,
-- a gold point outside it that turns to where you must go, and beside it the yards, the time to go, what to do there and
-- the steps before and after this one.
--   far       the ring is nearly empty; it is full where you must be (from the furthest you were from this target)
--   near      (NEAR yards) the ring glows
--   arrived   (HERE yards) "Here", a check and the gold burst (Animations.lua "arrive")
--   a timer   RestedXP's step timer: its time in the pin, a gold ring that runs down; "Wait" when there is no target
-- PERFORMANCE: the tick runs on every frame. It turns the point, and compares RestedXP's whole yards with the ones drawn:
-- a text is made only when they changed, and the step's words only after a step or target change.
local ADDON, root = ...; local ns = root.objectives

local arrow = ns.arrow
if not arrow then return end

local RXP = ns.rxp
local af = RXP.arrowFrame
local moons = arrow.moons
local GOLD_TEXT, WINDOW_BACK = arrow.GOLD_TEXT, arrow.WINDOW_BACK

local TEXTURES = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local TIP, SHAPE, CHECK = TEXTURES .. "ArrowTip", TEXTURES .. "ArrowShape", TEXTURES .. "TrailCheck"
local SOFT_DISC = "Interface\\AddOns\\RXPGuides\\Textures\\blur_mask"

-- sizes, as shares of the pin
local TIP_SIZE, WINDOW, SHADOW, HALO, MARK, BADGE = 140 / 89.5, 0.84, 1.3, 1.6, 0.8, 0.4 -- (TIP_SIZE: tests/make_worldhelpers.py)
local SHADOW_DROP = 0.03
local HALO_COLOR = {1, 0.88, 0.54}
local EMPTY, FILLED, TIMED = {0.24, 0.25, 0.27}, {1, 0.616, 0.27}, {0.957, 0.776, 0.329}
local SHADOW_ALPHA, HALO_ALPHA, HIGHLIGHT_ALPHA, PIN_ALPHA = 0.45, 0.35, 0.35, 0.96
local LOGO, LOGO_FILL = "rxp_logo-64", 1.0
local COVER_INSET = 0.04
local PIN_ART_LEVEL, RING_LEVEL, CLOCK_LEVEL, CLOCK_RING_LEVEL, TOP_LEVEL = 5, 6, 7, 8, 9

local NEAR, HERE, LEFT_HERE = 25, 8, 12 -- yards; "Here" stays until LEFT_HERE
local FAR = 100 -- yards: a ring never fills over less than this
local SETTLE = 0.15 -- seconds: RestedXP's yards are still the last target's on the first frame of a new one
local TEXT_SIDE, LINE_GAP, TRAIL_GAP, MOON_CLEAR = 0.27, 1, 6, 2
local WHAT_WIDTH = 220 -- what to do: longer text goes on a second line
local BIG = 0.42 -- the yards' letters, as a share of the pin
local AROUND = 2 -- steps before and after this one on the trail

local CLOCK_TEXT, CLOCK_FIT = 0.4, 0.88
local MINUTE, HOUR = 60, 3600

local cover, coverTip
local tag = {}
local look = {}

-- CONSTRAINT: the tooltip owner cannot tell hover: a pin with no use and no timer has no owner.
local function hovering()
	return cover.hovered and cover:IsMouseOver()
end

local function refreshTip()
	if hovering() then
		ns.hideTooltip()
		coverTip()
	end
end

-- with no target there is no point: only the round pin
local function dressShape(plain)
	local art, size = cover.art, cover.size or 1
	art.tip:SetShown(not plain)
	local texture = plain and arrow.RING or SHAPE
	local width = plain and size or size * TIP_SIZE
	for _, region in ipairs({art.highlight, cover.armGlow}) do
		region:SetTexture(texture)
		region:SetSize(width, width)
	end
end

local function syncPin()
	local art = cover.art
	-- Waypoint arrow > Arrow colour: the point (and RestedXP's own chevron) in that colour; none = gold
	local custom = type(ns.db.arrowColor) == "table" and ns.db.arrowColor or nil
	-- compared as numbers (no string built on every frame)
	local r, g, b = custom and custom[1], custom and custom[2], custom and custom[3]
	if not look.ready or r ~= look.r or g ~= look.g or b ~= look.b then
		look.ready, look.r, look.g, look.b = true, r, g, b
		art.tip:SetDesaturated(custom ~= nil)
		art.tip:SetVertexColor(r or 1, g or 1, b or 1)
		if af.texture then af.texture:SetVertexColor(r or 1, g or 1, b or 1) end
	end
	-- and its opacity (the pin and RestedXP's arrow frame, text included)
	local alpha = math.min(math.max(tonumber(ns.db.arrowAlpha) or 1, 0.1), 1)
	if cover.look ~= alpha then
		cover.look = alpha
		cover:SetAlpha(alpha)
		art:SetAlpha(alpha)
	end
	if af.GetAlpha and af:GetAlpha() ~= alpha then af:SetAlpha(alpha) end
	local theme = RXP.activeTheme
	local path = theme and theme.texturePath
	if path ~= look.logoPath then
		look.logoPath = path
		art.logo:SetTexture(ns.texture(LOGO))
	end
	local plain = not arrow.points()
	if plain ~= cover.plain then
		cover.plain = plain
		dressShape(plain)
	end
	local rotation = plain and 0 or af.orientation
	if rotation ~= cover.rotation then
		cover.rotation = rotation
		for _, texture in ipairs(art.nose) do texture:SetRotation(rotation) end
	end
end

-- the settings window changed the arrow's colour or opacity
function ns.applyArrowLook()
	look.ready = nil
	if cover and cover.art then pcall(syncPin) end
end

local function alphaTo(region, alpha)
	if region:GetAlpha() ~= alpha then region:SetAlpha(alpha) end
end

-- CONSTRAINT: RestedXP's chevron and text are hidden by a region's alpha (allowed in combat), never by Hide: DrawArrow
-- keeps writing them.
function arrow.shroud(dimmed)
	local alpha = (cover:IsShown() and not dimmed) and 0 or 1
	alphaTo(af.texture, alpha)
	alphaTo(af.text, alpha)
end

---------------------------------------------------------------------------------------------------------------------
-- The ring
---------------------------------------------------------------------------------------------------------------------
-- The toolkit loads after this file: its parts are made the first time the pin is placed.
local function buildTrail()
	local art = cover.art
	local T = not art.arc and arrow.trail()
	if not T then return end
	art.arc = T.arc(art, cover.size)
	art.arc:SetPoint("CENTER")
	art.empty:Hide() -- (the toolkit's ring has its own)
	tag.row = T.row(tag.box)
	tag.row:Hide()
end

local function syncRing()
	local art = cover.art
	local timed = art.clock:IsShown()
	if art.arc then art.arc:Set(timed and 0 or tag.share or 0, FILLED) end
	art.near:SetShown(not timed and tag.near == true)
	-- what the button uses stays in sight: the check is small then
	local here = not timed and tag.here == true
	art.check:SetShown(here)
	if here then
		local small = cover.use ~= nil
		local size = cover.size * (small and BADGE or WINDOW)
		art.check:SetSize(size, size)
		art.check:ClearAllPoints()
		if small then art.check:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", size * 0.2, -size * 0.1)
		else art.check:SetPoint("CENTER", art, "CENTER") end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The text beside the pin
---------------------------------------------------------------------------------------------------------------------
local function setLine(line, text)
	if line.shownText == text then return false end
	line.shownText = text
	line:SetText(text)
	return true
end

-- the walk at your speed now, or at your running speed while you stand
local function timeToGo(yards)
	if type(GetUnitSpeed) ~= "function" then return "" end
	local ok, now, run = pcall(GetUnitSpeed, "player")
	if not ok or ns.isSecret(now) or ns.isSecret(run) then return "" end
	local speed = type(now) == "number" and now > 0.5 and now or type(run) == "number" and run > 0.5 and run or 7
	local seconds = math.floor(yards / speed + 0.5)
	if seconds >= HOUR then
		return string.format("%d:%02d:%02d to go", math.floor(seconds / HOUR), math.floor(seconds / MINUTE) % MINUTE, seconds % MINUTE)
	end
	return string.format("%d:%02d to go", math.floor(seconds / MINUTE), seconds % MINUTE)
end

-- RestedXP's own title of the target (above its yards), else what the step wants now
local function whatToDo(element)
	if type(element) ~= "table" then return "" end
	if element.title then
		local title = (af.text:GetText() or ""):match("^(.*)\n[^\n]*$")
		if title and title ~= "" then return title end
	end
	if type(element.step) == "table" and ns.summarizeStep then
		local ok, title = pcall(ns.summarizeStep, element.step)
		if ok and type(title) == "string" then return title end
	end
	return ""
end

local function setTrail(step)
	local row = tag.row
	if not row then return end
	local guide = RXP.currentGuide
	local steps = type(guide) == "table" and guide.steps
	local index = type(step) == "table" and step.index
	local list, key = {}, ""
	if type(steps) == "table" and type(index) == "number" and steps[index] == step then
		for i = math.max(index - AROUND, 1), math.min(index + AROUND, #steps) do
			local other = steps[i]
			-- (a step before this one can still be open: RestedXP's sticky steps)
			local open = i > index or (other.active and not other.completed)
			local kind = i == index and "next" or open and "todo" or "done"
			list[#list + 1] = {state = kind, text = tostring(i)}
			key = key .. i .. kind
		end
	end
	local size = Clamp(cover.size * 0.34, 18, 30)
	key = key .. size
	if key == row.shownKey then return end
	row.shownKey = key
	row:SetShown(#list > 1)
	if #list < 2 then return end
	local big = size * 1.35
	row:Set(list, big + (#list - 1) * size * 1.6, {size = size, nextSize = big})
	local font = GameFontNormal:GetFont()
	for i, stop in ipairs(list) do
		local width = stop.state == "next" and big or size
		row.nodes[i].text:SetFont(font, math.max(math.floor(width * (#stop.text > 2 and 0.4 or 0.52)), 7), "")
	end
end

local function syncFonts()
	local font, sourceSize = af.text:GetFont()
	font = font or GameFontNormal:GetFont()
	local small = math.max(10, arrow.fontSize((sourceSize or 9) + 2))
	local big = math.max(small * 2, arrow.fontSize(cover.size * BIG))
	if font == tag.font and small == tag.small and big == tag.big then return end
	tag.font, tag.small, tag.big = font, small, big
	arrow.setFont(tag.yards, font, big)
	arrow.setFont(tag.unit, font, big * 0.5)
	arrow.setFont(tag.time, font, small)
	arrow.setFont(tag.what, font, small)
	tag.ready = nil
end

local function textHeight(line)
	return line.shownText ~= "" and line.shownText ~= nil and (line:GetStringHeight() or 0) or 0
end

-- The block stands right of the pin, left of it where the screen ends, and clear of the small circles.
local function layoutTag()
	tag.ready = true
	local box, size = tag.box, cover.size
	tag.what:SetWidth(0)
	if (tag.what:GetStringWidth() or 0) > WHAT_WIDTH then tag.what:SetWidth(WHAT_WIDTH) end
	local width, height, last = 60, tag.big, tag.yards
	tag.yards:ClearAllPoints()
	tag.yards:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
	for _, line in ipairs({tag.time, tag.what}) do
		local tall = textHeight(line)
		line:ClearAllPoints()
		if tall > 0 then
			line:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -height - LINE_GAP)
			height = height + LINE_GAP + tall
			width = math.max(width, line:GetStringWidth() or 0)
		end
	end
	if tag.row and tag.row:IsShown() then
		tag.row:ClearAllPoints()
		tag.row:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -height - TRAIL_GAP)
		height = height + TRAIL_GAP + tag.row:GetHeight()
		width = math.max(width, tag.row:GetWidth())
	end
	box:SetSize(width, height)
	local start = size * (0.5 + TEXT_SIDE)
	local x, y = cover.placedX or 0, cover.placedY or 0
	-- (at the top or bottom of the screen the block moves up or down to stay on it)
	local top = UIParent:GetHeight()
	local shift = top > height and Clamp(y, height / 2, top - height / 2) - y or 0
	local side = x + start + width <= UIParent:GetWidth() and 1 or -1
	for index = 1, moons.visible do
		local moon = moons[index]
		local offsetX, offsetY = (moon.x - x) * side, moon.y - y
		if offsetX > 0 and math.abs(offsetY) < height / 2 + moons.ring then
			start = math.max(start, offsetX + moons.ring + MOON_CLEAR)
		end
	end
	box:ClearAllPoints()
	box:SetPoint(side > 0 and "LEFT" or "RIGHT", cover.art, "CENTER", start * side, shift)
end

function arrow.textChanged()
	tag.stale = true
end

-- CONSTRAINT: RestedXP's distance has no hook: it is compared on every frame, nothing else is done while it stands.
local function syncTag()
	syncFonts()
	local now = GetTime()
	local element = af.element
	if element ~= tag.element then
		tag.element, tag.since, tag.from, tag.yardsDrawn = element, now, nil, nil
		tag.here, tag.stale = nil, true
	end
	local settled = now - tag.since >= SETTLE
	local timer = cover.art.clock.label
	local yards = arrow.points() and tonumber(af.distance) or nil
	if (yards ~= nil) ~= tag.hadYards then tag.hadYards, tag.stale = yards ~= nil, true end
	if tag.stale and settled then
		tag.stale = nil
		setTrail(yards and element and element.step or nil)
		tag.words = yards and whatToDo(element) or ""
		tag.yardsDrawn, tag.ready = nil, nil
	end
	local drawn = yards or timer or false
	if settled and drawn ~= tag.yardsDrawn then
		tag.yardsDrawn = drawn
		local arrived = false
		if yards then
			tag.from = math.max(tag.from or FAR, yards)
			local here = yards <= (tag.here and LEFT_HERE or HERE)
			arrived = here and tag.here == false -- (you walked there: a target that starts at your feet has no burst)
			tag.here, tag.near = here, yards <= NEAR
			tag.share = here and 1 or 1 - yards / tag.from
			setLine(tag.yards, here and "Here" or tostring(yards))
			setLine(tag.unit, here and "" or "yds")
			if setLine(tag.time, here and "" or timeToGo(yards)) and here ~= tag.timeHidden then
				tag.timeHidden, tag.ready = here, nil
			end
			if setLine(tag.what, tag.words or "") then tag.ready = nil end
		else
			tag.here, tag.near, tag.share, tag.timeHidden = nil, nil, nil, nil
			setLine(tag.yards, timer and "Wait" or "")
			setLine(tag.unit, "")
			setLine(tag.time, "")
			setLine(tag.what, timer or "")
			if tag.row then tag.row:Hide(); tag.row.shownKey = nil end
			tag.ready = nil
		end
		tag.box:SetShown(drawn ~= false)
		syncRing()
		if arrived then
			local api = root.tracker and root.tracker.api
			if api and api.animArrive then pcall(api.animArrive, cover.art, cover.art, cover.size * 0.6) end
		end
	end
	if not tag.ready then layoutTag() end
end

local function clockText(seconds)
	if seconds >= HOUR then
		return string.format("%d:%02d:%02d", math.floor(seconds / HOUR), math.floor(seconds / MINUTE) % MINUTE,
			seconds % MINUTE)
	elseif seconds >= MINUTE then
		return string.format("%d:%02d", math.floor(seconds / MINUTE), seconds % MINUTE)
	end
	return tostring(seconds)
end

local function fitClock(text)
	local clock = cover.art.clock
	local window = cover.size * WINDOW
	local font = GameFontNormal:GetFont()
	local size = arrow.setFont(clock.text, font, window * CLOCK_TEXT)
	clock.text:SetText(text)
	while size > arrow.FONT_MIN and clock.text:GetStringWidth() > window * CLOCK_FIT do
		size = arrow.setFont(clock.text, font, size - 1)
		clock.text:SetText(text)
	end
end

-- CONSTRAINT: SetCooldown runs only when the timer's start or end changes; the same one again restarts the swipe.
function arrow.syncTimer()
	local clock = cover.art.clock
	local label, start, expires = ns.activeTimer()
	if not expires then
		if clock:IsShown() then
			clock:Hide()
			clock.ring:Clear()
			clock.label, clock.start, clock.expires, clock.seconds, clock.time = nil, nil, nil, nil, nil
			arrow.textChanged()
			syncRing()
			refreshTip()
		end
		return
	end
	if not clock:IsShown() then
		clock:Show()
		syncRing()
	end
	if label ~= clock.label then
		clock.label = label
		arrow.textChanged()
		refreshTip()
	end
	if start ~= clock.start or expires ~= clock.expires then
		clock.start, clock.expires = start, expires
		clock.ring:SetCooldown(start, expires - start)
	end
	local seconds = math.ceil(expires - GetTime())
	if seconds ~= clock.seconds then
		clock.seconds = seconds
		local text = clockText(seconds)
		if clock.time and #text == #clock.time then clock.text:SetText(text) else fitClock(text) end
		clock.time = text
	end
end

function arrow.pinTick()
	if not cover:IsShown() then return end
	syncPin()
	syncTag()
	arrow.syncTimer()
end

local function buildClock(art)
	local clock = CreateFrame("Frame", nil, art)
	clock:EnableMouse(false)
	clock:SetPoint("CENTER")
	local back = clock:CreateTexture(nil, "BACKGROUND")
	back:SetTexture(arrow.DISC)
	back:SetVertexColor(unpack(WINDOW_BACK))
	back:SetAllPoints()
	clock.text = clock:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
	clock.text:SetFontObject("GameFontNormal")
	clock.text:SetTextColor(unpack(GOLD_TEXT))
	clock.text:SetPoint("CENTER")
	clock.ring = CreateFrame("Cooldown", nil, clock, "CooldownFrameTemplate")
	-- CONSTRAINT: CooldownFrameTemplate anchors TOPLEFT and BOTTOMRIGHT to the parent, overriding SetSize.
	clock.ring:ClearAllPoints()
	clock.ring:SetPoint("CENTER")
	clock.ring:SetSwipeTexture(arrow.RING)
	clock.ring:SetSwipeColor(TIMED[1], TIMED[2], TIMED[3], 1)
	clock.ring:SetDrawEdge(false)
	clock.ring:SetDrawBling(false)
	clock.ring:SetHideCountdownNumbers(true)
	clock.ring:EnableMouse(false)
	clock.ring.noCooldownCount = true
	clock:Hide()
	return clock
end

function coverTip()
	local label = cover.art.clock.label
	local timed = label ~= nil and label ~= ""
	local tooltip = timed and ns.getTooltip()
	if cover.use then
		ns.buttonEnter(cover)
	elseif timed then
		tooltip:SetOwner(cover, "ANCHOR_RIGHT")
	end
	if timed then
		if cover.use then tooltip:AddLine(" ") end
		tooltip:AddLine(label)
		tooltip:Show()
	end
end

local function coverEnter()
	cover.hovered = true
	if cover.use then
		cover.art.highlight:Show()
		cover.art.halo:Show()
	end
	coverTip()
end

local function coverLeave()
	cover.hovered = false
	cover.art.highlight:Hide()
	cover.art.halo:Hide()
	ns.releaseOwnTooltip(cover)
end

local function buildTag(art)
	local box = CreateFrame("Frame", nil, art)
	box:EnableMouse(false)
	box:SetSize(1, 1)
	box:Hide()
	tag.box = box
	tag.since = 0
	local function line(r, g, b)
		local text = box:CreateFontString(nil, "OVERLAY", "ForeverTrackerPlusFirstFont")
		text:SetFontObject("GameFontNormal")
		text:SetJustifyH("LEFT")
		text:SetShadowOffset(1, -1)
		text:SetShadowColor(0, 0, 0, 0.6)
		text:SetTextColor(r, g, b)
		return text
	end
	tag.yards = line(TIMED[1], TIMED[2], TIMED[3])
	tag.unit = line(TIMED[1], TIMED[2], TIMED[3])
	tag.unit:SetPoint("BOTTOMLEFT", tag.yards, "BOTTOMRIGHT", 3, 2)
	tag.time = line(0.949, 0.902, 0.784)
	tag.what = line(0.8, 0.8, 0.8)
	for _, text in ipairs({tag.yards, tag.unit, tag.time}) do text:SetWordWrap(false) end
end

local function centeredTexture(art, texture, layer, level)
	local region = art:CreateTexture(nil, layer, nil, level)
	region:SetTexture(texture)
	region:SetPoint("CENTER")
	return region
end

local function buildCover()
	cover = arrow.newButton(SHAPE)
	local art = cover.art
	art.shadow = art:CreateTexture(nil, "BACKGROUND")
	art.shadow:SetTexture(SOFT_DISC)
	art.shadow:SetVertexColor(0, 0, 0)
	art.shadow:SetAlpha(SHADOW_ALPHA)
	art.halo = centeredTexture(art, SOFT_DISC, "BACKGROUND", 1)
	art.halo:SetBlendMode("ADD")
	art.halo:SetVertexColor(unpack(HALO_COLOR))
	art.halo:SetAlpha(HALO_ALPHA)
	art.halo:Hide()
	art.near = centeredTexture(art, arrow.GLOW, "BACKGROUND", 2)
	art.near:SetVertexColor(unpack(FILLED))
	art.near:Hide()
	art.tip = centeredTexture(art, TIP, "BORDER")
	art.back = centeredTexture(art, arrow.DISC, "BORDER", 1)
	art.back:SetVertexColor(unpack(WINDOW_BACK))
	art.back:SetAlpha(PIN_ALPHA)
	art.empty = centeredTexture(art, arrow.RING, "OVERLAY")
	art.empty:SetVertexColor(unpack(EMPTY))
	art.highlight = centeredTexture(art, SHAPE, "OVERLAY", 1)
	art.highlight:SetBlendMode("ADD")
	art.highlight:SetAlpha(HIGHLIGHT_ALPHA)
	art.highlight:Hide()
	art.nose = {art.tip, art.highlight, cover.armGlow}
	buildTag(art)
	art.top = CreateFrame("Frame", nil, art) -- (above the ring)
	art.top:EnableMouse(false)
	art.top:SetAllPoints(art)
	art.check = art.top:CreateTexture(nil, "OVERLAY")
	art.check:SetTexture(CHECK)
	art.check:Hide()
	art.logo = art:CreateTexture(nil, "ARTWORK")
	art.logo:SetMask(ns.roundMask)
	art.logo:SetPoint("CENTER")
	art.logo:Hide()
	art.clock = buildClock(art)
	cover:SetScript("OnEnter", coverEnter)
	cover:SetScript("OnLeave", coverLeave)
	cover:HookScript("OnClick", ns.confirmClick)
	syncPin()
end

local function sizeCover(size)
	if cover.size == size then return end
	cover.size = size
	cover:SetSize(size, size)
	local inset = size * COVER_INSET
	cover:SetHitRectInsets(inset, inset, inset, inset)
	local art = cover.art
	art:SetSize(size, size)
	art.shadow:SetPoint("CENTER", 0, -size * SHADOW_DROP)
	art.shadow:SetSize(size * SHADOW, size * SHADOW)
	art.halo:SetSize(size * HALO, size * HALO)
	art.near:SetSize(size * 1.5, size * 1.5)
	art.tip:SetSize(size * TIP_SIZE, size * TIP_SIZE)
	art.back:SetSize(size * 0.98, size * 0.98)
	art.empty:SetSize(size, size)
	if art.arc then art.arc:SetSize(size, size) end
	dressShape(cover.plain)
	local window = size * WINDOW
	cover.icon:SetSize(window, window)
	cover.cross:SetSize(window * MARK, window * MARK)
	ns.sizeUnseenMark(cover, window)
	art.logo:SetSize(window * LOGO_FILL, window * LOGO_FILL)
	art.clock:SetSize(window, window)
	art.clock.ring:SetSize(size, size)
	art.clock.seconds, art.clock.time = nil, nil
	arrow.textChanged()
end

-- CONSTRAINT: unsuffixed attributes answer every button and the right one is the lock's, so the cover keeps them as
-- "*<key>1", which answers the left button with or without a modifier.
local LEFT_BUTTON_KEYS = {}
for index, key in ipairs(ns.useAttributes) do LEFT_BUTTON_KEYS[index] = "*" .. key .. "1" end

function arrow.setCover(use)
	if use then ns.setAction(cover, use) else ns.clearAction(cover) end
	for index, key in ipairs(ns.useAttributes) do
		cover:SetAttribute(LEFT_BUTTON_KEYS[index], cover:GetAttribute(key))
		cover:SetAttribute(key, nil)
	end
	arrow.setArt(cover, use)
	local art = cover.art
	art.logo:SetShown(use == nil)
	syncRing()
	if hovering() then
		art.highlight:SetShown(use ~= nil)
		art.halo:SetShown(use ~= nil)
		if not ns.tooltipOwnedBy(cover) then coverTip() end
	end
end

-- CONSTRAINT: the pin's art stands above the moons' (their buttons answer the clicks above its button): the nose is
-- never behind one.
function arrow.placeCover(x, y, size, strata, level)
	cover:ClearAllPoints()
	cover:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
	sizeCover(size)
	buildTrail()
	cover.placedX, cover.placedY, tag.ready = x, y, nil
	arrow.showButton(cover, strata, level, level + PIN_ART_LEVEL)
	local clock = cover.art.clock
	clock:SetFrameLevel(level + CLOCK_LEVEL)
	clock.ring:SetFrameLevel(level + CLOCK_RING_LEVEL)
	if cover.art.arc then cover.art.arc:SetFrameLevel(level + RING_LEVEL) end
	tag.box:SetFrameLevel(level + RING_LEVEL)
	cover.art.top:SetFrameLevel(level + TOP_LEVEL)
end

buildCover()
arrow.cover = cover
