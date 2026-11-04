--!nonstrict
--[[
	원격 등록 검사: 서버 코드가 연결한 클라이언트→서버 원격(NetService.on("이름"))과
	Remotes.ToServer · Remotes.Rules(레이트 리밋 + 인자 검증)가 정확히 일대일인지 본다.
	  - 규칙 없이 연결된 원격, 연결 안 된(죽은) 원격, 두 번 연결된 원격을 모두 실패로 본다.
	  - 클라이언트 Net.send("이름") 도 ToServer 에 있는 이름만 쓰는지 본다.
	사용: lune run tests/check_remotes.luau
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local VirtualGame = require("./lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json")
local Remotes = virtualRequire(game:GetService("ReplicatedStorage").Shared.Game.Net.Remotes)

local handled = {}
local sent = {}
local problems = {}

local function walk(dir: string, fn: (string, string) -> ())
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path, fn)
		elseif entry:match("%.luau$") then
			fn(path, fs.readFile(path))
		end
	end
end

walk("src/server", function(path, source)
	for name in source:gmatch('NetService%.on%(%s*"([%w_]+)"') do
		handled[name] = (handled[name] or 0) + 1
		if (handled[name] or 0) > 1 then
			table.insert(problems, ("%s is connected twice (%s)"):format(name, path))
		end
	end
end)
walk("src/client", function(path, source)
	for name in source:gmatch('Net%.send%(%s*"([%w_]+)"') do
		sent[name] = true
		if Remotes.ToServer[name] == nil then
			table.insert(problems, ("client sends unknown remote %s (%s)"):format(name, path))
		end
	end
end)

local count = 0
for name in Remotes.ToServer do
	count += 1
	if Remotes.Rules[name] == nil then
		table.insert(problems, name .. " has no rate limit / validation rule")
	end
	if handled[name] == nil then
		table.insert(problems, name .. " is declared but no server handler is connected")
	end
end
for name in handled do
	if Remotes.ToServer[name] == nil then
		table.insert(problems, name .. " is handled but not declared in Remotes.ToServer")
	end
end
for name in Remotes.Rules do
	if Remotes.ToServer[name] == nil then
		table.insert(problems, name .. " has a rule but is not a client-to-server remote")
	end
end

for _, line in problems do
	print("REMOTE PROBLEM " .. line)
end
print(("remotes check: %d client-to-server remotes, %d problems"):format(count, #problems))
process.exit(if #problems > 0 then 1 else 0)
