-- 3.2.8 (user's error: "WhatsNew.lua:26: '}' expected near 'Show'"): every Lua file in the toc must load (a syntax
-- error in a file no other test loads, like WhatsNew.lua, showed only in game)
local dir = arg[1] or ".."
local fails = 0
local toc = assert(io.open(dir .. "/ForeverTrackerPlus.toc")):read("a")
local n = 0
for line in toc:gmatch("[^\r\n]+") do
	local file = line:match("^([^#%s][^\r\n]-%.lua)%s*$")
	if file then
		n = n + 1
		local f, err = loadfile(dir .. "/" .. file:gsub("\\", "/"))
		if not f then fails = fails + 1; print("FAIL " .. err) end
	end
end
print((fails == 0 and "ok   " or "FAIL ") .. ("every toc Lua file loads (%d files)"):format(n))
if fails > 0 then print("FAILED") end
