--!strict
--[[
	작업대 카메라: 판 가운데를 중심으로 90도씩 돌려 보는 쿼터뷰 + 위에서 보기.
	판이 없으면 Roblox 기본 카메라로 돌아간다. 마우스 휠로 거리 조절.
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CameraRig = {}

CameraRig.yawStep = 0
CameraRig.topView = false

local focus: Vector3? = nil
local distance = 40
local minDistance, maxDistance = 18, 120
local current: CFrame? = nil

function CameraRig.setFocus(center: Vector3?, radius: number?)
	focus = center
	if center and radius then
		distance = math.clamp(radius * 2.4 + 14, minDistance, maxDistance)
	end
	local camera = workspace.CurrentCamera
	if center then
		camera.CameraType = Enum.CameraType.Scriptable
	else
		camera.CameraType = Enum.CameraType.Custom
		current = nil
	end
end

function CameraRig.active(): boolean
	return focus ~= nil
end

function CameraRig.turn(delta: number)
	CameraRig.yawStep = (CameraRig.yawStep + delta) % 4
end

-- 두 손가락 벌리기(scale > 1)는 가까이, 모으기는 멀리. TouchPinch 의 scale 은 제스처 시작부터의 누적값이라
-- 시작할 때 거리를 기억해 두고 그 거리 ÷ scale 로 맞춘다.
local pinchBase = distance

function CameraRig.pinch(scale: number, began: boolean)
	if began then
		pinchBase = distance
		return
	end
	if scale ~= scale or scale <= 0 then
		return
	end
	distance = math.clamp(pinchBase / scale, minDistance, maxDistance)
end

function CameraRig.toggleTop()
	CameraRig.topView = not CameraRig.topView
end

local function goal(): CFrame?
	local center = focus
	if center == nil then
		return nil
	end
	local yaw = math.rad(CameraRig.yawStep * 90 + 35)
	if CameraRig.topView then
		local eye = center
			+ CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(0, distance, distance * 0.08))
		return CFrame.lookAt(eye, center)
	end
	local eye = center
		+ CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(0, distance * 0.65, distance))
	return CFrame.lookAt(eye, center)
end

function CameraRig.start()
	RunService.RenderStepped:Connect(function(dt: number)
		local target = goal()
		if target == nil then
			return
		end
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		current = if current then current:Lerp(target, math.clamp(dt * 10, 0, 1)) else target
		camera.CFrame = current :: CFrame
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if processed or focus == nil then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			distance = math.clamp(distance - input.Position.Z * 4, minDistance, maxDistance)
		end
	end)
end

return CameraRig
