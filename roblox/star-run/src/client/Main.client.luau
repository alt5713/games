--[[
	별길 달리기 화면 안내(클라이언트).
	- 위: 스테이지 진행, 다음 목표
	- 화살표: 다음 체크포인트 방향(카메라 기준)과 거리
	- 아래: 처음 조작법 안내(버튼으로 닫거나 첫 체크포인트에서 자동으로 닫힘)
	- 체크포인트에 닿으면 짧은 알림
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local StageData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StageData"))

local player = Players.LocalPlayer
local TOTAL = StageData.STAGE_COUNT

local gui = Instance.new("ScreenGui")
gui.Name = "StarRunHud"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function maxWidth(parent: GuiObject, width: number)
	local c = Instance.new("UISizeConstraint")
	c.MaxSize = Vector2.new(width, math.huge)
	c.Parent = parent
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.4
	l.TextSize = 20
	for key, value in props do
		(l :: any)[key] = value
	end
	return l
end

-- 위쪽: 진행 상황
local topBar = Instance.new("Frame")
topBar.AnchorPoint = Vector2.new(0.5, 0)
topBar.Position = UDim2.new(0.5, 0, 0, 8)
topBar.Size = UDim2.new(0.9, 0, 0, 72)
topBar.BackgroundColor3 = Color3.fromRGB(40, 34, 80)
topBar.BackgroundTransparency = 0.25
corner(topBar, 14)
maxWidth(topBar, 440)
topBar.Parent = gui

local stageLabel = label({
	Size = UDim2.new(1, -16, 0, 34),
	Position = UDim2.fromOffset(8, 4),
	TextSize = 24,
	Font = Enum.Font.GothamBlack,
	Parent = topBar,
})
local goalLabel = label({
	Size = UDim2.new(1, -16, 0, 26),
	Position = UDim2.fromOffset(8, 40),
	TextSize = 18,
	TextColor3 = Color3.fromRGB(255, 226, 140),
	Parent = topBar,
})

-- 방향 화살표
local arrow = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 88),
	Size = UDim2.fromOffset(64, 64),
	Text = "▲",
	TextSize = 56,
	TextColor3 = Color3.fromRGB(255, 220, 90),
	TextStrokeTransparency = 0,
	TextStrokeColor3 = Color3.fromRGB(60, 40, 0),
	Parent = gui,
})
local distanceLabel = label({
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 150),
	Size = UDim2.fromOffset(160, 24),
	TextSize = 18,
	Parent = gui,
})

-- 알림
local toast = label({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.36),
	Size = UDim2.new(0.9, 0, 0, 60),
	TextSize = 36,
	Font = Enum.Font.GothamBlack,
	TextColor3 = Color3.fromRGB(255, 230, 120),
	TextStrokeTransparency = 0,
	TextTransparency = 1,
	TextStrokeColor3 = Color3.fromRGB(70, 40, 0),
	Parent = gui,
})

local toastToken = 0
local function showToast(text: string, seconds: number)
	toastToken += 1
	local token = toastToken
	toast.Text = text
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0
	task.delay(seconds, function()
		if token ~= toastToken then
			return
		end
		local info = TweenInfo.new(0.6)
		TweenService:Create(toast, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
end

-- 아래쪽: 처음 조작법 안내
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local tutorial = Instance.new("Frame")
tutorial.AnchorPoint = Vector2.new(0.5, 1)
tutorial.Position = UDim2.new(0.5, 0, 1, -24)
tutorial.Size = UDim2.new(0.8, 0, 0, 170)
tutorial.BackgroundColor3 = Color3.fromRGB(40, 34, 80)
tutorial.BackgroundTransparency = 0.15
corner(tutorial, 16)
maxWidth(tutorial, 500)
tutorial.Parent = gui

local tutorialText = if touch
	then "왼쪽 아래 조이스틱으로 움직이고,\n오른쪽 아래 버튼으로 점프해요.\n화면을 끌면 카메라가 돌아가요.\n떨어져도 괜찮아요! 마지막 체크포인트에서 다시 시작해요."
	else "W A S D 로 움직이고, 스페이스바로 점프해요.\n마우스 오른쪽 버튼을 누른 채 끌면 카메라가 돌아가요. 휠로 확대·축소!\n떨어져도 괜찮아요! 마지막 체크포인트에서 다시 시작해요."
label({
	Size = UDim2.new(1, -24, 1, -64),
	Position = UDim2.fromOffset(12, 8),
	Text = tutorialText,
	TextWrapped = true,
	TextSize = 18,
	Parent = tutorial,
})
local okButton = Instance.new("TextButton")
okButton.AnchorPoint = Vector2.new(0.5, 1)
okButton.Position = UDim2.new(0.5, 0, 1, -8)
okButton.Size = UDim2.fromOffset(160, 48)
okButton.BackgroundColor3 = Color3.fromRGB(255, 205, 80)
okButton.Font = Enum.Font.GothamBlack
okButton.TextSize = 22
okButton.TextColor3 = Color3.fromRGB(60, 40, 0)
okButton.Text = "알겠어요!"
corner(okButton, 12)
okButton.Parent = tutorial
okButton.Activated:Connect(function()
	tutorial.Visible = false
end)

-- 진행 상태 갱신
local lastIndex = player:GetAttribute("CheckpointIndex") or 0

local function refresh()
	local index = player:GetAttribute("CheckpointIndex") or 0
	if index >= TOTAL then
		stageLabel.Text = "★ 1구역 별밭 클리어! ★"
		goalLabel.Text = "다음 구역은 곧 열려요 · 파란 발판으로 광장에 돌아가요"
	elseif index == 0 then
		stageLabel.Text = string.format("1구역 별밭 · 0 / %d", TOTAL)
		goalLabel.Text = "다음 목표 ▶ 화살표를 따라 체크포인트 1 로!"
	else
		stageLabel.Text = string.format("1구역 별밭 · %d / %d", index, TOTAL)
		goalLabel.Text = string.format("다음 목표 ▶ 체크포인트 %d · %s", index + 1, StageData.stageName(index + 1))
	end
end

player:GetAttributeChangedSignal("CheckpointIndex"):Connect(function()
	local index = player:GetAttribute("CheckpointIndex") or 0
	if index > lastIndex then
		if index >= TOTAL then
			showToast("★ 1구역 클리어! 정말 잘했어요! ★", 4)
		else
			showToast(string.format("체크포인트 %d 저장!", index), 2)
		end
		if index >= 1 then
			task.delay(2, function()
				tutorial.Visible = false
			end)
		end
	end
	lastIndex = index
	refresh()
end)
refresh()

-- 화살표: 다음 체크포인트 방향
local checkpoints = workspace:WaitForChild("Checkpoints")

RunService.RenderStepped:Connect(function()
	local index = player:GetAttribute("CheckpointIndex") or 0
	local target = if index < TOTAL then checkpoints:FindFirstChild("CP_" .. (index + 1)) :: BasePart? else nil
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local camera = workspace.CurrentCamera
	if target == nil or root == nil or camera == nil then
		arrow.Visible = false
		distanceLabel.Visible = false
		return
	end
	local offset = target.Position - root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 or forward.Magnitude < 0.01 then
		arrow.Visible = false
		distanceLabel.Visible = false
		return
	end
	forward = forward.Unit
	local right = forward:Cross(Vector3.yAxis)
	local angle = math.deg(math.atan2(flat:Dot(right), flat:Dot(forward)))
	arrow.Rotation = angle
	arrow.Visible = true
	distanceLabel.Visible = true
	distanceLabel.Text = string.format("%d m", math.floor(offset.Magnitude + 0.5))
end)
