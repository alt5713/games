--!strict
--[[
	잡몹 상태 머신(서버 권한, 헤드리스 테스트 대상). 위치·방향은 여기서 갖고 있다.
	idle ─(어그로 범위 안)→ chase ─(공격 거리)→ windup → active → recover → chase
	  집에서 leashRange 보다 멀어지면 return(집으로 걸어가며 체력 회복, 무적)
	  강인도 붕괴·쳐내기 → stagger(다음 한 번 치명타) / 체력 0 → dead(등불에서 쉬면 부활)
]]

local Damage = require(script.Parent.Parent.Combat.Damage)
local Geometry = require(script.Parent.Parent.Combat.Geometry)
local MobDefs = require(script.Parent.MobDefs)

export type State = "idle" | "chase" | "windup" | "active" | "recover" | "stagger" | "return" | "dead"

export type Target = { id: any, x: number, z: number, alive: boolean }

export type Event = {
	kind: string,
	hit: any?,
	index: number?,
	duration: number?,
	x: number?,
	z: number?,
	yaw: number?,
}

-- 몹이 벽을 뚫고 다니지 않도록 머무는 방(축 정렬 사각형)
export type Bounds = { minX: number, maxX: number, minZ: number, maxZ: number }

export type Mob = {
	id: string,
	bounds: Bounds?,
	def: MobDefs.MobDef,
	state: State,
	body: Damage.Body,
	x: number,
	z: number,
	yaw: number,
	homeX: number,
	homeZ: number,
	homeYaw: number,
	stateStart: number,
	stateEnd: number,
	targetId: any,
	hitIndex: number,
	events: { Event },
	deadAt: number,
	lastHitBy: { [any]: number },
}

local TURN_SPEED = math.rad(240)

local MobBrain = {}

local function push(self: Mob, event: Event)
	table.insert(self.events, event)
end

local function enter(self: Mob, state: State, now: number, duration: number)
	self.state = state
	self.stateStart = now
	self.stateEnd = now + duration
end

function MobBrain.new(
	id: string,
	def: MobDefs.MobDef,
	x: number,
	z: number,
	yaw: number?,
	bounds: Bounds?
): Mob
	return {
		id = id,
		bounds = bounds,
		def = def,
		state = "idle",
		body = Damage.newBody(def.hp, def.poise, 2.5),
		x = x,
		z = z,
		yaw = yaw or 0,
		homeX = x,
		homeZ = z,
		homeYaw = yaw or 0,
		stateStart = 0,
		stateEnd = 0,
		targetId = nil,
		hitIndex = 1,
		events = {},
		deadAt = -math.huge,
		lastHitBy = {},
	}
end

local function turnToward(self: Mob, tx: number, tz: number, dt: number)
	local desired = Geometry.yawTo(tx - self.x, tz - self.z)
	local delta = (desired - self.yaw) % (2 * math.pi)
	if delta > math.pi then
		delta -= 2 * math.pi
	end
	local maxTurn = TURN_SPEED * dt
	self.yaw += math.clamp(delta, -maxTurn, maxTurn)
end

local function clampToBounds(self: Mob)
	local b = self.bounds
	if b then
		self.x = math.clamp(self.x, b.minX, b.maxX)
		self.z = math.clamp(self.z, b.minZ, b.maxZ)
	end
end

local function moveToward(self: Mob, tx: number, tz: number, speed: number, dt: number, stopAt: number)
	local dist = Geometry.distance(self.x, self.z, tx, tz)
	if dist <= stopAt then
		return
	end
	local step = math.min(speed * dt, dist - stopAt)
	self.x += (tx - self.x) / dist * step
	self.z += (tz - self.z) / dist * step
	clampToBounds(self)
end

local function homeDistance(self: Mob): number
	return Geometry.distance(self.x, self.z, self.homeX, self.homeZ)
end

local function findTarget(self: Mob, targets: { Target }, range: number): Target?
	local best: Target? = nil
	local bestDist = range
	for _, target in targets do
		if target.alive then
			local d = Geometry.distance(self.x, self.z, target.x, target.z)
			if target.id == self.targetId then
				d -= 3
			end
			if d <= bestDist then
				best, bestDist = target, d
			end
		end
	end
	return best
end

function MobBrain.isAlive(self: Mob): boolean
	return self.state ~= "dead"
end

