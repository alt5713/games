--!strict
--[[
	우주선 생성·탑승·워프·이동 검증.

	조종감: 배의 물리는 탑승한 플레이어 클라이언트가 소유하고(VehicleSeat 기본 동작),
	클라이언트 FlightController 가 LinearVelocity / AlignOrientation 을 조종한다(평면 호버 비행).
	서버 권한: 서버는 MOVEMENT_CHECK 마다 위치를 보고
	  - 최대 속도보다 너무 빨리 움직이면(순간이동 해킹) 마지막 정상 위치로 되돌리고
	  - 행성 밖·지면 아래로 나가면 정거장 패드로 돌려보낸다.
	흡입·판매 판정은 모두 이 서버 위치로만 한다(trustedPosition: 검사 사이에 순간이동한 위치는 믿지 않음).
	  - 유예(grace)는 서버가 배를 옮긴 직후(placeAt)와 탑승 직후(묶임 → 조종 전환)에만 준다.
	    탑승 요청을 반복해 유예를 이어 붙일 수 없고, 유예 중에도 큰 이동은 되돌린다(observeStrict).
	  - 배가 사라졌으면(월드 아래로 떨어져 엔진이 지움 등) 다음 검사에서 다시 만든다.
]]

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local WorldService = require(script.Parent.WorldService)

local Engine = ReplicatedStorage.Shared.Engine
local MovementGuard = require(Engine.Movement.MovementGuard)
local Game = ReplicatedStorage.Shared.Game
local Monetization = require(Game.Config.Monetization)
local Ships = require(Game.Config.Ships)
local Tuning = require(Game.Config.Tuning)

local ShipService = {}

ShipService.COLLISION_GROUP = "Ships"

type Record = {
	model: Model,
	hull: BasePart,
	seat: VehicleSeat,
	shipId: string,
	tracker: MovementGuard.Tracker,
	lastPos: Vector3,
	lastGood: CFrame,
	lastCheck: number,
	sucking: boolean,
	pendingGrace: boolean, -- 서버가 옮긴 뒤(placeAt) 첫 탑승에만 유예를 준다
}

