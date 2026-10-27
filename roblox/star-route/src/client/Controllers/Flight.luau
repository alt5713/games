--!strict
--[[
	수평면 비행 조종(클라이언트). 탑승 중일 때만 동작한다.
	  - 이동: 기본 조작(키보드 WASD·모바일 조이스틱·게임패드)의 이동 벡터를 카메라 기준으로 바꿔 쓴다.
	  - 높이: 서버가 넣어 준 PlaneY(성계 비행면)를 유지한다(상하 조작 없음 → 모바일 멀미·조작 부담 감소).
	  - 속도 상한: 서버가 넣어 준 MaxSpeed 속성. 서버도 따로 검증한다(MovementGuard).
	  - 자동 항로(게임 패스): 목적지를 정하면 같은 속도로 그쪽으로 날아간다. 손으로 조종하면 바로 꺼진다.
	  - 우주에서 실수로 내리지 않게 탑승 중에는 점프(내리기)를 막는다. 정거장에서 자동으로 내릴 일은 없다.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Flight = {}

local player = Players.LocalPlayer
local controls: any = nil
local velocity = Vector3.zero
local yaw: number? = nil
local autopilot: Vector3? = nil
local autopilotListeners: { (boolean) -> () } = {}

local ARRIVE_DISTANCE = 14

local function getControls(): any
	if controls then
		return controls
	end
	local ok, result = pcall(function()
		local module = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5)
		return (require(module :: any) :: any):GetControls()
	end)
	if ok then
		controls = result
	end
	return controls
end

function Flight.myShip(): Model?
	local folder = workspace:FindFirstChild("Ships")
	return folder and folder:FindFirstChild(tostring(player.UserId)) :: Model?
end

function Flight.position(): Vector3?
	local ship = Flight.myShip()
	local hull = ship and ship.PrimaryPart
	return if hull then hull.Position else nil
end

function Flight.isSeated(): boolean
	local ship = Flight.myShip()
	local seat = ship and ship:FindFirstChild("Seat") :: VehicleSeat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return seat ~= nil and humanoid ~= nil and seat.Occupant == humanoid
end

function Flight.onAutopilot(fn: (boolean) -> ())
	table.insert(autopilotListeners, fn)
end

function Flight.setAutopilot(target: Vector3?)
	autopilot = target
	for _, fn in autopilotListeners do
		task.spawn(fn, target ~= nil)
	end
end

function Flight.autopilotActive(): boolean
	return autopilot ~= nil
end

local function manualInput(seat: VehicleSeat): Vector3
	local c = getControls()
	local raw = if c then c:GetMoveVector() else Vector3.zero
	if raw.Magnitude < 0.05 then
		raw = Vector3.new(seat.SteerFloat, 0, -seat.ThrottleFloat)
	end
	if raw.Magnitude < 0.05 then
		return Vector3.zero
	end
	local camera = workspace.CurrentCamera
	local look = camera.CFrame.LookVector
	local right = camera.CFrame.RightVector
	local forward = Vector3.new(look.X, 0, look.Z)
	local side = Vector3.new(right.X, 0, right.Z)
	if forward.Magnitude < 1e-3 then
		return Vector3.zero
	end
	local dir = forward.Unit * -raw.Z + side.Unit * raw.X
	if dir.Magnitude > 1 then
		dir = dir.Unit
	end
	return dir
end

local function setJumpAllowed(allowed: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, allowed)
	end
end

local wasSeated = false

local function step(dt: number)
	local ship = Flight.myShip()
	local seated = ship ~= nil and Flight.isSeated()
	if seated ~= wasSeated then
		wasSeated = seated
		setJumpAllowed(not seated)
	end
	if ship == nil or not seated then
		velocity = Vector3.zero
		yaw = nil
		return
	end
	local hull = ship.PrimaryPart
	local seat = ship:FindFirstChild("Seat") :: VehicleSeat?
	local move = hull and hull:FindFirstChild("Move") :: LinearVelocity?
	local turn = hull and hull:FindFirstChild("Turn") :: AlignOrientation?
	if hull == nil or seat == nil or move == nil or turn == nil or hull.Anchored then
		return
	end
	local maxSpeed = (ship:GetAttribute("MaxSpeed") :: number?) or 40
	local planeY = (ship:GetAttribute("PlaneY") :: number?) or hull.Position.Y

	local dir = manualInput(seat)
	if dir.Magnitude > 0 and autopilot then
		Flight.setAutopilot(nil) -- 손으로 조종하면 자동 항로 끔
	end
	if autopilot then
		local target = autopilot :: Vector3
		local flat = Vector3.new(target.X - hull.Position.X, 0, target.Z - hull.Position.Z)
		if flat.Magnitude <= ARRIVE_DISTANCE then
			Flight.setAutopilot(nil)
			dir = Vector3.zero
		else
			-- 가까워지면 천천히(지나치지 않게)
			dir = flat.Unit * math.clamp(flat.Magnitude / 40, 0.3, 1)
		end
	end
	velocity = velocity:Lerp(dir * maxSpeed, math.clamp(dt * 4, 0, 1))
	local vy = math.clamp((planeY - hull.Position.Y) * 5, -30, 30)
	move.VectorVelocity = Vector3.new(velocity.X, vy, velocity.Z)

	if yaw == nil then
		local _, y = hull.CFrame:ToOrientation()
		yaw = y
	end
	if velocity.Magnitude > 2 then
		local desired = math.atan2(-velocity.X, -velocity.Z)
		local diff = (desired - (yaw :: number) + math.pi) % (2 * math.pi) - math.pi
		yaw = (yaw :: number) + diff * math.clamp(dt * 6, 0, 1)
	end
	local bank = math.clamp(-(velocity:Dot(hull.CFrame.RightVector)) / maxSpeed, -1, 1) * math.rad(12)
	turn.CFrame = CFrame.fromOrientation(0, yaw :: number, 0) * CFrame.Angles(0, 0, bank)
end

function Flight.start()
	RunService.Heartbeat:Connect(step)
end

return Flight
