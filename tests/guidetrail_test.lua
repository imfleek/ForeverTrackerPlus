-- 3.3.4, the Trail look: the guide as one trail, with the toolkit (Tracker/Trail.lua) loaded. Real Trail, SkipBox,
-- Summary, Rows and Header on fake frames that know where they are (guide_frames.lua): what stands where, what must not
-- overlap, the room the step buttons keep in combat, and the "Why did guide skip?" window.
-- texlua guidetrail_test.lua .. [folder]   with a folder: also writes the pictures as HTML there
local dir, out = arg[1], arg[2]
local G = assert(loadfile("guide_frames.lua"))().start()
local pass = true
local function check(label, cond) print((cond and "ok   " or "FAIL ") .. label); pass = pass and (cond and true or false) end
local function up(fn, want)
	for i = 1, 250 do
		local n, v = debug.getupvalue(fn, i)
		if not n then return end
		if n == want then return v end
	end
end

local ADDON = "ForeverTrackerPlus"
local db = { theme = "forever", enabled = true, upcomingShown = 3 }
local steps = {}
for i = 1, 132 do steps[i] = { index = i, elements = { { text = "Step number " .. i, tag = "goto" } } } end
steps[71].elements = { { text = "Turn in the letter to Grimand Elmore.", tag = "turnin" } }
steps[72].level, steps[73].level = nil, nil
steps[72].elements = { { text = "Kill boars", tooltipText = "Step skipped: x", skip = true } }
steps[73].elements = { { text = "Kill more boars", tooltipText = "Step skipped: x", skip = true } }
steps[70].sticky, steps[70].active = true, true
steps[75].elements = { { text = "Fly to Ironforge", tag = "fly", zone = 1453, x = 66, y = 62 } }
steps[76].elements = { { text = "Use your Hearthstone", tag = "hs" } }
steps[77].elements = { { text = "Accept The Fargodeep Mine from Marshal Dughan in front of the town hall", tag = "accept", zone = 1429, x = 42.1, y = 65.9 } }
local progress = 74
local RXP = { currentGuide = { name = "30-32 Hillsbrad", steps = steps }, guides = {}, GetGuideProgress = function() return progress end,
	SetStep = function(n) progress = n end, UpdateStepCompletion = function() end, LoadGuide = function() end,
	v2 = {}, settings = { profile = { guideFontSize = 12 } } }
_G.C_Map = { GetMapInfo = function(id) return { name = id == 1429 and "Elwynn Forest" or "Stormwind City" } end }

local use = function(id) return { type = "item", id = id } end
local uses = { use(1) }
local entries
local function build()
	entries = {
		{ number = "70", active = true, lines = { { text = "Collect Linen Cloth: 4/10", element = {} } } },
		{ number = "74", active = true, lines = {
			{ text = "Talk to Marshal Dughan", element = {}, done = true },
			{ text = "Use the Rune of Opening on the sealed door", element = {}, uses = uses },
			{ text = "Wolf slain: 3/8", element = {} },
			{ text = "The wolves are north of the road.", element = {}, note = true } } },
		{ number = "75", active = false, lines = { { text = "Fly to Ironforge", element = {} } } },
		{ number = "76", active = false, lines = { { text = "Use your Hearthstone", element = {} } } },
		{ number = "77", active = false, lines = { { text = "Accept The Fargodeep Mine from Marshal Dughan in front of the town hall", element = {} } } },
		{ number = "78", active = false, lines = { { text = "Step number 78", element = {} } } },
	}
	return entries
end
build()
local view, said, relayouts = { rows = {}, shown = 0 }, 0, 0
local snapshot = { title = "Alliance 20-45", subtitle = "30-32 Hillsbrad", progress = 74, total = 132 }
local nextGuide = "32-34 Stranglethorn"
local ns = { rxp = RXP, db = db, view = view, say = function() said = said + 1 end, releaseTooltip = function() end,
	forever = function() return true end, relayout = function() relayouts = relayouts + 1 end, invalidate = function() end,
	drawn = function() return snapshot end, isSecret = function() return false end, inQuestLog = function() return false end,
	L = function(t) return t end, texture = function() return 134400 end, playerClass = function() return "MAGE" end,
	guideFontSize = function() return 12 end, rxpProfile = function() return RXP.settings.profile end, rxpRelease = function() return "" end,
	guard = pcall, textStyle = function() return "f", { 1, 1, 1 } end, hideTooltip = function() end,
	getTooltip = function() return GameTooltip end, toggleHidden = function() end, windowsTooltip = function() return "" end,
	refresh = function() end, playClick = function() end,
	hookRxp = function(t, n, f) if type(t) == "table" and type(t[n]) == "function" then hooksecurefunc(t, n, f) end end }
