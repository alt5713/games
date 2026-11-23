--[[
	빌드된 dist/star-run.rbxl 을 Lune 으로 열어 서버 맵 생성·클라이언트 HUD 생성 코드를 실제 Roblox 클래스로 실행해 본다.
	(이벤트·물리는 Lune 에 없어서 연결 앞부분까지만 실행) → 속성 이름 오타, 잘못된 Enum, Anchored 누락 등을 잡는다.
	먼저: rojo build default.project.json -o dist/star-run.rbxl
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local failures, passes = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passes += 1
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail then (" — " .. detail) else ""))
	end
end

local game = roblox.deserializePlace(fs.readFile("dist/star-run.rbxl"))
local ws = game:GetService("Workspace")

-- Roblox 스크립트를 Lune 에서 돌리기 위한 환경
local base = { game = game, workspace = ws, task = task }
for k, v in roblox do
	base[k] = v
end
for _, k in {
	"print",
	"warn",
	"error",
	"pcall",
	"typeof",
	"type",
	"math",
	"string",
	"table",
	"ipairs",
	"pairs",
	"tostring",
	"tonumber",
	"setmetatable",
	"getmetatable",
	"select",
	"next",
	"os",
	"assert",
	"utf8",
} do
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
		local source = string.gsub(inst.Source, ":WaitForChild%(", ":FindFirstChild(")
		modules[inst] = luau.load(source, { debugName = inst.Name, environment = envWith({ script = inst }) })()
	end
	return modules[inst]
end
local function prepare(source: string, stopAt: string, tail: string): string
	source = string.gsub(source, ":WaitForChild%(", ":FindFirstChild(")
	local cut = string.find(source, stopAt, 1, true)
	assert(cut, "자르는 위치를 못 찾음: " .. stopAt)
	return string.sub(source, 1, cut - 1) .. "\n" .. tail
end

local Shared = game.ReplicatedStorage.Shared
local Course = loadModule(Shared.Course)

print("rbxl 안 맵")
local baked = ws:FindFirstChild("StarRunWorld")
do
	check("Workspace 에 StarRunWorld 가 들어 있음(편집 화면에서 보임)", baked ~= nil)
	local steps = 0
	if baked then
		for _, d in baked.Course:GetChildren() do
			if d:IsA("BasePart") and string.sub(d.Name, 1, 2) == "L_" and d.CanCollide then
				steps += 1
			end
		end
	end
	check("rbxl 안 밟는 발판 120개 이상", steps >= 120, tostring(steps))
	check("구운 맵 지문이 지금 코스와 같음", baked ~= nil and baked:GetAttribute("Fingerprint") == Course.fingerprint(Course.build()))
end

print("서버 맵 생성")
local serverScript = game.ServerScriptService.Server.Main
local serverCut = "-- 시작\n"
local serverTail = "builder.applyLighting(game:GetService(\"Lighting\"), 1)\nreturn checkpointParts, standCFrame, world, byId, buildReturnPad"
do
	-- 구운 맵이 있으면 서버는 다시 만들지 않는다(같은 폴더를 그대로 쓴다)
	local src = prepare(serverScript.Source, serverCut, serverTail)
	local ok, _, _, world = pcall(function()
		return luau.load(src, { debugName = "server-baked", environment = envWith({ script = serverScript }) })()
	end)
	check("구운 맵이 있으면 서버가 다시 만들지 않음", ok and baked ~= nil and world == baked, tostring(world))
end
-- 구운 맵을 지우고 서버가 처음부터 만드는 길도 확인한다
if baked then
	baked.Parent = nil
