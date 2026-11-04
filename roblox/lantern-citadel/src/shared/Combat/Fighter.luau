--!strict
--[[
	플레이어 전투 상태 기계(서버 권한). 클라이언트는 "약공격 하고 싶어요" 같은 요청만 보내고,
	되는지 안 되는지·언제 판정이 살아 있는지는 전부 여기서 정한다.

	상태: idle → attack(windup → active → recovery) / roll / parry / flask / stagger / dead
	  - 가드는 상태가 아니라 "누르고 있음" 표시다. idle 일 때만 효과가 있다(공격하면 잠깐 풀림).
	  - 구르기 무적: 시작 후 ROLL_IFRAME_START ~ ROLL_IFRAME_END
	  - 패리 창: 시작 후 PARRY_WINDOW_START ~ PARRY_WINDOW_END. 놓치면 PARRY_DURATION 동안 무방비
	  - 네트워크 지연 보정(LATENCY_GRACE): 맞는 순간보다 조금 늦게 누른 구르기·패리·가드도 인정한다.
]]

local Moves = require(script.Parent.Moves)
local Stamina = require(script.Parent.Stamina)
local Tuning = require(script.Parent.Parent.Game.Config.Tuning)

export type State = "idle" | "attack" | "roll" | "parry" | "flask" | "stagger" | "dead"
export type Action = "light" | "heavy" | "roll" | "parry" | "flask"

export type Stats = { maxHp: number, maxStamina: number, maxFlasks: number }

export type Fighter = {
	hp: number,
	maxHp: number,
	stamina: Stamina.Stamina,
	flasks: number,
	maxFlasks: number,
	state: State,
	stateStart: number,
	stateEnd: number,
	move: Moves.Move?,
	swingId: number,
	swingHits: { [any]: boolean },
	flaskHealed: boolean,
	guardHeld: boolean,
	guardSince: number?,
	lastGuardStart: number,
	lastGuardEnd: number,
	lastRollStart: number,
	lastParryStart: number,
	lastHurtAt: number,
}

-- 콤보 입력을 조금 일찍 보내도 받아 주는 허용치(네트워크 흔들림)
local INPUT_TOLERANCE = 0.08

local Fighter = {}

function Fighter.new(stats: Stats, now: number): Fighter
	return {
		hp = stats.maxHp,
		maxHp = stats.maxHp,
		stamina = Stamina.new(stats.maxStamina, now),
		flasks = stats.maxFlasks,
		maxFlasks = stats.maxFlasks,
		state = "idle",
		stateStart = now,
		stateEnd = now,
		move = nil,
		swingId = 0,
		swingHits = {},
		flaskHealed = false,
		guardHeld = false,
		guardSince = nil,
		lastGuardStart = -math.huge,
		lastGuardEnd = -math.huge,
		lastRollStart = -math.huge,
		lastParryStart = -math.huge,
		lastHurtAt = -math.huge,
	}
end

function Fighter.statsForLevel(level: number, maxFlasks: number?): Stats
	local l = math.clamp(math.floor(level), 1, Tuning.MAX_LEVEL)
	return {
		maxHp = Tuning.BASE_HP + (l - 1) * Tuning.HP_PER_LEVEL,
		maxStamina = Tuning.BASE_STAMINA + (l - 1) * Tuning.STAMINA_PER_LEVEL,
		maxFlasks = maxFlasks or Tuning.FLASK_MAX,
	}
end

local function dropGuard(self: Fighter, now: number)
	if self.guardSince ~= nil then
		self.lastGuardStart = self.guardSince
		self.lastGuardEnd = now
		self.guardSince = nil
	end
end

local function enter(self: Fighter, state: State, now: number, duration: number)
	self.state = state
	self.stateStart = now
	self.stateEnd = now + duration
	if state ~= "idle" then
		dropGuard(self, now)
	end
end

--[[
	시간을 흘린다: 상태 끝 처리, 물약 회복 순간, 가드 재개, 기력 회복.
	반환: 이번에 물약으로 회복한 양(없으면 0)
]]
function Fighter.update(self: Fighter, now: number): number
	local healed = 0
	if self.state == "flask" and not self.flaskHealed and now >= self.stateStart + Tuning.FLASK_HEAL_AT then
		self.flaskHealed = true
		local before = self.hp
		self.hp = math.min(self.maxHp, self.hp + self.maxHp * Tuning.FLASK_HEAL_RATIO)
		healed = self.hp - before
	end
	if self.state ~= "idle" and self.state ~= "dead" and now >= self.stateEnd then
		self.state = "idle"
		self.move = nil
		self.stateStart = self.stateEnd
	end
	if self.state == "idle" and self.guardHeld and self.guardSince == nil then
		self.guardSince = math.min(now, math.max(self.stateStart, self.lastGuardEnd))
	end
	Stamina.update(self.stamina, now, self.guardSince ~= nil)
	return healed
end

function Fighter.isGuarding(self: Fighter): boolean
	return self.guardSince ~= nil
end

function Fighter.setGuard(self: Fighter, held: boolean, now: number)
	Fighter.update(self, now)
	self.guardHeld = held
	if not held then
		dropGuard(self, now)
	elseif self.state == "idle" and self.guardSince == nil then
		self.guardSince = now
	end
end

local function startAttack(self: Fighter, move: Moves.Move, now: number)
	enter(self, "attack", now, move.total)
	self.move = move
	self.swingId += 1
	self.swingHits = {}
