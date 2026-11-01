--!strict
--[[
	우주선 생성·탑승·워프 배치·이동 검증.

	조종감: 배의 물리는 탑승한 플레이어 클라이언트가 소유하고(VehicleSeat 기본 동작),
	클라이언트 Flight 컨트롤러가 LinearVelocity / AlignOrientation 을 조종한다(수평면 비행).
	서버 권한: 서버는 MOVEMENT_CHECK 마다 위치를 보고
	  - 최대 속도보다 너무 빨리 움직이면(순간이동 해킹) 마지막 정상 위치로 되돌리고(엔진 MovementGuard)
	  - 성계 밖·비행면에서 크게 벗어나면 정거장 정박 자리로 돌려보낸다.
	채굴·수거·정박(거래)·해적 레이저 판정은 모두 이 서버 위치로만 한다
	(trustedPosition: 검사 사이에 순간이동한 위치는 믿지 않음).
	  - 유예(grace)는 서버가 배를 옮긴 직후(placeAt)의 첫 탑승에만 준다. Board 를 반복해 유예를 이어 붙일 수 없고,
	    유예 중에도 큰 이동은 되돌린다(엔진 MovementGuard.observeStrict).
	  - 성계 밖은 유예 중이어도 돌려보낸다(서버가 옮긴 직후 위치는 항상 성계 안).
	  - 배가 사라졌으면(낙하 삭제 등) 다음 검사에서 다시 만든다. 다시 만들 때는 마지막으로 검증된 위치를 쓴다.
	워프 중에는 배를 묶어 둔다(Anchored + Warping 속성). 워프 상태(엔진 WarpRoute.State)도 여기 둔다.
]]

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local DataService = require(script.Parent.DataService)
local WorldService = require(script.Parent.WorldService)

local Engine = ReplicatedStorage.Shared.Engine
local MovementGuard = require(Engine.Movement.MovementGuard)
local WarpRoute = require(Engine.Travel.WarpRoute)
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
	pendingGrace: boolean, -- 서버가 옮긴 뒤(placeAt) 첫 탑승에만 유예를 준다
}

local records: { [Player]: Record } = {}
local warps: { [Player]: WarpRoute.State } = {}
local statsProvider: ((Player) -> any)? = nil
-- 지금 쓸 수 있는 엔진 불꽃(VIP·Premium 이 끝났으면 기본으로). GameService 가 넣는다(순환 require 방지)
local trailCheck: ((Player, any) -> string)? = nil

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

--[[
	자리표시 모델: 둥근 몸통 + 날개 + 유리 덮개 + 엔진 불꽃.
	역할별 표시: 채굴형은 앞쪽 레이저 포신이 굵고, 화물형은 옆구리 화물 통, 고속형은 긴 날개.
]]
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
		Size = Vector3.one * s * 0.42,
		Color = rgb(def.color),
		CFrame = hull.CFrame * CFrame.new(0, 0, -s * 0.5),
	})
	local canopy = makePart(model, "Canopy", {
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * s * 0.4,
		Color = Color3.fromRGB(170, 230, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.35,
		CFrame = hull.CFrame * CFrame.new(0, s * 0.2, -s * 0.15),
	})
	local wingLength = if def.role == "fast" then 0.8 else 0.5
	local wingL = makePart(model, "WingL", {
		Shape = Enum.PartType.Wedge,
		Size = Vector3.new(0.4, s * wingLength, s * 0.6),
		Color = rgb(def.color):Lerp(Color3.new(1, 1, 1), 0.3),
		CFrame = hull.CFrame * CFrame.new(-s * 0.55, 0, s * 0.1) * CFrame.Angles(0, 0, math.rad(90)),
	})
	local wingR = makePart(model, "WingR", {
		Shape = Enum.PartType.Wedge,
		Size = Vector3.new(0.4, s * wingLength, s * 0.6),
		Color = rgb(def.color):Lerp(Color3.new(1, 1, 1), 0.3),
		CFrame = hull.CFrame * CFrame.new(s * 0.55, 0, s * 0.1) * CFrame.Angles(0, 0, math.rad(-90)),
	})
	local barrelSize = if def.role == "mining" then 0.22 else 0.12
	local barrel = makePart(model, "LaserBarrel", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(s * 0.5, s * barrelSize, s * barrelSize),
		Color = Color3.fromRGB(90, 90, 100),
		Material = Enum.Material.Metal,
		CFrame = hull.CFrame * CFrame.new(0, -s * 0.12, -s * 0.7) * CFrame.Angles(0, math.rad(90), 0),
	})
	local parts = { nose, canopy, wingL, wingR, barrel }
	if def.role == "cargo" then
		for _, side in { -1, 1 } do
			local pod = makePart(model, "CargoPod", {
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(s * 0.7, s * 0.3, s * 0.3),
				Color = Color3.fromRGB(230, 200, 120),
				CFrame = hull.CFrame
					* CFrame.new(side * s * 0.45, -s * 0.15, s * 0.1)
					* CFrame.Angles(0, math.rad(90), 0),
			})
			table.insert(parts, pod)
		end
	end
	-- VIP 도색(Quality Phase 6, 외형만): 선체 양옆 가장자리에 금색 띠 2줄
	if vip then
		for _, side in { -1, 1 } do
			local stripe = makePart(model, "VipStripe", {
				Size = Vector3.new(0.12, s * 0.08, s * 0.9),
				Color = rgb(Monetization.VIP_PAINT),
				Material = Enum.Material.Neon,
				CanQuery = false,
				CanTouch = false,
				CFrame = hull.CFrame * CFrame.new(side * (s * 0.35 + 0.06), s * 0.06, 0),
			})
			table.insert(parts, stripe)
		end
	end
	-- 조각 수거 범위 표시(아래쪽 원판, 아주 옅게)
	local field = makePart(model, "ScoopField", {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, 20, 20),
		Color = Color3.fromRGB(140, 230, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.92,
		CanQuery = false,
		CanTouch = false,
		CFrame = hull.CFrame * CFrame.new(0, -3, 0) * CFrame.Angles(0, 0, math.rad(90)),
	})
	table.insert(parts, field)
	for _, p in parts do
		weld(hull, p)
	end
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, -s * 0.12, -s * 0.95)
	muzzle.Parent = hull

	local seat = Instance.new("VehicleSeat")
	seat.Name = "Seat"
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

	-- 엔진 불꽃(VIP 꾸미기 색)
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
	tag.MaxDistance = 200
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

