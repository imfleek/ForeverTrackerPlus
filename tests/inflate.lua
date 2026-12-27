-- Dev only: unpacks zlib data in plain Lua (the game does it with C_EncodingUtil.DecompressString). Used by the path tests.
local byte, char, concat, unpack = string.byte, string.char, table.concat, unpack or table.unpack
local LB = { 3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258 }
local LX = { 0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0 }
local DB = { 1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577 }
local DX = { 0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13 }
local ORDER = { 16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15 }
return function(s)
	local at, hold, n = 3, 0, 0 -- (after the 2 bytes of the zlib head)
	local function bits(k)
		while n < k do hold = hold + byte(s, at) * 2 ^ n; at = at + 1; n = n + 8 end
		local p = 2 ^ k
		local v = hold % p
		hold = (hold - v) / p; n = n - k
		return v
	end
	local function codes(len, from, to)
		local count, nextc, map = {}, {}, {}
		for i = from, to do local l = len[i] or 0; count[l] = (count[l] or 0) + 1 end
		count[0] = 0
		local code = 0
		for l = 1, 15 do code = (code + (count[l - 1] or 0)) * 2; nextc[l] = code; map[l] = {} end
		for i = from, to do
			local l = len[i] or 0
			if l > 0 then map[l][nextc[l]] = i - from; nextc[l] = nextc[l] + 1 end
		end
		return map
	end
	local function symbol(map)
		local code = 0
		for l = 1, 15 do
			code = code * 2 + bits(1)
			local v = map[l][code]
			if v then return v end
		end
		error("bad code")
	end
	local out, o = {}, 0
	repeat
		local last, kind = bits(1), bits(2)
		if kind == 0 then
			bits(n % 8)
			local len = bits(16); bits(16)
			for _ = 1, len do o = o + 1; out[o] = bits(8) end
		else
			local lit, dist
			if kind == 1 then
				local l, d = {}, {}
				for i = 0, 287 do l[i] = i < 144 and 8 or i < 256 and 9 or i < 280 and 7 or 8 end
				for i = 0, 29 do d[i] = 5 end
				lit, dist = codes(l, 0, 287), codes(d, 0, 29)
			else
				local hl, hd, hc = bits(5) + 257, bits(5) + 1, bits(4) + 4
				local c = {}
				for i = 1, hc do c[ORDER[i]] = bits(3) end
				local cm = codes(c, 0, 18)
				local l, i = {}, 0
				while i < hl + hd do
					local v = symbol(cm)
					local times, what = 1, v
					if v == 16 then times, what = bits(2) + 3, l[i - 1]
					elseif v == 17 then times, what = bits(3) + 3, 0
					elseif v == 18 then times, what = bits(7) + 11, 0 end
					for _ = 1, times do l[i] = what; i = i + 1 end
				end
				lit, dist = codes(l, 0, hl - 1), codes(l, hl, hl + hd - 1)
			end
			while true do
				local v = symbol(lit)
				if v < 256 then o = o + 1; out[o] = v
				elseif v == 256 then break
				else
					local len = LB[v - 256] + bits(LX[v - 256])
					local d = symbol(dist) + 1
					local back = DB[d] + bits(DX[d])
					for _ = 1, len do o = o + 1; out[o] = out[o - back] end
				end
			end
		end
	until last == 1
	local parts = {}
	for i = 1, o, 4096 do parts[#parts + 1] = char(unpack(out, i, math.min(i + 4095, o))) end
	return concat(parts)
end