local records: { [Player]: Record } = {}
local statsProvider: ((Player) -> any)? = nil

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function makePart(model: Model, name: string, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Name = name
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.Massless = true
	for key, value in props do
		(p :: any)[key] = value
	end
	p.CollisionGroup = ShipService.COLLISION_GROUP
	p.Parent = model
	return p
end

-- 둥근 몸통 + 날개 + 유리 덮개 + 꼬리 빛. 배마다 크기·색만 다른 자리표시 모델.
local function buildModel(player: Player, shipId: string, trailId: string, vip: boolean): Record
	local def = Ships.byId[shipId] or Ships.byId[Ships.STARTER]
	local s = def.size
	local model = Instance.new("Model")
	model.Name = tostring(player.UserId)

	local hull = makePart(model, "Hull", {
		Size = Vector3.new(s * 0.7, s * 0.35, s),
		Color = rgb(def.color),
		CanCollide = true,
		Massless = false,
	})
	local nose = makePart(model, "Nose", {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(s * 0.7, s * 0.7, s * 0.7) * 0.6,
		Color = rgb(def.color),
		CFrame = hull.CFrame * CFrame.new(0, 0, -s * 0.5),
	})
	local canopy = makePart(model, "Canopy", {
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(s * 0.4, s * 0.4, s * 0.4),
		Color = Color3.fromRGB(170, 230, 255),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.35,
		CFrame = hull.CFrame * CFrame.new(0, s * 0.2, -s * 0.15),
	})
	local wingL = makePart(model, "WingL", {
		Shape = Enum.PartType.Wedge,
		Size = Vector3.new(0.4, s * 0.5, s * 0.6),
		Color = rgb(def.color):Lerp(Color3.new(1, 1, 1), 0.3),
		CFrame = hull.CFrame * CFrame.new(-s * 0.55, 0, s * 0.1) * CFrame.Angles(0, 0, math.rad(90)),
	})
	local wingR = makePart(model, "WingR", {
		Shape = Enum.PartType.Wedge,
		Size = Vector3.new(0.4, s * 0.5, s * 0.6),
		Color = rgb(def.color):Lerp(Color3.new(1, 1, 1), 0.3),
		CFrame = hull.CFrame * CFrame.new(s * 0.55, 0, s * 0.1) * CFrame.Angles(0, 0, math.rad(-90)),
	})
	-- 흡입 범위 표시(아래쪽 원판). 흡입 중일 때만 보인다.
	local field = makePart(model, "SuctionField", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 20, 20),
		Color = Color3.fromRGB(140, 230, 255),
		Material = Enum.Material.Neon,
		Transparency = 1,
		CanQuery = false,
		CanTouch = false,
		CFrame = hull.CFrame
			* CFrame.new(0, -Tuning.HOVER_HEIGHT + 0.5, 0)
			* CFrame.Angles(0, 0, math.rad(90)),
	})
	for _, p in { nose, canopy, wingL, wingR, field } do
		weld(hull, p)
	end
	-- VIP 도색(외형만, Quality Phase 6): 날개를 금빛 Neon 으로
	if vip then
		for _, wing in { wingL, wingR } do
			wing.Color = rgb(Monetization.VIP_PAINT)
			wing.Material = Enum.Material.Neon
		end
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name = "Seat"
	seat.Material = Enum.Material.SmoothPlastic
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.Size = Vector3.new(2, 0.6, 2)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.CFrame = hull.CFrame * CFrame.new(0, s * 0.18 + 0.3, s * 0.1)
	seat.CollisionGroup = ShipService.COLLISION_GROUP
	seat.Parent = model
	weld(hull, seat)

	-- 조종용 구속(클라이언트가 값을 넣는다)
	local attach = Instance.new("Attachment")
	attach.Name = "Drive"
	attach.Parent = hull
	local linear = Instance.new("LinearVelocity")
	linear.Name = "Move"
	linear.Attachment0 = attach
	linear.RelativeTo = Enum.ActuatorRelativeTo.World
	linear.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linear.MaxForce = 1e7
	linear.VectorVelocity = Vector3.zero
	linear.Parent = hull
	local align = Instance.new("AlignOrientation")
	align.Name = "Turn"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attach
	align.MaxTorque = 1e7
	align.Responsiveness = 25
	align.Parent = hull

	-- 꼬리 빛(VIP 꾸미기 색)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-s * 0.3, 0, s * 0.5)
	a0.Parent = hull
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(s * 0.3, 0, s * 0.5)
	a1.Parent = hull
	local trail = Instance.new("Trail")
	trail.Name = "Trail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.6
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(rgb(Monetization.trails[trailId] or Monetization.trails.default))
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = hull

	-- 이름표
	local tag = Instance.new("BillboardGui")
	tag.Name = "NameTag"
	tag.Size = UDim2.fromOffset(160, 30)
	tag.StudsOffset = Vector3.new(0, s * 0.6 + 2, 0)
	tag.MaxDistance = 150
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.FredokaOne
	text.TextStrokeTransparency = 0.4
	text.TextColor3 = if vip then Color3.fromRGB(255, 215, 90) else Color3.new(1, 1, 1)
	text.Text = (if vip then "VIP · " else "") .. player.DisplayName
	text.Parent = tag
	tag.Parent = hull

	model.PrimaryPart = hull
	model:SetAttribute("OwnerId", player.UserId)
	model:SetAttribute("ShipId", def.id)
	model:SetAttribute("HoverHeight", Tuning.HOVER_HEIGHT)
	model:SetAttribute("Vip", vip)

	return {
		model = model,
		hull = hull,
		seat = seat,
		shipId = def.id,
		tracker = MovementGuard.new(),
		lastPos = hull.CFrame.Position,
		lastGood = hull.CFrame,
		lastCheck = os.clock(),
		sucking = false,
		pendingGrace = false,
	}
end

local function setAnchored(record: Record, anchored: boolean)
	record.hull.Anchored = anchored
	if anchored then
		local move = record.hull:FindFirstChild("Move") :: LinearVelocity?
		if move then
			move.VectorVelocity = Vector3.zero
		end
		record.hull.AssemblyLinearVelocity = Vector3.zero
		record.hull.AssemblyAngularVelocity = Vector3.zero
	end
end

-- 흡입 반경·속도 등 능력치를 모델 속성에 반영(클라이언트 표시·조종용)
function ShipService.refresh(player: Player)
	local record = records[player]
	if record == nil or statsProvider == nil then
		return
	end
	local provider = statsProvider :: (Player) -> any
	local stats = provider(player)
	if stats == nil then
		return
	end
	if (stats.vip == true) ~= (record.model:GetAttribute("Vip") == true) then
		-- VIP 패스를 방금 샀다: 이름표·꾸미기를 다시 만든다
		task.defer(ShipService.spawn, player)
		return
	end
	record.model:SetAttribute("MaxSpeed", stats.speed)
	record.model:SetAttribute("Radius", stats.radius)
	local field = record.model:FindFirstChild("SuctionField") :: BasePart?
	if field then
		-- 충돌 없는 부품이라 크기만 바꿔도 중심(용접 위치)은 그대로다
		field.Size = Vector3.new(0.2, stats.radius * 2, stats.radius * 2)
	end
