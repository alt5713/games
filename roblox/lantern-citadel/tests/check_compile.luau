--!nonstrict
--[[
	모든 소스(.luau)가 Luau 로 컴파일되는지 확인한다(문법 오류 검사).
	서버·클라이언트 스크립트는 Roblox API 를 써서 Lune 에서 실행할 수 없으므로 컴파일만 본다.
	사용: lune run tests/check_compile.luau
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failures = 0
local count = 0

local function walk(dir: string)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path)
		elseif entry:match("%.luau$") then
			count += 1
			local ok, err = pcall(luau.compile, fs.readFile(path))
			if not ok then
				failures += 1
				print("COMPILE ERROR " .. path .. ": " .. tostring(err))
			end
		end
	end
end

walk("src")
for _, entry in fs.readDir("tests") do
	if entry:match("%.luau$") then
		count += 1
		local ok, err = pcall(luau.compile, fs.readFile("tests/" .. entry))
		if not ok then
			failures += 1
			print("COMPILE ERROR tests/" .. entry .. ": " .. tostring(err))
		end
	end
end
walk("tests/mocks")
walk("tests/lib")
walk("tests/sim")
walk("scripts")
print(("compiled %d files, %d failure(s)"):format(count, failures))
process.exit(if failures > 0 then 1 else 0)
