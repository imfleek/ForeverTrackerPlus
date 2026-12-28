-- 3.1 Guides (Settings > Guides). The ideas come from Questline (its Legacy Challenges tab, library books and
-- sleeping bag guide); the code and the data are our own: everything is read live from the game and from Questie.
--   legacy   WoW Forever's Legacy Challenges: every achievement with the legacy flag (0x8000000 in
--            GetAchievementInfo's flags), by category, with its criteria done/total; the tooltip lists the open ones.
--            db.legacyShowDone shows finished ones too.
--            3.1.2 db.legacyOnlyMine: only the ones this character can do. A challenge is left out when one of its open
--            steps cannot be done here (the game's criteria "eligible" is false, or a quest step is for another race
--            or class in Questie), or when it needs a profession this character has not learned (the profession is
--            named in the challenge, or a step is a skill level of it); db.legacyWithProfs keeps that second kind.
--   books    every library book and level 60 book (3.2: a fixed list, facts used with permission; Questie
--            only adds the book's item for "in your bags"), the librarian with the 10/20/25 reward quests, and the two
--            books not in the game. Click for a waypoint. db.booksShowDone (on) keeps the books already turned in.
--   3.3.4 (user picked the concept art for every module): the pages are drawn as trails (GuidePages.lua): the row
--            builders here also say what a row is (state, have, need, sub, card), and rowList is the plain look.
--   secrets  3.1.2 hidden toys, quests and mysteries (SECRETS below), with a found counter. 3.2: the Cozy Sleeping
--            Bag chain is one of them, with its steps.
-- Every achievement call is in pcall; a page whose data is not there says so.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
-- (Bootstrap.lua's root.centreIcon; tests load this file without it)
local centreIcon = root.centreIcon or function(t, p) t:SetTexture(p) end
local iconShift = root.iconShift or function() return 0, 0 end
if ns.disabled then return end
local api = ns.api
-- 3.2: the character key with the surname (Core.lua api.playerKey); without it (tests) "Name-Realm"
local function playerKey(...)
	if api.playerKey then return api.playerKey(...) end
	local name, realm = UnitName and UnitName("player"), GetRealmName and GetRealmName()
	if type(name) ~= "string" or (issecretvalue and (issecretvalue(name) or issecretvalue(realm))) then return nil end
	return name .. "-" .. tostring(realm or "")
end
local db
local refreshPage = function() end -- lays the open page out again (api.declareGuidePages sets it)

local LEGACY_FLAG = 0x8000000
local ICON_DONE = "Interface\\RaidFrame\\ReadyCheck-Ready"
local ICON_OPEN = "Interface\\GossipFrame\\AvailableQuestIcon"
local ICON_LOG = "Interface\\GossipFrame\\ActiveQuestIcon"
local ICON_BAG = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Bag"
local ICON_UNKNOWN = "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
local ICON_NO = "Interface\\RaidFrame\\ReadyCheck-NotReady"
local GOLD = { 1, 0.82, 0.25 }
local GREEN = { 0.45, 0.9, 0.45 }
local GREY = { 0.6, 0.6, 0.6 }
local ORANGE = { 1, 0.6, 0.25 }
local RED = { 1, 0.42, 0.32 }

local function try(fn, ...)
	if type(fn) ~= "function" then return false end
	return pcall(fn, ...)
end
local function questDone(id)
	return C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) and true or false
end
local function questInLog(id)
	local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
	return index ~= nil and index > 0
end
local function waypoint(map, x, y, label)
	if not (map and x and y and C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map) and UiMapPoint) then
		DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r no map spot for " .. (label or "this"))
		return
	end
	local now = root.setPin(map, x, y) -- (false: in a fight, it waits)
	-- 3.1.2 (an idea from SecretChecklist): TomTom's arrow too, when TomTom is loaded
	local tt = rawget(_G, "TomTom")
	if type(tt) == "table" and type(tt.AddWaypoint) == "function" then
		pcall(tt.AddWaypoint, tt, map, x, y, { title = label, from = "ForeverTrackerPlus" })
	end
	DEFAULT_CHAT_FRAME:AddMessage(("|cff33ff99ForeverTrackerPlus|r waypoint: %s (%.1f, %.1f)%s"):format(label or "", x * 100, y * 100,
		now and "" or " (when the fight ends)"))
end
api.guideWaypoint = waypoint -- 3.2.2: tracked Legacy steps (Own/Legacy.lua)

---------------------------------------------------------------------------------------------------------------------
-- A clickable list in the settings window's look. rows() -> { { icon, text, right, color, onClick, tip = {lines},
-- header = bool, note = bool, fold = bool (folded), clickHint } }; a tip line is a string (white) or { text, r, g, b };
-- a note row is grey and wraps
---------------------------------------------------------------------------------------------------------------------
local function showRowTip(self)
	local d = self.data
	if not (d and (d.tip or d.onClick)) or not GameTooltip then return end
	-- 3.2: the title is the row's text (d.text was never set: the tooltip had an empty first line)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	local title = tostring(d[2] or d.text or ""):gsub("^%s+", "")
	GameTooltip:AddLine(title ~= "" and title or " ", 1, 0.82, 0, true)
	for _, t in ipairs(d.tip or {}) do
		if type(t) == "table" then GameTooltip:AddLine(t[1], t[2], t[3], t[4], true)
		else GameTooltip:AddLine(t, 1, 1, 1, true) end
	end
	if d.onClick then GameTooltip:AddLine(d.clickHint or "Click: waypoint", 0.6, 0.85, 1) end
	GameTooltip:Show()
end
api.guideRowTip = showRowTip -- (GuidePages.lua)
local function plainList(rows, emptyText, maxRows)
	return function(holder, kit)
		local C = kit.C
		local list, arrows, splits = {}, {}, {}
		local function line(i)
			if list[i] then return list[i] end
			local r = CreateFrame("Button", nil, holder)
			r.icon = r:CreateTexture(nil, "ARTWORK")
			r.text = kit.text(r, "GameFontHighlight", 1.08, C.value)
			r.text:SetJustifyH("LEFT")
			r.text:SetWordWrap(false)
			r.right = kit.text(r, "GameFontHighlight", 1.0, C.label)
			r.right:SetJustifyH("RIGHT")
			r.right:SetWordWrap(false)
			local hl = r:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.9, 0.6, 0.06)
			r:SetScript("OnClick", function(self) if self.data and self.data.onClick then pcall(self.data.onClick) end end)
			r:SetScript("OnEnter", showRowTip)
			r:SetScript("OnLeave", function(self) if GameTooltip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end end)
			list[i] = r
			return r
		end
		local w = {}
		function w.draw(width)
			local k = kit.ts()
			local data = rows() or {}
			if #data == 0 then data = { { nil, emptyText or "Nothing here." } } end
			local made = #list
			for i = 1, math.min(#data, maxRows or 120) do line(i) end
			if #list > made then kit.refreshFonts() end
			local rowH = math.floor(22 * k + 0.5)
			local is = math.floor(16 * k + 0.5)
			local y = 0
			for _, t in pairs(splits) do t:Hide() end
			for i, r in ipairs(list) do
				local d = i <= (maxRows or 120) and data[i] or nil
				r.data = d
				r:SetShown(d ~= nil)
				if d then
					if d.header and i > 1 then y = y + math.floor(6 * k) end
					-- 3.2: split = a line between this row and the one above
					if d.split and i > 1 then
						local t = splits[i]
						if not t then
							t = holder:CreateTexture(nil, "BORDER")
							t:SetColorTexture(1, 0.82, 0, 0.18)
							splits[i] = t
						end
						y = y + math.floor(4 * k)
						t:ClearAllPoints()
						t:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
						t:SetSize(math.max(width, 1), 1)
						t:Show()
						y = y + math.floor(4 * k) + 1
					end
					r:ClearAllPoints()
					r:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -y)
					r:SetSize(width, rowH)
					r.icon:SetShown(d[1] ~= nil)
					centreIcon(r.icon, d[1]) -- 3.2.2: the game's "!" and "?" centred
					r.icon:SetSize(is, is)
					r.icon:ClearAllPoints()
					-- 3.2: a fold row with an icon (a secret): the arrow first, the icon after it
					local both = d.fold ~= nil and d[1] ~= nil
					r.icon:SetPoint("LEFT", r, "LEFT", both and (is + 6) or 2, 0)
					-- 3.1.2 a row that folds (fold = true): an arrow in the icon's place, pointing down while open
					if d.fold ~= nil and not arrows[r] and kit.arrow then arrows[r] = kit.arrow(r, false, 12) end
					local arrow = arrows[r]
					if arrow then
						arrow:SetShown(d.fold ~= nil)
						if d.fold ~= nil then
							arrow:ClearAllPoints()
							arrow:SetPoint("CENTER", r, "LEFT", 2 + is / 2, 0)
							if arrow.SetRotation then pcall(arrow.SetRotation, arrow, d.fold and 0 or -math.pi / 2) end
						end
					end
					r.text:ClearAllPoints()
					local h = rowH
					if d.note then
						-- a paragraph: wraps over the whole width, the row as tall as its text
						r.text:SetWordWrap(true)
						r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 2, -3)
						r.text:SetWidth(math.max(width - 6, 40))
					else
						r.text:SetWordWrap(false)
						r.text:SetPoint("LEFT", r, "LEFT", both and (2 * is + 12) or (d[1] or d.fold ~= nil) and (is + 8) or 2, 0)
						r.text:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
					end
					r.text:SetText(d[2] or "")
					local c = d.header and GOLD or d[4] or d.note and C.label or C.value
					r.text:SetTextColor(c[1], c[2], c[3])
					if d.note then
						h = math.max(rowH, math.ceil(tonumber(r.text:GetStringHeight()) or 0) + 8)
						r:SetSize(width, h)
					end
					r.right:ClearAllPoints()
					r.right:SetPoint("RIGHT", r, "RIGHT", -4, 0)
					r.right:SetWidth(math.floor(width * 0.4))
					r.right:SetText(d[3] or "")
					r:EnableMouse(d.onClick ~= nil or d.tip ~= nil)
					-- 3.2.10: pulse(icon) = a one-time effect on the row's icon (a writ that came into your bags)
					if d.pulse and r.icon:IsShown() then pcall(d.pulse, r.icon); d.pulse = nil end
					y = y + h
				end
			end
			return math.max(y, 1)
		end
		w.refresh = function() end
		return w
	end
end
-- 3.3.4: the list as trails (GuidePages.lua api.guideTrailList); the plain list when that is missing or has an error.
-- look: { trail = every group is a chain, cards = the next step gets a card with its tip and a Waypoint button }
local function rowList(rows, emptyText, maxRows, look)
	local makePlain = plainList(rows, emptyText, maxRows)
	return function(holder, kit)
		local plain, trail, broken
		local w = { refresh = function() end }
		function w.draw(width)
			if not broken and api.guideTrailList and api.trail then
				local ok, h = pcall(function()
					trail = trail or api.guideTrailList(holder, rows, { empty = emptyText, max = maxRows, look = look })
					trail:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
					return trail:Refresh(width)
				end)
				if ok then return h end
				broken = true
				if trail then trail:Hide() end
				if geterrorhandler then geterrorhandler()(h) end
			end
			plain = plain or makePlain(holder, kit)
			return plain.draw(width)
		end
		return w
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Legacy Challenges
---------------------------------------------------------------------------------------------------------------------
local legacyCache, legacyAt = nil, -100
local function isLegacy(flags) return type(flags) == "number" and math.floor(flags / LEGACY_FLAG) % 2 == 1 end

