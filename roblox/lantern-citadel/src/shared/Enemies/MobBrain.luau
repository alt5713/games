--!strict
--[[
	잡몹 상태 머신(서버 권한, 헤드리스 테스트 대상). 위치·방향은 여기서 갖고 있다.
	idle ─(어그로 범위 안)→ chase ─(고른 공격의 거리 안)→ windup → active → recover → chase
	  공격이 여러 개면(중간 보스) 거리·쿨다운·가중치로 고르고, 같은 공격 연속은 가중치 1/3.
	  "marks" 판정(깃털 화살 등)은 예고 순간의 대상 위치에 떨어진다. 중간 보스는 판정 직전 imminent 를 보낸다.
	  집에서 leashRange 보다 멀어지면 return(집으로 걸어가며 체력 회복, 무적)
	  강인도 붕괴·쳐내기 → stagger(다음 한 번 치명타) / 체력 0 → dead(등불에서 쉬면 부활)
]]

local BossDefs = require(script.Parent.BossDefs)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Geometry = require(script.Parent.Parent.Combat.Geometry)
local Hash = require(script.Parent.Parent.Engine.Util.Hash)
local MobDefs = require(script.Parent.MobDefs)

export type State = "idle" | "chase" | "windup" | "active" | "recover" | "stagger" | "return" | "dead"

export type Target = { id: any, x: number, z: number, alive: boolean }

export type Mark = { x: number, z: number }

export type Event = {
	kind: string,
	attack: MobDefs.Attack?,
	hit: any?,
	index: number?,
	duration: number?,
	x: number?,
	z: number?,
	yaw: number?,
	marks: { Mark }?,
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
	damageBy: { [any]: number }, -- 이번 생애에 공격자별로 준 피해(중간 보스 보상 조건)
	attack: MobDefs.Attack?, -- 지금 쓰는 공격
	lastAttack: string?,
	cooldowns: { [string]: number },
	marks: { Mark },
	rng: Hash.Rng,
	imminentSent: boolean,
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
		damageBy = {},
		attack = nil,
		lastAttack = nil,
		cooldowns = {},
		marks = {},
		rng = Hash.rng(Hash.string("mob-" .. id)),
		imminentSent = false,
	}
end

-- 지금 거리에서 쓸 수 있는 공격을 고른다(없으면 nil)
function MobBrain.chooseAttack(self: Mob, dist: number, now: number): MobDefs.Attack?
	local candidates: { MobDefs.Attack } = {}
	local weights: { number } = {}
	for _, attack in self.def.attacks do
		local ready = (self.cooldowns[attack.key] or -math.huge) <= now
		if ready and dist >= attack.minRange and dist <= attack.maxRange then
			table.insert(candidates, attack)
			table.insert(weights, if attack.key == self.lastAttack then attack.weight / 3 else attack.weight)
		end
	end
	if #candidates == 0 then
		return nil
	end
	if #candidates == 1 then
		return candidates[1]
	end
	local index = Hash.weighted(self.rng, weights)
	return if index then candidates[index] else nil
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
			local attack = if facing then MobBrain.chooseAttack(self, dist, now) else nil
			if attack then
				self.hitIndex = 1
				self.attack = attack
				self.lastAttack = attack.key
				self.cooldowns[attack.key] = now + attack.cooldown
				self.imminentSent = false
				local marks: { Mark } = {}
				for _, hit in attack.hits do
					if hit.origin == "marks" then
						for _, other in targets do
							-- 공격 거리 안의 대상만(멀리 있는 다른 플레이어 발밑에 떨어지지 않게)
							local near = Geometry.distance(self.x, self.z, other.x, other.z)
								<= attack.maxRange
							if other.alive and near then
								table.insert(marks, { x = other.x, z = other.z })
							end
						end
						break
					end
				end
				self.marks = marks
				enter(self, "windup", now, attack.windup)
				push(self, {
					kind = "telegraph",
					attack = attack,
					duration = attack.windup,
					x = self.x,
					z = self.z,
					yaw = self.yaw,
					marks = marks,
				})
			else
				moveToward(self, t.x, t.z, def.speed, dt, def.keepDistance)
			end
		end
	elseif state == "windup" then
		local attack = self.attack :: MobDefs.Attack
		local target = findTarget(self, targets, def.leashRange)
		local elapsed = now - self.stateStart
		if target and elapsed <= attack.windup * attack.trackUntil then
			turnToward(self, target.x, target.z, dt)
		end
		if def.miniBoss and not self.imminentSent and now >= self.stateEnd - BossDefs.IMMINENT_CUE then
			self.imminentSent = true
			push(self, { kind = "imminent", attack = attack, duration = math.max(0, self.stateEnd - now) })
		end
		if now >= self.stateEnd then
			enter(self, "active", now, attack.active)
		end
	elseif state == "active" then
		local attack = self.attack :: MobDefs.Attack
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
				attack = attack,
				hit = attack.hits[self.hitIndex],
				index = self.hitIndex,
				x = self.x,
				z = self.z,
				yaw = self.yaw,
				marks = self.marks,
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
		self.damageBy[attackerId] = (self.damageBy[attackerId] or 0) + result.dealt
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
	self.damageBy = {}
	self.events = {}
	self.attack = nil
	self.cooldowns = {}
	self.marks = {}
	enter(self, "idle", now, 0)
	return true
end

return MobBrain
