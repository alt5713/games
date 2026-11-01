--!strict
--[[
	플레이어 전투(서버 권한).
	  - 클라이언트는 Action(약공격·강공격·구르기·패리·물약)과 Guard(누름/뗌)만 보낸다.
	  - Fighter 상태 기계가 쿨다운·상태·기력을 검사해 되는 행동만 시작한다.
	  - 공격 판정이 살아 있는 동안 서버가 캐릭터 위치로 대상을 찾는다:
	      거리(동작 사거리 + 몸 반지름 + 허용치) · 각도(부채꼴) · 높이 차 · 벽 가림(레이캐스트)
	    같은 휘두름에 같은 대상은 한 번만 맞는다.
	  - 적의 공격은 queueHit 로 들어와 LATENCY_GRACE 뒤에 확정된다(그사이 누른 구르기·패리 인정).
	  - 플레이어끼리는 기본적으로 맞지 않는다. 예외는 서로 동의한 결투(DuelService)뿐이며, 결투 상대 목록은
	    공격자마다 따로 만든다(TargetSource.list(attacker)). 결투에서 체력이 0 이 되면 쓰러지지 않고
	    결투만 끝난다(불씨를 떨어뜨리지 않음 — setDuelDefeat).
	  - 깨어나기(접속·부활·슬롯 변경): 슬롯의 마지막 등불(lastLantern) 자리로 옮긴다.
	  - 이동 검사(MoveCheck): 허용 속도보다 빠른 이동이 이어지면 마지막 정상 위치로 되돌린다.
	  - 쓰러지면 불씨를 그 자리에 떨어뜨리고, RESPAWN_DELAY 뒤 등불에서 깨어난다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Bus = require(script.Parent.Parent.Bus)
local Clock = require(script.Parent.Parent.Clock)
local DataService = require(script.Parent.DataService)
local NetService = require(script.Parent.NetService)

local Shared = ReplicatedStorage.Shared
local Account = require(Shared.Game.Account)
local Cheer = require(Shared.Game.Cheer)
local Curves = require(Shared.Game.Config.Curves)
local Damage = require(Shared.Combat.Damage)
local Embers = require(Shared.Game.Embers)
local Fighter = require(Shared.Combat.Fighter)
local Geometry = require(Shared.Combat.Geometry)
local Lantern = require(Shared.Game.Lantern)
local Layout = require(Shared.Game.Layout)
local Moves = require(Shared.Combat.Moves)
local MoveCheck = require(Shared.Engine.Security.MoveCheck)
local Tuning = require(Shared.Game.Config.Tuning)

export type TargetInfo = { key: any, x: number, y: number, z: number, radius: number }

export type TargetSource = {
	list: (attacker: Player) -> { TargetInfo },
	hit: (key: any, move: Moves.Move, player: Player, now: number) -> (),
}

export type HitSpec = {
	damage: number,
	poise: number,
	parryable: boolean,
	guardable: boolean,
}

type Pending = {
	player: Player,
	hit: HitSpec,
	fromX: number,
	fromZ: number,
	hitTime: number,
	resolveAt: number,
	onParried: (() -> ())?,
	source: string,
}

type PlayerState = {
	fighter: Fighter.Fighter,
	move: MoveCheck.State?,
	lastSwing: number,
	respawnAt: number?,
	lastSynced: { [string]: number },
	actionId: number,
}

local CombatService = {}

local states: { [Player]: PlayerState } = {}
local pending: { Pending } = {}
local sources: { [string]: TargetSource } = {}
local rayParams: RaycastParams? = nil
-- 결투에서 진 경우 true 를 돌려주면 쓰러짐(불씨 떨어뜨림) 대신 결투 끝 처리만 한다.
local duelDefeat: ((Player) -> boolean)? = nil
-- 예약된 결투 피해가 확정되는 순간에도 아직 결투 중인지(끝난 뒤 늦게 도착한 피해는 버린다)
local duelActive: ((Player) -> boolean)? = nil

local function rootOf(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function yawOf(part: BasePart): number
	local look = part.CFrame.LookVector
	return Geometry.yawTo(look.X, look.Z)
end

local function slotOf(player: Player)
	local profile = DataService.get(player)
	return if profile then Account.activeSlot(profile) else nil
end

-- 등불의 응원(품질 Phase 4): 같은 구역에서 여러 번 잠들면 물약·체력이 조금 늘어난다(무료, 접속마다 새로)
local cheers: { [Player]: Cheer.State } = {}

local function statsFor(player: Player): Fighter.Stats
	local slot = slotOf(player)
	local base = Fighter.statsForLevel(if slot then slot.level else 1)
	local cheer = cheers[player]
	return if cheer then Cheer.stats(Cheer.level(cheer), base) else base
end

-- 지금 응원 단계(HUD·테스트용)
function CombatService.cheerLevel(player: Player): number
	local cheer = cheers[player]
	return if cheer then Cheer.level(cheer) else 0
end

-- 새 등불을 켰거나 중간 보스·보스를 쓰러뜨림 → 응원 끝(다음 구역은 처음부터)
function CombatService.cheerProgress(player: Player)
	local cheer = cheers[player]
	if cheer and cheer.sleeps > 0 then
		Cheer.onProgress(cheer)
	end
end

function CombatService.addTargetSource(name: string, source: TargetSource)
	sources[name] = source
end

function CombatService.fighter(player: Player): Fighter.Fighter?
	local state = states[player]
	return if state then state.fighter else nil
end

function CombatService.isAlive(player: Player): boolean
	local state = states[player]
	return state ~= nil and not Fighter.isDead(state.fighter) and rootOf(player) ~= nil
end

function CombatService.position(player: Player): Vector3?
	local part = rootOf(player)
	return if part then part.CFrame.Position else nil
end

-- 살아 있는 플레이어 위치(적 AI 의 대상 목록)
function CombatService.targets(): { { id: Player, x: number, y: number, z: number, alive: boolean } }
	local list = {}
	for player in states do
		local part = rootOf(player)
		if part and CombatService.isAlive(player) then
			local p = part.CFrame.Position
			table.insert(list, { id = player, x = p.X, y = p.Y, z = p.Z, alive = true })
		end
	end
	return list
end

function CombatService.teleport(player: Player, cframe: CFrame)
	local character = player.Character
	if character == nil then
		return
	end
	character:PivotTo(cframe)
	local state = states[player]
	if state and state.move then
		local p = cframe.Position
		MoveCheck.teleport(state.move, p.X, p.Y, p.Z)
	end
end

local function sendFx(player: Player, kind: string, data: { [string]: any }?)
	NetService.fire(player, "CombatFx", kind, data or {})
end

function CombatService.fx(player: Player, kind: string, data: { [string]: any }?)
	sendFx(player, kind, data)
end

-- 서버 → 캐릭터 속성(클라이언트 HUD·다른 플레이어 연출용). 바뀐 값만 쓴다.
local function syncAttributes(player: Player, state: PlayerState, force: boolean?)
	local f = state.fighter
	local values: { [string]: number } = {
		LC_HP = math.ceil(f.hp),
		LC_MaxHP = f.maxHp,
		LC_Stamina = math.floor(f.stamina.value),
		LC_MaxStamina = f.stamina.max,
		LC_Flasks = f.flasks,
		LC_MaxFlasks = f.maxFlasks,
	}
	for key, value in values do
		if force or state.lastSynced[key] ~= value then
			state.lastSynced[key] = value
			player:SetAttribute(key, value)
		end
	end
	if force or player:GetAttribute("LC_State") ~= f.state then
		player:SetAttribute("LC_State", f.state)
	end
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		humanoid.MaxHealth = f.maxHp
		humanoid.Health = math.max(1, f.hp)
	end
end

local function walkSpeedFor(f: Fighter.Fighter): number
	if f.state == "flask" or f.state == "parry" then
		return Tuning.GUARD_WALK_SPEED
	elseif f.state == "attack" then
		return 6
	elseif f.state == "stagger" then
		return 2
	elseif Fighter.isGuarding(f) then
		return Tuning.GUARD_WALK_SPEED
	end
	return Tuning.WALK_SPEED
end

local function onCharacter(player: Player, character: Model)
	local state = states[player]
	if state == nil then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if humanoid == nil or root == nil then
		return
	end
	humanoid.BreakJointsOnDeath = false
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = 0
	humanoid.WalkSpeed = Tuning.WALK_SPEED
	humanoid.MaxHealth = state.fighter.maxHp
	humanoid.Health = state.fighter.maxHp
	-- 마지막으로 쉰 등불에서 깨어난다(재접속 포함). SpawnLocation 은 첫 등불 자리일 뿐이다.
	local point = Lantern.respawnPoint(slotOf(player))
	pcall(function()
		character:PivotTo(CFrame.new(point.x, point.y + 3, point.z))
	end)
	local p = root.CFrame.Position
	state.move = MoveCheck.new(p.X, p.Y, p.Z)
	humanoid.Died:Connect(function()
		-- 맵 밖으로 떨어지는 등 다른 이유로 죽어도 같은 규칙으로 처리
		if states[player] == state and not Fighter.isDead(state.fighter) then
			Fighter.takeDamage(state.fighter, math.huge, Clock.now())
			CombatService.onDeath(player)
		end
	end)
	syncAttributes(player, state, true)
	Bus.characterReady:fire(player, character)
end

function CombatService.spawn(player: Player)
	local state = states[player]
	if state == nil then
		return
	end
	state.respawnAt = nil
	Fighter.restore(state.fighter, statsFor(player), Clock.now())
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		warn("[CombatService] LoadCharacter failed: " .. tostring(err))
	end
end

-- 쓰러짐 처리: 불씨 떨어뜨림 → 알림 → 부활 예약
function CombatService.onDeath(player: Player)
	local state = states[player]
	if state == nil or state.respawnAt ~= nil then
		return
	end
	local now = Clock.now()
	state.respawnAt = now + Tuning.RESPAWN_DELAY
	local slot = slotOf(player)
	local dropped = 0
	if slot then
		local pos = CombatService.position(player)
			or Vector3.new(Layout.respawn.x, Layout.respawn.y, Layout.respawn.z)
		dropped = Embers.onDeath(slot, pos.X, pos.Y, pos.Z, Clock.wall())
		slot.deaths += 1
		local cheer = cheers[player]
		if cheer == nil then
			cheer = Cheer.new()
			cheers[player] = cheer
		end
		if Cheer.onSleep(cheer, Layout.zoneAt(pos.X, pos.Z)) then
			local level = Cheer.level(cheer)
			NetService.notify(player, "msg.cheer", {
				flasks = level * Curves.CHEER.flasksPerLevel,
				hp = math.floor(level * Curves.CHEER.hpPerLevel * 100 + 0.5),
			})
		end
	end
	local humanoid = humanoidOf(player)
	if humanoid and humanoid.Health > 0 then
		humanoid.Health = 0
	end
	player:SetAttribute("LC_State", "dead")
	NetService.fire(player, "CombatFx", "died", { dropped = dropped, respawnIn = Tuning.RESPAWN_DELAY })
	Bus.playerDied:fire(player)
	Bus.dirty:fire(player)
end

-- 등불 휴식·슬롯 변경·결투 시작/끝 뒤 능력치 다시 적용(stats 를 주면 그 값으로: 결투 전용 능력치)
function CombatService.restore(player: Player, stats: Fighter.Stats?)
	local state = states[player]
	if state == nil or state.respawnAt ~= nil then
		return -- 잠든(부활 대기) 동안은 되살리지 않는다
	end
	Fighter.restore(state.fighter, stats or statsFor(player), Clock.now())
	syncAttributes(player, state, true)
end

-- 마지막 등불 자리로 옮긴다(슬롯 변경 등)
function CombatService.toLastLantern(player: Player)
	local point = Lantern.respawnPoint(slotOf(player))
	CombatService.teleport(player, CFrame.new(point.x, point.y + 3, point.z))
end

function CombatService.setDuelDefeat(fn: (Player) -> boolean)
	duelDefeat = fn
end

function CombatService.setDuelActive(fn: (Player) -> boolean)
	duelActive = fn
end

--[[
	적 공격을 플레이어에게 예약한다. fromX/fromZ 는 공격자 위치(정면 판정용).
	확정은 LATENCY_GRACE 뒤 step 에서 한다.
]]
function CombatService.queueHit(
	player: Player,
	hit: HitSpec,
	fromX: number,
	fromZ: number,
	now: number,
	onParried: (() -> ())?,
	source: string?
)
	if not CombatService.isAlive(player) then
		return
	end
	table.insert(pending, {
		player = player,
		hit = hit,
		fromX = fromX,
		fromZ = fromZ,
		hitTime = now,
		resolveAt = now + Tuning.LATENCY_GRACE,
		onParried = onParried,
		source = source or "enemy",
	})
end

local function resolvePending(now: number)
	local keep = {}
	for _, item in pending do
		if item.resolveAt > now then
			table.insert(keep, item)
			continue
		end
		local state = states[item.player]
		local root = rootOf(item.player)
		if state == nil or root == nil or Fighter.isDead(state.fighter) then
			continue
		end
		if item.source == "duel" and not (duelActive ~= nil and (duelActive :: any)(item.player)) then
			continue
		end
		local p = root.CFrame.Position
		local frontal = Geometry.facing(yawOf(root), item.fromX - p.X, item.fromZ - p.Z)
		local outcome = Damage.resolveOnFighter(state.fighter, {
			damage = item.hit.damage,
			poise = item.hit.poise,
			parryable = item.hit.parryable,
			guardable = item.hit.guardable,
			frontal = frontal,
			hitTime = item.hitTime,
		}, now)
		sendFx(item.player, outcome.result, { damage = outcome.damage, source = item.source })
		if outcome.result == "parry" and item.onParried then
			item.onParried()
		end
		if outcome.result == "dead" then
			local handled = item.source == "duel" and duelDefeat ~= nil and (duelDefeat :: any)(item.player)
			if not handled then
				CombatService.onDeath(item.player)
			end
		end
	end
	pending = keep
end

-- 벽에 가려졌는지(대상 몸 반지름만큼 앞에서 멈춰서 대상 자신은 가림으로 치지 않는다)
local function lineOfSight(from: Vector3, to: Vector3, radius: number): boolean
	local params = rayParams
	if params == nil then
		return true
	end
	local full = to - from
	local length = full.Magnitude
	if length <= radius + 0.5 then
		return true
	end
	local direction = full.Unit * (length - radius - 0.5)
	local ok, result = pcall(function()
		return workspace:Raycast(from, direction, params)
	end)
	return not ok or result == nil
end

-- 지금 판정이 살아 있는 공격으로 대상을 찾는다(서버 위치 기준).
local function swing(player: Player, state: PlayerState, now: number)
	local move, swingId = Fighter.activeMove(state.fighter, now)
	if move == nil then
		return
	end
	local root = rootOf(player)
	if root == nil then
		return
	end
	local origin = root.CFrame.Position
	local yaw = yawOf(root)
	local shape: Geometry.Shape = {
		kind = "arc",
		range = move.range + Tuning.ATTACK_RANGE_TOLERANCE,
		arc = move.arc,
	}
	state.lastSwing = swingId
	for name, source in sources do
		for _, target in source.list(player) do
			if math.abs(target.y - origin.Y) > Tuning.ATTACK_HEIGHT_TOLERANCE then
				continue
			end
			if not Geometry.contains(shape, origin.X, origin.Z, yaw, target.x, target.z, target.radius) then
				continue
			end
			local hitKey = name .. ":" .. tostring(target.key)
			if not Fighter.markHit(state.fighter, hitKey) then
				continue
			end
			if not lineOfSight(origin, Vector3.new(target.x, target.y, target.z), target.radius) then
				continue
			end
			source.hit(target.key, move, player, now)
		end
	end
end

function CombatService.step(now: number, dt: number)
	for player, state in states do
		local f = state.fighter
		if state.respawnAt ~= nil then
			if now >= (state.respawnAt :: number) then
				CombatService.spawn(player)
			end
			continue
		end
		if player.Character == nil then
			continue
		end
		local healed = Fighter.update(f, now)
		if healed > 0 then
			sendFx(player, "healed", { amount = math.floor(healed) })
		end
		swing(player, state, now)
		local humanoid = humanoidOf(player)
		if humanoid then
			local speed = walkSpeedFor(f)
			if humanoid.WalkSpeed ~= speed then
				humanoid.WalkSpeed = speed
			end
		end
		local root = rootOf(player)
		if root and state.move then
			local p = root.CFrame.Position
			local verdict =
				MoveCheck.step(state.move, p.X, p.Y, p.Z, dt, Tuning.MAX_MOVE_SPEED, Tuning.MOVE_STRIKES)
			if verdict == "rewind" then
				local m = state.move :: MoveCheck.State
				warn(("[CombatService] movement rewind for %d"):format(player.UserId))
				CombatService.teleport(player, CFrame.new(m.goodX, m.goodY, m.goodZ))
			end
		end
		syncAttributes(player, state)
	end
	resolvePending(now)
end

local function onAction(player: Player, action: string)
	local state = states[player]
	if state == nil or state.respawnAt ~= nil or rootOf(player) == nil then
		return
	end
	local now = Clock.now()
	local ok, reason = Fighter.tryAction(state.fighter, action :: Fighter.Action, now)
	if ok then
		state.actionId += 1
		local character = player.Character :: Model
		local label = if state.fighter.state == "attack" and state.fighter.move
			then (state.fighter.move :: Moves.Move).key
			else action
		character:SetAttribute("LC_Action", label)
		character:SetAttribute("LC_ActionId", state.actionId)
		syncAttributes(player, state)
		Bus.actionDone:fire(player, action)
	elseif reason == "stamina" then
		sendFx(player, "no_stamina")
	elseif reason == "no_flask" then
		sendFx(player, "no_flask")
	end
end

local function onGuard(player: Player, held: boolean)
	local state = states[player]
	if state == nil or state.respawnAt ~= nil then
		return
	end
	Fighter.setGuard(state.fighter, held, Clock.now())
	if player.Character then
		(player.Character :: Model):SetAttribute("LC_Guard", held)
	end
end

local function addPlayer(player: Player)
	if states[player] then
		return
	end
	states[player] = {
		fighter = Fighter.new(statsFor(player), Clock.now()),
		move = nil,
		lastSwing = 0,
		respawnAt = nil,
		lastSynced = {},
		actionId = 0,
	}
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	CombatService.spawn(player)
end

function CombatService.init()
	local ok, params = pcall(function()
		local p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Include
		return p
	end)
	if ok then
		rayParams = params
	end
end

-- 벽 가림 검사에 쓸 지형(성채 폴더). WorldService 가 만든 뒤 부른다.
function CombatService.setOccluders(list: { Instance })
	local params = rayParams
	if params then
		params.FilterDescendantsInstances = list
	end
end

function CombatService.start()
	NetService.on("Action", onAction)
	NetService.on("Guard", onGuard)
	Bus.profileLoaded:connect(addPlayer)
	-- 앞으로 나아가면 등불의 응원이 끝난다
	Bus.midbossCleared:connect(function(player: Player)
		CombatService.cheerProgress(player)
	end)
	Bus.bossFight:connect(function(player: Player, status: string)
		if status == "complete" then
			CombatService.cheerProgress(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		cheers[player] = nil
		local keep = {}
		for _, item in pending do
			if item.player ~= player then
				table.insert(keep, item)
			end
		end
		pending = keep
	end)
end

return CombatService