end

function ShipService.setStatsProvider(fn: (Player) -> any)
	statsProvider = fn
end

function ShipService.get(player: Player): Model?
	local record = records[player]
	return if record then record.model else nil
end

function ShipService.position(player: Player): Vector3?
	local record = records[player]
	return if record then record.hull.Position else nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

--[[
	판매·흡입 판정에 쓰는 위치. 마지막 검사 이후 최고 속도로 갈 수 없는 곳에 있거나 의심 상태면
	마지막으로 확인된 위치를 돌려준다(순간이동해서 판매 패드에 닿은 뒤 바로 Sell 을 보내는 수법 차단).
]]
function ShipService.trustedPosition(player: Player): Vector3?
	local record = records[player]
	if record == nil or record.hull.Parent == nil then
		return nil
	end
	local pos = record.hull.Position
	if record.hull.Anchored then
		return pos
	end
	local def = Ships.byId[record.shipId]
	local speed = if def then def.speed else 60
	local plausible =
		MovementGuard.isPlausible(flatDistance(pos, record.lastPos), os.clock() - record.lastCheck, speed)
	if record.tracker.strikes > 0 or not plausible then
		return record.lastPos
	end
	return pos
end

function ShipService.isSeated(player: Player): boolean
	local record = records[player]
	if record == nil then
		return false
	end
	local occupant = record.seat.Occupant
	return occupant ~= nil and occupant.Parent == player.Character
end

function ShipService.board(player: Player): boolean
	local record = records[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if record == nil or humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	local wasAnchored = record.hull.Anchored
	local grant = wasAnchored and record.pendingGrace
	record.pendingGrace = false
	setAnchored(record, false)
	if record.seat.Occupant ~= humanoid then
		-- 캐릭터를 좌석 위로 옮긴 뒤 앉힌다
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			root.CFrame = record.seat.CFrame + Vector3.new(0, 3, 0)
		end
		record.seat:Sit(humanoid)
	end
	task.defer(function()
		if record.hull.Parent and not record.hull.Anchored then
			pcall(function()
				record.hull:SetNetworkOwner(player)
			end)
		end
	end)
	if wasAnchored then
		-- 묶임 → 조종 전환: 기준 위치를 지금으로. 유예는 서버가 옮긴 직후(placeAt)의 첫 탑승에만 준다.
		-- 이미 타고 있을 때 Board 를 또 보내거나, 내렸다 다시 타도 유예가 생기지 않는다(유예 이어 붙이기 방지).
		record.lastPos = record.hull.Position
		record.lastCheck = os.clock()
		if grant then
			MovementGuard.grant(record.tracker, os.clock(), Tuning.WARP_GRACE_SECONDS)
		end
	end
	return true
end

local function placeAt(record: Record, cf: CFrame)
	setAnchored(record, true)
	record.model:PivotTo(cf)
	record.lastPos = cf.Position
	record.lastGood = cf
	record.pendingGrace = true
	MovementGuard.grant(record.tracker, os.clock(), Tuning.WARP_GRACE_SECONDS)
end

function ShipService.spawn(player: Player)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local old = records[player]
	local wasSeated = old ~= nil and ShipService.isSeated(player)
	-- 다시 만들 때는 마지막으로 검증된 위치를 쓴다(지금 위치는 클라이언트가 옮겼을 수 있음:
	-- 순간이동 → SetTrail 로 다시 만들기 → 그 자리를 정상 위치로 인정받는 수법 방지)
	local oldCFrame = if old then old.lastGood else nil
	if old then
		old.model:Destroy()
		records[player] = nil
	end
	local vip = false
	if statsProvider then
		local stats = (statsProvider :: (Player) -> any)(player)
		vip = stats ~= nil and stats.vip == true
	end
	local record = buildModel(player, profile.ships.equipped, profile.cosmetics.trail, vip)
	records[player] = record
	record.model.Parent = workspace:FindFirstChild("Ships")
	placeAt(record, oldCFrame or WorldService.spawnCFrame(profile.zones.current))
	record.model:SetAttribute("ZoneId", profile.zones.current)
	ShipService.refresh(player)

	record.seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if record.seat.Occupant == nil and records[player] == record then
			setAnchored(record, true)
			record.sucking = false
			record.model:SetAttribute("Sucking", false)
			Bus.dirty:fire(player)
		end
	end)

	if wasSeated or profile.tutorial.done or profile.tutorial.step > 1 then
		task.delay(0.2, function()
			if records[player] == record then
				ShipService.board(player)
			end
		end)
	end