end
local serverSource = prepare(serverScript.Source, serverCut, serverTail)
local ok, a, b, c, d, e = pcall(function()
	return luau.load(serverSource, { debugName = "server", environment = envWith({ script = serverScript }) })()
end)
check("서버 맵·조명 생성 코드 실행", ok, tostring(a))
if ok then
	local checkpointParts, standCFrame, world, byId, buildReturnPad = a, b, c, d, e
	local pad = buildReturnPad()
	local total, loose, decorCount, ghosts = 0, 0, 0, 0
	local materials = {}
	for _, inst in world:GetDescendants() do
		if inst:IsA("BasePart") then
			total += 1
			materials[inst.Material.Name] = true
			if not inst.Anchored then
				loose += 1
			end
		end
	end
	for _, inst in world.Decor:GetChildren() do
		decorCount += 1
		if not inst.CanCollide and not inst.CanQuery and not inst.CanTouch then
			ghosts += 1
		end
	end
	local matList = {}
	for m in materials do
		table.insert(matList, m)
	end
	table.sort(matList)
	print(string.format("  info 파트 %d개(꾸밈 %d개), 재질 %d종: %s", total, decorCount, #matList, table.concat(matList, ",")))
	check("전체 파트 1,500개 이하(휴대폰)", total <= 1500, tostring(total))
	check("모든 파트 Anchored", loose == 0, tostring(loose))
	check("꾸밈은 충돌·조회·터치 모두 끔", ghosts == decorCount)
	check("광장 귀환 발판은 밟는 높이를 바꾸지 않음", pad.CanCollide == false)
	local data = Course.build()
	local missing = 0
	for _, p in data.pieces do
		if byId[p.id] == nil then
			missing += 1
		end
	end
	check("코스 조각마다 파트가 있음", missing == 0, tostring(missing))
	local kinds = {}
	for _, inst in world:GetDescendants() do
		if inst:IsA("BasePart") then
			kinds[inst.ClassName] = true
		end
	end
	check("TrussPart·WedgePart·SpawnLocation 사용", kinds.TrussPart and kinds.WedgePart and kinds.SpawnLocation or false)
	check("체크포인트 0~24", #world.Checkpoints:GetChildren() == 25)
	local spawns = 0
	for _, inst in ws:GetDescendants() do
		if inst:IsA("SpawnLocation") then
			spawns += 1
		end
	end
	check("SpawnLocation 은 광장 하나", spawns == 1, tostring(spawns))
	check("Lighting 효과 4개(대기·하늘·빛번짐·색보정)", #game:GetService("Lighting"):GetChildren() == 4)
	local lavaOk = true
	for _, inst in world.Hazards:GetChildren() do
		if string.sub(inst.Name, 1, 5) == "Lava_" and (inst.CanCollide or not inst.CanTouch) then
			lavaOk = false
		end
	end
	check("용암은 통과(빠지며 닿음)·터치 켬", lavaOk)

	-- 리스폰 자리: 체크포인트 윗면 바로 위, 발판 안쪽
	local function rig(rigType, hip: number, rootY: number)
		local model = roblox.Instance.new("Model")
		local humanoid = roblox.Instance.new("Humanoid")
		humanoid.RigType = rigType
		humanoid.HipHeight = hip
		humanoid.Parent = model
		local root = roblox.Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Size = roblox.Vector3.new(2, rootY, 1)
		root.Parent = model
		return model
	end
	local bad = {}
	for index = 0, 24 do
		local cf = standCFrame(index, rig(roblox.Enum.HumanoidRigType.R15, 2, 2))
		local part = checkpointParts[index]
		local center = part.CFrame.Position
		local top = center.Y + (if part:IsA("SpawnLocation") then part.Size.Y / 2 else part.Size.X / 2)
		local feet = cf.Position.Y - 3
		local inside = math.abs(cf.Position.X - center.X) < 2 and math.abs(cf.Position.Z - center.Z) < 2
		if not inside or feet < top - 0.01 or feet > top + 1 then
			table.insert(bad, string.format("%d(발 %.2f 윗면 %.2f)", index, feet, top))
		end
	end
	check("리스폰 자리가 체크포인트 0~24 윗면 위(끼지 않음)", #bad == 0, table.concat(bad, ","))
	-- R6·작은 R15 도 발이 윗면 바로 위
	local rigBad = {}
	for _, r in { { roblox.Enum.HumanoidRigType.R6, 0, 2, 3 }, { roblox.Enum.HumanoidRigType.R15, 1.35, 2, 2.35 } } do
		for _, index in { 0, 5, 24 } do
			local cf = standCFrame(index, rig(r[1], r[2], r[3]))
			local part = checkpointParts[index]
			local top = part.CFrame.Position.Y + (if part:IsA("SpawnLocation") then part.Size.Y / 2 else part.Size.X / 2)
			local feet = cf.Position.Y - r[4]
			if feet < top - 0.01 or feet > top + 1 then
				table.insert(rigBad, string.format("%s %d", r[1].Name, index))
			end
		end
	end
	check("R6·작은 R15 리스폰도 윗면 위(발 높이 계산)", #rigBad == 0, table.concat(rigBad, ","))
	check("되돌리기 페이드 신호(RemoteEvent) 준비", game.ReplicatedStorage:FindFirstChild("StarRunRemotes") ~= nil
		and game.ReplicatedStorage.StarRunRemotes:FindFirstChild("Fade") ~= nil)
end

print("저장")
do
	local SaveStoreModule = game.ServerScriptService.Server:FindFirstChild("SaveStore")
	local okSave, result = pcall(function()
		local SaveStore = loadModule(SaveStoreModule)
		local okService, service = pcall(function()
			return game:GetService("DataStoreService")
		end)
		local s = SaveStore.new({ service = if okService then service else nil, wait = function() end })
		local data, ok = s:load(1)
		return { data = data, ok = ok, saved = s:save(1, data), disabled = s.disabled }
	end)
	check("DataStore 를 못 써도(Lune·Studio API 꺼짐) 저장 모듈이 멈추지 않음", okSave and result.data ~= nil, tostring(result))
	if okSave then
		print(string.format("  info 저장 상태: 불러오기 %s, 저장 %s, 꺼짐 %s", tostring(result.ok), tostring(result.saved), tostring(result.disabled)))
	end
end

print("클라이언트 HUD 생성")
local player = roblox.Instance.new("Player")
local playerGui = roblox.Instance.new("PlayerGui")
playerGui.Parent = player
local clientFolder = game.StarterPlayer.StarterPlayerScripts.Client
local HudModule = clientFolder:FindFirstChild("Hud")
check("Hud 모듈이 빌드에 들어 있음", HudModule ~= nil)
for _, touchMode in { false, true } do
	local okHud, hud = pcall(function()
		local Hud = loadModule(HudModule)
		return Hud.create(playerGui, { touch = touchMode })
	end)
	local label = if touchMode then "휴대폰" else "PC"
	check("HUD 생성 코드 실행(" .. label .. ")", okHud, tostring(hud))
	if okHud then
		local gui = hud.gui
		local texts = {}
		for _, inst in gui:GetDescendants() do
			if inst:IsA("TextButton") then
				table.insert(texts, inst.Text)
			end
		end
		check("버튼: 알겠어요!·다시 하기·닫기·소리", table.find(texts, "알겠어요!") ~= nil
			and table.find(texts, "다시 하기") ~= nil
			and table.find(texts, "닫기") ~= nil
			and table.find(texts, "소리 켬") ~= nil, table.concat(texts, ","))
		local scalesOk = true
		for _, inst in gui:GetChildren() do
			if inst:IsA("GuiObject") and inst:FindFirstChildOfClass("UIScale") == nil then
				scalesOk = false
			end
		end
		check("HUD 덩어리마다 UIScale(휴대폰 화면 맞춤)", scalesOk)
		check("진행 막대: 구역 아이콘 3개 + 칸 구분 21개", #hud.zoneIcons == 3 and #hud.ticks == 21)
		local okCalls, err = pcall(function()
			for _, index in { 0, 1, 8, 9, 16, 23, 24 } do
				hud.setProgress(index, index)
			end
			hud.setTimer(83.456, 21.3, 175.1)
			hud.setTimer(nil, nil, 0)
			hud.setSound(false)
			hud.showResult({ time = 190.5, falls = 3, zones = { 50, 60, 80.5 }, best = 180, newBest = false, valid = true })
			hud.showResult({ time = 170, falls = 0, zones = { 0, 60, 70 }, best = 170, newBest = true, valid = false })
			hud.hideResult()
			hud.setNav(true, 30, "체크포인트 1 · 12 m", false)
		end)
		check("HUD 바꾸기 함수(진행·타이머·소리·결과·화살표) 실행", okCalls, tostring(err))
		hud.setProgress(8, 8)
		check("체크포인트 8 → 1구역 막대 꽉 참, 2구역 비어 있음", hud.zoneFills[1].Size.X.Scale == 1 and hud.zoneFills[2].Size.X.Scale == 0)
		hud.setTimer(83.456, nil, 0)
		check("타이머 글자 1:23.46", hud.totalLabel.Text == "1:23.46", hud.totalLabel.Text)

		-- 작은 휴대폰 가로 화면(800×360)에서 겹침 검사: 서로 안 겹치고, 아래 모서리(조이스틱·점프 버튼) 비움
		local vw, vh = 800, 360
		local k = hud.updateScale(roblox.Vector2.new(vw, vh))
		local function rect(obj)
			local sx = obj.Size.X.Offset * k + obj.Size.X.Scale * vw
			local sy = obj.Size.Y.Offset * k + obj.Size.Y.Scale * vh
			local px = obj.Position.X.Offset + obj.Position.X.Scale * vw - obj.AnchorPoint.X * sx
			local py = obj.Position.Y.Offset + obj.Position.Y.Scale * vh - obj.AnchorPoint.Y * sy
			return { x0 = px, y0 = py, x1 = px + sx, y1 = py + sy, name = obj.Name }
		end
		local function hit(a, b)
			return a.x0 < b.x1 and a.x1 > b.x0 and a.y0 < b.y1 and a.y1 > b.y0
		end
		local boxes = {}
		for _, name in { "Progress", "Timer", "SoundButton", "StarRunNav", "Tutorial" } do
			table.insert(boxes, rect(gui[name]))
		end
		local over = {}
		for i = 1, #boxes do
			for j = i + 1, #boxes do
				if hit(boxes[i], boxes[j]) then
					table.insert(over, boxes[i].name .. "↔" .. boxes[j].name)
				end
			end
		end
		check("HUD 덩어리끼리 안 겹침(" .. label .. " 800×360)", #over == 0, table.concat(over, ", "))
		if touchMode then
			local stick = { x0 = 0, y0 = vh - 190, x1 = 260, y1 = vh, name = "조이스틱" }
			local jump = { x0 = vw - 200, y0 = vh - 190, x1 = vw, y1 = vh, name = "점프" }
			local blocked = {}
			for _, b in boxes do
				if hit(b, stick) or hit(b, jump) then
					table.insert(blocked, b.name)
				end
			end
			for _, name in { "Result" } do
				local r = rect(gui[name])
				if hit(r, stick) or hit(r, jump) then
					table.insert(blocked, name)
				end
			end
			check("휴대폰: 조이스틱·점프 버튼 자리와 안 겹침", #blocked == 0, table.concat(blocked, ","))
		end
		gui:Destroy()
	end
end

if failures > 0 then
	print(string.format("%d개 통과, %d개 실패", passes, failures))
	process.exit(1)
end
print(string.format("모두 통과 (%d개)", passes))