local main = G.new("Frame", G.screen)
main.Text, main.MinimizeButton = main:CreateFontString(), G.new("Button", main)
local C = setmetatable({}, { __index = function(_, k)
	return k:find("indow") and { 0.07, 0.07, 0.08 } or k:find("anel") and { 0.055, 0.059, 0.071 } or k:find("dge") and { 0.3, 0.27, 0.2 }
		or { 0.86, 0.83, 0.77 } end })
local kit = { C = C, create = function(kind, _, parent) return G.new(kind, parent), true end,
	solid = function(f, layer, c, a, sub) local t = f:CreateTexture(nil, layer, nil, sub); t:SetColorTexture(c[1], c[2], c[3], a or 1) return t end,
	gradient = function(t) t:SetColorTexture(0.12, 0.11, 0.1) end, border = function() end,
	makeButton = function(p, label, w, f) local b = G.new("Button", p); b:SetSize(w, 22); b.label = label; b.scripts.OnClick = f
		local t = b:CreateFontString(nil, "OVERLAY"); t:SetPoint("CENTER"); t:SetText(label) return b end }
local root = { objectives = ns, scrollSkin = { bar = function() end },
	tracker = { db = {}, api = { themeKit = kit, ownMainHeader = function() return { frame = main, Text = main.Text, MinimizeButton = main.MinimizeButton } end } } }
for _, file in ipairs({ "Tracker/Trail", "Objectives/rxp/Summary", "Objectives/features/WhyWindow", "Objectives/tracker/SkipBox",
	"Objectives/tracker/Rows", "Objectives/tracker/Header" }) do
	assert(loadfile(dir .. "/" .. file .. ".lua"))(ADDON, root)
end
ns.nextGuideName = function() return nextGuide end
local T = root.tracker.api.trail
local factor = 1
ns.circleFactor = function() return factor end

local width = 250
local module = G.module(width)
ns.attachRows(module, function() return entries end)
ns.buildHeaders(module)
local function draw(room)
	ns.updateHeaders(snapshot)
	module:draw(room)
end
draw()
local rows = view.rows

---------------------------------------------------------------------------------------------------------------------
check("5 steps drawn", view.shown == 5)
check("the step you are on first, the open one under it", rows[1].HeaderText.text == "Step 74" and rows[2].HeaderText.text == "Step 70 stays open")
check("steps ahead have no heading, their number is on the trail", rows[3].HeaderText.text == "" and rows[3].Stop.text.text == "75")
check("the current stop is the biggest and glows", rows[1].Stop:GetWidth() > rows[2].Stop:GetWidth() and rows[1].Stop.glow:IsShown()
	and not rows[2].Stop.glow:IsShown())
local function middle(f) local l, _, r = G.rect(f); return (l + r) / 2 end
local head = up(up(module.LayoutContents, "placeHead"), "head")
check("the stops are on one line", math.abs(middle(rows[1].Stop) - middle(rows[3].Stop)) < 0.1
	and math.abs(middle(rows[1].Stop) - middle(head.done)) < 0.1)
check("the open step hangs beside it", middle(rows[2].Stop) > middle(rows[1].Stop) + 10 and rows[2].Branch:IsShown())
check("only the current step has a card", rows[1].Card:IsShown() and not rawget(rows[2], "Card") and not rawget(rows[3], "Card"))
check("behind you: the last step you did, in its words", head.done:IsShown() and head.doneText.text == "Turn in the letter to Grimand Elmore")
check("and the two that were passed", head.passedText.text == "2 steps passed" and head.why:IsShown())
local opened = 0
local show = ns.printMoves
ns.printMoves = function() opened = opened + 1 end
head.why.scripts.OnClick(head.why)
check("Why? opens the window", opened == 1)
ns.printMoves = show

