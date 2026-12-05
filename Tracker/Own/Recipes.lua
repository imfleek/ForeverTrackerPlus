-- ForeverTrackerPlus: our own tracker, phase 5 (OWN_TRACKER_PLAN.md): the Professions section (tracked recipes).
--
-- Blizzard's tracker is invisible with our own tracker, so its Professions section is too (user: "I don't see the
-- professions/tracked recipes"). This file reads the tracked recipes and their reagents; Frame.lua draws them under
-- the quests, with a "Professions" header as on Blizzard's tracker.
--
--   data      C_TradeSkillUI.GetRecipesTracked (recipes and recrafts) and GetRecipeSchematic: the recipe's name and
--             its basic reagents (each slot: the count you have of all its items, the count it needs).
--   clicks    left: open the recipe in its profession window. Shift+left: stop tracking it (as on Blizzard's tracker).
--             Right: a menu with both. Hover a reagent: its item tooltip.
--
-- RULE (tests/own_tracker_rules_test.lua): nothing here touches Blizzard's tracker; reads only.
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local ADDON, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local function itemName(id)
	local name
	if C_Item and C_Item.GetItemNameByID then
		local ok, n = pcall(C_Item.GetItemNameByID, id)
		if ok then name = n end
	end
	if not name and GetItemInfo then
		local ok, n = pcall(GetItemInfo, id)
		if ok then name = n end
	end
	if C_Item and C_Item.RequestLoadItemDataByID and not name then pcall(C_Item.RequestLoadItemDataByID, id) end
	return name
end

-- what you carry, with the reagent bank (as Blizzard's tracker counts it)
local function itemCount(id)
	if ItemUtil and ItemUtil.GetCraftingReagentCount then
		local ok, n = pcall(ItemUtil.GetCraftingReagentCount, id)
		if ok and type(n) == "number" then return n end
	end
	if C_Item and C_Item.GetItemCount then
		local ok, n = pcall(C_Item.GetItemCount, id, false, false, true)
		if ok and type(n) == "number" then return n end
	end
	if GetItemCount then
		local ok, n = pcall(GetItemCount, id)
		if ok and type(n) == "number" then return n end
	end
	return 0
end

local function basicType()
	return Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
end

---------------------------------------------------------------------------------------------------------------------
-- 3.2.2 (user picked idea 6): the recipe's colour for your skill (orange, yellow, green, grey; red: too high), as the
-- profession window shows it, and the chance of a skill point. The bands are SkillUpForever's (when it is loaded, its
-- live API; else our copy, Tracker/RecipeBands.lua, GPL-3.0-or-later, cjber). The chance is SkillUpForever's Model.Chance
-- way: certain below yellow, then (grey - skill) / (grey - yellow), none from grey.
-- (speed) a recipe's bands are found once (string.find) and kept; your skills are read once and kept until
-- SKILL_LINES_CHANGED. Nothing runs with no tracked recipe.
local COLORS = { red = { 1, 0.1, 0.1 }, orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 },
	grey = { 0.5, 0.5, 0.5 } }
local bandCache = {}
local function bandsOf(id)
	local b = bandCache[id]
	if b ~= nil then return b or nil end
	b = false
	local data = ns.recipeBands
	if type(id) == "number" and type(data) == "string" then
		local sl, o, y, g, gr = data:match(";" .. id .. ":(%d+),(%d+),(%d+),(%d+),(%d+);")
		if sl then b = { line = tonumber(sl), tonumber(o), tonumber(y), tonumber(g), tonumber(gr) } end
	end
	local su = rawget(_G, "SkillUpForever")
	local fn = type(su) == "table" and type(su.API) == "table" and su.API.RecipeSkill
	if b and type(fn) == "function" then
		local ok, live = pcall(fn, id)
		if ok and type(live) == "table" and type(live.grey) == "number" and type(live.yellow) == "number" then
			b = { line = b.line, live.orange or b[1], live.yellow, live.green or b[3], live.grey }
		end
	end
	bandCache[id] = b
	return b or nil
end
local skills -- [skillLine] = your skill with its bonus
local function skillFor(line)
	if not skills then
		skills = {}
		local names = ns.recipeSkillLines or {}
		if GetProfessions and GetProfessionInfo then
			local list = { pcall(GetProfessions) }
			for i = 2, #list + 1 do
				local index = list[i]
				if type(index) == "number" then
					local ok, name, _, rank, _, _, _, _, modifier = pcall(GetProfessionInfo, index)
					if ok and names[name] and type(rank) == "number" then
						skills[names[name]] = rank + (type(modifier) == "number" and modifier or 0)
					end
				end
			end
		end
	end
	return skills[line]
end
api.recipeSkillsChanged = function() skills = nil end
local function colorOf(b, skill)
	if skill < b[1] then return "red" end
	if skill < b[2] then return "orange" end
	if skill < b[3] then return "yellow" end
	if skill < b[4] then return "green" end
	return "grey"
