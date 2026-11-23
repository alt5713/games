-- src 아래 모든 .luau 파일이 Luau 문법상 올바른지(컴파일되는지) 확인한다.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failures = 0
local count = 0
local function walk(dir: string)
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			walk(path)
		elseif string.sub(name, -5) == ".luau" then
			count += 1
			local ok, err = pcall(luau.load, fs.readFile(path), { debugName = path })
			if not ok then
				failures += 1
				print("  FAIL " .. path .. " — " .. tostring(err))
			end
		end
	end
end
walk("src")
walk("scripts")
print(string.format("문법 검사: 파일 %d개, 실패 %d개", count, failures))
if failures > 0 then
	process.exit(1)
end