-- professions: skill line ID -> English name (also what a challenge's text is searched for)
local PROFESSIONS = { [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering",
	[182] = "Herbalism", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring",
	[185] = "Cooking", [356] = "Fishing", [129] = "First Aid", [755] = "Jewelcrafting", [773] = "Inscription" }
-- criteria types whose asset is a skill line: reach a skill level, learn a skill line, learn its spells, learn a rank
local SKILL_CRITERIA = { [7] = true, [40] = true, [75] = true, [112] = true }
local QUEST_CRITERIA = 27
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
-- the professions this character has learned: { [skill line ID] = true, [lower-case name] = true }
local function knownSkills()
	local out = {}
	local function add(name, id, rank)
		if isSecret(name) or (rank ~= nil and (tonumber(rank) or 0) <= 0) then return end
		if type(name) == "string" and name ~= "" then out[name:lower()] = true end
		if tonumber(id) then out[tonumber(id)] = true end
	end
	local si = C_SkillInfo
	if si and type(si.GetSkillLineInfoByID) == "function" then
		for id in pairs(PROFESSIONS) do
			local ok, info = pcall(si.GetSkillLineInfoByID, id)
			if ok and type(info) == "table" then add(info.name, info.skillID or id, info.rank) end
		end
	end
	if si and type(si.GetNumSkillLines) == "function" and type(si.GetSkillLineInfo) == "function" then
		local ok, n = pcall(si.GetNumSkillLines)
		for i = 1, ok and tonumber(n) or 0 do
			local okI, info = pcall(si.GetSkillLineInfo, i)
			if okI and type(info) == "table" and not info.isHeader then add(info.name, info.skillID, info.rank) end
		end
	elseif type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
		local ok, n = pcall(GetNumSkillLines)
		for i = 1, ok and tonumber(n) or 0 do
			local okI, name, header, _, rank = pcall(GetSkillLineInfo, i)
			if okI and not header then add(name, nil, rank) end
		end
	end
	return out
end
api.guideKnownSkills = knownSkills -- (tests)
local function hasProfession(known, id) return known[id] or known[PROFESSIONS[id]:lower()] or false end
-- the professions a text names, as skill line IDs into set
local function professionsIn(text, set)
	if type(text) ~= "string" or text == "" or isSecret(text) then return end
	local lower = " " .. text:lower():gsub("[^%a ]", " ") .. " "
	for id, name in pairs(PROFESSIONS) do
		if lower:find(" " .. name:lower() .. " ", 1, true) then set[id] = true end
	end
end

-- 3.1.2 PvP: the PvP category is shown as "PVP Ranking", and a challenge for a PvP rank gets that rank's title for
-- this character's faction. The rank is a number in its name or text ("Rank 6"), or a title of either faction in it.
local PVP_TITLES = {
	Alliance = { "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight", "Knight-Lieutenant",
		"Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander", "Marshal", "Field Marshal", "Grand Marshal" },
	Horde = { "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard", "Legionnaire",
		"Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord" },
}
local function isPvpCategory(name)
	if type(name) ~= "string" or isSecret(name) then return false end
	local l = name:lower()
	return l:find("pvp", 1, true) or l:find("player vs", 1, true) or l:find("honor", 1, true) or l:find("rank", 1, true) or false
end
-- the rank (1-14) a text names
local function pvpRank(text)
	if type(text) ~= "string" or isSecret(text) then return nil end
	local n = tonumber(text:match("[Rr]ank%s*(%d+)") or text:match("^%s*(%d+)%s*$") or text:match("[Rr](%d+)%f[%D]"))
	if n and n >= 1 and n <= 14 then return n end
	-- a title: the longest that is in the text (so "Senior Sergeant" before "Sergeant", "Knight-Champion" before "Champion")
	local best, bestLen
	local lower = " " .. text:lower() .. " "
	for _, list in pairs(PVP_TITLES) do
		for i, t in ipairs(list) do
			local s = t:lower()
			local at = lower:find(s, 1, true)
			if at then
				local before, after = lower:sub(at - 1, at - 1), lower:sub(at + #s, at + #s)
				if not before:find("[%a%-]") and not after:find("[%a%-]") and (not bestLen or #s > bestLen) then best, bestLen = i, #s end
			end
		end
	end
	return best
end
local function pvpTitle(rank)
	local f = UnitFactionGroup and UnitFactionGroup("player")
	local list = PVP_TITLES[f] or nil
	return rank and list and list[rank] or nil
end
api.guidePvpRank, api.guidePvpTitle = pvpRank, pvpTitle -- (tests)

-- 3.2 (user: no other classes' challenges with "only this character"): the classes a text names. A challenge that
-- names a class, and not yours, is for another class. English names and the game's own (LOCALIZED_CLASS_NAMES_*).
local CLASS_TOKENS = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID",
	"DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }
local CLASS_ENGLISH = { DEATHKNIGHT = "Death Knight", DEMONHUNTER = "Demon Hunter" }
local classWords
local function classNames()
	if classWords then return classWords end
	classWords = {}
	local function add(token, name)
		if type(name) == "string" and name ~= "" and not isSecret(name) then
			classWords[#classWords + 1] = { token, " " .. name:lower():gsub("[^%a ]", " ") .. " " }
		end
	end
	for _, token in ipairs(CLASS_TOKENS) do
		add(token, CLASS_ENGLISH[token] or (token:sub(1, 1) .. token:sub(2):lower()))
		for _, t in ipairs({ rawget(_G, "LOCALIZED_CLASS_NAMES_MALE"), rawget(_G, "LOCALIZED_CLASS_NAMES_FEMALE") }) do
			if type(t) == "table" then add(token, t[token]) end
		end
	end
	return classWords
end
-- the class tokens a text names, into set ("Mage" and "Mages", not "image")
local function classesIn(text, set)
	if type(text) ~= "string" or text == "" or isSecret(text) then return end
	local lower = " " .. text:lower():gsub("[^%a ]", " ") .. " "
	-- not a class: "Druids of the Fang", "bounty hunter"
	lower = lower:gsub(" %a+ of the ", " "):gsub(" bounty hunters? ", " "):gsub(" treasure hunters? ", " ")
		:gsub(" monster hunters? ", " "):gsub(" rare hunters? ", " "):gsub(" game hunters? ", " ")
	for _, c in ipairs(classNames()) do
		local word = c[2]:sub(1, -2)
		if lower:find(c[2], 1, true) or lower:find(word .. "s ", 1, true) then set[c[1]] = true end
	end
end
local function playerClass()
	local fn = rawget(_G, "UnitClass")
	if type(fn) ~= "function" then return nil end
	local _, token = fn("player")
	return type(token) == "string" and not isSecret(token) and token or nil
end
api.guideClassesIn = classesIn -- (tests)

local function legacyData()
	if legacyCache and GetTime() - legacyAt < 10 then return legacyCache end
	local out = { categories = {}, done = 0, total = 0 }
	local ok, cats = try(GetCategoryList)
	if not ok or type(cats) ~= "table" then legacyCache, legacyAt = out, GetTime() return out end
	local known = knownSkills()
	local questieOn = api.questieOn and api.questieOn() and api.questieForPlayer
	for _, cid in ipairs(cats) do
		local okN, count = try(GetCategoryNumAchievements, cid, true)
		local cat
		for i = 1, okN and tonumber(count) or 0 do
			local okI, id, name, _, done, _, _, _, desc, flags, icon = try(GetAchievementInfo, cid, i)
			if okI and id and isLegacy(flags) then
				if not cat then
					local okC, title = try(GetCategoryInfo, cid)
					title = okC and type(title) == "string" and title or "Legacy"
					local pvp = isPvpCategory(title)
					cat = { name = pvp and "PVP Ranking" or title, list = {}, pvp = pvp }
					out.categories[#out.categories + 1] = cat
				end
				local a = { id = id, name = name, done = done and true or false, desc = desc, have = 0, need = 0, open = {},
					category = cat.name, needs = {}, blocked = {}, icon = (type(icon) == "number" or type(icon) == "string") and icon or nil,
					rank = cat.pvp and (pvpRank(name) or pvpRank(desc)) or nil }
				local profs, classes = {}, {}
				professionsIn(name, profs)
				professionsIn(desc, profs)
				classesIn(name, classes) -- (not the steps: "Druids of the Fang" are mobs)
				classesIn(desc, classes)
				local okK, n = try(GetAchievementNumCriteria, id)
				for k = 1, okK and tonumber(n) or 0 do
					local okR, cname, ctype, cdone, _, _, _, _, asset, _, _, eligible = try(GetAchievementCriteriaInfo, id, k)
					if okR then
						a.need = a.need + 1
						if cdone then a.have = a.have + 1
						else
							if type(cname) == "string" and cname ~= "" then a.open[#a.open + 1] = cname end
							professionsIn(cname, profs)
							if SKILL_CRITERIA[ctype] and PROFESSIONS[asset] then profs[asset] = true end
							if eligible == false then
								a.blocked[#a.blocked + 1] = "The game says this character cannot do: " .. tostring(cname or "a step")
							elseif ctype == QUEST_CRITERIA and tonumber(asset) and questieOn and not api.questieForPlayer(asset) then
								a.blocked[#a.blocked + 1] = "A quest for another race or class: " .. tostring(cname or asset)
							end
						end
					end
				end
				for pid in pairs(profs) do
					if not hasProfession(known, pid) then
						a.needs[#a.needs + 1] = PROFESSIONS[pid]
						a.needIDs = a.needIDs or {}
						a.needIDs[#a.needIDs + 1] = pid
					end
				end
				-- 3.2: named classes, none of them yours: for another class
				local mine, others = playerClass(), {}
				if mine and next(classes) and not classes[mine] then
					for token in pairs(classes) do others[#others + 1] = CLASS_ENGLISH[token] or (token:sub(1, 1) .. token:sub(2):lower()) end
					table.sort(others)
					a.blocked[#a.blocked + 1] = "For another class: " .. table.concat(others, ", ")
					a.otherClass, a.classTokens = true, classes -- (Characters.lua: which of yours can do it)
				end
				table.sort(a.needs)
				cat.list[#cat.list + 1] = a
				out.total = out.total + 1
				if a.done then out.done = out.done + 1 end
			end
		end
	end
	legacyCache, legacyAt = out, GetTime()
	return out
end
local function legacyRows()
	local data = legacyData()
	local rows = {}
	local showDone = db and db.legacyShowDone == true
	local onlyMine = db and db.legacyOnlyMine == true
	local withProfs = db and db.legacyWithProfs == true
	-- 3.2: another class's challenge is hidden even when done
	local function canDo(a)
		if not onlyMine then return true end
		if a.otherClass then return false end
		if a.done then return true end
		if #a.blocked > 0 then return false end
		return #a.needs == 0 or withProfs
	end
	-- 3.2 filters: search (name, text, steps), progress, category, sort
	local search = db and type(db.legacySearch) == "string" and db.legacySearch:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
	local progress = db and db.legacyProgress or "all"
	local onlyCat = db and db.legacyCategory or "all"
	local sortBy = db and db.legacySort or "game"
	local function found(a)
		if search == "" then return true end
		for _, t in ipairs({ a.name, a.desc }) do
			if type(t) == "string" and t:lower():find(search, 1, true) then return true end
		end
		for _, t in ipairs(a.open) do if t:lower():find(search, 1, true) then return true end end
		return false
	end
	local function frac(a) return a.need > 0 and a.have / a.need or 0 end
	local function stage(a)
		if a.done or progress == "all" then return true end
		if progress == "started" then return a.have > 0 end
		if progress == "notstarted" then return a.have == 0 end
		if progress == "almost" then return frac(a) >= 0.75 end
		return true
	end
	for _, cat in ipairs(data.categories) do
		local list = {}
		if onlyCat == "all" or onlyCat == cat.name then
			for _, a in ipairs(cat.list) do if canDo(a) and found(a) and stage(a) then list[#list + 1] = a end end
		end
		if sortBy == "progress" then
						table.sort(list, function(x, y)
				if frac(x) ~= frac(y) then return frac(x) > frac(y) end
				return tostring(x.name) < tostring(y.name)
			end)
		elseif sortBy == "name" then
						table.sort(list, function(x, y) return tostring(x.name) < tostring(y.name) end)
		end
		local open = 0
		for _, a in ipairs(list) do if not a.done then open = open + 1 end end
		if #list > 0 and (showDone or open > 0) then
			-- 3.1.2: each category folds; open until you close it (db.legacyClosed[category name], kept)
			local isOpen = not (db and type(db.legacyClosed) == "table" and db.legacyClosed[cat.name] == true) or search ~= ""
			local catName = cat.name
			rows[#rows + 1] = { nil, cat.name, ("%d of %d done"):format(#list - open, #list), header = true, fold = not isOpen, have = #list - open, need = #list,
				clickHint = isOpen and "Click: close" or "Click: open",
				onClick = function()
					if not db then return end
					db.legacyClosed = type(db.legacyClosed) == "table" and db.legacyClosed or {}
					db.legacyClosed[catName] = isOpen or nil
					refreshPage()
				end,
				tip = { ("%d Legacy Challenges in this category: %d done, %d still open."):format(#list, #list - open, open) } }
			for _, a in ipairs(isOpen and list or {}) do
				if showDone or not a.done then
					local tip = {}
					if a.desc and a.desc ~= "" then tip[1] = a.desc end
					if a.done then
						tip[#tip + 1] = { "Done.", GREEN[1], GREEN[2], GREEN[3] }
					elseif a.need > 0 then
						tip[#tip + 1] = { ("%d of %d steps done."):format(a.have, a.need), GOLD[1], GOLD[2], GOLD[3] }
					end
					if not a.done then
						if #a.needs > 0 then
							tip[#tip + 1] = { "Needs a profession you have not learned: " .. table.concat(a.needs, ", "),
								ORANGE[1], ORANGE[2], ORANGE[3] }
						end
						for _, why in ipairs(a.blocked) do tip[#tip + 1] = { why, RED[1], RED[2], RED[3] } end
					end
					if #a.open > 0 then
						tip[#tip + 1] = " "
						tip[#tip + 1] = "Still to do:"
						for i = 1, math.min(#a.open, 15) do tip[#tip + 1] = "  " .. a.open[i] end
						if #a.open > 15 then tip[#tip + 1] = ("  and %d more"):format(#a.open - 15) end
					end
					-- 3.1.2: an open challenge shows its own icon (not the "!")
					local icon = a.done and ICON_DONE or (#a.blocked > 0 and ICON_NO) or a.icon or ICON_OPEN
					local color = a.done and GREEN or (#a.blocked > 0 or #a.needs > 0) and GREY or nil
					local title = pvpTitle(a.rank)
					if title then tip[#tip + 1] = { "PvP title: " .. title, GOLD[1], GOLD[2], GOLD[3] } end
					-- (not again when the name already is this title)
					if title and type(a.name) == "string" and a.name:lower():find(title:lower(), 1, true) then title = nil end
					-- 3.2 (user: the game has no way to track a Legacy Challenge): click an open one to track it in our own
					-- tracker (Own/Legacy.lua), click again to stop
					local canTrack = not a.done and api.legacySetTracked and true or false
					local tracked = canTrack and api.legacyIsTracked(a.id)
					local right = a.need > 0 and ("%d / %d"):format(a.have, a.need) or (a.done and "done" or "")
					if tracked then right = "|cff33ff99tracked|r  " .. right end
					local id = a.id
					rows[#rows + 1] = { icon, title and (a.name .. "  |cffffd100" .. title .. "|r") or a.name,
						right, color, tip = tip, have = not a.done and a.have or nil, need = not a.done and a.need or nil,
						clickHint = canTrack and (tracked and "Click: stop tracking" or "Click: track in the tracker") or nil,
						onClick = canTrack and function()
							api.legacySetTracked(id, not api.legacyIsTracked(id))
							refreshPage()
						end or nil }
				end
			end
		end
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- Library books and the sleeping bag chain (Questie)
---------------------------------------------------------------------------------------------------------------------
local function itemCount(id)
	if not id then return 0 end
	-- 3.2.2 (SecretChecklist's way, idea 7): the bank counts too (the game knows it after the bank was opened once)
	local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true)) or (GetItemCount and GetItemCount(id, true))
	return tonumber(n) or 0
end
-- (refreshPage: declared at the top, set by declareGuidePages)
local function onGuideReady() refreshPage() end
local function guideData() return api.questieGuideData and api.questieGuideData(nil, onGuideReady) end

-- 3.2 (user): every library book, by its quest. The facts (quest IDs, map
-- spots, where each book lies, the turn-in NPCs and the Friend of the Library quests) are the community's findings, as
-- used with permission; the wording is our own. The page needs no
-- Questie now: Questie only adds the book's item (for "in your bags").
-- { quest, name, uiMapID, x, y (0-1), zone, hint, more = { further spots } }
local BOOKS = {
	{ 81955, "A Mind of Metal", 1427, 0.379, 0.496, "Searing Gorge", "On the table inside the tent." },
	{ 79949, "A Web of Lies", 1417, 0.736, 0.652, "Arathi Highlands", "A scroll by a tent entrance in Winterbark Village." },
	{ 78145, "Arcanic Systems Manual", 1413, 0.563, 0.088, "The Barrens", "In the control room at the top of the oil rig in the Sludge Fen." },
	{ 79091, "Archmage Antonidas", 1455, 0.760, 0.106, "Ironforge", "On the centre table in the Hall of Explorers." },
	{ 79092, "Archmage Theocritus", 1429, 0.655, 0.701, "Elwynn Forest", "Halfway up the Tower of Azora. Nothing to fight." },
	{ 79096, "Ataeric", 1421, 0.434, 0.412, "Silverpine Forest", "In the tomb at the Sepulcher, near Sebastian Meloche (\"Arcane Secrets\")." },
	{ 79535, "Basilisks", 1434, 0.415, 0.509, "Stranglethorn Vale", "On a bench right of the Crystalvein Mine entrance." },
	{ 79097, "Baxtan", 1413, 0.627, 0.363, "The Barrens", "Next to Gazlowe in Ratchet." },
	{ 78142, "Bewitchments and Glamours", 1436, 0.454, 0.705, "Westfall", "A red book low on a bookshelf in the first hut on the left in Moonbrook." },
	{ 81956, "Conjurer's Codex", 1419, 0.553, 0.322, "Blasted Lands", "It sparkles on the ground here." },
	{ 78147, "Crimes Against Anatomy", 1431, 0.167, 0.285, "Duskwood", "In the last room of the catacombs under the Raven Hill Crypt (western building)." },
	{ 79948, "Defensive Magics 101", 1416, 0.486, 0.578, "Alterac Mountains", "On a crate just inside the ogre tower at Gallows' Corner." },
	{ 79950, "Demons and You", 1443, 0.551, 0.262, "Desolace", "On a bench by a cauldron in Thunder Axe Fortress." },
	{ 81952, "Everyday Etiquette", 1447, 0.208, 0.621, "Azshara", "On a crate in the Haldarr Encampment." },
	{ 78149, "Fury of the Land", 1442, 0.744, 0.857, "Stonetalon Mountains", "On a small barrel in a tent at Grimtotem Post." },
	{ 79947, "Geomancy", 1441, 0.344, 0.402, "Thousand Needles", "On the floor of the largest hut on the Darkcloud Pinnacle mesa (the path up starts near 31, 36)." },
	{ 78146, "Goaz Scrolls", 1437, 0.336, 0.479, "Wetlands", "In a big urn on the lowest level of Whelgar's Excavation Site." },
	{ 81949, "Legends of the Tidesages", 1446, 0.727, 0.478, "Tanaris", "In a bookshelf in the middle pirate building at the Pirate Cove." },
	{ 79951, "Mummies", 1418, 0.567, 0.399, "Badlands", "Inside the crypt. Go up by the path from the south (near 56, 45)." },
	{ 78124, "Nar'thalas Almanac", 1439, 0.596, 0.221, "Darkshore", "Down the stairs at the Ruins of Mathystra." },
	{ 79093, "Rumi of Gnomeregan", 1432, 0.356, 0.489, "Loch Modan", "On a table behind the innkeeper in Thelsamar. It can also be in Westfall.",
		more = { { 1436, 0.527, 0.538, "Westfall" } } },
	{ 78148, "Runes of the Sorcerer-Kings", 1432, 0.775, 0.142, "Loch Modan", "Keep left as you go into the Mo'grosh Stronghold (an ogre cave)." },
	{ 79952, "RwlRwlRwlRwl!", 1445, 0.572, 0.208, "Dustwallow Marsh", "On the ground at the east side of the Witch Hill murloc camp." },
	{ 81947, "Sanguine Sorcery", 1435, 0.701, 0.529, "Swamp of Sorrows", "On the top walkway of the Sunken Temple, outside the dungeon." },
	{ 78143, "Secrets of the Dreamers", 1413, 0.462, 0.344, "The Barrens", "In the Cavern of Mists (the Wailing Caverns entrance), on the far side: about 52.8, 54.7 on the cave map." },
	{ 81953, "Stonewrought Design", 1428, 0.28, 0.29, "Burning Steppes", "Deep in Blackrock Mountain: walk down a chain to Lothos Riftwaker's platform. The book is on the slab in the altar room on his left." },
	{ 79095, "The Apothecary", 1420, 0.595, 0.523, "Tirisfal Glades", "On the shelf next to Apothecary Johaan in Brill." },
	{ 78127, "The Dalaran Digest", 1421, 0.635, 0.631, "Silverpine Forest", "On a bookshelf in the main Amber Mill building." },
	{ 79094, "The Lessons of Ta'zo", 1454, 0.387, 0.784, "Orgrimmar", "A large stone tablet against the wall in the Valley of Spirits, near the mage trainers." },
	{ 81954, "Venomous Journeys", 1425, 0.360, 0.727, "The Hinterlands", "Behind a brown wall." },
}
-- the level 60 books, turned in at their own NPC
local BOOKS_60 = {
	{ 84398, "A Study of the Light", 1423, 0.718, 0.483, "Eastern Plaguelands", "In the back left corner of Light's Hope Chapel." },
	{ 84399, "Ka-Boom!", 1452, 0.607, 0.377, "Winterspring", "On a shelf behind the vendor in the alchemy hut in Everlook." },
	{ 84396, "Magma or Lava?", 1428, 0.30, 0.24, "Burning Steppes", "Deep in Blackrock Mountain: from the altar room by Lothos Riftwaker, in the cave behind it." },
	{ 84402, "Necromancy 101", 1422, 0.694, 0.728, "Western Plaguelands", "On a table in a nook near Blood of Heroes, outside Scholomance (do not go into the dungeon)." },
	{ 84397, "Northern Kalimdor", 1448, 0.652, 0.33, "Felwood", "In Timbermaw Hold, near the reputation vendor." },
	{ 84401, "Scourge", 1423, 0.26, 0.15, "Eastern Plaguelands", "On the table before the bridge to Stratholme." },
	{ 84400, "The Knight and the Lady", 1423, 0.453, 0.425, "Eastern Plaguelands", "In a small house by the lake." },
	{ 84395, "Undead Potatoes", 1422, 0.382, 0.546, "Western Plaguelands", "Upstairs in the farmhouse." },
}
-- the two books that are not in the game: their quests were removed (user: only these two)
local BOOKS_NOT_IN_GAME = {
	{ 79953, "A Luddite's Guide to Caring for Your Demonic Pet", 1435, 0.616, 0.224, "Swamp of Sorrows", "In a rusted cage. Its quest was removed, so it gives no credit." },
	{ 81951, "The Liminal and the Arcane", 1444, 0.506, 0.157, "Feralas", "Missing. Its quest was removed." },
}
-- the turn-in NPCs: { name, uiMapID, x, y, city }
local LIBRARIANS = {
	Alliance = { "Garion Wendell", 1453, 0.490, 0.866, "Stormwind City" },
	Horde = { "Owen Thadd", 1458, 0.741, 0.345, "Undercity" },
}
local LIBRARIANS_60 = {
	Alliance = { "Jennea Cannon", 1453, 0.386, 0.796, "Stormwind City" },
	Horde = { "Oran Snakewrithe", 1458, 0.736, 0.326, "Undercity" },
}
-- the reward quests at 10, 20, 25 and 35 books (books, name, from this level)
-- 3.2.4 (SecretChecklist 2.2.6: the Greater Friend quests are tiers at level 20, 35 and 50; user: "The greater friend
-- of the library takes 35 books. I know because I did it."): the level 50 tier needs 35 books
local FRIEND_QUESTS = { { 78150, 10, "Friend of the Library" }, { 79536, 20, "Greater Friend of the Library", 20 },
	{ 82208, 25, "Greater Friend of the Library", 35 }, { 84394, 35, "Greater Friend of the Library", 50 } }

local function bookNotInGame(quest)
	for _, b in ipairs(BOOKS_NOT_IN_GAME) do if b[1] == quest then return true end end
	return false
end
api.bookNotInGame = bookNotInGame -- for tests
api.guideBookLists = function() return BOOKS, BOOKS_60, BOOKS_NOT_IN_GAME, FRIEND_QUESTS end -- for tests

local function myLibrarian(list)
	local f = UnitFactionGroup and UnitFactionGroup("player")
	return list[f] or list.Alliance
end
-- the book's item, from Questie when it is loaded (for "in your bags")
local function bookItems()
	local data = api.questieOn and api.questieOn() and guideData()
	local items = {}
	for _, b in ipairs(data and data.books or {}) do if b.item then items[b.quest] = b.item end end
	return items
end

local function bookRow(b, items, librarian, showDone)
	local quest, name, map, x, y, zone, hint = b[1], b[2], b[3], b[4], b[5], b[6], b[7]
	local isDone = questDone(quest)
	if isDone and not showDone then return nil, true end
	local inBag = not isDone and itemCount(items[quest]) > 0
	local tip = {}
	if isDone then
		tip[#tip + 1] = { "Turned in. This book is in the library.", GREEN[1], GREEN[2], GREEN[3] }
	elseif inBag then
		tip[#tip + 1] = { "In your bags: take it to " .. librarian .. ".", GOLD[1], GOLD[2], GOLD[3] }
	else
		tip[#tip + 1] = ("In %s (%.1f, %.1f)."):format(zone, x * 100, y * 100)
		if hint then tip[#tip + 1] = hint end
		for _, m in ipairs(b.more or {}) do tip[#tip + 1] = ("Or in %s (%.1f, %.1f)."):format(m[4], m[2] * 100, m[3] * 100) end
		tip[#tip + 1] = "Pick it up, then take it to " .. librarian .. "."
	end
	return { isDone and ICON_DONE or inBag and ICON_BAG or ICON_OPEN, name,
		isDone and "turned in" or inBag and "in your bags" or zone,
		isDone and GREEN or nil,
		onClick = not isDone and function() waypoint(map, x, y, name) end or nil,
		tip = tip, look = "Book", bag = inBag or nil }, isDone
end
-- 3.3.4: the books you turned in, for the rewards. The level 60 books count too: there are only 30 normal books in the
-- game and the last reward takes 35 (user: "I know because I did it.")
local function booksDone()
	local n, n60 = 0, 0
	for _, b in ipairs(BOOKS) do if questDone(b[1]) then n = n + 1 end end
	for _, b in ipairs(BOOKS_60) do if questDone(b[1]) then n60 = n60 + 1 end end
	return n + n60, n, n60
end
-- { done (both lists), books (normal ones), total, total60, steps = { { need, name, level, done } }, next = its step }
function api.guideBookState()
	local all, n, n60 = booksDone()
	local out = { done = all, books = n, books60 = n60, total = #BOOKS, total60 = #BOOKS_60, steps = {} }
	for _, step in ipairs(FRIEND_QUESTS) do
		local s = { need = step[2], name = step[3], level = step[4], done = questDone(step[1]) }
		out.steps[#out.steps + 1] = s
		if not s.done and not out.next then out.next = s end
	end
	return out
end

local function turnInRow(lib, steps)
	local tip = { ("Turn your books in to %s in %s (%.1f, %.1f)."):format(lib[1], lib[5], lib[3] * 100, lib[4] * 100) }
	local nextStep
	for _, step in ipairs(steps or {}) do
		local got = questDone(step[1])
		tip[#tip + 1] = { ("%s: %d books%s%s"):format(step[3], step[2], step[4] and (", level %d+"):format(step[4]) or "",
			got and " (done)" or ""), got and GREEN[1] or 1,
			got and GREEN[2] or 1, got and GREEN[3] or 1 }
		if not got and not nextStep then nextStep = step end
	end
	-- the status: how far to the next reward quest (or the city)
	local status = nextStep and ("%d of %d: %s"):format(math.min((booksDone()), nextStep[2]), nextStep[2], nextStep[3]) or lib[5]
	return { ICON_LOG, "Turn in: " .. lib[1], status, nil, onClick = function() waypoint(lib[2], lib[3], lib[4], lib[1]) end,
		tip = tip, look = "Scroll" }
end

local function bookRows()
	local showDone = not (db and db.booksShowDone == false)
	local items = bookItems()
	local rows = {}
	local function section(title, list, lib, steps)
		local bookList, done = {}, 0
		for _, b in ipairs(list) do
			local row, isDone = bookRow(b, items, lib[1], showDone)
			if isDone then done = done + 1 end
			if row then bookList[#bookList + 1] = row end
		end
		rows[#rows + 1] = { nil, title, ("%d of %d turned in"):format(done, #list), header = true, have = done, need = #list }
		rows[#rows + 1] = turnInRow(lib, steps)
		for _, row in ipairs(bookList) do rows[#rows + 1] = row end
		if #bookList == 0 then rows[#rows + 1] = { ICON_DONE, "Every book is turned in.", nil, GREEN } end
	end
	section("Library books", BOOKS, myLibrarian(LIBRARIANS), FRIEND_QUESTS)
	section("Level 60 books", BOOKS_60, myLibrarian(LIBRARIANS_60))
	rows[#rows + 1] = { nil, "Not in the game", nil, header = true }
	for _, b in ipairs(BOOKS_NOT_IN_GAME) do
		rows[#rows + 1] = { ICON_UNKNOWN, b[2], "not in the game", GREY,
			tip = { { "Not in the game: you cannot get this book now.", ORANGE[1], ORANGE[2], ORANGE[3] },
				("Was in %s (%.1f, %.1f). %s"):format(b[6], b[4] * 100, b[5] * 100, b[7]) } }
	end
	return rows
end

---------------------------------------------------------------------------------------------------------------------
-- 3.2.10 (user: "Add a \"Craftman's Writ\" section next to our library books section. It should show all of the
-- available writs in the game, how much it costs to fulfill the writ, and how much you'll get from doing it." and
-- "It should also show if you've already completed a writ."): every Craftsman's Writ (WritData.lua), by tier. The cost:
-- the writ's auction price plus the asked-for items (auction price, else the craft cost); the pay: the tier's range
-- (the user's numbers). Each writ is done once per character (its quest). Click: the customer's waypoint.
---------------------------------------------------------------------------------------------------------------------
local WRIT_PAY = { Journeyman = { 5000, 10000 }, Expert = { 15000, 25000 }, Artisan = { 45000, 55000 } }
local WRIT_TIERS = { "Journeyman", "Expert", "Artisan" }
local function coins(c) return api.lootShortCoins and api.lootShortCoins(c) or tostring(c) end
local function priceOf(id)
	local ah = api.auctionPrice and api.auctionPrice(id)
	if ah then return ah, "auction" end
	local cc, miss
	if api.lootCraftCost then cc, miss = api.lootCraftCost(id) end
	if cc then return cc, miss and "craft+" or "craft" end
end
-- the cost of one writ: total (nil when a part has no price), and the tooltip lines
local function writCost(w)
	local writId, item, n = w[1], w[5], w[6] or 1
	local lines, total = {}, 0
	local wp = priceOf(writId)
	if wp then total = total + wp; lines[#lines + 1] = "The writ: " .. coins(wp) .. " (auction house)"
	else total = nil; lines[#lines + 1] = "The writ: no auction price" end
	local have = itemCount(item)
	local need = math.max(0, n - have)
	local name = (GetItemInfo and GetItemInfo(item)) or w[3]
	if need == 0 then
		lines[#lines + 1] = { ("%s%s: in your bags"):format(n > 1 and n .. "x " or "", name), GREEN[1], GREEN[2], GREEN[3] }
	else
		local ip, how = priceOf(item)
		if ip then
			if total then total = total + ip * need end
			lines[#lines + 1] = ("%s%s: %s (%s)"):format(need > 1 and need .. "x " or "", name, coins(ip * need),
				how == "auction" and "auction house" or how == "craft" and "craft cost" or "craft cost, some reagents have no price")
		else
			total = nil
			lines[#lines + 1] = ("%s%s: no price"):format(need > 1 and need .. "x " or "", name)
		end
	end
	return total, lines
end
api.guideWritCost = writCost -- (tests)

-- 3.2.10 (user: "Show the cost as red if less than pay amount, and green if more", then picked "Green = profit"): the
-- cost is green when the lowest pay covers it, red when even the highest pay does not, orange in between
local function hex(c)
	local function b(v) return math.floor(v * 255 + 0.5) end
	return ("|cff%02x%02x%02x"):format(b(c[1]), b(c[2]), b(c[3]))
end
local function costText(total, pay)
	if not total then return "?" end
	local c = total <= pay[1] and GREEN or total >= pay[2] and RED or ORANGE
	return hex(c) .. coins(total) .. "|r"
end
api.guideWritCostText = costText -- (tests)
-- 3.2.10 (user: "Show if you have a writ in your bags."): bags only (not the bank). The user picked "one gold pulse":
-- a writ that came into your bags since the page last looked pulses once (writSeen: the writs seen in the bags; the
-- first look this session only notes them, so nothing pulses at login)
local writSeen
local function inBags(id)
	local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, false)) or (GetItemCount and GetItemCount(id, false))
	return (tonumber(n) or 0) > 0
end
api.guideWritInBags = inBags -- (tests)
local function pulseBag(icon) if api.animWritBag then api.animWritBag(icon) end end

local function writRows()
	local firstLook = writSeen == nil
	writSeen = writSeen or {}
	local list = ns.writs or {}
	local showDone = not (db and db.writsShowDone == false)
	local rows = {}
	local byTier = {}
	for _, w in ipairs(list) do
		byTier[w[4]] = byTier[w[4]] or {}
		table.insert(byTier[w[4]], w)
	end
	for _, tier in ipairs(WRIT_TIERS) do
		local tierList = byTier[tier] or {}
		local pay = WRIT_PAY[tier]
		local payText = coins(pay[1]) .. " - " .. coins(pay[2])
		local done, shown = 0, {}
		for _, w in ipairs(tierList) do
			local isDone = questDone(w[2])
			if isDone then done = done + 1 end
			if not isDone or showDone then
				local inLog = not isDone and questInLog(w[2])
				local bag = not isDone and inBags(w[1])
				local pulse
				if bag and not writSeen[w[1]] then
					writSeen[w[1]] = true
					if not firstLook then pulse = pulseBag end
				elseif not bag then
					writSeen[w[1]] = nil
				end
				local tip = {}
				local right, color
				if isDone then
					tip[#tip + 1] = { "Done. Each writ can be done once per character.", GREEN[1], GREEN[2], GREEN[3] }
					right, color = "done", GREEN
				else
					local total, lines = writCost(w)
					for _, l in ipairs(lines) do tip[#tip + 1] = l end
					tip[#tip + 1] = { "Cost: " .. (total and coins(total) or "unknown"), GOLD[1], GOLD[2], GOLD[3] }
					tip[#tip + 1] = { "Pays: " .. payText .. " (" .. tier .. ")", GOLD[1], GOLD[2], GOLD[3] }
					if inLog then tip[#tip + 1] = { "In your quest log.", GOLD[1], GOLD[2], GOLD[3] } end
					if bag then tip[#tip + 1] = { "The writ is in your bags.", GREEN[1], GREEN[2], GREEN[3] } end
					tip[#tip + 1] = { "You can do each writ once per character.", GREY[1], GREY[2], GREY[3] }
					right = ("cost %s  pays %s"):format(costText(total, pay), payText)
				end
				if w[7] then
					table.insert(tip, 1, ("Hand in to %s (%.1f, %.1f)."):format(w[7], (w[9] or 0) * 100, (w[10] or 0) * 100))
				end
				-- the bag icon (and "in bags") for a writ you carry, before the quest log mark
				shown[#shown + 1] = { isDone and ICON_DONE or bag and ICON_BAG or inLog and ICON_LOG or ICON_OPEN,
					bag and (w[3] .. "  |cff73e673(in bags)|r") or w[3], right, color,
					onClick = w[8] and function() waypoint(w[8], w[9], w[10], w[7]) end or nil, tip = tip, pulse = pulse,
					bag = bag or nil, look = "Letter" }
			end
		end
		rows[#rows + 1] = { nil, tier .. " writs", ("%d of %d done  pays %s each"):format(done, #tierList, payText), header = true, have = done, need = #tierList }
		for _, r in ipairs(shown) do rows[#rows + 1] = r end
		if #shown == 0 then rows[#rows + 1] = { ICON_DONE, "Every " .. tier .. " writ is done.", nil, GREEN } end
	end
	return rows
end
api.guideWritRows = writRows -- (tests)
-- 3.3.4: done, total, and the first open writ in your bags
function api.guideWritCount()
	local done, bag = 0, nil
	for _, w in ipairs(ns.writs or {}) do
		if questDone(w[2]) then done = done + 1 elseif not bag and inBags(w[1]) then bag = w end
	end
	return done, #(ns.writs or {}), bag
end

local function giverSpot(quest)
	local by = api.questieGet("Quest", quest, "startedBy")
	local npc = type(by) == "table" and type(by[1]) == "table" and by[1][1]
	if npc then
		local map, x, y, zone = api.questieSpot("Npc", npc)
		local name = api.questieGet("Npc", npc, "name")
		return map, x, y, zone, type(name) == "string" and name or nil
	end
	local object = type(by) == "table" and type(by[2]) == "table" and by[2][1]
	if object then
		local map, x, y, zone = api.questieSpot("Object", object)
		return map, x, y, zone, api.questieObjectName(object)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- 3.1.2 Secrets: WoW Forever's hidden toys, quests and mysteries. The idea comes from SecretChecklist (its Forever
-- list, its self-ticking steps, waypoints and found counter); the code and the wording are our own. The facts (IDs,
-- map spots) are the community's findings.
--   A step is done when its quest is turned in (quest, or any of quests), or its item is in your bags or worn (item,
--   count; with a quest too, the item in your bags only means "turn it in"). A step with neither is text: done only
--   when a later step is done. Every step before a done step counts as done too (except optional ones and
--   unordered = true). A secret is found when its toy is known or in your bags (toy), its quest is done (quest; or its
--   reward item, item, is in your bags), or,
--   for a mystery, its last step is done; unsolved = true: the community has not solved it yet.
--   spots: a click on the step sets a waypoint at the next spot in turn (map is a uiMapID; x, y 0-1).
--   faction: for only one faction (the other sees it grey, with no steps). class: the same for one class ("HUNTER") or a list of them.
--   boss: an encounter ID; the step is done when you win that fight. petName: done when your pet has that name.
--   worn: item IDs; done when you wear all of them.
--   accepted: a quest ID; the step is done once that quest is in your log or done (SecretChecklist's onQuestID).
-- 3.2.2 (user picked idea 7, SecretChecklist 2.2.4, Calaglyn, GPL-3.0-or-later: its chain progress kept per
--   character): a done step is kept (db.secretsProgress["Name-Realm"][id][step]), so it stays done when its item is
--   used up or its quest leaves the log. Not for unsolved steps. Looked at only when the page draws or the counter runs.
-- A secret found for the first time says so in the chat (db.secretsFound["Name-Realm"][id]; not in profiles).
---------------------------------------------------------------------------------------------------------------------
local SECRETS = {
	-- 3.2 (user: "Add steps to complete Cozy Sleeping Bag under it, like other secrets"): the chain as a secret. Quest IDs,
	-- places and how each step goes: facts used with permission, in our own words.
	{ id = "bedroll", name = "Cozy Sleeping Bag", kind = "Quest chain", quest = 79976, item = 211527, icon = 211527,
		about = "A quest chain from level 14, both factions. Its reward is the Cozy Sleeping Bag.",
		steps = {
			{ "... and that note you found", quests = { 79007, 79008 },
				tip = "Alliance: click the Burned-Out Remains in a wrecked cart at the Alexston Farmstead (Westfall), then turn it in at the burned tower far south of Camp Taurajo (The Barrens). Horde: the other way round.",
				spots = { { 1436, 0.375, 0.507, "Alexston Farmstead, Westfall" }, { 1413, 0.464, 0.739, "Burned tower, The Barrens" } } },
			{ "Stepping Stones", quest = 79192,
				tip = "Picked up at the other end (Alliance: the Burnt-Out Remains at the tower; Horde: the charred note in Westfall). Turn it in at the abandoned camp in Stonetalon: Pocket Litter on a first-aid crate in the tent.",
				spots = { { 1442, 0.509, 0.523, "Mountain path, north-east of Sun Rock Retreat" },
					{ 1442, 0.408, 0.525, "Abandoned camp, Stonetalon" } } },
			{ "Scramble", quest = 79980,
				tip = "Go north-north-west to a patch of dirt that does not match the land around it, and click the Mound of Dirt.",
				spots = { { 1442, 0.396, 0.499, "Mound of Dirt, Stonetalon" } } },
			{ "Wet Job", quest = 79974,
				tip = "The Stonewrought Dam: a carved eagle figurine lies on the brim of a dwarf face's hat, on the Wetlands side. Jump down to the ledge with care.",
				spots = { { 1432, 0.495, 0.128, "Stonewrought Dam, Loch Modan" } } },
			{ "Eagle's Fist", quest = 79975,
				tip = "Thoradin's Wall: start from the Hillsbrad side. At the cart, jump on the round barrel first, then to the higher beam on the right, then over to the ladder. On the next wall, start on the lower-left rocks and go up the bigger ones. For the last part, start on the beam on the left. Go through the arch and click the hanging messenger bag. Turn off speed boosts (for example Aspect of the Cheetah).",
				spots = { { 1424, 0.873, 0.496, "Climb start, Hillsbrad" }, { 1417, 0.225, 0.242, "Thoradin's Wall, Arathi Highlands" } } },
			{ "This Must Be The Place", quest = 79976,
				tip = "Click the rolled-up sleeping bag under the messenger bag. Its reward is the Cozy Sleeping Bag.",
				spots = { { 1417, 0.225, 0.242, "Thoradin's Wall, Arathi Highlands" } } },
			{ "Rekindle", optional = true,
				tip = "Click the campfire at the abandoned camp in Stonetalon. Light it with the Simple Wood and the Flint and Tinder from Stepping Stones. Not needed for the sleeping bag.",
				spots = { { 1442, 0.406, 0.524, "Abandoned camp, Stonetalon" } } },
		} },
	{ id = "alcaz", name = "Alcaz Operative Insignia", kind = "Toy", toy = 279471, icon = 279471,
		about = "A toy from the Alcaz Prison story in Westfall.",
		steps = {
			{ "Free Mason Connery in Alcaz Prison", quest = 96335,
				tip = "Clear the prison, but do not kill The Questioner yet. Talk to Mason at the end. Then kill The Questioner for the Ornate Shackle Key and give it to Mason. If The Questioner dies first, reset the dungeon." },
			{ "More Valuable Than Gold", quest = 96337, tip = "Mason's note points to Westfall 43.4, 67.8: the Moonbrook inn, top floor, middle room. Search the loose floorboard in the corner for a Document Box. Do not sell it.",
				spots = { { 1436, 0.434, 0.678, "Moonbrook inn" } } },
			{ "State Secrets: hand in the Document Box", item = 274041, quests = { 96376, 96377, 96379 },
				tip = "Horde: Nazgrel, Valley of Wisdom, Orgrimmar. Alliance: Renzik \"The Shiv\", SI:7 in Old Town, Stormwind. Either faction: Rix Xizzix in Booty Bay.",
				spots = { { 1454, 0.324, 0.360, "Nazgrel (Horde)" }, { 1453, 0.758, 0.602, "Renzik (Alliance)" },
					{ 1434, 0.284, 0.758, "Rix Xizzix (both)" } } },
			{ "Collect 6 Fractured Insignia", item = 279450, count = 6, tip = "Each State Secrets gives one. They can be traded: use other characters, friends or the Auction House. Put six together to learn the toy (a Defias disguise for 10 minutes)." },
		} },
	{ id = "torch", name = "Night Watchman's Torch", kind = "Quest", quest = 98372, icon = 280612,
		about = "A slain Night Watch guard in Duskwood. Any level, both factions.",
		steps = {
			{ "Find the slain Night Watch Guard", tip = "He can be at any of ten places. Click again for the next one.",
				spots = { { 1431, 0.210, 0.320, "Raven Hill Cemetery, top" }, { 1431, 0.209, 0.344, "Raven Hill Cemetery" },
					{ 1431, 0.237, 0.334, "Raven Hill Cemetery, east" }, { 1431, 0.170, 0.540, "Raven Hill" },
					{ 1431, 0.218, 0.726, "Inside a house" }, { 1431, 0.300, 0.674, "Vul'Gol Ogre Mound" },
					{ 1431, 0.459, 0.783, "Duskwood, south" }, { 1431, 0.478, 0.594, "Duskwood, middle" },
					{ 1431, 0.661, 0.341, "Duskwood, north-east" }, { 1431, 0.688, 0.697, "Tranquil Gardens Cemetery" } } },
			{ "An Unfortunate End", quest = 98372, item = 280612, tip = "Turn it in at once at the guard." },
		} },
	{ id = "symbols", name = "Traveler's Symbols", kind = "Toy", toy = 221315, icon = 221315,
		about = "A jumping puzzle in Blackrock Depths. Level 60. The toy puts up a sign you can write on (it lasts up to 1 hour). From the platform, a one-way drop leads toward Lord Incendius.",
		steps = {
			{ "Go to the platform east of the Ring of Law", tip = "Take the bridge north, over the lava. Jump from its railing to the wall platform, then to the rock ledge. A missed jump means starting again." },
			{ "Clear the Blazing Fireguards and Shadowforge Dwarves on the bridge" },
			{ "Jump to the hidden spot and take the symbols", item = 221315 },
			{ "Premo's Poise-Demanding Uniform", item = 221316, optional = true },
			{ "Student Fodder", item = 216619, optional = true, tip = "Keep it. If you eat it, this step is open again." },
		} },
	{ id = "banner", name = "Scarlet Banner", kind = "Mystery", item = 278030, icon = 278030,
		about = "Four echoes for the statues in the Scarlet Monastery library. Level 33+ for the Library.",
		steps = {
			{ "Graveyard Echo", item = 215426, tip = "Scarlet Monastery, Graveyard: about halfway in, on the left, in a fenced area near the southern tomb. Loot the grave.", unordered = true },
			{ "Arathi Echo", item = 215427, tip = "Go'shek Farm: behind the big barn on the north side. Loot the grave.", unordered = true, spots = { { 1417, 0.620, 0.540, "Go'shek Farm" } } },
			{ "Theramore Echo", item = 215428, tip = "The Theramore graveyard, over the bridge just outside the town. Loot the grave.", unordered = true,
				spots = { { 1445, 0.637, 0.425, "Dustwallow grave" } } },
			{ "Swamp Echo", item = 215425, tip = "By a tree at Splinterspear Junction, near the road from Deadwind Pass. Loot the grave.", unordered = true, spots = { { 1435, 0.168, 0.538, "Swamp of Sorrows" } } },
			{ "Give the echoes to the library statues", tip = "Library: after the first boss, go toward Arcanist Doan. Pass an alcove on the left, then take the next hall on the right. Warrior: Swamp. Mage: Arathi. Paladin: Theramore. Priest: Graveyard. A wrong echo means you must reset the dungeon. Have a campfire near." },
			{ "Scarlet Banner", item = 278030, tip = "Loot the banner in the middle of the room." },
		} },
	-- 3.2.10 (SecretChecklist 2.2.11, GPL-3.0-or-later, Calaglyn; facts in our own words): solved. The last step forges
	-- Eluvi'tor and gives the Shen'dorei Wisp pet: owning either one is found.
	{ id = "dawn", name = "Dawn Waker", kind = "Mystery", item = 284042, pet = 282291, icon = 264908,
		about = "A long Highborne chain that starts on Zephras Isle. It ends with the sword Eluvi'tor and the Shen'dorei Wisp pet.",
		steps = {
			{ "Ancient Heirloom ring", item = 264908, tip = "Top floor, Zephras Isle (Ailee Farheart, Skyborne only). Wear it for the later steps.",
				spots = { { 2521, 0.417, 0.234, "The ring" }, { 2521, 0.4283, 0.2345, "Ailee Farheart" } } },
			{ "Night Watchman's Torch", quest = 98372, item = 280612, tip = "See the Night Watchman's Torch secret." },
			{ "The Ancient Hilt", quest = 93161, tip = "Ruins of Ban'aethal. Wait until Altairus is asleep before you go in.", spots = { { 2521, 0.5813, 0.2406, "Ruins of Ban'aethal" } } },
			{ "Eluvi'ana", quest = 97029, item = 276188, tip = "The Ancient Skyborne Blade can be at five places. Then see Ealaane Nimbuswalker.",
				spots = { { 2521, 0.4894, 0.7268, "Blade spot 1" }, { 2521, 0.5040, 0.4430, "Blade spot 2" },
					{ 2521, 0.6625, 0.4315, "Blade spot 3" }, { 2521, 0.5990, 0.8220, "Blade spot 4" },
					{ 2521, 0.476, 0.719, "Blade spot 5 (mountainside)" },
					{ 2521, 0.6594, 0.7437, "Ealaane Nimbuswalker" } } },
			{ "Befouled Water Globe", item = 282337, tip = "About level 22. Horde: Baron Aquanis in Blackfathom Deeps, then Je'neu at Zoram'gar. Alliance: 20 Mathystra Amulet Fragments, use the amulet at the Darkshore water ruin, Baron Marinous, then Onu.",
				spots = { { 1440, 0.116, 0.342, "Horde: Zoram'gar" }, { 1439, 0.436, 0.764, "Alliance: Grove of the Ancients" } } },
			{ "Speak to the Highborne Spirit on Zoram Strand", tip = "Wear the ring, have the globe in your bags.",
				spots = { { 1440, 0.1568, 0.1933, "Highborne Spirit" } } },
			{ "Narassin's Tome", item = 282404, tip = "Tower of Althalaxx: kill Narassin for the Azsharan Key, open the strongbox.",
				spots = { { 1439, 0.564, 0.265, "Tower of Althalaxx" } } },
			{ "Show the hilt, Eluvi'ana and the tome to Mordent Evenshade", quest = 98642,
				tip = "Have Narassin's Tome in your bags when you speak with him. Some players also needed the Befouled Water Globe in their bags.", spots = { { 2652, 0.3505, 0.4649, "Mordent Evenshade" } } },
			{ "Star of Elune", item = 282548, unordered = true, tip = "Shen'dralar Vault, Feralas. Wear the ring to see it. Four players: each stands on an Ancient Switch and you press them at the same time. Then the vault opens. Level 50+ is best.",
				spots = { { 1444, 0.585, 0.716, "Shen'dralar Vault" }, { 1444, 0.585, 0.710, "Switch 1 (2nd floor)" },
					{ 1444, 0.573, 0.717, "Switch 2" }, { 1444, 0.597, 0.720, "Switch 3" }, { 1444, 0.611, 0.736, "Switch 4" } } },
			{ "Abyssal Mote", item = 282547, unordered = true, tip = "An Abyssal Chest under the water in Azshara. Needs the chain that ends with Azsharite.",
				spots = { { 1447, 0.660, 0.541, "Abyssal Chest" } } },
			{ "Tears of Anguish", item = 282431, count = 20, unordered = true, tip = "You need 20. After you speak to Mordent: drops from Anguished and Suffering Highborne at Lake Kel'theril. Not every time. You need not wear the ring.",
				spots = { { 1452, 0.536, 0.432, "Lake Kel'theril" } } },
			{ "Cleansed Water Globe", item = 282699, tip = "Shrine of Coalescence, Hyjal: bring the three items, use the globe from your bags. Then take it back to Mordent.",
				spots = { { 2482, 0.727, 0.372, "Shrine of Coalescence" }, { 2652, 0.3505, 0.4649, "Mordent Evenshade" } } },
			{ "Royal Seal of Eldre'Thalas in your bags", optional = true, tip = "From your class book quest in Dire Maul. Not needed to go on: it only gives a clue." },
			{ "Speak to Prince Tortheldrin in Dire Maul", optional = true, tip = "Wear the seal. Not needed to go on: he only gives a clue and sends you to Lorekeeper Lydros." },
			{ "Speak to Lorekeeper Lydros", tip = "He points you to the Libram of Binding." },
			{ "Arcanum of Binding", item = 282707, tip = "First do Elven Legends (level 54+) to open the librams. The Dire Maul North library needs the Crescent Key from Pusillin (Dire Maul East). Bring the Libram of Binding, a Pristine Black Diamond, 2 Large Brilliant Shards and an Arcane Crystal to Lorekeeper Lydros." },
			{ "Scrawled Note from Tortheldrin", item = 283387 },
			{ "Quel'Serrar or Quel'Shalla in your group", tip = "One Paladin or Warrior in your group needs Quel'Serrar (The Forging of Quel'Serrar, Dire Maul). Quel'Shalla works too (see its own secret). A friend who already has one can come along." },
			{ "Forge Eluvi'tor at Altairus", item = 284042, pet = 282291, tip = "Zephras Isle. Bring a bigger group with a tank: Altairus hits hard. Put the bound Ancient Hilt down in front of him, then pull him. He breathes once and flies away. While his breath hits the hilt, the player with Eluvi'ana and the player with Quel'Serrar (or Quel'Shalla) both click the hilt (a 10 second channel). Then each player who did every step can loot Eluvi'tor. Have the hilt and the items from the earlier steps in your bags. The Shen'dorei Wisp pet then comes to your bags.",
				spots = { { 2521, 0.582, 0.246, "Altairus" } } },
		} },
	-- 3.3.4: not solved yet: what the Dawn Waker pet does next
	{ id = "wisdom", name = "Ancient Wisdom", kind = "Mystery", unsolved = true, icon = 282291,
		about = "The Shen'dorei Wisp pet from Dawn Waker reacts at old night elf places all over the world. Nobody knows yet what it leads to.",
		steps = {
			{ "Get the Shen'dorei Wisp", item = 282291, pet = 282291, tip = "The reward of the Dawn Waker secret." },
			{ "Take the wisp to old night elf places", unsolved = true, tip = "Call the pet first. Known so far: places in Ashenvale, Azshara, Darkshore, Desolace, Dire Maul, Eastern Plaguelands, Felwood, Feralas, the Hinterlands, Hyjal, Teldrassil, Winterspring and Zephras Isle." },
		} },
	-- 3.3.4: the glaive's quests have no known quest IDs yet, so its steps are text: the sword itself marks it found.
	{ id = "quelshalla", name = "Quel'Shalla, the Perfect Darkness", kind = "Mystery", item = 276786, icon = 276786,
		about = "A hidden chain that turns a glaive from The Barrow Deeps into a one-hand sword. Level 60 raid.",
		steps = {
			{ "Sonya's Darkened Glaive", item = 269027, tip = "Sonya Darkhallow in The Barrow Deeps can drop it, not every time. She is behind a locked door: someone in the raid needs the Brooch of the Wardens." },
			{ "Show the glaive to Maerion Thaelemaches", tip = "Mount Hyjal. Wear the glaive, or he does not talk about it.",
				spots = { { 2482, 0.6332, 0.2589, "Maerion Thaelemaches" } } },
			{ "Speak to Lorekeeper Lydros", tip = "In the library of Dire Maul. He studies the glaive." },
			{ "Go back to Maerion", tip = "He tells you which demon to fight with the glaive.",
				spots = { { 2482, 0.6332, 0.2589, "Maerion Thaelemaches" } } },
			{ "Wake Umbrinoth", tip = "The Barrow Deeps. Kill Sonya Darkhallow, then cast a resurrection spell on her body. Ask her to show you the way: a hidden passage opens." },
			{ "Quel'Shalla", item = 276786, tip = "Wear the glaive in the fight. Kill Umbrinoth's minions with it until it has fed enough, then kill Umbrinoth. How many minions it needs is not known yet." },
		} },
	{ id = "hunt", name = "Manual Scavenger Hunt", kind = "Mystery", unsolved = true, unordered = true, icon = 281358,
		about = "Stashes all over the world. Not solved yet; some things have moved.",
		steps = {
			{ "Night Watchman's Torch", quest = 98372, item = 280612, tip = "You need it as a tool." },
			{ "Keystone Fragment", items = { 281350, 284092, 284093 }, tip = "A barrel in the Undercity sewers.",
				spots = { { 1458, 0.2286, 0.3619, "Undercity sewers" } } },
			{ "Stone Key", item = 281358, tip = "Riverglades. In a small pack behind a sleeping Twilight Peon. Bring the Keystone Fragment.", spots = { { 2548, 0.2656, 0.4558, "Riverglades" } } },
			{ "Burnt Page (Dreadmaul Hold)", item = 281356, tip = "Needs the Stone Key.", spots = { { 1419, 0.4519, 0.1647, "Dreadmaul Hold" } } },
			{ "Burnt Page (Thoradin's Wall)", spots = { { 1417, 0.2269, 0.2417, "Thoradin's Wall" } } },
			{ "Brittle Key", item = 221324, tip = "A hidden stash in Stonetalon.", spots = { { 1442, 0.4071, 0.5275, "Stonetalon stash" } } },
			{ "Torn Page", item = 281347, tip = "The Traveler's Cache in Stranglethorn.", spots = { { 1434, 0.1443, 0.2715, "Traveler's Cache" } } },
			{ "Ancient Runestone", item = 281352, tip = "A stash in Alterac.", spots = { { 1416, 0.556, 0.483, "Alterac stash" } } },
			{ "Ringo's cave", tip = "Un'Goro Crater. Go in and light the Night Watchman's Torch: then you see a stash near Ringo.", spots = { { 1449, 0.5248, 0.5110, "Cave entrance" }, { 1449, 0.5216, 0.4964, "Ringo's cave" } } },
			{ "Skeletal Chest", tip = "Under the water in the Western Plaguelands.", spots = { { 1422, 0.616, 0.728, "Skeletal Chest" } } },
			{ "Other finds", tip = "A note in Stormwind, an orc in Redridge, a snake in the Deadmines.",
				spots = { { 1453, 0.6720, 0.8253, "Stormwind note" } } },
		} },
	-- 3.2.1 (SecretChecklist 2.2.4's new entry, our own words): the Horde partner of the Chicken Egg
	{ id = "slime", name = "Excitable Slime", kind = "Quest", quest = 97583, pet = 275682, icon = 275682, faction = "Horde",
		about = "The WRIGGLE. quest in the Undercity. Horde only. Its reward is a slime pet.",
		steps = {
			{ "Buy Nutritious Slime Sludge", item = 278265, tip = "From Boyle in the Undercity.",
				spots = { { 1458, 0.555, 0.641, "Boyle" } } },
			{ "/dance at an Excitable Slime in the canal", accepted = 97583, tip = "Do it again until chat says it wriggles. Stand on the edge, not in the sludge." },
			{ "WRIGGLE.", quest = 97583, pet = 275682, item = 275682, tip = "Click the slime to take the quest, then turn it in for the pet." },
		} },
	-- 3.2.1 (user picked it from HandyNotes: Rares, Treasures & Secrets Forever 1.7.4; facts only, our own words)
	{ id = "bloodymap", name = "Bloody Map", kind = "Quest", quest = 95682, item = 271745, icon = 271745, faction = "Horde",
		about = "A Dragonmaw chain in the Wetlands. Horde only, level 24+. Its reward is the Bloody Map (no known use yet) and a choice of bracers.",
		steps = {
			{ "Dragonmaw Rumors", quest = 95663, tip = "From Zaruk at the bottom of the stairs in Hammerfall.",
				spots = { { 1417, 0.740, 0.360, "Zaruk, Hammerfall" } } },
			{ "Find the new path", tip = "Cross the Thandol Span. Go south on the road past Dun Modr. Near the meeting stone by Thelgen Rock, a new path goes up the hill.",
				spots = { { 1437, 0.523, 0.660, "New path, Wetlands" } } },
			{ "Speak to the Deathstalker Agent", tip = "On the hills above the Dragonmaw camp. Turn in Dragonmaw Rumors and take Open the Maw.",
				spots = { { 1437, 0.514, 0.592, "Deathstalker Agent" } } },
			{ "Dragonmaw Dispatch", item = 284844, tip = "In the Excavation Site (a Wetlands dungeon): kill 2 Dragonmaw Saboteurs and 4 Dragonmaw Warders, then loot the dispatch." },
			{ "Open the Maw", quest = 95682, item = 271745, tip = "Go back to the Deathstalker Agent for the Bloody Map.",
				spots = { { 1437, 0.514, 0.592, "Deathstalker Agent" } } },
		} },
	-- 3.3.4 (user: "Take all", 22 Dec): five small secrets, facts only, our own words
	{ id = "strahnbrad", name = "Strahnbrad Mystery", kind = "Quest", quest = 95534, item = 277206, icon = 277206,
		about = "A cold forge in the Alterac Mountains hides a fire elemental. Level 25+. Its reward is the Brilliant Cloak.",
		steps = {
			{ "Singed Note", item = 213421, tip = "Drops from Syndicate Wizards and Argus Shadow Mages in the Alterac Mountains, not every time. Use it to start the quest." },
			{ "Light both bellows with fire damage", tip = "At the old forge in Strahnbrad. A fire spell or dynamite works. You see a flash when it is right.",
				spots = { { 1416, 0.6096, 0.4691, "Old forge" } } },
			{ "Kill the Ancient Fire Elemental", tip = "It comes to the forge. It hits hard, and fire does not hurt it.",
				spots = { { 1416, 0.6096, 0.4691, "Old forge" } } },
			{ "Strahnbrad Mystery", quest = 95534, item = 277206, tip = "Turn it in at Hillsbrad. Alliance: Kundric Zanden in Southshore. Horde: Shara Blazen in Tarren Mill.",
				spots = { { 1424, 0.4864, 0.5901, "Alliance: Kundric Zanden" }, { 1424, 0.6366, 0.2116, "Horde: Shara Blazen" } } },
		} },
	{ id = "silverwaves", name = "Silver of the Waves", kind = "Quest", quest = 86614, item = 281256, icon = 281256, faction = "Alliance",
		about = "A lost hair clip on the bottom of Loch Modan. Alliance only, level 13+. Its reward is the Repurposed Hair Band.",
		steps = {
			{ "Discarded Fishing Toolbox", accepted = 86614, item = 278051, tip = "Under the water in Loch Modan, at one of four places. It starts the quest.",
				spots = { { 1432, 0.4568, 0.4329, "Toolbox spot 1" }, { 1432, 0.4810, 0.3940, "Toolbox spot 2" },
					{ 1432, 0.4890, 0.5410, "Toolbox spot 3" }, { 1432, 0.5050, 0.5350, "Toolbox spot 4" } } },
			{ "Silver of the Waves", quest = 86614, item = 281256, tip = "Bring the hair clip to Khara Deepwater, by the lake near Thelsamar.",
				spots = { { 1432, 0.4028, 0.3928, "Khara Deepwater" } } },
		} },
	{ id = "whisperhorror", name = "Whispering Horror Residue", kind = "Quest", quest = 95328, icon = 268812, faction = "Horde",
		about = "An elite hides in a crypt in the west of Tirisfal Glades. Horde only, level 7+.",
		steps = {
			{ "Whispering Horror Residue", item = 268812, accepted = 95328, tip = "Kill the Whispering Horror, a level 13 elite, in the crypt. Bring a friend at a low level. Use the residue to start the quest.",
				spots = { { 1420, 0.0869, 0.6007, "Whispering Horror" } } },
			{ "Bring the residue to Father Lankester", quest = 95328, tip = "In the War Quarter of the Undercity.",
				spots = { { 1458, 0.4937, 0.1588, "Father Lankester" } } },
		} },
	{ id = "malignantroot", name = "Malignant Root", kind = "Mystery", item = 282283, icon = 282283, faction = "Alliance",
		about = "A rare in the Wetlands carries something the Greenwarden wants. The trade is Alliance only. Its reward is a good ring for about level 30.",
		steps = {
			{ "Rotheap Innards", item = 279537, tip = "Kill the Nightveiled Rotheap, a level 31 elite. It walks around the Wetlands. You can trade the innards or mail them to another character.",
				spots = { { 1437, 0.2120, 0.4320, "Nightveiled Rotheap" }, { 1437, 0.4200, 0.2870, "Nightveiled Rotheap" }, { 1437, 0.5410, 0.4060, "Nightveiled Rotheap" } } },
			{ "Malignant Root", item = 282283, tip = "Bring the innards to Rethiel the Greenwarden and pick the extra line when you talk.",
				spots = { { 1437, 0.5637, 0.4040, "Rethiel the Greenwarden" } } },
		} },
	{ id = "gustjumper", name = "Musical Gustjumper", kind = "Mystery", item = 268109, pet = 268109, icon = 268109,
		about = "Sing with the frogs on Zephras Isle to get one as a pet.",
		steps = {
			{ "/sing at a Musical Gustjumper", tip = "They sit on a rock at the top of the waterfall, on the road south from Thendal Village. Climb the log. Target a frog, then type /sing.",
				spots = { { 2521, 0.5151, 0.7219, "Musical Gustjumpers" } } },
			{ "Click the frog on the log", item = 268109, pet = 268109, tip = "The group goes away and one frog stays on the log for a short time. Be quick.",
				spots = { { 2521, 0.5151, 0.7219, "Musical Gustjumpers" } } },
		} },
	-- 3.3.6 (user: "Take all", 25 Dec): four more secrets, facts only, our own words
	{ id = "redbag", name = "Red Bag and Sun Shades", kind = "Quest chain", quest = 84213, icon = 208424,
		about = "A quest chain that starts at a buried mech in Tanaris. Level 55 for the Red Bag (16 slots), level 58 and a group of five for the Sun Shades. Both factions.",
		steps = {
			{ "Beach Bot", quest = 84135, tip = "On the beach in the far south of Tanaris. Click the half-buried mech, then its hatch. You get a drink with three uses that makes you swim much faster.",
				spots = { { 1446, 0.592, 0.915, "Half-buried mech" } } },
			{ "Mechanical Romance", quest = 84137, tip = "Take it from the mech. Use the drink and swim straight south to the oil rig. Sebastian Jurgens is on the top deck.",
				spots = { { 1446, 0.592, 0.996, "Sebastian Jurgens" } } },
			{ "Frosty Favors", quest = 84138, tip = "Take it from Sebastian and bring it to Nami in Everlook.",
				spots = { { 1452, 0.613, 0.369, "Nami" } } },
			{ "Red Bag Blues", quest = 84146, tip = "Take it from Nami. Follow the path up to the crashed camp and click the red bag on the table. That is your 16-slot bag. You can stop here if you only want the bag.",
				spots = { { 1428, 0.530, 0.245, "Red bag" } } },
			{ "Poacher's Den", quest = 84211, tip = "From level 58, the red bag has another quest. The Blackrock and Sulfuron Smugglers drop what you need: 5 patch applicators and 5 flanges. Bring them to Nami.",
				spots = { { 1428, 0.470, 0.272, "Smugglers' camp" }, { 1452, 0.613, 0.369, "Nami" } } },
			{ "Bookin' it Back", quest = 84212, tip = "Take it from Nami and go back to Sebastian on the oil rig.",
				spots = { { 1446, 0.592, 0.996, "Sebastian Jurgens" } } },
			{ "Rift Away", quest = 84213, tip = "Take it from Sebastian and use the teleporter on the second floor of the rig. Use the Distant Communication Device where you land. Bring five players: Harvest Golem V000-A has more than 200,000 health. Hand the quest in at the mech arm.",
				spots = { { 1436, 0.535, 0.399, "Alliance: Westfall" }, { 1420, 0.536, 0.572, "Horde: Tirisfal Glades" } } },
		} },
	{ id = "postal", name = "Hyjal Postal Satchel", kind = "Quest chain", quest = 93269, item = 260307, icon = 260307,
		about = "Lost mail on Mount Hyjal. Level 56, both factions. Its rewards are an 18-slot bag and the Hyjal Postal Clasp, a trinket that makes you run and swim 5% faster.",
		steps = {
			{ "Mending Communications: take it from Sebelia", accepted = 93197, tip = "The innkeeper at the summit camp on Mount Hyjal. The way there goes through Darkwhisper Gorge, with level 60 elites.",
				spots = { { 2482, 0.709, 0.515, "Sebelia" } } },
			{ "Mending Communications", quest = 93197, tip = "Bring the mail to Innkeeper Vizzie in Everlook.",
				spots = { { 1452, 0.614, 0.388, "Innkeeper Vizzie" } } },
			{ "Unfrozen Deliveries", quest = 93406, item = 258323, count = 4, tip = "Take it from Vizzie. Loot 4 Missing Mail from the Ice Thistle Yetis in the hills north of Everlook. About one yeti in ten has one. Then go back to Vizzie.",
				spots = { { 1452, 0.580, 0.332, "Ice Thistle Yetis" }, { 1452, 0.614, 0.388, "Innkeeper Vizzie" } } },
			{ "Top of the Post", quest = 93269, tip = "Take it from Vizzie and go back to Sebelia for the bag and the trinket.",
				spots = { { 2482, 0.709, 0.515, "Sebelia" } } },
		} },
	{ id = "lyn", name = "Lyn the Ignored", kind = "Hidden boss", icon = 275989,
		about = "A hidden boss in the City of Dalaran. A group of about level 30. One of you needs the key and the tome.",
		steps = {
			{ "Dalaran Sewer Key", item = 277507, unordered = true, tip = "It opens the dungeon. Alliance: take An Alarming Request from Emissary Jacques in Southshore. Horde: do Key to the City, Dalaran Patrols and Blood in the Streets for Magus Wordeen Voidglare in Tarren Mill. Then take Heart of Disruption from the Image of Archmage Modera: she gives you the key.",
				spots = { { 1424, 0.483, 0.600, "Alliance: Emissary Jacques" }, { 1424, 0.616, 0.209, "Horde: Magus Wordeen Voidglare" },
					{ 1416, 0.143, 0.596, "Image of Archmage Modera" } } },
			{ "Black Tome", item = 276561, tip = "In Shadowfang Keep. Kill Archmage Arugal, then take the tome from the table in his room.",
				spots = { { 1421, 0.448, 0.678, "Shadowfang Keep" } } },
			{ "Tome of Dalaran", item = 275989, tip = "Use the Black Tome at the Leyline Focus, a blue crystal in the town hall of Ambermill.",
				spots = { { 1421, 0.634, 0.643, "Leyline Focus" } } },
			{ "Kill Lyn the Ignored", boss = 3310, tip = "In the City of Dalaran, go past Atrexis and clear the room with the market stalls. Click the small pink circle with the Tome of Dalaran in your bags. Remove his curse.",
				spots = { { 1416, 0.085, 0.592, "City of Dalaran" } } },
		} },
	{ id = "tashkal", name = "Ta'shkal", kind = "Hunter pet", icon = 276909, class = "HUNTER",
		about = "A secret cat on Mount Hyjal that attacks fast. Hunters only. It is level 57 or 58, and you cannot tame a pet above your own level.",
		steps = {
			{ "Corrupted Cat Figurine", item = 276909, tip = "Under water, in one of the green fel pools around Felblood Scar.",
				spots = { { 2482, 0.440, 0.820, "Fel pool 1" }, { 2482, 0.440, 0.832, "Fel pool 2" }, { 2482, 0.483, 0.827, "Fel pool 3" }, { 2482, 0.482, 0.781, "Fel pool 4" },
					{ 2482, 0.475, 0.773, "Fel pool 5" }, { 2482, 0.475, 0.745, "Fel pool 6" }, { 2482, 0.444, 0.758, "Fel pool 7" }, { 2482, 0.432, 0.750, "Fel pool 8" } } },
			{ "Tame Ta'shkal", petName = "Ta'shkal", tip = "Dismiss your pet and keep a stable slot free. Click the Lonely Lantern: Ta'shkal comes. This uses up the figurine. If another hunter has just called the cat, wait before you click.",
				spots = { { 2482, 0.265, 0.650, "Lonely Lantern" } } },
		} },
	-- 3.3.6 (user: "Take all", 25 Dec, evening): five more, facts only, our own words
	{ id = "coldflame", name = "Coldflame Saber", kind = "Hidden item", item = 276631, icon = 276631, class = "MAGE",
		about = "A sword from Shadowfang Keep that a scroll turns into a better one. Mages only, about level 21. It deals extra fire damage to frozen targets.",
		steps = {
			{ "Blade of Silverlaine", item = 273637, unordered = true, tip = "Baron Silverlaine in Shadowfang Keep drops it, not every time. Keep it: do not sell it.",
				spots = { { 1421, 0.448, 0.678, "Shadowfang Keep" } } },
			{ "Scroll of the Saber", item = 277490, unordered = true, tip = "Cast Comprehend Scroll on Untranslated Scrolls that need 15 Comprehension or more. This scroll is rare, so it can take many tries." },
			{ "Use the scroll on the blade", item = 276631, tip = "Have both in your bags, then use the Scroll of the Saber on the Blade of Silverlaine." },
		} },
	{ id = "wolfsbane", name = "Wolfsbane", kind = "Quest chain", quest = 95140, item = 267369, icon = 267369, faction = "Horde", class = "PALADIN",
		about = "A quest chain for Forsaken paladins, level 20. Its reward is a two-hand sword that hits wolves and worgen harder.",
		steps = {
			{ "Diplomatic Incident", quest = 91858, tip = "The chain starts at Bandarion Keep." },
			{ "Lumina Windsinger", quest = 91862, tip = "Follow the chain to Fenris Isle in Silverpine Forest and free Lumina. Later she stands in the Sepulcher.",
				spots = { { 1421, 0.434, 0.410, "Lumina Windsinger" } } },
			{ "The Debt", quest = 95034, tip = "Go on with Lumina's quests until she offers A Moon-Kissed Blade.",
				spots = { { 1421, 0.434, 0.410, "Lumina Windsinger" } } },
			{ "Seeking the Kor Gem", quest = 95042, unordered = true, tip = "Take it from Ulric Frostveil at Zoram'gar Outpost first. The Corrupted Kor Gem drops in and around Blackfathom Deeps. He gives you the Purified Kor Gem for it.",
				spots = { { 1440, 0.1186, 0.3446, "Ulric Frostveil" }, { 1440, 0.145, 0.142, "Blackfathom Deeps" } } },
			{ "A Moon-Kissed Blade", quest = 95036, tip = "Bring three things to Trevan Rol in the Sepulcher: the Purified Kor Gem, the Enchanted Silver Ingot from Archmage Arugal's room in Shadowfang Keep, and the Whitestone Oak Lumber from the Goblin Woodcarvers in the Deadmines.",
				spots = { { 1421, 0.448, 0.678, "Shadowfang Keep" }, { 1436, 0.425, 0.717, "The Deadmines" }, { 1421, 0.434, 0.411, "Trevan Rol" } } },
			{ "Ott's Masterwork", quest = 95125, tip = "Ott, the weaponsmith in Tarren Mill, forges the blade.",
				spots = { { 1424, 0.6043, 0.2618, "Ott" } } },
			{ "The Moonsilver Blade", quest = 95126, tip = "Take the blade back to Trevan Rol.",
				spots = { { 1421, 0.434, 0.411, "Trevan Rol" } } },
			{ "Old Fire-Eye", quest = 95140, tip = "Take it from Lumina. Kill Old Fire-Eye in the south of Silverpine Forest with the Moonsilver Blade, then go back to her.",
				spots = { { 1421, 0.434, 0.410, "Lumina Windsinger" } } },
		} },
	{ id = "serpent", name = "Serpent Form", kind = "Hidden look", icon = 6473, class = "DRUID",
		about = "Five Fang pieces from Wailing Caverns turn your Cat Form into a snake. Druids only. It is only a look: your abilities stay the same, and it lasts while you wear all five.",
		steps = {
			{ "Armor of the Fang", item = 6473, unordered = true, tip = "Lord Pythas in Wailing Caverns.", spots = { { 1413, 0.460, 0.364, "Wailing Caverns" } } },
			{ "Leggings of the Fang", item = 10410, unordered = true, tip = "Lord Cobrahn in Wailing Caverns.", spots = { { 1413, 0.460, 0.364, "Wailing Caverns" } } },
			{ "Belt of the Fang", item = 10412, unordered = true, tip = "Lady Anacondra in Wailing Caverns.", spots = { { 1413, 0.460, 0.364, "Wailing Caverns" } } },
			{ "Footpads of the Fang", item = 10411, unordered = true, tip = "Lord Serpentis in Wailing Caverns.", spots = { { 1413, 0.460, 0.364, "Wailing Caverns" } } },
			{ "Gloves of the Fang", item = 10413, unordered = true, tip = "The smaller enemies in Wailing Caverns drop them, such as the Druids of the Fang. You can trade them until someone wears them.", spots = { { 1413, 0.460, 0.364, "Wailing Caverns" } } },
			{ "Wear all five and use Cat Form", worn = { 6473, 10410, 10412, 10411, 10413 }, tip = "This step ticks when you wear all five." },
		} },
	{ id = "coldrasp", name = "Coldrasp", kind = "Hunter pet", icon = 1132, class = "HUNTER",
		about = "A rare blue ghost wolf in the west of Tirisfal Glades. Hunters only, from level 12. Both factions can tame it.",
		steps = {
			{ "Tame Coldrasp", petName = "Coldrasp", tip = "It walks around near the mushroom ring in the Whispering Forest. Dismiss your pet and keep a stable slot free. Nobody knows yet how long it takes to come back.",
				spots = { { 1420, 0.197, 0.656, "Mushroom ring" }, { 1420, 0.195, 0.704, "Coldrasp, south" }, { 1420, 0.174, 0.688, "Coldrasp, south-west" }, { 1420, 0.160, 0.668, "Coldrasp, west" } } },
		} },
	-- 3.3.9 (user: "Take all"): the healers' legendary staff, as far as it is known; facts only, our own words
	{ id = "taldramir", name = "Taldramir, the Whispering Wood", kind = "Legendary", unsolved = true, item = 266153, icon = 266153, class = { "PRIEST", "SHAMAN", "DRUID" },
		about = "A legendary healer staff for priests, shamans and druids, level 60. It starts with a drop from Hyjal Summit. The last steps are not known yet.",
		steps = {
			{ "Twisted Bough of the World Tree", item = 266151, tip = "Nythus the Dreambound in Hyjal Summit drops it, not every time." },
			{ "Saturated Power", quest = 94859, tip = "Equip the Twisted Bough and speak with Noruu, upstairs in the tree building next to the inn. The Seed of the World Tree is at the bottom of the lake under Nordrassil. Bring something to breathe under water.",
				spots = { { 2482, 0.6892, 0.5067, "Noruu" }, { 2482, 0.743, 0.365, "Seed of the World Tree" } } },
			{ "Whispers of Power", quest = 94862, tip = "Go to Elaren Stargrove in Moonglade, by the moonwell at the Stormrage Barrow Dens.",
				spots = { { 1450, 0.7077, 0.5672, "Elaren Stargrove" } } },
			{ "Communing with Dreamers", quest = 94874, tip = "Use the staff on five Slumbering Druids in the barrow den. Then speak with Zavirax close by.",
				spots = { { 1450, 0.6698, 0.6478, "Zavirax" } } },
			{ "The Cloud of Darkness", quest = 95073, tip = "Listen to Zavirax's story.", spots = { { 1450, 0.6698, 0.6478, "Zavirax" } } },
			{ "Sharing Knowledge", quest = 94916, tip = "Go back to Elaren Stargrove.", spots = { { 1450, 0.7077, 0.5672, "Elaren Stargrove" } } },
			{ "The Bookworm", quest = 94922, tip = "Find Umber. He walks between the houses of Nighthaven.", spots = { { 1450, 0.4481, 0.3562, "Umber" } } },
			{ "The Book Thief", quest = 95013, tip = "Catch the imp that stole the book. It runs over colored spores. Remove a disease from it on orange, a poison on green or a curse on purple: that stuns it. Take the book back to Elaren Stargrove.",
				spots = { { 1450, 0.4481, 0.3562, "Umber" }, { 1450, 0.7077, 0.5672, "Elaren Stargrove" } } },
			{ "Undying Leaves", item = 266436, count = 25, unordered = true, tip = "For Zavirax. You need 25. The bosses of Hyjal Summit drop them.",
				spots = { { 1450, 0.6698, 0.6478, "Zavirax" } } },
			{ "Six ritual vessels", unordered = true, tip = "For Elaren's quest Make a Deal. Players with 300 skill make one each: Alchemy, Blacksmithing, Enchanting, Engineering, Leatherworking and Tailoring. The crafting vendors at the Azeroth Commerce Authority in Redridge (Alliance) or at Durotar Supply and Logistics near the Crossroads (Horde) give the letters that start them. Perhaps only priests, shamans and druids can learn the recipes: ask before you trade a letter.",
				spots = { { 1450, 0.7077, 0.5672, "Elaren Stargrove" } } },
			{ "Finish the staff", item = 266153, unsolved = true, tip = "Nobody knows yet how it ends." },
		} },
	{ id = "firstmate", name = "First Mate Band", kind = "Mystery", unsolved = true, unordered = true, icon = 284715,
		about = "A ring that belongs to a set of two, Partners in Crime. Nobody has found the second ring yet.",
		steps = {
			{ "First Mate Band", item = 284715, tip = "Mr. Smite in the Deadmines drops it, not every time. From level 17. Keep it in your bank.",
				spots = { { 1436, 0.425, 0.717, "The Deadmines" } } },
			{ "Band of the Better Half", item = 284716, unsolved = true, tip = "Nobody knows yet where it comes from." },
		} },
	-- 3.3.10 (user: "All plus the warning", 28 Dec): four small ones, facts only, our own words
	{ id = "applejack", name = "Applejack Still", kind = "Quest", quest = 91738, icon = 247824, faction = "Alliance",
		about = "A still above the lake in Elwynn Forest turns apples into Thunder Applejack. A sergeant wants the bottle. Alliance only, level 7+.",
		steps = {
			{ "Buy 4 Shiny Red Apples", item = 4536, count = 4, tip = "Tharynn Bouden in Goldshire sells them.",
				spots = { { 1429, 0.418, 0.672, "Tharynn Bouden" } } },
			{ "Thunder Applejack", item = 247824, tip = "Click the still on the hill at Thunder Falls, with 4 apples and one free bag slot. You do not need Cooking.",
				spots = { { 1429, 0.246, 0.580, "Applejack Still" } } },
			{ "An Apple Treat", quest = 91738, item = 247824, tip = "Bring the bottle to Sergeant De Vries at the Westbrook Garrison. He has the quest only when you carry the bottle and are level 7 or higher.",
				spots = { { 1429, 0.241, 0.732, "Sergeant De Vries" } } },
		} },
	{ id = "whimsyfin", name = "Savory Whimsyfin Delight", kind = "Recipe", icon = 251525,
		about = "A meal that turns you into something else for an hour. You need Cooking 85.",
		steps = {
			{ "Recipe: Savory Whimsyfin Delight", item = 251526, tip = "Enemies all over the Redridge Mountains drop it, very rarely. Players sell it at the auction house too." },
			{ "Catch a Whimsyfin and buy Mild Spices", tip = "Fish in the Whimsyfin schools in the Redridge Mountains, such as in the small lake in the east, by the murloc village. Cooking vendors sell the spices." },
			{ "Cook a Savory Whimsyfin Delight", item = 251525, tip = "Eat it and see what you become. It ends when you die or change your form." },
		} },
	{ id = "drunkendwarf", name = "The Drunken Dwarf", kind = "Mystery", unsolved = true, unordered = true, icon = 274616,
		about = "A hidden inn in the mountains above Dun Algaz. Nobody knows how to open its cellar.",
		steps = {
			{ "Aetherstill Spirits", item = 274616, tip = "Walk up the slope behind the building near the orc camp in Dun Algaz and follow the mountain path to the inn. Take care at the edges. The free drink from the bartender is gone after 45 seconds.",
				spots = { { 1437, 0.485, 0.750, "Start of the mountain path" }, { 1437, 0.530, 0.796, "The Drunken Dwarf" } } },
			{ "Open the cellar", unsolved = true, tip = "It is locked. Nobody has found a key yet." },
		} },
	-- (no waypoint: the way there kills)
	{ id = "submarines", name = "Sunken Gnomish Submarines", kind = "Mystery", unsolved = true, icon = 10506,
		about = "Three wrecks lie in the deep sea west of the Wetlands. Nobody knows what they are for. Hardcore: do not go there. Sharks stun you and kill fast.",
		steps = {
			{ "Find out what the wrecks are for", unsolved = true, tip = "One lies far off the coast of Menethil Harbor, two more are farther out in the open sea. No quest and no reward is known. The sharks there stun you and take 10% of your health every 2 seconds." },
		} },
	-- 3.2 (user): the Chicken Egg is the last entry
	{ id = "egg", name = "Chicken Egg", kind = "Quest", quest = 3861, pet = 11110, icon = 11110, faction = "Alliance",
		about = "The CLUCK! quest. Alliance only.",
		steps = {
			{ "/chicken at a farm chicken until it offers CLUCK!", accepted = 3861, tip = "Keep doing /chicken at it. It can take many tries. The chickens next to Farmer Saldean in Westfall work well: he sells the feed.",
				spots = { { 1436, 0.562, 0.318, "Saldean's Farm chickens" } } },
			{ "Buy Special Chicken Feed", item = 11109, tip = "From Farmer Saldean in Westfall.",
				spots = { { 1436, 0.560, 0.312, "Farmer Saldean" } } },
			{ "CLUCK!", quest = 3861, pet = 11110, item = 11110, tip = "Go back to the same chicken, /chicken again, then give it the feed. Done when you own the pet." },
		} },
}
-- the counter also has the secret with a page of its own
local OTHER_SECRETS = {
	{ id = "library", name = "Greater Friend of the Library", quests = { 79536, 82208, 84394 } },
}

local function anyDone(list)
	for _, q in ipairs(list or {}) do if questDone(q) then return true end end
	return false
end
local function stepItems(s)
	if s.items then return s.items end
	return s.item and { s.item } or nil
end
local function itemsHeld(s)
	local need = s.count or 1
	for _, id in ipairs(stepItems(s) or {}) do if itemCount(id) >= need then return true end end
	return false
end
local function hasToy(id)
	local fn = rawget(_G, "PlayerHasToy")
	if type(fn) == "function" then
		local ok, v = pcall(fn, id)
		if ok and v == true then return true end
	end
	return itemCount(id) > 0
end
-- 3.2.4 (SecretChecklist 2.2.5, GPL-3.0-or-later, Calaglyn; its IsPetFromItemOwned, our own code): CLUCK! and
-- WRIGGLE. can be done again, so the game does not keep them done. Owning the pet the quest gives counts as done.
-- The pet's species comes from its item (C_PetJournal), else the item's spell in the companion list.
local function petOwned(itemID)
	if type(itemID) ~= "number" then return false end
	local pj = rawget(_G, "C_PetJournal")
	if type(pj) == "table" and pj.GetPetInfoByItemID and pj.GetNumCollectedInfo then
		local ok, species = pcall(function() return select(13, pj.GetPetInfoByItemID(itemID)) end)
		if ok and type(species) == "number" and species > 0 then
			local ok2, owned = pcall(pj.GetNumCollectedInfo, species)
			if ok2 and type(owned) == "number" then return owned > 0 end
		end
	end
	local num, info = rawget(_G, "GetNumCompanions"), rawget(_G, "GetCompanionInfo")
	if type(num) == "function" and type(info) == "function" then
		local getSpell = (C_Item and C_Item.GetItemSpell) or rawget(_G, "GetItemSpell")
		local ok, spell = pcall(function() return getSpell and select(2, getSpell(itemID)) end)
		if not (ok and spell) then return false end
		for i = 1, num("CRITTER") or 0 do
			local _, _, critterSpell = info("CRITTER", i)
			if critterSpell == spell then return true end
		end
	end
	return false
end
api.guidePetOwned = petOwned -- (tests)
local function playerFaction()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	return type(f) == "string" and f or nil
end
local CLASS_ONLY = { HUNTER = "Hunter only", MAGE = "Mage only", PALADIN = "Paladin only", DRUID = "Druid only" }
-- a secret this character cannot do: "Horde only", "Hunter only"; else nil
local function notForYou(e)
	local f = playerFaction()
	if e.faction and f and e.faction ~= f then return e.faction .. " only" end
	if e.class then
		local class = UnitClass and select(2, UnitClass("player"))
		if type(class) == "string" and not isSecret(class) then
			-- 3.3.9: a list: for any of these classes
			if type(e.class) == "table" then
				for _, c in ipairs(e.class) do if c == class then return nil end end
				return "Other classes only"
			end
			if class ~= e.class then return CLASS_ONLY[e.class] end
		end
	end
end
local function petNamed(name)
	local n = UnitName and UnitName("pet")
	return type(n) == "string" and not isSecret(n) and n == name
end

local function wearsAll(ids)
	local fn = C_Item and C_Item.IsEquippedItem or IsEquippedItem
	for _, id in ipairs(ids) do
		local ok, v = try(fn, id)
		if not ok or isSecret(v) or not v then return false end
	end
	return true
end

-- 3.2.2: this character's kept steps for a secret (nil before login)
local progressWho
local function progressOf(id)
	if type(db) ~= "table" then return nil end
	if type(db.secretsProgress) ~= "table" then db.secretsProgress = {} end
	progressWho = progressWho or playerKey(db.secretsProgress)
	if not progressWho then return nil end
	local mine = db.secretsProgress[progressWho]
	if type(mine) ~= "table" then mine = {}; db.secretsProgress[progressWho] = mine end
	local t = mine[id]
	if type(t) ~= "table" then t = {}; mine[id] = t end
	return t
end

-- every step: "done", "bag" (the item is here, the quest to turn in) or "open"
local function secretState(e)
	local states = {}
	for i, s in ipairs(e.steps) do
		local quests = s.quests or (s.quest and { s.quest })
		if s.accepted and (questInLog(s.accepted) or questDone(s.accepted)) then
			states[i] = "done"
		elseif quests then
			states[i] = (anyDone(quests) or (s.pet and petOwned(s.pet))) and "done" or itemsHeld(s) and "bag" or "open"
		elseif stepItems(s) then
			states[i] = (itemsHeld(s) or (s.pet and petOwned(s.pet))) and "done" or "open"
		elseif (s.petName and petNamed(s.petName)) or (s.worn and wearsAll(s.worn)) then
			states[i] = "done"
		else
			states[i] = "open"
		end
	end
	local kept = e.id and progressOf(e.id)
	if kept then
		for i, s in ipairs(e.steps) do
			if states[i] == "done" then kept[i] = true
			elseif kept[i] == true and not s.unsolved then states[i] = "done" end
		end
	end
	local found
	if e.toy then found = hasToy(e.toy)
	elseif e.quest then found = questDone(e.quest) or (e.pet and petOwned(e.pet)) or (e.item and itemCount(e.item) > 0) or false
	elseif e.item then found = itemCount(e.item) > 0 or (e.pet and petOwned(e.pet)) or false
	else found = states[#e.steps] == "done" end -- (a boss or a pet: its last step)
	-- a later done step: the ones before it are done (not optional ones, not unordered ones)
	if not e.unordered then
		local last = 0
		for i, s in ipairs(e.steps) do if states[i] == "done" and not s.optional then last = i end end
		if found then last = #e.steps end
		for i = 1, last do
			local s = e.steps[i]
			if not s.optional and not s.unordered and not s.unsolved then states[i] = "done" end
		end
	end
	if e.unsolved and not (e.item and itemCount(e.item) > 0) then found = false end
	return states, found
end

local function secretFound(e)
	if e.steps then local _, found = secretState(e) return found end
	return anyDone(e.quests)
end
local function secretsCount()
	local found, total = 0, 0
	for _, list in ipairs({ SECRETS, OTHER_SECRETS }) do
		for _, e in ipairs(list) do
			if not notForYou(e) then
				total = total + 1
				if secretFound(e) then found = found + 1 end
			end
		end
	end
	return found, total
end
api.guideSecretsCount = secretsCount

-- a click: the next spot of the step in turn
local spotTurn = {}
local function spotClick(key, spots)
	return function()
		local i = (spotTurn[key] or 0) % #spots + 1
		spotTurn[key] = i
		local p = spots[i]
		waypoint(p[1], p[2], p[3], #spots > 1 and ("%s (%d of %d)"):format(p[4], i, #spots) or p[4])
	end
end

local function itemIcon(id)
	if type(id) == "string" then return id end -- a texture path
	local fn = C_Item and C_Item.GetItemIconByID or GetItemIcon
	local ok, icon = try(fn, id)
	return ok and icon or "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\Icons\\Question"
end

-- 3.3.4: the step to do now: one whose item you carry, else the first open one (not optional, not unsolved)
local function nextStepOf(e, states)
	local first
	for i, s in ipairs(e.steps) do
		if states[i] == "bag" then return i end
		if states[i] == "open" and not s.optional and not s.unsolved and not first then first = i end
	end
	return first
end
local function mapName(id)
	local ok, info = try(C_Map and C_Map.GetMapInfo, id)
	return ok and type(info) == "table" and type(info.name) == "string" and not isSecret(info.name) and info.name or nil
end
-- the zones of a step's spots: "Westfall, The Barrens"
local function stepPlace(s)
	local names, seen = {}, {}
	for _, p in ipairs(s.spots or {}) do
		local n = mapName(p[1])
		if n and not seen[n] then seen[n] = true; names[#names + 1] = n end
	end
	return #names > 0 and #names <= 2 and table.concat(names, ", ") or names[1]
end
-- what to do at a step: { title, text, onClick } (the card with the Waypoint button)
local function stepCard(e, i, bag)
	local s = e.steps[i]
	local p = s.spots and s.spots[1]
	local title = p and (#s.spots > 1 and ("%s, %d spots"):format(p[4], #s.spots) or ("%s, %.1f, %.1f"):format(p[4], p[2] * 100, p[3] * 100))
	local text = s.tip or e.about
	if bag then text = "In your bags: turn it in. " .. (s.tip or "") end
	return { title = title or s[1], text = text, onClick = s.spots and spotClick(e.id .. i, s.spots) or nil }
end
-- every secret of your faction: { id, name, kind, about, icon, found, unsolved, unordered, have, need, next,
-- steps = { { name, state = "done"|"next"|"todo", place, optional, tip } } , card }
function api.guideSecretList()
	local out = {}
	for _, e in ipairs(SECRETS) do
		if not notForYou(e) then
			local states, found = secretState(e)
			local at = not found and nextStepOf(e, states) or nil
			local x = { id = e.id, name = e.name, kind = e.kind, about = e.about, icon = itemIcon(e.icon), found = found,
				unsolved = e.unsolved, unordered = e.unordered, have = 0, need = 0, next = at, steps = {} }
			for i, s in ipairs(e.steps) do
				local d = states[i] == "done"
				if not s.optional then x.need = x.need + 1; if d then x.have = x.have + 1 end end
				x.steps[i] = { name = s[1], state = d and "done" or i == at and "next" or "todo", place = stepPlace(s),
					optional = s.optional, tip = s.tip, onClick = not d and s.spots and spotClick(e.id .. i, s.spots) or nil }
			end
			if at then x.card = stepCard(e, at, states[at] == "bag") end
			out[#out + 1] = x
		end
	end
	return out
end

local function secretRows()
	local rows = {}
	local found, total = secretsCount()
	rows[#rows + 1] = { nil, "Secrets", ("%d of %d found"):format(found, total), header = true, have = found, need = total,
		tip = { "Counts the secrets on this page and Greater Friend of the Library (the Library books page)." } }
	local showFound = not (db and db.secretsShowFound == false)
	local showOther = not (db and db.secretsOtherFaction == false)
	local first = (#rows == 1)
	for _, e in ipairs(SECRETS) do
		local states, isFound = secretState(e)
		local other = notForYou(e)
		if other and not showOther then states = nil end
		local stepsDone, stepsAll = 0, 0
		for i, s in ipairs(e.steps) do
			if not s.optional then stepsAll = stepsAll + 1; if states and states[i] == "done" then stepsDone = stepsDone + 1 end end
		end
		local right = other or isFound and "found"
			or ("%s, %d of %d steps%s"):format(e.kind, stepsDone, stepsAll, e.unsolved and ", unsolved" or "")
		if states and (showFound or not isFound) then
			-- 3.2: each secret folds (db.secretsClosed[id], kept); a line between secrets
			-- 3.2 (user: steps under the Cozy Sleeping Bag): a found secret folds too, closed until you open it
			-- (db.secretsClosed[id] == false: opened by hand)
			local foldable = not other
			local closed
			if db and type(db.secretsClosed) == "table" then closed = db.secretsClosed[e.id] end
			local isOpen = closed == false or (closed == nil and not isFound)
			local id = e.id
			local fold
			if foldable then fold = not isOpen end
			-- 3.2 (user): a found secret keeps its own icon and its gold name ("found" on the right says it)
			rows[#rows + 1] = { other and ICON_NO or itemIcon(e.icon), e.name, right,
				other and GREY or GOLD, split = not first, big = true, trail = not e.unordered, have = stepsDone, need = stepsAll,
				fold = fold,
				clickHint = foldable and (isOpen and "Click: close" or "Click: open") or nil,
				onClick = foldable and function()
					if not db then return end
					db.secretsClosed = type(db.secretsClosed) == "table" and db.secretsClosed or {}
					db.secretsClosed[id] = isOpen
					refreshPage()
				end or nil,
				tip = { e.about, e.unsolved and { "Not solved yet: these are the steps found so far.", ORANGE[1], ORANGE[2], ORANGE[3] } or nil } }
			first = false
			if foldable and isOpen then
				local at = not isFound and nextStepOf(e, states) or nil
				for i, s in ipairs(e.steps) do
					local st = states[i]
					local text = "    " .. s[1] .. (s.optional and "  |cff999999(optional)|r" or "")
					local r = st == "done" and "done" or st == "bag" and "in your bags: turn it in" or s.unsolved and "unsolved"
						or (s.spots and (#s.spots > 1 and (#s.spots .. " spots") or "waypoint")) or ""
					local tip = {}
					if s.tip then tip[#tip + 1] = s.tip end
					if s.spots and #s.spots > 1 then tip[#tip + 1] = { "Each click: the next spot.", GREY[1], GREY[2], GREY[3] } end
					if not (s.quest or s.quests or s.accepted or s.boss or s.petName or s.worn or stepItems(s)) and not s.unsolved and not s.optional then
						tip[#tip + 1] = { "Ticks itself when a later step is done.", GREY[1], GREY[2], GREY[3] }
					end
					rows[#rows + 1] = { st == "done" and ICON_DONE or st == "bag" and ICON_BAG or s.unsolved and ICON_UNKNOWN or ICON_OPEN,
						text, r, st == "done" and GREEN or s.unsolved and ORANGE or nil,
						onClick = st ~= "done" and s.spots and spotClick(e.id .. i, s.spots) or nil,
						state = st == "done" and "done" or i == at and "next" or "todo", sub = stepPlace(s),
						card = i == at and stepCard(e, i, st == "bag") or nil,
						tip = #tip > 0 and tip or nil }
				end
			end
		end
	end
	return rows
end

-- a fight you won: the secret step of that boss is kept as done. True when there was one
local function bossWon(enc, success)
	if type(enc) ~= "number" or isSecret(enc) or isSecret(success) or (success ~= 1 and success ~= true) then return false end
	local any = false
	for _, e in ipairs(SECRETS) do
		for i, s in ipairs(e.steps) do
			local kept = s.boss == enc and progressOf(e.id)
			if kept then kept[i] = true; any = true end
		end
	end
	return any
end
api.guideBossWon = bossWon -- (tests)

-- the chat line when a secret is found for the first time
local function announceFound()
	if not db then return end
	db.secretsFound = type(db.secretsFound) == "table" and db.secretsFound or {}
	local who = playerKey(db.secretsFound) or "?" -- 3.2: with the surname
	local mine = type(db.secretsFound[who]) == "table" and db.secretsFound[who] or {}
	db.secretsFound[who] = mine
	local seen = mine.seen
	for _, list in ipairs({ SECRETS, OTHER_SECRETS }) do
		for _, e in ipairs(list) do
			if not mine[e.id] and not notForYou(e) and secretFound(e) then
				mine[e.id] = true
				-- the first look only learns what was found before (no chat line for old finds)
				if seen then
					DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverTrackerPlus|r |cffffd100Secret found: " .. e.name .. "!|r")
					if PlaySound and SOUNDKIT and SOUNDKIT.UI_EPICLOOT_TOAST then (root.playSound or pcall)(PlaySound, SOUNDKIT.UI_EPICLOOT_TOAST) end
				end
			end
		end
	end
	mine.seen = true
end
api.guideAnnounceSecrets = announceFound -- (tests)

---------------------------------------------------------------------------------------------------------------------
-- Settings > Guides (declared by Config.lua: api.declareGuidePages(kit))
---------------------------------------------------------------------------------------------------------------------
api.guideLegacyRows, api.guideBookRows = legacyRows, bookRows -- (tests)
api.guideSecretRows = secretRows -- (tests)
-- 3.2: for the newer guide pages (Chains.lua)
api.guideWaypoint, api.guideRowList, api.guideLegacyData = waypoint, rowList, legacyData
api.guideQuestDone, api.guideQuestInLog, api.guideItemCount = questDone, questInLog, itemCount
api.guideRefreshPage = function() refreshPage() end
api.guideGiverSpot, api.guideKnownSkills, api.guideProfessions = giverSpot, knownSkills, PROFESSIONS
function api.declareGuidePages(k)
	refreshPage = function() if k.refresh then pcall(k.refresh) end end
	-- 3.3.4 (the concept art's "Carry on"): your next step in each guide, on one page: the first tab of Quest chains
	k.page("carryon", "quests", "Carry on")
	k.pageByKey.carryon.cardTitle = "Where you stopped, and what comes next"
	k.pageByKey.carryon.section = "chains"
	k.custom("Carry on next step guides overview", rowList(function() return api.guideCarryRows and api.guideCarryRows() or {} end, nil, 60), true)
	k.page("legacy", "quests", "Legacy Challenges")
	k.pageByKey.legacy.cardTitle = "WoW Forever's Legacy Challenges"
	k.check("Show finished challenges", function() return db.legacyShowDone == true end,
		function(v) db.legacyShowDone = v and true or false; legacyAt = -100; refreshPage() end)
	k.help("hover a challenge to see what is left to do")
	k.check("Only challenges this character can do", function() return db.legacyOnlyMine == true end,
		function(v) db.legacyOnlyMine = v and true or false; refreshPage() end)
	k.help("hides challenges for another race, class or faction, or that need a profession you have not learned")
	k.check("Include professions you have not learned", function() return db.legacyWithProfs == true end,
		function(v) db.legacyWithProfs = v and true or false; refreshPage() end,
		function() return db.legacyOnlyMine == true end, 24)
	k.help("keeps challenges that need a profession this character can still learn")
	-- 3.2 filters
	k.heading("Filter")
	k.input("Search challenges", function() return db.legacySearch or "" end,
		function(v) db.legacySearch = v; refreshPage() end, 1, "a name, a word in the text or a step")
	k.choice("Progress", function()
		return { { "all", "All" }, { "started", "Started" }, { "notstarted", "Not started" }, { "almost", "Almost done (75%+)" } }
	end, function() return db.legacyProgress or "all" end, function(v) db.legacyProgress = v; refreshPage() end)
	k.help("finished challenges follow \"Show finished challenges\"")
	k.choice("Category", function()
		local list = { { "all", "All categories" } }
		for _, cat in ipairs(legacyData().categories) do list[#list + 1] = { cat.name, cat.name } end
		return list
	end, function() return db.legacyCategory or "all" end, function(v) db.legacyCategory = v; refreshPage() end)
	k.choice("Sort", function()
		return { { "game", "The game's order" }, { "progress", "Most done first" }, { "name", "By name" } }
	end, function() return db.legacySort or "game" end, function(v) db.legacySort = v; refreshPage() end)
	k.buttons("Clear the filters", {
		{ "Clear the filters", function()
			db.legacySearch, db.legacyProgress, db.legacyCategory, db.legacySort = nil, nil, nil, nil
			refreshPage()
		end, 140 },
	})
	-- 3.1.2: open or close every category at once (a click on a category opens or closes just that one)
	k.buttons("Open all close all categories", {
		{ "Open all", function() db.legacyClosed = {}; refreshPage() end, 110 },
		{ "Close all", function()
			db.legacyClosed = {}
			for _, cat in ipairs(legacyData().categories) do db.legacyClosed[cat.name] = true end
			refreshPage()
		end, 110 },
	})
	k.custom("Legacy challenges dungeon explorer achievements", rowList(legacyRows,
		"No Legacy Challenges found (or all are done).", 160), true)

	k.page("books", "quests", "Library books")
	k.pageByKey.books.cardTitle = "Books for the library"
	k.note("Find each book and take it to the librarian. Click a book or the librarian for a waypoint; hover it for more. ")
	k.check("Show collected books", function() return db.booksShowDone ~= false end,
		function(v) db.booksShowDone = v and true or false; refreshPage() end)
	k.help("books you have already turned in")
	k.custom("Library books friend of the library", rowList(bookRows, nil, 60), true)

	-- 3.2.10 (user): Craftsman's Writs, next to the library books
	k.page("writs", "quests", "Craftsman's Writs")
	k.pageByKey.writs.cardTitle = "Craftsman's Writs"
	k.note("Every writ, with what it costs you and what it pays. You can do each writ once per character. Click a writ for a waypoint to its customer; hover it for the cost. Prices come from your auction price addon.")
	if k.declared and k.declared[#k.declared] then k.declared[#k.declared].drawn = false end -- (stays under the drawn page)
	k.check("Show done writs", function() return db.writsShowDone ~= false end,
		function(v) db.writsShowDone = v and true or false; refreshPage() end)
	k.help("writs this character has already done")
	k.custom("Craftsmans writs journeyman expert artisan", rowList(writRows, nil, 160), true)

	-- 3.2 (user): the Sleeping bag page is part of Secrets now (secretRows)
	k.page("secrets", "quests", "Secrets")
	k.pageByKey.secrets.cardTitle = "WoW Forever's hidden toys, quests and mysteries"
	k.note("Steps tick themselves when you have the item or the quest is done. Click a step for a waypoint; hover it for more. Ideas from SecretChecklist.")
	k.check("Show found secrets", function() return db.secretsShowFound ~= false end,
		function(v) db.secretsShowFound = v and true or false; refreshPage() end)
	k.help("a found secret shows as one gold line; click it for its steps")
	k.check("Show the other faction's secrets", function() return db.secretsOtherFaction ~= false end,
		function(v) db.secretsOtherFaction = v and true or false; refreshPage() end)
	k.help("secrets only the other faction can do, shown as grey lines")
	k.buttons("Open all close all secrets", {
		{ "Open all", function()
			db.secretsClosed = {}
			for _, e in ipairs(SECRETS) do db.secretsClosed[e.id] = false end
			refreshPage()
		end, 110 },
		{ "Close all", function()
			db.secretsClosed = {}
			for _, e in ipairs(SECRETS) do db.secretsClosed[e.id] = true end
			refreshPage()
		end, 110 },
	})
	k.custom("Secrets toys mysteries cozy sleeping bag bedroll alcaz insignia night watchman torch chicken egg traveler symbols scarlet banner dawn waker scavenger hunt red bag sun shades hyjal postal satchel lyn dalaran tashkal hunter pet coldrasp wolf coldflame saber mage applejack still apple whimsyfin drunken dwarf tavern inn submarine wreck wolfsbane paladin serpent form druid first mate band",
		rowList(secretRows, nil, 120, { cards = true }), true)
end

ns.onLogin[#ns.onLogin + 1] = function()
	db = ns.db
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "ACHIEVEMENT_EARNED")
	pcall(f.RegisterEvent, f, "CRITERIA_UPDATE")
	pcall(f.RegisterEvent, f, "SKILL_LINES_CHANGED")
	f:SetScript("OnEvent", ftpTimed("Tracker/Guides", function() legacyAt = -100 end))
	-- secrets: a found one says so in the chat (looked at a moment after a quest, a bag or a toy change)
	local s = CreateFrame("Frame")
	for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_ACCEPTED", "BAG_UPDATE_DELAYED", "TOYS_UPDATED", "NEW_TOY_ADDED", "BANKFRAME_OPENED", "ENCOUNTER_END", "PLAYER_EQUIPMENT_CHANGED" }) do pcall(s.RegisterEvent, s, e) end
	pcall(s.RegisterUnitEvent, s, "UNIT_PET", "player")
	local after = C_Timer and C_Timer.After
	if type(after) ~= "function" then return end
	local pending = false
	s:SetScript("OnEvent", ftpTimed("Tracker/Guides", function(_, event, enc, _, _, _, success)
		if event == "ENCOUNTER_END" and not bossWon(enc, success) then return end
		if pending then return end
		pending = true
		after(2, function() pending = false; pcall(announceFound) end)
	end))
	after(8, function() pcall(announceFound) end)
end
