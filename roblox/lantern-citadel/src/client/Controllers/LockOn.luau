--!strict
--[[
	대상 고정(락온). 클라이언트 카메라·몸 방향만 바꾼다(판정은 서버가 캐릭터 방향으로 계산).
	  - 켜면 화면 가운데에 가장 가까운 적(잡몹·보스)을 고른다. 다시 누르면 끈다.
	  - 고정 중에는 카메라가 내 뒤에서 대상을 보고, 캐릭터가 대상을 향한다.
	  - 대상이 쓰러지거나 멀어지면 자동으로 풀린다.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Store = require(script.Parent.Parent.Store)

local LockOn = {}

local MAX_RANGE = 60
local CAMERA_BACK = 14
local CAMERA_UP = 6

local player = Players.LocalPlayer
local target: Model? = nil
local marker: BillboardGui? = nil

local function citadel(): Instance?
	return workspace:FindFirstChild("Citadel")
end

local function candidates(): { Model }
	local list = {}
	local root = citadel()
	if root == nil then
		return list
	end
	for _, folderName in { "Enemies", "Boss" } do
		local folder = root:FindFirstChild(folderName)
		if folder then
			for _, child in folder:GetChildren() do
				if
					child:IsA("Model")
					and child:GetAttribute("LC_Targetable") == true
					and child.PrimaryPart
				then
					table.insert(list, child)
				end
			end
		end
	end
	return list
end

local function rootPart(): BasePart?
	local char = player.Character
	return if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function valid(model: Model?): boolean
	if model == nil or model.Parent == nil or model.PrimaryPart == nil then
		return false
	end
	if model:GetAttribute("LC_Targetable") ~= true then
		return false
	end
	local root = rootPart()
	return root ~= nil and ((model.PrimaryPart :: BasePart).Position - root.Position).Magnitude <= MAX_RANGE
end

local function setMarker(model: Model?)
	if marker then
		marker:Destroy()
		marker = nil
	end
	if model and model.PrimaryPart then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(40, 40)
		gui.AlwaysOnTop = true
		gui.StudsOffset = Vector3.new(0, 1, 0)
		local dot = Instance.new("TextLabel")
		dot.Size = UDim2.fromScale(1, 1)
		dot.BackgroundTransparency = 1
		dot.Text = "◆"
		dot.TextColor3 = Color3.fromRGB(255, 240, 200)
		dot.TextStrokeTransparency = 0.2
		dot.TextScaled = true
		dot.Parent = gui
		gui.Adornee = model.PrimaryPart
		gui.Parent = player:WaitForChild("PlayerGui")
		marker = gui
	end
end

local function setTarget(model: Model?)
	target = model
	setMarker(model)
	Store.set("lockTarget", model)
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = model == nil
	end
end

function LockOn.pick(): Model?
	local camera = workspace.CurrentCamera
	local root = rootPart()
	if camera == nil or root == nil then
		return nil
	end
	local best: Model? = nil
	local bestScore = math.huge
	for _, model in candidates() do
		if valid(model) then
			local pos = (model.PrimaryPart :: BasePart).Position
			local toTarget = pos - camera.CFrame.Position
			local facing = camera.CFrame.LookVector:Dot(toTarget.Unit)
			if facing > 0.2 then
				local score = (pos - root.Position).Magnitude * (2 - facing)
				if score < bestScore then
					best, bestScore = model, score
				end
			end
		end
	end
	return best
end

function LockOn.toggle()
	if target then
		setTarget(nil)
	else
		setTarget(LockOn.pick())
	end
end

function LockOn.current(): Model?
	return target
end

function LockOn.start()
	RunService:BindToRenderStep("LC_LockOn", Enum.RenderPriority.Camera.Value + 1, function()
		if target == nil then
			return
		end
		if not valid(target) then
			setTarget(nil)
			return
		end
		local root = rootPart()
		local camera = workspace.CurrentCamera
		if root == nil or camera == nil then
			return
		end
		local targetPos = ((target :: Model).PrimaryPart :: BasePart).Position
		local flat = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
		if flat.Magnitude > 0.5 then
			local dir = flat.Unit
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
			local eye = root.Position - dir * CAMERA_BACK + Vector3.new(0, CAMERA_UP, 0)
			camera.CFrame = CFrame.lookAt(eye, targetPos:Lerp(root.Position, 0.35))
		end
	end)
	player.CharacterAdded:Connect(function()
		setTarget(nil)
	end)
end

return LockOn