local function texts(row)
	local list = { row.HeaderText }
	for _, line in ipairs(row.usedLines) do list[#list + 1] = line.Text end
	if rawget(row, "Place") and row.Place:IsShown() then list[#list + 1] = row.Place end
	return list
end
local function clean(label)
	local all, bad = {}, nil
	local function add(name, f) if f and f:IsVisible() and (f.kind ~= "FontString" or G.plain(f.text) ~= "") then all[#all + 1] = { name, f } end end
	local strip = up(ns.placeStepStrip, "strip")
	add("number", strip.number) add("of", strip.of) add("next", strip.next) add("bar", strip.bar)
	add("done", head.done) add("done text", head.doneText) add("passed", head.passedText) add("why", head.why)
	for i = 1, view.shown do
		local row = view.rows[i]
		for k, fs in ipairs(texts(row)) do add("row " .. i .. " text " .. k, fs) end
		for _, key in ipairs({ "Stop", "Done", "Info", "Picture" }) do add("row " .. i .. " " .. key, rawget(row, key)) end
		for k, line in ipairs(row.usedLines) do
			add("row " .. i .. " mark " .. k, rawget(line, "Mark"))
			add("row " .. i .. " circles " .. k, line.Slots)
		end
	end
	local header = module.Header
	for _, name in ipairs({ "browseButton", "helpButton", "prevButton", "restartButton", "nextButton", "journal" }) do
		add(name, up(up(up(up(ns.updateHeaders, "updateModuleHeader"), "showForeverHeader"), "placeJournal"), name)
			or up(up(up(ns.updateHeaders, "updateModuleHeader"), "showForeverHeader"), name))
	end
	add("name", header.Text) add("fold", header.MinimizeButton)
	local upcoming = up(module.LayoutContents, "upcoming")
	if upcoming and upcoming:IsShown() then add("upcoming", upcoming.Text) add("upcoming fold", upcoming.MinimizeButton) end
	for i = 1, #all do
		local l, _, r = G.ink(all[i][2])
		if r > width + 0.5 or l < -0.5 then bad = (bad or "") .. " [" .. all[i][1] .. " leaves the tracker]" end
		for j = i + 1, #all do
			if G.overlap(all[i][2], all[j][2]) then bad = (bad or "") .. " [" .. all[i][1] .. " / " .. all[j][1] .. "]" end
		end
	end
	check("nothing overlaps or leaves the tracker: " .. label .. (bad or ""), not bad)
end
clean("250 px")
if out then G.dump(out .. "/guide250.html", 270, 620) end

-- marks
local lines = rows[1].usedLines
check("a done objective has a tick, an open one a box, a note none", lines[1].Mark.ftpSign == "tick" and lines[2].Mark.ftpSign == "box"
	and not rawget(lines[4], "Mark"))
do -- (the game measures a text it has not laid out yet as 0; a texture of size 0 is drawn at its file's full size)
	local dashes = {}
	for i = 1, view.shown do
		for _, line in ipairs(view.rows[i].usedLines) do dashes[#dashes + 1] = line.Dash; line.Dash.GetStringHeight = function() return 0 end end
	end
	draw()
	local size, small = select(2, rows[1].HeaderText:GetFont()), true
	for i = 1, 2 do
		local w, h = rows[1].usedLines[i].Mark:GetWidth(), rows[1].usedLines[i].Mark:GetHeight()
		small = small and w > 0 and h > 0 and w <= size * 1.5 and h <= size * 1.5
	end
	check("the boxes stay small when the text is not measured yet", small)
	for _, dash in ipairs(dashes) do dash.GetStringHeight = nil end
	draw()
	lines = rows[1].usedLines
end
check("the header buttons: seven, none lost", #up(up(up(ns.updateHeaders, "updateModuleHeader"), "showForeverHeader"), "foreverButtons") == 7)

-- the step buttons in the card
local slots = lines[2].Slots
local _, cardTop, cardRight, cardBottom = G.rect(rows[1].Card)
local function inside(s)
	local l, t, r, b = G.rect(s)
	return r <= cardRight + 0.1 and t <= cardTop and t - (t - b) * factor >= cardBottom - 0.1, l
end
check("one button: in the card, bigger", inside(slots) and slots.columns == 1)
for n = 2, 6 do
	uses[n] = use(n)
	build()
	draw()
	rows, lines = view.rows, view.rows[1].usedLines
	_, cardTop, cardRight, cardBottom = G.rect(rows[1].Card)
	check(n .. " buttons: in the card, " .. (n > 2 and 2 or 1) .. " in a row", inside(lines[2].Slots) and lines[2].Slots.columns == (n > 2 and 2 or 1))
	clean(n .. " buttons")
end
if out then G.dump(out .. "/guide6.html", 270, 700) end
-- resized by the player (Ctrl+right-drag): the card keeps that much more room
factor = 1.5
for n = 6, 2, -1 do uses[n] = nil end
build() draw() rows, lines = view.rows, view.rows[1].usedLines
_, cardTop, cardRight, cardBottom = G.rect(rows[1].Card)
local textRight = select(3, G.rect(lines[2].Text))
check("bigger buttons still fit beside the text", inside(lines[2].Slots) and textRight <= cardRight - lines[2].Slots:GetWidth() * factor)
factor = 1

-- combat: the buttons cannot move or hide, so no step's text may run under them
build() draw()
local buttonLeft = (G.rect(view.rows[1].usedLines[2].Slots))
G.combat = true
progress, snapshot.progress = 75, 75
entries = { { number = "75", active = true, lines = { { text = "Fly to Ironforge and walk all the way down to the bank there", element = {} } } },
	{ number = "76", active = false, lines = { { text = "Use your Hearthstone and then wait until the inn shows up around you", element = {} } } } }
draw()
local worst = 0
for i = 1, view.shown do for _, fs in ipairs(texts(view.rows[i])) do worst = math.max(worst, (select(3, G.ink(fs)))) end end
check("in combat the next steps keep the buttons' room free", worst <= buttonLeft + 0.5)
G.combat = false
draw()
check("after it the text gets the room back", select(3, G.rect(view.rows[1].usedLines[1].Text)) > buttonLeft + 5)
check("a row that had a card and a side step's colour is plain again", (function()
	for i = 1, view.shown do if entries[i].trailKind == "next" and rawget(view.rows[i], "Card") and view.rows[i].Card:IsShown() then return false end end
	return true end)())
progress, snapshot.progress = 74, 74

-- a place the player chose
db.circleOffset = { -40, 10 }
build() draw()
local s = view.rows[1].usedLines[2].Slots
check("a place saved before 3.3.4 still counts from the left side", select(3, G.rect(s)) < (G.rect(view.rows[1].usedLines[2])))
db.circleHome = "card"
build() draw()
s = view.rows[1].usedLines[2].Slots
local right = select(3, G.rect(s))
db.circleOffset, db.circleHome = nil, nil
build() draw()
check("a new one counts from the card, from the very same spot", math.abs(right - select(3, G.rect(view.rows[1].usedLines[2].Slots))) < 0.1)

-- narrow, wide, big text, scaled and moved steps
for _, w in ipairs({ 200, 330 }) do
	width, module.w = w, w
	build() draw() clean(w .. " px")
	if out then G.dump(out .. "/guide" .. w .. ".html", w + 20, 700) end
end
width, module.w = 250, 250
db.currentScale, db.upcomingScale, db.currentX = 1.2, 0.8, 4
build() draw()
clean("steps scaled")
check("scaled: the stops stay on the line", math.abs(middle(view.rows[1].Stop) - middle(view.rows[3].Stop)) < 0.1)
if out then G.dump(out .. "/guidescaled.html", 270, 700) end
db.currentScale, db.upcomingScale, db.currentX = nil, nil, nil
for _, n in ipairs({ 3, 100, 132 }) do
	snapshot.progress, snapshot.total = n, 132
	draw() clean("step " .. n .. " of 132")
end
snapshot.progress = 74

-- folded, no room, no toolkit
db.upcomingCollapsed = true
draw()
check("upcoming folded: a plus, no step ahead", view.shown == 2 and up(module.LayoutContents, "upcoming").MinimizeButton.icon.ftpSign == "plus")
db.upcomingCollapsed = nil
db.currentCollapsed = true
draw()
check("current folded: the steps ahead stay, nothing behind you is shown", view.shown == 3 and not head.done:IsShown() and up(ns.placeStepStrip, "strip"):IsVisible())
clean("current folded")
db.currentCollapsed = nil
draw(200)
check("little room: what is behind you gives way to the step", not head.done:IsShown() and view.rows[1].HeaderText.text == "Step 74")
draw(120)
check("less room: the count too", not head:IsShown())
draw()
check("room again: all back", head:IsShown() and head.done:IsShown())
local strip = up(ns.placeStepStrip, "strip")
check("the count and the way through the guide", strip.number.text == "74" and strip.of.text == "of 132" and math.abs(strip.bar.share - 74 / 132) < 1e-6)
db.stepCountShown = false
draw()
check("Step counter off: the line stays, the number goes", strip.number.text == "" and strip.bar:IsVisible())
db.stepCountShown = nil
draw()

---------------------------------------------------------------------------------------------------------------------
-- behind you, and the way a jump went
local done, passed = ns.trailBehind()
check("trailBehind: step 71, two passed, the open one is not counted", done == 71 and passed == 2)
-- RestedXP goes 71 > 74: the hooks see the landing first, then the passed ones
local move = ns.whyMoves()
for i = #move, 1, -1 do move[i] = nil end
local label = "30-32 Hillsbrad"
move[1] = { kind = "step", guide = label, step = 71, now = 71, time = "14:20:00", byUs = false, flags = {}, objectives = {} }
move[2] = { kind = "finished", guide = label, step = 71, now = 71, time = "14:32:10", byUs = false, flags = {}, objectives = {} }
move[3] = { kind = "step", guide = label, step = 74, now = 74, time = "14:32:10", byUs = false, flags = {}, objectives = {} }
move[4] = { kind = "step", guide = label, step = 73, now = 74, time = "14:32:10", byUs = false, flags = {}, objectives = {}, reason = "you are past its level" }
move[5] = { kind = "step", guide = label, step = 72, now = 74, time = "14:32:10", byUs = false, flags = {}, objectives = {}, reason = "you are past its level" }
local way = ns.whyWay()
check("whyWay: 71 to 74, in order, with what to change", way and way.from == 71 and way.to == 74 and way.finished and #way.passed == 2
	and way.passed[1].step == 72 and way.passed[2].step == 73 and type(way.passed[1].fix) == "string")
move[6] = { kind = "step", guide = label, step = 75, now = 75, time = "14:40:00", byUs = true, flags = {}, objectives = {} }
check("a plain step later does not hide the last jump", ns.whyWay().to == 74)
move[6] = nil

RXP.GetGuideProgress = function() return progress end
ns.showWhyWindow()
local render = up(ns.whyChanged, "render")
local shown = {}
for _, fs in ipairs(up(render, "lines")) do if fs:IsShown() and G.plain(fs.text) ~= "" then shown[#shown + 1] = fs end end
local text = {}
for i, fs in ipairs(shown) do text[i] = G.plain(fs.text) end
text = table.concat(text, "\n")
for _, want in ipairs({ "71 to 74", "RestedXP passed 2 steps by itself, at 14:32.", "Step 71 was finished", "Passed step 72", "Passed step 73",
	"Now on step 74", "Moved there by RestedXP", "Skip overleveled steps:", "Step skips:", "Skipped in this guide so far", "What moved your guide" }) do
	check("window: " .. want, text:find(want, 1, true))
end
local content = up(render, "content")
local bad
local cl, _, cr = G.rect(content)
for i = 1, #shown do
	local l, _, r = G.ink(shown[i])
	if l < cl - 0.5 or r > cr + 0.5 then bad = (bad or "") .. " [out: " .. shown[i].text .. "]" end
	for j = i + 1, #shown do if G.overlap(shown[i], shown[j]) then bad = (bad or "") .. " [" .. shown[i].text .. " / " .. shown[j].text .. "]" end end
end
check("window: no text over another or outside" .. (bad or ""), not bad)
if out then
	for _, f in ipairs(G.all) do if f == module then f:Hide() end end
	main:Hide()
	G.dump(out .. "/why.html", 1200, 900)
end
-- a jump of your own, and an empty list
for i = #move, 1, -1 do move[i] = nil end
check("an empty list draws", pcall(render))
move[1] = { kind = "step", guide = label, step = 74, now = 74, time = "15:00:00", byUs = true, flags = {}, objectives = {} }
check("one move of yours draws", pcall(render))
print(pass and "PASS" or "FAILED")
