--[[
	별길 달리기 화면 안내·손맛(클라이언트).
	- 위: 스테이지 진행, 다음 목표 / 그 아래: 다음 체크포인트 방향 화살표와 거리
	- 아래: 처음 조작법 안내("알겠어요!" 또는 첫 체크포인트에서 닫힘, 이번 접속 동안 다시 안 뜸)
	- 체크포인트·클리어·되돌아가기 알림, 착지 반짝임, 체크포인트 반짝임과 효과음
	- 처음 태어날 때 카메라를 코스가 잘 보이는 거리로
	모든 UI 는 오프셋 크기 + UIScale(화면 크기에 맞춤) + 안전 영역(ScreenInsets) 안에 둔다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Course = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Course"))

local player = Players.LocalPlayer
local TOTAL = Course.STAGE_COUNT
local CAMERA_START_DISTANCE = 18

local function attr(name: string): number
	local v = player:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local gui = Instance.new("ScreenGui")
gui.Name = "StarRunHud"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function()
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
end)
gui.Parent = player:WaitForChild("PlayerGui")

-- 화면 크기에 맞춰 줄이기(휴대폰 가로 화면에서도 위·아래 UI 가 가운데를 덮지 않게)
local scales: { UIScale } = {}
local function scaled(obj: GuiObject)
	local s = Instance.new("UIScale")
	s.Parent = obj
	table.insert(scales, s)
end
local function updateScale()
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local v = camera.ViewportSize
	local k = math.clamp(math.min(v.X / 760, v.Y / 560), 0.6, 1.15)
	for _, s in scales do
		s.Scale = k
	end
	-- 화살표는 위 진행 막대 바로 아래(막대가 줄어든 만큼 같이 올라온다)
	local navRef = gui:FindFirstChild("StarRunNav") :: Frame?
	if navRef then
		navRef.Position = UDim2.new(0.5, 0, 0, math.floor(6 + 76 * k))
	end
end

local function corner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: GuiObject, color: Color3)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = 2
	s.Transparency = 0.3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	l.TextScaled = true
	local maxSize = props.MaxTextSize or 20
	props.MaxTextSize = nil
	for key, value in props do
		(l :: any)[key] = value
	end
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = maxSize
	c.MinTextSize = 9
	c.Parent = l
	return l
end

local PANEL = Color3.fromRGB(38, 32, 82)
local GOLD = Color3.fromRGB(255, 220, 110)

-- 위쪽: 진행 상황
local topBar = Instance.new("Frame")
topBar.AnchorPoint = Vector2.new(0.5, 0)
topBar.Position = UDim2.new(0.5, 0, 0, 6)
topBar.Size = UDim2.fromOffset(420, 70)
topBar.BackgroundColor3 = PANEL
topBar.BackgroundTransparency = 0.2
corner(topBar, 14)
stroke(topBar, GOLD)
scaled(topBar)
topBar.Parent = gui

local stageLabel = label({
	Size = UDim2.new(1, -20, 0, 32),
	Position = UDim2.fromOffset(10, 5),
	MaxTextSize = 24,
	Font = Enum.Font.GothamBlack,
	Parent = topBar,
})
local goalLabel = label({
	Size = UDim2.new(1, -20, 0, 24),
	Position = UDim2.fromOffset(10, 40),
	MaxTextSize = 18,
	TextColor3 = GOLD,
	Parent = topBar,
})

-- 방향 화살표 + 거리
local nav = Instance.new("Frame")
nav.Name = "StarRunNav"
nav.AnchorPoint = Vector2.new(0.5, 0)
nav.Position = UDim2.new(0.5, 0, 0, 82)
nav.Size = UDim2.fromOffset(180, 86)
nav.BackgroundTransparency = 1
scaled(nav)
nav.Parent = gui

local arrow = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromOffset(58, 58),
	Text = "▲",
	MaxTextSize = 54,
	TextColor3 = GOLD,
	TextStrokeTransparency = 0,
	TextStrokeColor3 = Color3.fromRGB(70, 40, 0),
	Parent = nav,
})
local distanceLabel = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 60),
	Size = UDim2.new(1, 0, 0, 24),
	MaxTextSize = 17,
	TextStrokeTransparency = 0.2,
	Parent = nav,
})

-- 가운데 알림
local toast = label({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.4),
	Size = UDim2.fromOffset(560, 56),
	MaxTextSize = 38,
	Font = Enum.Font.GothamBlack,
	TextColor3 = Color3.fromRGB(255, 232, 120),
	TextStrokeTransparency = 1,
	TextTransparency = 1,
	TextStrokeColor3 = Color3.fromRGB(70, 40, 0),
	Parent = gui,
})
scaled(toast)

