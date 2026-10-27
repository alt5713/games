--!nonstrict
--[[
	rojo build 결과(.rbxl)에 모든 소스 파일이 제자리에 들어갔는지 확인한다.
	(Rojo 는 $path 폴더 안의 같은 이름 자식과 프로젝트 노드가 겹치면 조용히 하나를 버리므로,
	 공통 엔진 파일을 경로로 재사용하는 이 프로젝트는 빌드 결과를 직접 검사한다)
	사용: lune run tests/check_project.luau build/star-route.rbxl
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local placePath = process.args[1] or "build/star-route.rbxl"
local game = roblox.deserializePlace(fs.readFile(placePath))

local ENGINE = "../space-collector"
local expected = {} -- { path = "A.B.C", class = "ModuleScript" }

local function baseName(file: string): (string, string)
	local name = file:gsub("%.luau$", "")
	if name:match("%.server$") then
		return (name:gsub("%.server$", "")), "Script"
	elseif name:match("%.client$") then
		return (name:gsub("%.client$", "")), "LocalScript"
	end
	return name, "ModuleScript"
end

local function walk(dir: string, prefix: string)
	for _, entry in fs.readDir(dir) do
		local full = dir .. "/" .. entry
		if fs.isDir(full) then
			walk(full, prefix .. "." .. entry)
		elseif entry:match("%.luau$") then
			local name, class = baseName(entry)
			table.insert(expected, { path = prefix .. "." .. name, class = class, file = full })
		end
	end
end

walk(ENGINE .. "/src/shared/Engine", "ReplicatedStorage.Shared.Engine")
walk("src/shared/Game", "ReplicatedStorage.Shared.Game")
walk(ENGINE .. "/src/server/Engine", "ServerScriptService.Server.Engine")
walk("src/server", "ServerScriptService.Server")
walk("src/client", "StarterPlayer.StarterPlayerScripts.Client")
for _, reused in
	{
		{ "ServerScriptService.Server.Bus", "ModuleScript" },
		{ "ServerScriptService.Server.Services.NetService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.DataService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.MonetizationService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.FriendService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.LeaderboardService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.MetricsService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.InviteService", "ModuleScript" },
		{ "ServerScriptService.Server.Services.Progress", "ModuleScript" },
		{ "StarterPlayer.StarterPlayerScripts.Client.Net", "ModuleScript" },
		{ "StarterPlayer.StarterPlayerScripts.Client.Store", "ModuleScript" },
		{ "StarterPlayer.StarterPlayerScripts.Client.UI.Make", "ModuleScript" },
		{ "StarterPlayer.StarterPlayerScripts.Client.UI.Layout", "ModuleScript" },
		{ "StarterPlayer.StarterPlayerScripts.Client.UI.Locale", "ModuleScript" },
		{ "StarterPlayer.StarterPlayerScripts.Client.Controllers.Toast", "ModuleScript" },
	}
do
	table.insert(expected, { path = reused[1], class = reused[2], file = "(reused)" })
end

local failures = 0
for _, item in expected do
	local node = game
	for part in item.path:gmatch("[^%.]+") do
		node = node and node:FindFirstChild(part)
	end
	if node == nil or node.ClassName ~= item.class then
		failures += 1
		print(("MISSING %s (%s) from %s"):format(item.path, item.class, item.file))
	end
end
print(("project check: %d instances expected, %d missing"):format(#expected, failures))
process.exit(if failures > 0 then 1 else 0)
