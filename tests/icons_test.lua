-- 3.3.4 (user: "None of the icons we use across our addon should have a ugly black background."): no code uses a
-- picture of the game's Interface\Icons folder, every own picture named is there, and api.softIcon (Tracker/Core.lua)
local dir = arg[1] or ".."
local pass = true
local function check(name, ok) print((ok and "ok   " or "FAIL ") .. name); pass = pass and ok and true or false end
local game, missing = {}, {}
for line in io.open(dir .. "/ForeverTrackerPlus.toc"):lines() do
	local f = line:gsub("%s+$", ""):gsub("\\", "/")
	if f:find("%.lua$") then
		local s = io.open(dir .. "/" .. f, "rb"):read("a")
		if s:lower():find("interface[\\/]+icons") then game[#game + 1] = f end
		for n in s:gmatch("Icons\\\\([%w_]+)\"") do
			local t = io.open(dir .. "/Textures/Icons/" .. n .. ".tga", "rb")
			if t then t:close() else missing[#missing + 1] = n end
		end
	end
end
check("no game icons by name " .. table.concat(game, ", "), #game == 0)
check("our pictures are there " .. table.concat(missing, ", "), #missing == 0)
local src = io.open(dir .. "/Tracker/Core.lua", "rb"):read("a"):gsub("\r\n", "\n")
local code = src:match("(local SOFT_MASK.-\nend\n)")
local ns = { api = {} }
assert(load("local ns = ...\n" .. code))(ns)
local masks, log = 0, {}
local parent = { CreateMaskTexture = function() masks = masks + 1 return { SetTexture = function() end, SetAllPoints = function() end } end }
local r = { SetTexture = function(_, t) log.tex = t end, SetBlendMode = function(_, m) log.blend = m end, GetParent = function() return parent end,
	AddMaskTexture = function() log.mask = true end, RemoveMaskTexture = function() log.mask = false end }
ns.api.softIcon(r, 132889)
check("an item's picture: black off, soft edges", log.tex == 132889 and log.blend == "ADD" and log.mask == true)
ns.api.softIcon(r, "Interface\\AddOns\\ForeverTrackerPlus\\Textures\\LootBag")
check("our own picture: as it is", log.blend == "BLEND" and log.mask == false)
ns.api.softIcon(r, 132890); ns.api.softIcon(r, 132891)
check("one mask for each picture", masks == 1 and log.mask == true and log.blend == "ADD")
ns.api.softIcon(r, 136441, true)
check("plain: as it is", log.blend == "BLEND" and log.mask == false)
print(pass and "PASS" or "FAILED")
