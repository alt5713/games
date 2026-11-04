--!strict
--[[
	보스 상태 머신(서버 권한, Roblox API 없음 → 헤드리스 테스트).
	위치(x, z)·방향(yaw)도 여기서 갖고 있어서 서버는 결과대로 모델을 옮기기만 한다.

	dormant ─wake→ intro → idle ─(패턴 선택)→ windup(텔레그래프) → active(판정) → recover(빈틈) → idle
	                         │                     │                   │
	                         └─ 강인도 붕괴 → stagger ←── 쳐내기 당함(parried) ┘
	1페이즈 체력이 PHASE2_AT 이하 → transition(무적, 연출) → 밀어내기 파동 → 2페이즈 idle
	체력 0 → dead

	step 이 돌려주는 이벤트:
	  intro / telegraph{pattern, duration, x,z,yaw, marks} / active{pattern} / hit{pattern, hit, index, x,z,yaw, marks}
	  recover{pattern} / stagger{reason} / transition{duration} / phase2 / pulse{hit, x,z,yaw} / dead
]]

local BossDefs = require(script.Parent.BossDefs)
local Damage = require(script.Parent.Parent.Combat.Damage)
local Geometry = require(script.Parent.Parent.Combat.Geometry)
local Hash = require(script.Parent.Parent.Engine.Util.Hash)

export type State =
	"dormant"
	| "intro"
	| "idle"
	| "windup"
	| "active"
	| "recover"
	| "stagger"
	| "transition"
	| "dead"

export type Target = { id: any, x: number, z: number, alive: boolean }
export type Mark = { x: number, z: number }

export type Event = {
	kind: string,
	pattern: BossDefs.Pattern?,
	hit: BossDefs.Hit?,
	index: number?,
	duration: number?,
	reason: string?,
	x: number?,
	z: number?,
	yaw: number?,
	marks: { Mark }?,
}

export type Options = {
	x: number,
	z: number,
	yaw: number?,
	seed: number?,
	hpScale: number?,
	windupScale: number?, -- 일일 변형
	speedScale: number?,
	poiseScale: number?,
	phase2At: number?,
}

export type Brain = {
	state: State,
	phase: number,
	body: Damage.Body,
	x: number,
	z: number,
	yaw: number,
	homeX: number,
	homeZ: number,
	homeYaw: number,
	stateStart: number,
	stateEnd: number,
	pattern: BossDefs.Pattern?,
	hitIndex: number,
	marks: { Mark },
	targetId: any,
	lastPattern: string?,
	cooldowns: { [string]: number },
	rng: Hash.Rng,
	events: { Event },
	options: Options,
	phase2At: number,
	patternCount: number,
	imminentSent: boolean,
}

local BossBrain = {}

local function push(self: Brain, event: Event)
	table.insert(self.events, event)
end

local function enter(self: Brain, state: State, now: number, duration: number)
	self.state = state
	self.stateStart = now
	self.stateEnd = now + duration
end

function BossBrain.new(options: Options): Brain
	local hp = math.floor(BossDefs.MAX_HP * (options.hpScale or 1) + 0.5)
	local poise = BossDefs.MAX_POISE * (options.poiseScale or 1)
	return {
		state = "dormant",
		phase = 1,
		body = Damage.newBody(hp, poise, BossDefs.POISE_REGEN_DELAY),
		x = options.x,
		z = options.z,
		yaw = options.yaw or 0,
		homeX = options.x,
		homeZ = options.z,
		homeYaw = options.yaw or 0,
		stateStart = 0,
		stateEnd = 0,
		pattern = nil,
		hitIndex = 1,
		marks = {},
		targetId = nil,
		lastPattern = nil,
		cooldowns = {},
		rng = Hash.rng(options.seed or 1),
		events = {},
		options = options,
		phase2At = options.phase2At or BossDefs.PHASE2_AT,
		patternCount = 0,
		imminentSent = false,
	}
end

function BossBrain.isActive(self: Brain): boolean
	return self.state ~= "dormant" and self.state ~= "dead"
