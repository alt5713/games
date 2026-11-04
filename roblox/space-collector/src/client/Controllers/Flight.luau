--!strict
--[[
	평면 호버 비행 조종(클라이언트). 탑승 중일 때만 동작한다.
	  - 이동: 기본 조작(키보드 WASD·모바일 조이스틱·게임패드)의 이동 벡터를 카메라 기준으로 바꿔 쓴다.
	  - 높이: 아래로 레이캐스트해 지면 위 HoverHeight 를 유지한다(모바일에서 어지럽지 않게 상하 조작 없음).
	  - 속도 상한: 서버가 넣어 준 MaxSpeed 속성. 서버도 따로 검증한다.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Flight = {}

local player = Players.LocalPlayer
local controls: any = nil
local velocity = Vector3.zero
local yaw: number? = nil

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

function Flight.isSeated(): boolean
	local ship = Flight.myShip()
	local seat = ship and ship:FindFirstChild("Seat") :: VehicleSeat?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return seat ~= nil and humanoid ~= nil and seat.Occupant == humanoid
end

local function moveInput(seat: VehicleSeat): Vector3
	local c = getControls()
	local raw = if c then c:GetMoveVector() else Vector3.zero
	if raw.Magnitude < 0.05 then
		-- 대체: 좌석의 스로틀·조향 입력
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

local function step(dt: number)
	local ship = Flight.myShip()
	if ship == nil or not Flight.isSeated() then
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
	local hover = (ship:GetAttribute("HoverHeight") :: number?) or 7

	local dir = moveInput(seat)
	local target = dir * maxSpeed
	velocity = velocity:Lerp(target, math.clamp(dt * 4, 0, 1))

	-- 지면 높이 유지
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { ship }
	for _, name in { "Ships", "Collectibles" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(hull.Position, Vector3.new(0, -80, 0), params)
	local vy = -12
	if hit then
		vy = math.clamp((hit.Position.Y + hover - hull.Position.Y) * 5, -30, 30)
	end
	move.VectorVelocity = Vector3.new(velocity.X, vy, velocity.Z)

	-- 진행 방향으로 부드럽게 회전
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
