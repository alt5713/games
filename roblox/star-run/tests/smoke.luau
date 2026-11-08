--[[
	빌드된 dist/star-run.rbxl 을 Lune 으로 열어 서버 맵 생성·클라이언트 HUD 생성 코드를 실제 Roblox 클래스로 실행해 본다.
	(이벤트·물리는 Lune 에 없어서 그 앞부분까지만 실행) → 속성 이름 오타, 잘못된 Enum, Anchored 누락 등을 잡는다.
	먼저: rojo build default.project.json -o dist/star-run.rbxl
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local failures = 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail then (" — " .. detail) else ""))
	end
end

local game = roblox.deserializePlace(fs.readFile("dist/star-run.rbxl"))
local base = { game = game, workspace = game:GetService("Workspace"), task = task }
for k, v in roblox do
	base[k] = v
end
for _, k in { "print", "warn", "error", "pcall", "typeof", "type", "math", "string", "table", "ipairs", "pairs", "tostring", "tonumber", "setmetatable", "getmetatable", "select", "next", "os" } do
	base[k] = (getfenv() :: any)[k]
end
local modules = {}
local loadModule
local function envWith(extra)
	local t = table.clone(base)
	t.require = loadModule
	for k, v in extra do
		t[k] = v
	end
	return t
end
function loadModule(inst)
	if modules[inst] == nil then
		modules[inst] = luau.load(inst.Source, { debugName = inst.Name, environment = envWith({ script = inst }) })()
	end
	return modules[inst]
end
local function prepare(source: string, stopAt: string, tail: string): string
	source = string.gsub(source, ":WaitForChild%(", ":FindFirstChild(")
	local cut = string.find(source, stopAt, 1, true)
	assert(cut, "자르는 위치를 못 찾음: " .. stopAt)
	return string.sub(source, 1, cut - 1) .. "\n" .. tail
end

print("서버 맵 생성")
local serverScript = game.ServerScriptService.Server.Main
local serverSource = prepare(serverScript.Source, "hookCheckpoints()\nhookReturnPad", "return checkpointParts, buildReturnPad, standCFrame")
serverSource = string.gsub(serverSource, "\nsetupCollisionGroup%(%)", "\n") -- PhysicsService 는 Lune 에 없음
local ok, a, b, c = pcall(function()
	return luau.load(serverSource, { debugName = "server", environment = envWith({ script = serverScript }) })()
end)
check("서버 맵·조명 생성 코드 실행", ok, tostring(a))
if ok then
	local checkpointParts, buildReturnPad, standCFrame = a, b, c
	local pad = buildReturnPad()
	local ws = game:GetService("Workspace")
	local total, loose, decorCount, ghosts = 0, 0, 0, 0
	for _, d in ws:GetDescendants() do
		if d:IsA("BasePart") then
			total += 1
			if not d.Anchored then
				loose += 1
			end
		end
	end
	for _, d in ws.StarRunWorld.Decor:GetChildren() do
		decorCount += 1
		if not d.CanCollide and not d.CanQuery and not d.CanTouch then
			ghosts += 1
		end
	end
	print(string.format("  info 파트 %d개(꾸밈 %d개)", total, decorCount))
	check("모든 파트 Anchored", loose == 0, tostring(loose))
	check("꾸밈은 충돌·조회·터치 모두 끔", ghosts == decorCount)
	check("광장 귀환 발판은 밟는 높이를 바꾸지 않음", pad.CanCollide == false)
	local steps = 0
	for _, d in ws.StarRunWorld:GetChildren() do
		if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Step_" and d.CanCollide then
			steps += 1
		end
	end
	check("밟는 발판 56개 + 체크포인트 10 + 광장", steps == 56 and #ws.Checkpoints:GetChildren() == 11, tostring(steps))
	local spawns = 0
	for _, d in ws:GetDescendants() do
		if d:IsA("SpawnLocation") then
			spawns += 1
		end
	end
	check("SpawnLocation 은 광장 하나(처음 아무 체크포인트에서 태어나지 않음)", spawns == 1, tostring(spawns))
	check("Lighting 효과 4개(대기·하늘·빛번짐·색보정)", #game:GetService("Lighting"):GetChildren() == 4)

	-- 리스폰 자리: 체크포인트 윗면 바로 위, 발판 안쪽, 다음 길 쪽을 바라봄
	local model = roblox.Instance.new("Model")
	local humanoid = roblox.Instance.new("Humanoid")
	humanoid.RigType = roblox.Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2
	humanoid.Parent = model
	local root = roblox.Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = roblox.Vector3.new(2, 2, 1)
	root.Parent = model
	local bad = {}
	for index = 0, 10 do
		local cf = standCFrame(index, model)
		local part = checkpointParts[index]
		local center = if part:IsA("SpawnLocation") then part.CFrame.Position else part.Position -- Lune 은 Position↔CFrame 을 서로 맞춰 주지 않음
		local top = center.Y + part.Size.Y / 2
		local feet = cf.Position.Y - 3
		local inside = math.abs(cf.Position.X - center.X) < 2 and math.abs(cf.Position.Z - center.Z) < 2
		if not inside or feet < top or feet > top + 1 then
			table.insert(bad, tostring(index))
		end
	end
	check("리스폰 자리가 체크포인트 0~10 윗면 위(끼지 않음)", #bad == 0, table.concat(bad, ","))
end

print("클라이언트 HUD 생성")
local player = roblox.Instance.new("Player")
local playerGui = roblox.Instance.new("PlayerGui")
playerGui.Parent = player
local players = { LocalPlayer = player }
local clientScript = game.StarterPlayer.StarterPlayerScripts.Client.Main
local clientSource = prepare(clientScript.Source, "okButton.Activated:Connect", "return gui")
clientSource = string.gsub(clientSource, 'local Players = game:GetService%("Players"%)', "local Players, UserInputServiceStub = ...")
clientSource = string.gsub(clientSource, 'local UserInputService = game:GetService%("UserInputService"%)', "local UserInputService = UserInputServiceStub")
local okClient, hud = pcall(function()
	return luau.load(clientSource, { debugName = "client", environment = envWith({ script = clientScript }) })(players, { TouchEnabled = false, KeyboardEnabled = true })
end)
check("HUD 생성 코드 실행", okClient, tostring(hud))
if okClient then
	local texts = {}
	for _, d in hud:GetDescendants() do
		if d:IsA("TextButton") then
			table.insert(texts, d.Text)
		end
	end
	check("'알겠어요!' 버튼", table.find(texts, "알겠어요!") ~= nil)
	local scalesOk = true
	for _, d in hud:GetChildren() do
		if d:IsA("GuiObject") and d:FindFirstChildOfClass("UIScale") == nil then
			scalesOk = false
		end
	end
	check("HUD 덩어리마다 UIScale(휴대폰 화면 맞춤)", scalesOk)
end

if failures > 0 then
	print(failures .. "개 실패")
	process.exit(1)
end
print("모두 통과")