local toastToken = 0
local function showToast(text: string, seconds: number)
	toastToken += 1
	local token = toastToken
	toast.Text = text
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0
	local pop = toast:FindFirstChildOfClass("UIScale")
	if pop then
		local base = pop.Scale
		pop.Scale = base * 0.8
		TweenService:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = base }):Play()
	end
	task.delay(seconds, function()
		if token ~= toastToken then
			return
		end
		TweenService:Create(toast, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
end

-- 아래쪽: 처음 조작법 안내(이번 접속 동안 한 번만)
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local tutorial = Instance.new("Frame")
tutorial.AnchorPoint = Vector2.new(0.5, 1)
-- 휴대폰: 조이스틱·점프 버튼(아래 모서리)과 겹치지 않게 조금 위로
tutorial.Position = if touch then UDim2.new(0.5, 0, 1, -120) else UDim2.new(0.5, 0, 1, -20)
tutorial.Size = UDim2.fromOffset(400, 132)
tutorial.BackgroundColor3 = PANEL
tutorial.BackgroundTransparency = 0.12
corner(tutorial, 16)
stroke(tutorial, GOLD)
scaled(tutorial)
tutorial.Parent = gui

local tutorialText = if touch
	then "왼쪽 조이스틱: 이동 · 오른쪽 버튼: 점프\n화면을 끌면 카메라가 돌아요\n떨어져도 마지막 체크포인트에서 다시 시작!"
	else "WASD: 이동 · 스페이스바: 점프\n마우스 오른쪽 끌기: 카메라 · 휠: 확대/축소\n떨어져도 마지막 체크포인트에서 다시 시작!"
label({
	Size = UDim2.new(1, -24, 0, 74),
	Position = UDim2.fromOffset(12, 6),
	Text = tutorialText,
	TextWrapped = true,
	MaxTextSize = 17,
	LineHeight = 1.1,
	Parent = tutorial,
})
local okButton = Instance.new("TextButton")
okButton.AnchorPoint = Vector2.new(0.5, 1)
okButton.Position = UDim2.new(0.5, 0, 1, -8)
okButton.Size = UDim2.fromOffset(150, 42)
okButton.BackgroundColor3 = Color3.fromRGB(255, 205, 80)
okButton.Font = Enum.Font.GothamBlack
okButton.TextSize = 20
okButton.TextColor3 = Color3.fromRGB(60, 40, 0)
okButton.Text = "알겠어요!"
okButton.AutoButtonColor = true
corner(okButton, 12)
okButton.Parent = tutorial

local tutorialDone = false
local function closeTutorial()
	if tutorialDone then
		return
	end
	tutorialDone = true
	TweenService:Create(tutorial, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	task.delay(0.2, function()
		tutorial.Visible = false
	end)
end
okButton.Activated:Connect(closeTutorial)

local function onViewport()
	updateScale()
end
local function hookCamera()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(onViewport)
	end
	onViewport()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
hookCamera()

-- 효과음: Roblox 클라이언트 기본 소리만(rbxasset://sounds/). 없으면 조용히 넘어간다.
local function makeSound(id: string, volume: number, speed: number): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume
	s.PlaybackSpeed = speed
	s.Parent = SoundService
	return s
end
local cpSound = makeSound("rbxasset://sounds/volume_slider.ogg", 0.6, 1.2)
local clearSound = makeSound("rbxasset://sounds/impact_explosion_03.mp3", 0.25, 1.3)
local function play(s: Sound)
	pcall(function()
		s:Play()
	end)
end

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

-- 진행 상태 갱신
local lastIndex = attr("CheckpointIndex")
local lastRespawn = attr("RespawnCount")

local function refresh()
	local index = attr("CheckpointIndex")
	local best = attr("BestCheckpoint")
	local zone = Course.ZONES[Course.zoneOf(math.min(index + 1, TOTAL))]
	if index >= TOTAL then
		stageLabel.Text = "★ 모든 구역 클리어! ★"
		goalLabel.Text = "파란 발판을 밟으면 광장으로 돌아가요"
	elseif index == 0 and best >= TOTAL then
		stageLabel.Text = string.format("다시 도전 · 0 / %d (클리어함)", TOTAL)
		goalLabel.Text = "다음 목표 ▶ 체크포인트 1"
	elseif index == 0 then
		stageLabel.Text = string.format("%d구역 %s · 0 / %d", zone.id, zone.name, TOTAL)
		goalLabel.Text = "다음 목표 ▶ 화살표를 따라 체크포인트 1 로!"
	else
		stageLabel.Text = string.format("%d구역 %s · %d / %d", zone.id, zone.name, index, TOTAL)
		goalLabel.Text = string.format("다음 목표 ▶ 체크포인트 %d · %s", index + 1, Course.stageName(index + 1))
	end
end

player:GetAttributeChangedSignal("CheckpointIndex"):Connect(function()
	local index = attr("CheckpointIndex")
	if index > lastIndex then
		local part = checkpointPart(index)
		if index >= TOTAL then
			showToast("★ 모두 클리어! 정말 잘했어요! ★", 4)
			play(clearSound)
			if part then
				burst(part, 70, Color3.fromRGB(255, 226, 120), 22)
				burst(part, 40, Color3.fromRGB(180, 220, 255), 16)
			end
		else
			showToast(string.format("체크포인트 %d 저장!", index), 2)
			play(cpSound)
			if part then
				burst(part, 26, Color3.fromRGB(255, 232, 140), 12)
			end
		end
		if index >= 1 then
			task.delay(1.5, closeTutorial)
		end
	elseif index == 0 and lastIndex >= TOTAL then
		showToast("광장으로 돌아왔어요!", 2)
	end
	lastIndex = index
	refresh()
end)
player:GetAttributeChangedSignal("BestCheckpoint"):Connect(refresh)
player:GetAttributeChangedSignal("RespawnCount"):Connect(function()
	local count = attr("RespawnCount")
	if count > lastRespawn then
		local index = attr("CheckpointIndex")
		showToast(if index == 0 then "광장에서 다시 시작!" else string.format("체크포인트 %d 에서 다시!", index), 1.4)
	end
	lastRespawn = count
end)
refresh()

-- 캐릭터: 처음 한 번 카메라 거리 맞추기 + 착지 반짝임
local cameraSet = false
local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if humanoid == nil or root == nil then
		return
	end
	if not cameraSet then
		cameraSet = true
		task.defer(function()
			pcall(function()
				local before = player.CameraMinZoomDistance
				player.CameraMinZoomDistance = CAMERA_START_DISTANCE
				task.wait(0.1)
				player.CameraMinZoomDistance = before
			end)
		end)
	end
	local feet = Instance.new("Attachment")
	feet.Name = "StarRunFeet"
	feet.Position = Vector3.new(0, -2.8, 0)
	feet.Parent = root
	local dust = Instance.new("ParticleEmitter")
	dust.Rate = 0
	dust.Lifetime = NumberRange.new(0.25, 0.45)
	dust.Speed = NumberRange.new(3, 5)
	dust.SpreadAngle = Vector2.new(85, 85)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 0) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	dust.LightEmission = 0.8
	dust.Color = ColorSequence.new(Color3.fromRGB(255, 244, 200))
	dust.Parent = feet
	local airborneSince = 0
	humanoid.StateChanged:Connect(function(old, new)
		if new == Enum.HumanoidStateType.Freefall then
			airborneSince = os.clock()
		elseif new == Enum.HumanoidStateType.Landed and old == Enum.HumanoidStateType.Freefall then
			if os.clock() - airborneSince > 0.15 then
				dust:Emit(7)
			end
		end
	end)
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

-- 화살표: 다음 체크포인트 방향(카메라 기준)
RunService.RenderStepped:Connect(function()
	local index = attr("CheckpointIndex")
	local target = if index < TOTAL then checkpointPart(index + 1) else nil
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if target == nil or root == nil or camera == nil then
		nav.Visible = false
		return
	end
	local offset = target.Position - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if forward.Magnitude < 0.01 then
		nav.Visible = false
		return
	end
	nav.Visible = true
	if flat.Magnitude < 1 then
		arrow.Text = "▼" -- 바로 아래/위: 방향 대신 표시만
		arrow.Rotation = 0
	else
		forward = forward.Unit
		local right = forward:Cross(Vector3.yAxis)
		arrow.Text = "▲"
		arrow.Rotation = math.deg(math.atan2(flat:Dot(right), flat:Dot(forward)))
	end
	distanceLabel.Text = string.format("체크포인트 %d · %d m", index + 1, math.floor(offset.Magnitude + 0.5))
end)

-- 구역 조명(구역에 들어가면 부드럽게 바뀜)
require(script.Parent:WaitForChild("Ambience")).start(player)