end

function ShipService.warp(player: Player, zoneId: string)
	local record = records[player]
	if record == nil then
		return
	end
	local seated = ShipService.isSeated(player)
	placeAt(record, WorldService.spawnCFrame(zoneId))
	record.model:SetAttribute("ZoneId", zoneId)
	if seated then
		task.delay(0.1, function()
			ShipService.board(player)
		end)
	end
end

function ShipService.setSuction(player: Player, on: boolean)
	local record = records[player]
	if record == nil then
		return
	end
	record.sucking = on and ShipService.isSeated(player)
	record.model:SetAttribute("Sucking", record.sucking)
	local field = record.model:FindFirstChild("SuctionField") :: BasePart?
	if field then
		field.Transparency = if record.sucking then 0.8 else 1
	end
end

function ShipService.isSucking(player: Player): boolean
	local record = records[player]
	return record ~= nil and record.sucking
end

local function checkMovement(player: Player, record: Record, maxSpeed: number)
	local now = os.clock()
	local pos = record.hull.Position
	local dt = now - record.lastCheck
	record.lastCheck = now
	local verdict: string =
		MovementGuard.observeStrict(record.tracker, flatDistance(pos, record.lastPos), dt, maxSpeed, now)
	local profile = DataService.get(player)
	local zoneId = if profile then profile.zones.current else "meadow"
	local origin = WorldService.origin(zoneId)
	local outside = WorldService.zoneAt(pos) ~= zoneId or pos.Y < origin.Y - 30 or pos.Y > origin.Y + 120
	-- 행성 밖은 유예 중이어도 돌려보낸다(서버가 옮긴 직후 위치는 항상 행성 안이다)
	if outside then
		placeAt(record, WorldService.spawnCFrame(zoneId))
		if ShipService.isSeated(player) then
			ShipService.board(player)
		end
		return
	end
	if verdict == "reset" then
		warn(("[ShipService] movement reset for %d"):format(player.UserId))
		placeAt(record, record.lastGood)
		if ShipService.isSeated(player) then
			ShipService.board(player)
		end
		return
	end
	if verdict == "suspicious" then
		-- 기준 위치를 옮기지 않는다: "순간이동 → 잠깐 쉬기"를 반복해도 거리가 쌓여 3번째에 되돌린다
		return
	end
	record.lastPos = pos
	if verdict == "ok" then
		record.lastGood = record.hull.CFrame
	end
end

-- 배가 월드에서 사라졌으면(낙하 삭제·예기치 않은 Destroy) 다시 만든다. 반환: 다시 만들었는지
local function ensureAlive(player: Player, record: Record): boolean
	if record.hull.Parent ~= nil and record.model.Parent ~= nil then
		return false
	end
	if records[player] ~= record or player.Parent == nil then
		return false
	end
	warn(("[ShipService] ship of %d was lost, respawning"):format(player.UserId))
	records[player] = nil
	pcall(function()
		record.model:Destroy()
	end)
	ShipService.spawn(player)
	return true
end

-- 헤드리스 스모크 테스트용(tests/smoke.luau)
ShipService._buildModel = buildModel
ShipService._checkMovement = checkMovement
ShipService._ensureAlive = ensureAlive
ShipService._records = records

function ShipService.init()
	pcall(function()
		PhysicsService:RegisterCollisionGroup(ShipService.COLLISION_GROUP)
	end)
	PhysicsService:CollisionGroupSetCollidable(
		ShipService.COLLISION_GROUP,
		ShipService.COLLISION_GROUP,
		false
	)
end

function ShipService.start()
	Bus.profileLoaded:connect(function(player: Player)
		if player.Character then
			ShipService.spawn(player)
		end
		player.CharacterAdded:Connect(function()
			task.wait(0.3)
			if records[player] == nil then
				ShipService.spawn(player)
			elseif player.Parent then
				local profile = DataService.get(player)
				if profile and (profile.tutorial.done or profile.tutorial.step > 1) then
					ShipService.board(player)
				end
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local record = records[player]
		if record then
			record.model:Destroy()
			records[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Tuning.MOVEMENT_CHECK)
			for player, record in records do
				if ensureAlive(player, record) then
					continue
				end
				if not record.hull.Anchored then
					local def = Ships.byId[record.shipId]
					checkMovement(player, record, if def then def.speed else 60)
				end
			end
		end
	end)
end

return ShipService