end

function BossBrain.wake(self: Brain, now: number)
	if self.state ~= "dormant" then
		return
	end
	enter(self, "intro", now, BossDefs.INTRO_TIME)
	push(self, { kind = "intro", duration = BossDefs.INTRO_TIME })
end

-- 체력·위치를 처음으로(파티 전멸 등)
function BossBrain.reset(self: Brain, hpScale: number?)
	local options = self.options
	if hpScale then
		options.hpScale = hpScale
	end
	local hp = math.floor(BossDefs.MAX_HP * (options.hpScale or 1) + 0.5)
	self.body = Damage.newBody(hp, BossDefs.MAX_POISE * (options.poiseScale or 1), BossDefs.POISE_REGEN_DELAY)
	self.state = "dormant"
	self.phase = 1
	self.x, self.z, self.yaw = self.homeX, self.homeZ, self.homeYaw
	self.pattern = nil
	self.marks = {}
	self.cooldowns = {}
	self.targetId = nil
	self.lastPattern = nil
	self.events = {}
	self.patternCount = 0
end

function BossBrain.windupFor(pattern: BossDefs.Pattern, phase: number, windupScale: number?): number
	local scale = (windupScale or 1) * (if phase >= 2 then BossDefs.PHASE2_WINDUP_SCALE else 1)
	return math.max(BossDefs.MIN_WINDUP, pattern.windup * scale)
end

local function windupOf(self: Brain, pattern: BossDefs.Pattern): number
	return BossBrain.windupFor(pattern, self.phase, self.options.windupScale)
end

local function recoverOf(self: Brain, pattern: BossDefs.Pattern): number
	return pattern.recover * (if self.phase >= 2 then BossDefs.PHASE2_RECOVER_SCALE else 1)
end

local function moveSpeed(self: Brain): number
	return BossDefs.MOVE_SPEED[self.phase] * (self.options.speedScale or 1)
end

local function angleDelta(from: number, to: number): number
	local d = (to - from) % (2 * math.pi)
	if d > math.pi then
		d -= 2 * math.pi
	end
	return d
end

local function turnToward(self: Brain, tx: number, tz: number, dt: number)
	local desired = Geometry.yawTo(tx - self.x, tz - self.z)
	local delta = angleDelta(self.yaw, desired)
	local maxTurn = BossDefs.TURN_SPEED[self.phase] * dt
	self.yaw += math.clamp(delta, -maxTurn, maxTurn)
end

local function clampToArena(self: Brain)
	local dx, dz = self.x - self.homeX, self.z - self.homeZ
	local dist = math.sqrt(dx * dx + dz * dz)
	local limit = BossDefs.ARENA_RADIUS - BossDefs.BODY_RADIUS
	if dist > limit then
		self.x = self.homeX + dx / dist * limit
		self.z = self.homeZ + dz / dist * limit
	end
end

local function nearest(self: Brain, targets: { Target }): Target?
	local best: Target? = nil
	local bestDist = math.huge
	for _, target in targets do
		if target.alive then
			local d = Geometry.distance(self.x, self.z, target.x, target.z)
			-- 지금 대상을 조금 더 선호해서 대상이 자꾸 바뀌지 않게 한다.
			if target.id == self.targetId then
				d -= 4
			end
			if d < bestDist then
				best, bestDist = target, d
			end
		end
	end
	return best
end

local function patternAllowed(self: Brain, pattern: BossDefs.Pattern, dist: number, now: number): boolean
	if table.find(pattern.phases, self.phase) == nil then
		return false
	end
	if (self.cooldowns[pattern.key] or -math.huge) > now then
		return false
	end
	return dist >= pattern.minRange and dist <= pattern.maxRange
end