local function currentSystem(player: Player): string
	local profile = DataService.get(player)
	return if profile then profile.zones.current else "anchor"
end

-- 능력치를 모델 속성에 반영(클라이언트 조종·표시용)
function ShipService.refresh(player: Player)
	local record = records[player]
	if record == nil or statsProvider == nil then
		return
	end
	local stats = (statsProvider :: (Player) -> any)(player)
	if stats == nil then
		return
	end
	if (stats.vip == true) ~= (record.model:GetAttribute("Vip") == true) then
		task.defer(ShipService.spawn, player)
		return
	end
	record.model:SetAttribute("MaxSpeed", stats.speed)
	record.model:SetAttribute("Radius", stats.radius)
	record.model:SetAttribute("PlaneY", WorldService.planeY(currentSystem(player)))
	record.model:SetAttribute("SystemId", currentSystem(player))
	local field = record.model:FindFirstChild("ScoopField") :: BasePart?
	if field then
		field.Size = Vector3.new(0.2, stats.radius * 2, stats.radius * 2)
	end
end

function ShipService.setTrailCheck(fn: (Player, any) -> string)
	trailCheck = fn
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
	판정에 쓰는 위치. 마지막 검사 이후 최고 속도로 갈 수 없는 곳에 있거나 의심 상태면
	마지막으로 확인된 위치를 돌려준다(순간이동으로 정거장·노드·해적 옆에 붙은 뒤 바로 요청을 보내는 수법 차단).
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

function ShipService.warpState(player: Player): WarpRoute.State
	local state = warps[player]
	if state == nil then
		state = WarpRoute.newState()
		warps[player] = state
	end
	return state
end

-- 새로 만들지 않고 읽기만(퇴장한 플레이어 항목이 다시 생기지 않게)
function ShipService.peekWarp(player: Player): WarpRoute.State?
	return warps[player]
end

function ShipService.isWarping(player: Player): boolean
	local state = warps[player]
	return state ~= nil and WarpRoute.isWarping(state)
end

-- 서버가 본 "정박 중인 정거장"(탑승 중 + 정거장 반경 안)
function ShipService.dockedAt(player: Player): string?
	local position = ShipService.trustedPosition(player)
	if position == nil or not ShipService.isSeated(player) or ShipService.isWarping(player) then
		return nil
	end
	return WorldService.dockedAt(position)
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
	if not ShipService.isWarping(player) then
		record.pendingGrace = false
		setAnchored(record, false)
	else
		wasAnchored = false -- 워프 중에는 묶인 채로 둔다(유예는 도착 뒤 placeAt 에서)
	end
	if record.seat.Occupant ~= humanoid then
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
		-- 묶임 → 조종 전환: 기준 위치를 지금으로. 유예는 서버가 옮긴 직후의 첫 탑승에만 준다.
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

