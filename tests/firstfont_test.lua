-- 3.3.4: every text gets a font when it is made (text before a font is an error in the game: "Font not set")
local dir = arg[1]
local pass = true
local function check(l, c) print((c and "ok   " or "FAIL ") .. l); pass = pass and c and true or false end
local bad, n, boot = {}, 0, nil
for l in io.lines(dir .. "/ForeverTrackerPlus.toc") do
	local file = l:gsub("[\r%s]+$", ""):gsub("\\", "/")
	if file:match("^[^#].*%.lua$") then
		local f = io.open(dir .. "/" .. file, "rb")
		local src = f and f:read("a") or ""
		if f then f:close() end
		if file == "Bootstrap.lua" then boot = src end
		for args in src:gmatch("CreateFontString(%b())") do
			n = n + 1
			if select(2, args:gsub(",", "")) < 2 then bad[#bad + 1] = file .. " " .. args end
		end
	end
end
for _, b in ipairs(bad) do print("  no first font: " .. b) end
check("texts found", n > 100)
check("each one has a font from the start", #bad == 0)
check("our own first font is made before the other files", boot and boot:find('CreateFont("ForeverTrackerPlusFirstFont")', 1, true) and true)
print(pass and "ALL OK" or "SOME FAILED")
if not pass then os.exit(1) end
