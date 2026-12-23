-- 3.3.4 (user: "Start group 2"): keys for the RestedXP guide: next step, previous step, mark the step done (Bindings.xml,
-- Key Bindings > AddOns). Hidden buttons the bindings click, as our other keys. They do what the header's < and > and the
-- step's check do; Shift is part of the key here, so it never jumps to another guide.
local ADDON, root = ...; local ns = root.objectives
if not ns or ns.disabled then return end

local function step()
	local RXP = ns.rxp
	local guide = RXP and RXP.currentGuide
	if type(guide) ~= "table" or guide.empty or type(RXP.GetGuideProgress) ~= "function" then return nil end
	local ok, n = pcall(RXP.GetGuideProgress)
	return ok and type(n) == "number" and not ns.isSecret(n) and n or nil
end
local doneAt, doneStep = -100, nil
local KEYS = {
	{ "Next", "RXP guide: next step", function() ns.stepForward(true) end },
	{ "Back", "RXP guide: previous step", function() ns.stepBack(true) end },
	{ "Done", "RXP guide: mark the step done", function(n)
		-- (the step's row slides away first: a second press for the same step does nothing)
		if doneStep == n and GetTime() - doneAt < 1 then return end
		doneStep, doneAt = n, GetTime()
		ns.markStepDone(n)
	end },
}
for _, k in ipairs(KEYS) do
	local name = "ForeverTrackerPlusStep" .. k[1]
	local b = CreateFrame("Button", name, UIParent)
	b:Hide()
	b:SetScript("OnClick", function()
		local n = step()
		if n then k[3](n) else ns.say("No RestedXP guide is loaded.") end
	end)
	_G["BINDING_NAME_CLICK " .. name .. ":LeftButton"] = k[2]
end