local function placeCharacterOnDeck(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.CFrame = WorldService.deckCFrame(currentSystem(player))
	end
end

function ShipService.spawn(player: Player, startCFrame: CFrame?)
	local profile = DataService.get(player)
	if profile == nil then
		return
	end
	local old = records[player]
	local wasSeated = old ~= nil and ShipService.isSeated(player)
	-- 다시 만들 때는 마지막으로 검증된 위치를 쓴다(지금 위치는 클라이언트가 옮겼을 수 있음:
	-- 순간이동 → SetTrail 로 다시 만들기 → 그 자리를 정상 위치로 인정받는 수법 방지)
	local oldCFrame = if old then old.lastGood else nil
	local vip = false
	if statsProvider then
		local stats = (statsProvider :: (Player) -> any)(player)
		vip = stats ~= nil and stats.vip == true
	end
	local warping = if old then old.model:GetAttribute("Warping") else nil
	if old then
		old.model:Destroy()
		records[player] = nil
	end
	local trailId = if trailCheck
		then (trailCheck :: (Player, any) -> string)(player, profile)
		else profile.cosmetics.trail
	local record = buildModel(player, profile.ships.equipped, trailId, vip)
	records[player] = record
	record.model.Parent = workspace:FindFirstChild("Ships")
	placeAt(record, oldCFrame or startCFrame or WorldService.spawnCFrame(profile.zones.current))
	if ShipService.isWarping(player) then
		record.model:SetAttribute("Warping", warping)
	end
	ShipService.refresh(player)

	record.seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if record.seat.Occupant == nil and records[player] == record then
			-- 내렸다: 배는 정박 자리로, 캐릭터는 갑판으로(우주에 떨어지지 않게)
			record.model:SetAttribute("LaserTarget", nil)
			placeAt(record, WorldService.spawnCFrame(currentSystem(player)))
			task.defer(placeCharacterOnDeck, player)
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

-- 워프 충전: 배를 묶고 남은 시간을 속성으로 알린다(클라이언트 연출)
function ShipService.beginWarp(player: Player, targetSystem: string, seconds: number)
	local record = records[player]
	if record == nil then
		return
	end
	setAnchored(record, true)
	record.model:SetAttribute("LaserTarget", nil)
	record.model:SetAttribute("Warping", targetSystem)
	record.model:SetAttribute("WarpSeconds", seconds)
end

function ShipService.finishWarp(player: Player, systemId: string)
	local record = records[player]
	if record == nil then
		return
	end
	local seated = ShipService.isSeated(player)
	record.model:SetAttribute("Warping", nil)
	placeAt(record, WorldService.spawnCFrame(systemId))
	ShipService.refresh(player)
	if seated then
		task.delay(0.1, function()
			ShipService.board(player)
		end)
	else
		placeCharacterOnDeck(player)
	end
end

local function checkMovement(player: Player, record: Record, maxSpeed: number)
	local now = os.clock()
	local pos = record.hull.Position
	local dt = now - record.lastCheck
	record.lastCheck = now
	local verdict: string =
		MovementGuard.observeStrict(record.tracker, flatDistance(pos, record.lastPos), dt, maxSpeed, now)
	local systemId = currentSystem(player)
	local planeY = WorldService.planeY(systemId)
	local outside = WorldService.systemAt(pos) ~= systemId or math.abs(pos.Y - planeY) > 40
	if outside then
		placeAt(record, WorldService.spawnCFrame(systemId))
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
	-- 마지막으로 검증된 위치에서 다시 만든다(성계 밖이면 다음 이동 검사가 정박 자리로 돌려보냄)
	ShipService.spawn(player, record.lastGood)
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
		local character = player.Character
		if character then
			task.spawn(function()
				character:WaitForChild("HumanoidRootPart", 5)
				if player.Parent == nil or records[player] ~= nil then
					return
				end
				placeCharacterOnDeck(player)
				ShipService.spawn(player)
			end)
		end
		player.CharacterAdded:Connect(function()
			task.wait(0.3)
			if player.Parent == nil then
				return
			end
			placeCharacterOnDeck(player)
			if records[player] == nil then
				ShipService.spawn(player)
			else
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
		-- 퇴장 처리(워프 도착 처리)가 먼저 끝나도록 한 박자 늦게 지운다
		task.defer(function()
			warps[player] = nil
		end)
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