end
-- { band, color = { r, g, b }, chance (0..1), skill } or nil
function api.recipeDifficulty(id)
	local b = bandsOf(id)
	if not b then return nil end
	local skill = skillFor(b.line)
	if not skill then return nil end
	local band = colorOf(b, skill)
	local chance = 0
	if band == "orange" then chance = 1
	elseif (band == "yellow" or band == "green") and b[4] > b[2] then chance = math.min(1, (b[4] - skill) / (b[4] - b[2])) end
	return { band = band, color = COLORS[band], chance = chance, skill = skill, bands = b }
end
ns.onLogin[#ns.onLogin + 1] = function()
	local f = CreateFrame("Frame")
	pcall(f.RegisterEvent, f, "SKILL_LINES_CHANGED")
	f:SetScript("OnEvent", ftpTimed("Tracker/Own/Recipes", function() skills = nil end))
end

-- { { id, recraft, name, icon, difficulty, reagents = { { itemID, name, have, need } } } }
function api.ownRecipes()
	local out = {}
	local ui = C_TradeSkillUI
	if not (ui and ui.GetRecipesTracked and ui.GetRecipeSchematic) then return out end
	for _, recraft in ipairs({ false, true }) do
		local ok, ids = pcall(ui.GetRecipesTracked, recraft)
		for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
			local okS, s = pcall(ui.GetRecipeSchematic, id, recraft)
			if okS and type(s) == "table" then
				local r = { id = id, recraft = recraft, name = s.name or ("Recipe " .. id), icon = s.icon, reagents = {},
					difficulty = api.recipeDifficulty(id) }
				for _, slot in ipairs(s.reagentSlotSchematics or {}) do
					if slot.reagentType == basicType() and type(slot.reagents) == "table" and slot.reagents[1] then
						local have, first = 0, nil
						for _, reagent in ipairs(slot.reagents) do
							if reagent.itemID then
								first = first or reagent.itemID
								have = have + itemCount(reagent.itemID)
							end
						end
						if first then
							r.reagents[#r.reagents + 1] = { itemID = first, name = itemName(first) or "...", have = have,
								need = tonumber(slot.quantityRequired) or 1 }
						end
					end
				end
				out[#out + 1] = r
			end
		end
	end
	return out
end

---------------------------------------------------------------------------------------------------------------------
-- Clicks and tooltips
local function untrack(self)
	if C_TradeSkillUI and C_TradeSkillUI.SetRecipeTracked then
		pcall(C_TradeSkillUI.SetRecipeTracked, self.recipeID, false, self.recraft and true or false)
	end
end
local function open(self)
	if C_TradeSkillUI and C_TradeSkillUI.OpenRecipe then pcall(C_TradeSkillUI.OpenRecipe, self.recipeID) end
end
local function onClick(self, button)
	if not self.recipeID then return end
	if button == "LeftButton" then
		if IsShiftKeyDown and IsShiftKeyDown() then untrack(self) else open(self) end
		return
	end
	if button == "RightButton" and api.contextMenu then
		api.contextMenu(self, function(_, root) -- our own menu (Menu.lua)
			root:CreateTitle(self.title or "")
			root:CreateButton(PROFESSIONS_OPEN_RECIPE or "Open recipe", function() open(self) end)
			root:CreateButton(PROFESSIONS_UNTRACK_RECIPE or "Stop tracking", function() untrack(self) end)
		end)
	end
end
api.ownRecipeClick = onClick -- for tests
local function onEnter(self)
	self.ftpTip = true; GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	if self.itemID and GameTooltip.SetItemByID then
		GameTooltip:SetItemByID(self.itemID)
	else
		GameTooltip:SetText(self.title or "", 1, 1, 1, 1, true)
		local d = self.difficulty
		if d then
			local c = d.color
			GameTooltip:AddLine(("Your skill %d: %s (%d / %d / %d / %d)"):format(d.skill, d.band, d.bands[1], d.bands[2], d.bands[3],
				d.bands[4]), c[1], c[2], c[3])
			GameTooltip:AddLine(("Skill point chance: %d%%"):format(math.floor(d.chance * 100 + 0.5)), c[1], c[2], c[3])
		end
		GameTooltip:AddLine("Click: open the recipe. Shift-click: stop tracking. Right-click: its menu.", 0.6, 0.6, 0.6, true)
	end
	GameTooltip:Show()
end
local function onLeave(self)
	if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
end

local clickers, used = {}, 0
-- a hover button over fs (a recipe title or a reagent line)
function api.ownRecipeClicker(parent, fs, recipe, itemID)
	used = used + 1
	local b = clickers[used]
	if not b then
		b = CreateFrame("Button", nil, parent)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetScript("OnClick", onClick)
		b:SetScript("OnEnter", onEnter)
		b:SetScript("OnLeave", onLeave)
		clickers[used] = b
	end
	b.recipeID, b.recraft, b.title, b.itemID, b.difficulty = recipe.id, recipe.recraft, recipe.name, itemID, recipe.difficulty
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", fs, "TOPLEFT")
	b:SetPoint("BOTTOMRIGHT", fs, "BOTTOMRIGHT")
	b:Show()
	return b
end
function api.ownRecipeClickersReset() used = 0 end
function api.ownRecipeClickersDone() for i = used + 1, #clickers do clickers[i]:Hide() end end