-- 거리·페이즈·쿨다운에 맞는 패턴을 가중치로 고른다(같은 패턴 연속은 가중치 1/3).
function BossBrain.choosePattern(self: Brain, dist: number, now: number): BossDefs.Pattern?
	local candidates: { BossDefs.Pattern } = {}
	local weights: { number } = {}
	for _, pattern in BossDefs.patterns do
		if patternAllowed(self, pattern, dist, now) then
			table.insert(candidates, pattern)
			table.insert(
				weights,
				if pattern.key == self.lastPattern then pattern.weight / 3 else pattern.weight
			)
		end
	end
	local index = Hash.weighted(self.rng, weights)
	return if index then candidates[index] else nil
end

local function startPattern(self: Brain, pattern: BossDefs.Pattern, targets: { Target }, now: number)
	self.pattern = pattern
	self.hitIndex = 1
	self.lastPattern = pattern.key
	self.patternCount += 1
	self.cooldowns[pattern.key] = now + pattern.cooldown
	local marks: { Mark } = {}
	for _, hit in pattern.hits do
		if hit.origin == "marks" then
			for _, target in targets do
				if target.alive then
					table.insert(marks, { x = target.x, z = target.z })
				end
			end
			break
		end
	end
	self.marks = marks
	self.imminentSent = false
	local duration = windupOf(self, pattern)
	enter(self, "windup", now, duration)
	push(self, {
		kind = "telegraph",
		pattern = pattern,
		duration = duration,
		x = self.x,
		z = self.z,
		yaw = self.yaw,
		marks = marks,
	})
end

local function idleGap(self: Brain): number
	return BossDefs.IDLE_GAP[self.phase]
end

local function finishTransition(self: Brain, now: number)
	self.phase = 2
	self.body.invulnerable = false
	push(self, {
		kind = "pulse",
		hit = BossDefs.transitionPulse,
		x = self.x,
		z = self.z,
		yaw = self.yaw,
	})
	push(self, { kind = "phase2" })
	-- 2페이즈 첫 공격을 바로 고를 수 있게 쿨다운을 비운다.
	self.cooldowns = {}
	enter(self, "idle", now, idleGap(self))
end

--[[
	시간을 흘리고 쌓인 이벤트를 돌려준다.
	targets: 살아 있는 참가자 위치(서버가 캐릭터 위치로 채움)
]]
function BossBrain.step(self: Brain, now: number, dt: number, targets: { Target }): { Event }
	Damage.updateBody(self.body, now)
	local state = self.state
	local target = nearest(self, targets)
	if target then
		self.targetId = target.id
	end

	if state == "intro" then
		if target then
			turnToward(self, target.x, target.z, dt)
		end
		if now >= self.stateEnd then
			enter(self, "idle", now, idleGap(self))
		end
	elseif state == "idle" then
		if target then
			local t = target :: Target
			turnToward(self, t.x, t.z, dt)
			local dist = Geometry.distance(self.x, self.z, t.x, t.z)
			if dist > BossDefs.PREFERRED_RANGE then
				local fx, fz = Geometry.forward(self.yaw)
				local step = math.min(moveSpeed(self) * dt, dist - BossDefs.PREFERRED_RANGE)
				self.x += fx * step
				self.z += fz * step
				clampToArena(self)
			end
			if now >= self.stateEnd then
				local pattern = BossBrain.choosePattern(self, dist, now)
				if pattern then
					startPattern(self, pattern, targets, now)
				end
			end
		end
	elseif state == "windup" then
		local pattern = self.pattern :: BossDefs.Pattern
		local elapsed = now - self.stateStart
		local duration = self.stateEnd - self.stateStart
		if target and pattern.trackUntil > 0 and elapsed <= duration * pattern.trackUntil then
			turnToward(self, target.x, target.z, dt)
		end
		if not self.imminentSent and now >= self.stateEnd - BossDefs.IMMINENT_CUE then
			self.imminentSent = true
			push(self, { kind = "imminent", pattern = pattern, duration = math.max(0, self.stateEnd - now) })
		end
		if now >= self.stateEnd then
			enter(self, "active", now, pattern.active)
			push(self, { kind = "active", pattern = pattern })
		end
	elseif state == "active" then
		local pattern = self.pattern :: BossDefs.Pattern
		local fx, fz = Geometry.forward(self.yaw)
		if pattern.dashSpeed then
			self.x += fx * pattern.dashSpeed * dt
			self.z += fz * pattern.dashSpeed * dt
			clampToArena(self)
		elseif pattern.chaseSpeed and target then
			turnToward(self, target.x, target.z, dt)
			local dist = Geometry.distance(self.x, self.z, target.x, target.z)
			local step = math.min(pattern.chaseSpeed * dt, math.max(0, dist - 2))
			self.x += fx * step
			self.z += fz * step
			clampToArena(self)
		end
		local elapsed = now - self.stateStart
		while self.hitIndex <= #pattern.hits and pattern.hits[self.hitIndex].at <= elapsed do
			local hit = pattern.hits[self.hitIndex]
			push(self, {
				kind = "hit",
				pattern = pattern,
				hit = hit,
				index = self.hitIndex,
				x = self.x,
				z = self.z,
				yaw = self.yaw + (hit.yawOffset or 0),
				marks = self.marks,
			})
			self.hitIndex += 1
		end
		if now >= self.stateEnd then
			local recover = recoverOf(self, pattern)
			enter(self, "recover", now, recover)
			push(self, { kind = "recover", pattern = pattern, duration = recover })
		end
	elseif state == "recover" or state == "stagger" then
		if now >= self.stateEnd then
			self.pattern = nil
			enter(self, "idle", now, idleGap(self))
		end
	elseif state == "transition" then
		if now >= self.stateEnd then
			finishTransition(self, now)
		end
	end

	local events = self.events
	self.events = {}
	return events
