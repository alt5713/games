--[[
	별길 달리기 클라이언트: 화면(Hud), 조작감(Feel), 조명(Ambience), 소리(Sfx·Soundscape)를 묶는다.
	  - 진행 막대·다음 목표·방향 화살표는 플레이어 속성(CheckpointIndex 등)을 따라 바뀐다.
	  - 타이머는 서버가 정한 시작 시각(RunStart·ZoneStart)과 서버 시계로 계산한다.
	  - 완주하면(ResultSeq 증가) 결과 화면. "다시 하기"는 서버에 알려 광장에서 새로 시작한다.
	  - 소리 버튼: 효과음·음악을 함께 끄고 켠다. 서버에 알려 저장한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Course = require(Shared:WaitForChild("Course"))

local Hud = require(script.Parent:WaitForChild("Hud"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local player = Players.LocalPlayer
local TOTAL = Course.STAGE_COUNT

local function attr(name: string): number
	local v = player:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local hud = Hud.create(player:WaitForChild("PlayerGui"), { touch = touch })

-- 화면 크기 맞춤
local function hookCamera()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			hud.updateScale(camera.ViewportSize)
		end)
		hud.updateScale(camera.ViewportSize)
	end
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
hookCamera()

local remotes = ReplicatedStorage:WaitForChild("StarRunRemotes")
local Soundscape = require(script.Parent:WaitForChild("Soundscape"))

local soundOn = true
local function applySound(on: boolean)
	soundOn = on
	Soundscape.setEnabled(on, Sfx)
	hud.setSound(on)
end

Hud.bind(hud, {
	tween = TweenService,
	onRestart = function()
		Sfx.play("click")
		remotes:WaitForChild("Restart"):FireServer()
	end,
	onSound = function()
		applySound(not soundOn)
		Sfx.play("click")
		remotes:WaitForChild("Settings"):FireServer("soundOn", soundOn)
	end,
	onTutorialDone = function()
		Sfx.play("click")
	end,
})
-- 저장된 소리 설정(서버가 불러와 SoundOn 속성으로 준다)
local savedSound = player:GetAttribute("SoundOn")
applySound(savedSound ~= false)
player:GetAttributeChangedSignal("SoundOn"):Connect(function()
	local v = player:GetAttribute("SoundOn")
	if type(v) == "boolean" and v ~= soundOn then
		applySound(v)
	end
end)

-- 반짝임 터뜨리기
local function burst(parent: Instance, count: number, color: Color3, speed: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.6, 1.2)
	emitter.Speed = NumberRange.new(speed * 0.6, speed)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, -10, 0)
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	emitter.LightEmission = 1
	emitter.Color = ColorSequence.new(color)
	emitter.Parent = parent
	emitter:Emit(count)
	task.delay(2, function()
		emitter:Destroy()
	end)
end

local checkpoints = workspace:WaitForChild("StarRunWorld"):WaitForChild("Checkpoints")
local function checkpointPart(index: number): BasePart?
	local p = checkpoints:FindFirstChild("CP_" .. index)
	return if p and p:IsA("BasePart") then p else nil
end

-- 진행 상태
local lastIndex = attr("CheckpointIndex")
local lastRespawn = attr("RespawnCount")
local function refresh()
	hud.setProgress(attr("CheckpointIndex"), attr("BestCheckpoint"))
end

player:GetAttributeChangedSignal("CheckpointIndex"):Connect(function()
	local index = attr("CheckpointIndex")
	if index > lastIndex then
		local part = checkpointPart(index)
		if index >= TOTAL then
			hud.showToast("★ 모두 클리어! 정말 잘했어요! ★", 4)
			Sfx.play("clear")
			if part then
				burst(part, 70, Color3.fromRGB(255, 226, 120), 22)
				burst(part, 40, Color3.fromRGB(180, 220, 255), 16)
			end
		elseif index % Course.STAGES_PER_ZONE == 0 then
			local nextZone = Course.ZONES[Course.zoneOf(index + 1)]
			hud.showToast(string.format("%d구역 %s 도착!", nextZone.id, nextZone.name), 3)
			Sfx.play("zone")
			if part then
				burst(part, 50, Color3.fromRGB(200, 230, 255), 18)
			end
		else
			hud.showToast(string.format("체크포인트 %d 저장!", index), 2)
			Sfx.play("checkpoint")
			if part then
				burst(part, 26, Color3.fromRGB(255, 232, 140), 12)
			end
		end
		if index >= 1 then
			task.delay(1.5, hud.closeTutorial)
		end
	elseif index == 0 and lastIndex >= TOTAL then
		hud.showToast("광장으로 돌아왔어요!", 2)
	end
	lastIndex = index
	refresh()
end)
player:GetAttributeChangedSignal("BestCheckpoint"):Connect(refresh)
player:GetAttributeChangedSignal("RespawnCount"):Connect(function()
	local count = attr("RespawnCount")
	if count > lastRespawn then
		local index = attr("CheckpointIndex")
		hud.showToast(if index == 0 then "광장에서 다시 시작!" else string.format("체크포인트 %d 에서 다시!", index), 1.4)
	end
	lastRespawn = count
end)
refresh()

-- 완주 결과 화면
local lastResult = attr("ResultSeq")
player:GetAttributeChangedSignal("ResultSeq"):Connect(function()
	local seq = attr("ResultSeq")
	if seq <= lastResult then
		return
	end
	lastResult = seq
	task.delay(1.2, function()
		hud.showResult({
			time = attr("LastTime"),
			falls = attr("LastFalls"),
			zones = { attr("Zone1Time"), attr("Zone2Time"), attr("Zone3Time") },
			best = attr("BestTime"),
			newBest = player:GetAttribute("LastNewBest") == true,
			valid = player:GetAttribute("LastValid") == true,
		})
	end)
end)

-- 효과·조명·소리
require(script.Parent:WaitForChild("Feel")).start({ sfx = Sfx, toast = hud.showToast })
require(script.Parent:WaitForChild("Ambience")).start(player)
Soundscape.start(Sfx)

-- 매 프레임: 타이머와 방향 화살표
RunService.RenderStepped:Connect(function()
	local nowTime = workspace:GetServerTimeNow()
	local start = attr("RunStart")
	local finish = attr("RunEnd")
	local zoneStart = attr("ZoneStart")
	local total = if start > 0 then (if finish > 0 then finish else nowTime) - start else nil
	local zone = nil
	if start > 0 and player:GetAttribute("ZoneValid") == true then
		zone = (if finish > 0 then finish else nowTime) - zoneStart
	end
	hud.setTimer(total, zone, attr("BestTime"))

	local index = attr("CheckpointIndex")
	local target = if index < TOTAL then checkpointPart(index + 1) else nil
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if target == nil or root == nil or camera == nil then
		hud.setNav(false)
		return
	end
	local offset = target.Position - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 0.01 then
		hud.setNav(false)
		return
	end
	local text = string.format("체크포인트 %d · %d m", index + 1, math.floor(offset.Magnitude + 0.5))
	if flat.Magnitude < 1 then
		hud.setNav(true, 0, text, true)
	else
		forward = forward.Unit
		local right = forward:Cross(Vector3.yAxis)
		hud.setNav(true, math.deg(math.atan2(flat:Dot(right), flat:Dot(forward))), text, false)
	end
end)
