--!nonstrict
--[[
	원격 등록 검사 (Quality Phase 8): 서버 코드가 연결한 클라이언트→서버 원격(NetService.on("이름"))과
	Remotes.ToServer · Remotes.Rules(레이트 리밋 + 인자 검증)가 정확히 일대일인지 본다.
	  - 대상: C 의 src/** + default.project.json 이 ../space-collector 에서 가져오는 공유 서비스·클라이언트 파일
	  - 규칙 없이 연결된 원격, 연결 안 된(죽은) 원격, 두 번 연결된 원격, 서버→클라이언트 목록과 겹치는 이름을 실패로 본다.
	  - 클라이언트 Net.send("이름") 도 ToServer 에 있는 이름만 쓰는지 본다.
	사용: lune run tests/check_remotes.luau
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local VirtualGame = require("../../space-collector/tests/lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json")
local Remotes = virtualRequire(game:GetService("ReplicatedStorage").Shared.Game.Net.Remotes)

local handled = {}
local sent = {}
local problems = {}
local scanned = {}

local function scanFile(path: string, side: string)
	if scanned[path] then
		return
	end
	scanned[path] = true
	local source = fs.readFile(path)
	if side == "server" then
		for name in source:gmatch('NetService%.on%(%s*"([%w_]+)"') do
			handled[name] = (handled[name] or 0) + 1
			if handled[name] > 1 then
				table.insert(problems, ("%s is connected twice (%s)"):format(name, path))
			end
		end
	else
		for name in source:gmatch('Net%.send%(%s*"([%w_]+)"') do
			sent[name] = true
			if Remotes.ToServer[name] == nil then
				table.insert(problems, ("client sends unknown remote %s (%s)"):format(name, path))
			end
		end
	end
end

local function walk(path: string, side: string)
	if fs.isFile(path) then
		if path:match("%.luau$") then
			scanFile(path, side)
		end
		return
	end
	if not fs.isDir(path) then
		return
	end
	for _, entry in fs.readDir(path) do
		walk(path .. "/" .. entry, side)
	end
end

walk("src/server", "server")
walk("src/client", "client")
local project = serde.decode("json", fs.readFile("default.project.json"))
local function mounts(node, side)
	for key, value in node do
		if key == "$path" and type(value) == "string" and value:sub(1, 3) == "../" then
			if value:find("/src/server") then
				walk(value, "server")
			elseif value:find("/src/client") then
				walk(value, "client")
			end
		elseif type(value) == "table" then
			mounts(value, side)
		end
	end
end
mounts(project.tree)

local count = 0
for name in Remotes.ToServer do
	count += 1
	if Remotes.Rules[name] == nil then
		table.insert(problems, name .. " has no rate limit / validation rule")
	end
	if handled[name] == nil then
		table.insert(problems, name .. " is declared but no server handler is connected")
	end
	if Remotes.ToClient[name] ~= nil then
		table.insert(problems, name .. " is both a client-to-server and a server-to-client remote")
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