end

local function staggerFor(self: Brain, duration: number, reason: string, now: number)
	self.pattern = nil
	enter(self, "stagger", now, duration)
	Damage.openCritical(self.body)
	push(self, { kind = "stagger", reason = reason, duration = duration })
end

local function startTransition(self: Brain, now: number)
	self.pattern = nil
	self.body.invulnerable = true
	self.body.critReady = false
	enter(self, "transition", now, BossDefs.TRANSITION_TIME)
	push(self, { kind = "transition", duration = BossDefs.TRANSITION_TIME })
end

--[[
	플레이어 공격이 맞았을 때. 반환: Damage.BodyHit
	1페이즈에서는 체력이 1 아래로 내려가지 않고, 문턱을 넘으면 즉시 2페이즈 전환이 시작된다.
]]
function BossBrain.damage(self: Brain, amount: number, poise: number, now: number): Damage.BodyHit
	if not BossBrain.isActive(self) or self.state == "intro" then
		return { dealt = 0, critical = false, broke = false, killed = false }
	end
	local result = Damage.hitBody(self.body, amount, poise, now)
	if result.dealt <= 0 and not result.critical then
		return result
	end
	local body = self.body
	if self.phase == 1 then
		if body.hp <= 0 then
			result.dealt -= 1 - body.hp
			body.hp = 1
			result.killed = false
		end
		if body.hp <= body.maxHp * self.phase2At then
			startTransition(self, now)
			return result
		end
	elseif result.killed then
		self.pattern = nil
		enter(self, "dead", now, math.huge)
		push(self, { kind = "dead" })
		return result
	end
	if result.broke and self.state ~= "stagger" then
		staggerFor(self, BossDefs.STAGGER_TIME, "poise", now)
	end
	return result
end

-- 플레이어가 이 보스의 공격을 쳐냈다(서버가 Damage 결과 "parry" 를 받았을 때).
-- 판정 확정이 LATENCY_GRACE 만큼 늦으므로 공격 직후 빈틈(recover)에 도착해도 인정한다.
function BossBrain.parried(self: Brain, now: number): boolean
	if self.state ~= "active" and self.state ~= "recover" then
		return false
	end
	staggerFor(self, BossDefs.PARRIED_TIME, "parry", now)
	return true
end

function BossBrain.hpRatio(self: Brain): number
	return self.body.hp / self.body.maxHp
end

return BossBrain
