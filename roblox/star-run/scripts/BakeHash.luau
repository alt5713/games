-- 맵에 영향을 주는 소스 파일들의 짧은 해시. 구운 맵이 최신인지 검사할 때 쓴다(tests/run.luau).
local fs = require("@lune/fs")

local BakeHash = {}

BakeHash.FILES = {
	"src/shared/Physics.luau",
	"src/shared/Course.luau",
	"src/shared/Theme.luau",
	"src/shared/Decor.luau",
	"src/shared/WorldBuilder.luau",
}

function BakeHash.compute(): string
	local h1, h2 = 5381, 0
	for _, path in BakeHash.FILES do
		local text = string.gsub(fs.readFile(path), "\r\n", "\n")
		for i = 1, #text do
			local b = string.byte(text, i)
			h1 = (h1 * 33 + b) % 4294967291
			h2 = (h2 * 131 + b + i) % 2147483629
		end
	end
	return string.format("%08x%08x", h1, h2)
end

return BakeHash