end

--[[
	행동 요청. 반환: 성공 여부, 실패 이유("dead" | "busy" | "stamina" | "no_flask")
]]
function Fighter.tryAction(self: Fighter, action: Action, now: number): (boolean, string?)
	Fighter.update(self, now)
	if self.state == "dead" then
		return false, "dead"
	end
	local state = self.state
	local elapsed = now - self.stateStart

	if action == "light" or action == "heavy" then
		local moveKey = if action == "heavy" then "heavy" else "light1"
		if state == "attack" then
			local current = self.move :: Moves.Move
			if elapsed + INPUT_TOLERANCE < current.comboFrom then
				return false, "busy"
			end
			if action == "light" and current.next then
				moveKey = current.next
			end
		elseif state ~= "idle" then
			return false, "busy"
		end
		local move = Moves.byKey[moveKey]
		if not Stamina.spend(self.stamina, move.stamina, now) then
			return false, "stamina"
		end
		startAttack(self, move, now)
		return true, nil
	elseif action == "roll" then
		if state == "attack" then
			-- 판정이 끝난 뒤의 후딜레이는 구르기로 끊을 수 있다.
			local current = self.move :: Moves.Move
			if elapsed < current.windup + current.active then
				return false, "busy"
			end
		elseif state ~= "idle" then
			return false, "busy"
		end
		if not Stamina.spend(self.stamina, Tuning.ROLL_COST, now) then
			return false, "stamina"
		end
		enter(self, "roll", now, Tuning.ROLL_DURATION)
		self.lastRollStart = now
		return true, nil
	elseif action == "parry" then
		if state ~= "idle" then
			return false, "busy"
		end
		if not Stamina.spend(self.stamina, Tuning.PARRY_COST, now) then
			return false, "stamina"
		end
		enter(self, "parry", now, Tuning.PARRY_DURATION)
		self.lastParryStart = now
		return true, nil
	elseif action == "flask" then
		if state ~= "idle" then
			return false, "busy"
		end
		if self.flasks <= 0 then
			return false, "no_flask"
		end
		self.flasks -= 1
		self.flaskHealed = false
		enter(self, "flask", now, Tuning.FLASK_DRINK_TIME)
		return true, nil
	end
	return false, "busy"
end

-- 지금 판정이 살아 있는 공격(없으면 nil). 반환: 동작, 휘두름 번호
function Fighter.activeMove(self: Fighter, now: number): (Moves.Move?, number)
	if self.state ~= "attack" or self.move == nil then
		return nil, self.swingId
	end
	local move = self.move :: Moves.Move
	local elapsed = now - self.stateStart
	if elapsed >= move.windup and elapsed <= move.windup + move.active then
		return move, self.swingId
	end
	return nil, self.swingId
end

-- 같은 휘두름에서 같은 대상은 한 번만 맞는다. 반환: 처음 맞힌 것인지
function Fighter.markHit(self: Fighter, target: any): boolean
	if self.swingHits[target] then
		return false
	end
	self.swingHits[target] = true
	return true
end

function Fighter.isInvulnerableAt(self: Fighter, t: number, grace: number?): boolean
	local g = grace or 0
	local s = self.lastRollStart
	return t >= s + Tuning.ROLL_IFRAME_START - g and t <= s + Tuning.ROLL_IFRAME_END
end

function Fighter.isParryingAt(self: Fighter, t: number, grace: number?): boolean
	local g = grace or 0
	local s = self.lastParryStart
	return t >= s + Tuning.PARRY_WINDOW_START - g and t <= s + Tuning.PARRY_WINDOW_END
end

function Fighter.isGuardingAt(self: Fighter, t: number, grace: number?): boolean
	local g = grace or 0
	if self.guardSince ~= nil and (self.guardSince :: number) - g <= t then
		return true
	end
	return t >= self.lastGuardStart - g and t <= self.lastGuardEnd
end

function Fighter.isDead(self: Fighter): boolean
	return self.state == "dead"
end

function Fighter.stagger(self: Fighter, duration: number, now: number)
	if self.state == "dead" then
		return
	end
	enter(self, "stagger", now, duration)
	self.move = nil
end

-- 체력을 깎는다. 반환: 죽었는지
function Fighter.takeDamage(self: Fighter, amount: number, now: number): boolean
	if self.state == "dead" then
		return true
	end
	self.hp = math.max(0, self.hp - amount)
	self.lastHurtAt = now
	if self.hp <= 0 then
		enter(self, "dead", now, math.huge)
		self.move = nil
		return true
	end
	return false
end

function Fighter.inCombat(self: Fighter, now: number): boolean
	return now - self.lastHurtAt < Tuning.COMBAT_TAG_SECONDS
end

-- 등불 휴식·부활: 체력·기력·물약을 전부 채우고 상태를 초기화한다.
function Fighter.restore(self: Fighter, stats: Stats, now: number)
	self.maxHp = stats.maxHp
	self.hp = stats.maxHp
	Stamina.setMax(self.stamina, stats.maxStamina)
	Stamina.refill(self.stamina)
	self.maxFlasks = stats.maxFlasks
	self.flasks = stats.maxFlasks
	self.state = "idle"
	self.stateStart = now
	self.stateEnd = now
	self.move = nil
	self.guardHeld = false
	self.guardSince = nil
	self.lastHurtAt = -math.huge
end

return Fighter
