-- ForeverTrackerPlus: an NPC's flat picture by its NPC ID (3.2.10, user: "Instead of the red dots for units, show a 2d
-- picture of the unit instead"), for the database's pins on the world map and the minimap.
-- The game draws a flat picture from a display ID only (SetPortraitTextureFromCreatureDisplayID), so one hidden model is
-- set to the NPC (SetCreature) and asked which display it shows (GetDisplayInfo), one NPC at a time. An answer is kept
-- in db.npcDisplays[npcID] (all characters), so each NPC is asked once. No answer: asked again after a minute.
-- Switch for the pins: db.unitPictures (Basics > Main), on by default. The RXP Tracker's target buttons use the same
-- answers whatever that switch says (api.npcDisplay; Objectives/circle/Models.lua).
local ftpTimed = (type((select(2, ...))) == "table" and (select(2, ...)).timedFn) or function(_, f) return f end -- (Bootstrap.lua: slow handlers written down)
local _, root = ...; local ns = root.tracker
if not ns or ns.disabled then return end
local api = ns.api

local WAIT, TRIES, RETRY = 2.5, 3, 60 -- seconds for one answer, asks in a row, seconds until it is asked again
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function now() return GetTime and GetTime() or 0 end
local function book()
	local db = ns.db
	if not db then return {} end
	db.npcDisplays = type(db.npcDisplays) == "table" and db.npcDisplays or {}
	return db.npcDisplays
end
local function canDraw() return ns.db ~= nil and type(SetPortraitTextureFromCreatureDisplayID) == "function" end
function api.npcFacesOn() return canDraw() and ns.db.unitPictures ~= false end

local queue, queued, later = {}, {}, {}
local model, frame, ask
local changed = false
local function display()
	local ok, d = pcall(model.GetDisplayInfo, model)
	return ok and type(d) == "number" and not isSecret(d) and d > 0 and d or nil
end
local function start(id, tries)
	ask = { id = id, at = now(), tries = tries }
	if model.ClearModel then pcall(model.ClearModel, model) end
	ask.before, model.ftpLoaded = display(), false
	if not pcall(model.SetCreature, model, id) then ask.at, ask.tries = -math.huge, TRIES end
end
local function makeModel()
	if model ~= nil then return model end
	local ok, m = pcall(CreateFrame, "PlayerModel", nil, UIParent)
	if not (ok and m and m.SetCreature and m.GetDisplayInfo) then model = false return false end
	model = m
	m:SetSize(1, 1)
	m:SetPoint("CENTER")
	m:SetAlpha(0) -- (a hidden model does not load)
	m.ftpLoaded = false
	pcall(m.SetScript, m, "OnModelLoaded", function(self) self.ftpLoaded = true end)
	return m
end
local function step()
	if ask then
		local d = display()
		if d and (model.ftpLoaded or d ~= ask.before) then
			book()[ask.id] = d
			queued[ask.id], ask, changed = nil, nil, true
			local objectives = root.objectives
			if objectives and objectives.npcDisplayReady then objectives.npcDisplayReady() end
		elseif now() - ask.at > WAIT then
			if ask.tries < TRIES then start(ask.id, ask.tries + 1)
			else later[ask.id], queued[ask.id], ask = now() + RETRY, nil, nil end
		end
	end
	if not ask then
		local id = table.remove(queue, 1)
		if id then start(id, 1) end
	end
	if not ask then
		frame:Hide()
		model:Hide()
		-- the pins are drawn again once the waiting ones are done
		if changed then
			changed = false
			if api.dbPicturesReady then api.dbPicturesReady() end
		end
	end
end
api.npcFacesStep = step -- (tests)

-- the display ID of an NPC, or nil (then it is asked for, and api.dbPicturesReady runs when it is known)
function api.npcDisplay(id)
	if type(id) ~= "number" or not canDraw() then return nil end
	local d = book()[id]
	if d then return d end
	if queued[id] or (later[id] or 0) > now() or not makeModel() then return nil end
	if not frame then
		frame = CreateFrame("Frame")
		local wait = 0
		frame:SetScript("OnUpdate", ftpTimed("Tracker/NpcFaces", function(_, el)
			wait = wait + (el or 0)
			if wait < 0.05 then return end
			wait = 0
			step()
		end))
	end
	queued[id] = true
	queue[#queue + 1] = id
	model:Show()
	frame:Show()
	return nil
end

-- the same for the map pins: nil while "Unit pictures on the map" is off
function api.npcFace(id)
	if not api.npcFacesOn() then return nil end
	return api.npcDisplay(id)
end