function MobBrain.step(self: Mob, now: number, dt: number, targets: { Target }): { Event }
	local def = self.def
	Damage.updateBody(self.body, now)
	local state = self.state

	if state ~= "dead" and state ~= "return" and homeDistance(self) > def.leashRange then
		self.targetId = nil
		self.body.invulnerable = true
		enter(self, "return", now, math.huge)
		state = "return"
	end

	if state == "idle" then
		local target = findTarget(self, targets, def.aggroRange)
		if target then
			self.targetId = target.id
			enter(self, "chase", now, 0)
			push(self, { kind = "aggro" })
		end
	elseif state == "chase" then
		local target = findTarget(self, targets, def.leashRange)
		if target == nil then
			self.targetId = nil
			enter(self, "return", now, math.huge)
			self.body.invulnerable = true
		else
			local t = target :: Target
			self.targetId = t.id
			turnToward(self, t.x, t.z, dt)
			local dist = Geometry.distance(self.x, self.z, t.x, t.z)
			-- 공격은 대상을 거의 바라볼 때만 시작한다(등 뒤로 휘두르지 않게)
			local facing = Geometry.angleFrom(self.yaw, t.x - self.x, t.z - self.z) <= 35
			if dist <= def.attackRange and facing then
				self.hitIndex = 1
				enter(self, "windup", now, def.attack.windup)
				push(self, {
					kind = "telegraph",
					duration = def.attack.windup,
					x = self.x,
					z = self.z,
					yaw = self.yaw,
				})
			else
				moveToward(self, t.x, t.z, def.speed, dt, def.keepDistance)
			end
		end
	elseif state == "windup" then
		local target = findTarget(self, targets, def.leashRange)
		local elapsed = now - self.stateStart
		if target and elapsed <= def.attack.windup * def.attack.trackUntil then
			turnToward(self, target.x, target.z, dt)
		end
		if now >= self.stateEnd then
			enter(self, "active", now, def.attack.active)
		end
	elseif state == "active" then
		local attack = def.attack
		if attack.dashSpeed then
			local fx, fz = Geometry.forward(self.yaw)
			self.x += fx * attack.dashSpeed * dt
			self.z += fz * attack.dashSpeed * dt
			clampToBounds(self)
		end
		local elapsed = now - self.stateStart
		while self.hitIndex <= #attack.hits and attack.hits[self.hitIndex].at <= elapsed do
			push(self, {
				kind = "hit",
				hit = attack.hits[self.hitIndex],
				index = self.hitIndex,
				x = self.x,
				z = self.z,
				yaw = self.yaw,
			})
			self.hitIndex += 1
		end
		if now >= self.stateEnd then
			enter(self, "recover", now, attack.recover)
		end
	elseif state == "recover" or state == "stagger" then
		if now >= self.stateEnd then
			enter(self, "chase", now, 0)
		end
	elseif state == "return" then
		moveToward(self, self.homeX, self.homeZ, def.speed * 1.5, dt, 0)
		turnToward(self, self.homeX, self.homeZ, dt)
		if homeDistance(self) < 0.5 then
			self.body.hp = self.body.maxHp
			self.body.invulnerable = false
			self.yaw = self.homeYaw
			enter(self, "idle", now, 0)
		end
	end

	local events = self.events
	self.events = {}
	return events
end

--[[
	플레이어 공격이 맞음. attackerId 쪽으로 어그로가 바뀐다.
]]
function MobBrain.damage(
	self: Mob,
	amount: number,
	poise: number,
	now: number,
	attackerId: any
): Damage.BodyHit
	if self.state == "dead" or self.state == "return" then
		return { dealt = 0, critical = false, broke = false, killed = false }
	end
	local result = Damage.hitBody(self.body, amount, poise, now)
	if result.dealt > 0 then
		self.lastHitBy[attackerId] = now
		self.targetId = attackerId
		if self.state == "idle" then
			enter(self, "chase", now, 0)
		end
	end
	if result.killed then
		self.deadAt = now
		enter(self, "dead", now, math.huge)
		push(self, { kind = "dead" })
	elseif result.broke and self.state ~= "stagger" then
		enter(self, "stagger", now, self.def.staggerTime)
		Damage.openCritical(self.body)
		push(self, { kind = "stagger", duration = self.def.staggerTime })
	end
	return result
end

function MobBrain.parried(self: Mob, now: number): boolean
	if self.state ~= "active" and self.state ~= "recover" then
		return false
	end
	enter(self, "stagger", now, self.def.staggerTime + 0.4)
	Damage.openCritical(self.body)
	push(self, { kind = "stagger", duration = self.def.staggerTime + 0.4 })
	return true
end

-- 등불 휴식 때: 죽었거나 싸우지 않는 적은 처음 자리·체력으로 되돌린다.
-- 반환: 되돌렸는지(누군가와 싸우는 중이면 그대로 둔다)
function MobBrain.reset(self: Mob, now: number, force: boolean?): boolean
	local engaged = self.state ~= "idle" and self.state ~= "dead" and self.state ~= "return"
	if engaged and not force then
		return false
	end
	self.body = Damage.newBody(self.def.hp, self.def.poise, 2.5)
	self.x, self.z, self.yaw = self.homeX, self.homeZ, self.homeYaw
	self.targetId = nil
	self.lastHitBy = {}
	self.events = {}
	enter(self, "idle", now, 0)
	return true
end

return MobBrain
