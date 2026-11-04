--!strict
--[[
	피해 계산(서버 권한, 헤드리스 테스트 대상).

	플레이어가 맞을 때(resolveOnFighter) 순서:
	  1) 구르기 무적 → "dodge"(피해 없음)
	  2) 정면 + 쳐낼 수 있는 공격 + 패리 창 → "parry"(공격자 경직은 호출한 쪽이 처리)
	  3) 정면 + 막을 수 있는 공격 + 가드 → 기력으로 막음 "guard", 기력이 모자라면 "guardBreak"(경직)
	  4) 그 외 → "hit". 경직 수치가 PLAYER_POISE 이상이면 경직. 체력 0 → "dead"
	적이 맞을 때(hitBody): 강인도(poise)가 0 이 되면 경직, 경직 중 첫 타격은 치명타(RIPOSTE_MULTIPLIER).
]]

local Fighter = require(script.Parent.Fighter)
local Stamina = require(script.Parent.Stamina)
local Tuning = require(script.Parent.Parent.Game.Config.Tuning)

export type IncomingHit = {
	damage: number,
	poise: number,
	parryable: boolean,
	guardable: boolean,
	frontal: boolean, -- 피격자가 공격자를 보고 있는가(서버가 위치로 계산)
	hitTime: number,
}

export type Result = "dodge" | "parry" | "guard" | "guardBreak" | "hit" | "dead"

export type Outcome = {
	result: Result,
	damage: number,
	staggered: boolean,
}

export type Body = {
	hp: number,
	maxHp: number,
	poise: number,
	maxPoise: number,
	poiseRegenDelay: number,
	lastPoiseHit: number,
	invulnerable: boolean,
	critReady: boolean,
}

export type BodyHit = {
	dealt: number,
	critical: boolean,
	broke: boolean, -- 이번 타격으로 강인도가 깨짐
	killed: boolean,
}

local Damage = {}

function Damage.resolveOnFighter(
	fighter: Fighter.Fighter,
	hit: IncomingHit,
	now: number,
	grace: number?
): Outcome
	local g = if grace == nil then Tuning.LATENCY_GRACE else grace
	if Fighter.isDead(fighter) then
		return { result = "dead", damage = 0, staggered = false }
	end
	Fighter.update(fighter, now)

	if Fighter.isInvulnerableAt(fighter, hit.hitTime, g) then
		return { result = "dodge", damage = 0, staggered = false }
	end
	if hit.frontal and hit.parryable and Fighter.isParryingAt(fighter, hit.hitTime, g) then
		-- 성공하면 패리 후딜레이를 없애 바로 반격할 수 있게 한다.
		fighter.state = "idle"
		fighter.stateEnd = now
		return { result = "parry", damage = 0, staggered = false }
	end

	local amount = hit.damage
	local result: Result = "hit"
	local staggered = false
	if hit.frontal and hit.guardable and Fighter.isGuardingAt(fighter, hit.hitTime, g) then
		local enough = Stamina.drain(fighter.stamina, hit.damage * Tuning.GUARD_STAMINA_PER_DAMAGE, now)
		if enough then
			result = "guard"
			amount = hit.damage * Tuning.GUARD_DAMAGE_TAKEN
		else
			result = "guardBreak"
			amount = hit.damage * 0.5
			staggered = true
			Fighter.stagger(fighter, Tuning.GUARD_BREAK_STAGGER, now)
		end
	elseif hit.poise >= Tuning.PLAYER_POISE then
		staggered = true
		Fighter.stagger(fighter, Tuning.PLAYER_STAGGER, now)
	end

	amount = math.floor(amount + 0.5)
	local dead = Fighter.takeDamage(fighter, amount, now)
	if dead then
		return { result = "dead", damage = amount, staggered = false }
	end
	return { result = result, damage = amount, staggered = staggered }
end

function Damage.newBody(maxHp: number, maxPoise: number, poiseRegenDelay: number?): Body
	return {
		hp = maxHp,
		maxHp = maxHp,
		poise = maxPoise,
		maxPoise = maxPoise,
		poiseRegenDelay = poiseRegenDelay or 3,
		lastPoiseHit = -math.huge,
		invulnerable = false,
		critReady = false,
	}
end

-- 일정 시간 안 맞으면 강인도가 다시 꽉 찬다.
function Damage.updateBody(body: Body, now: number)
	if body.poise < body.maxPoise and now - body.lastPoiseHit >= body.poiseRegenDelay then
		body.poise = body.maxPoise
	end
end

-- 적(잡몹·보스)에게 피해를 준다. staggered 는 지금 경직 중인지(치명타 판단)
function Damage.hitBody(body: Body, damage: number, poise: number, now: number): BodyHit
	if body.invulnerable or body.hp <= 0 then
		return { dealt = 0, critical = false, broke = false, killed = false }
	end
	Damage.updateBody(body, now)
	local critical = body.critReady
	local amount = if critical then damage * Tuning.RIPOSTE_MULTIPLIER else damage
	body.critReady = false
	amount = math.floor(amount + 0.5)
	local before = body.hp
	body.hp = math.max(0, body.hp - amount)
	local broke = false
	if not critical then
		body.poise -= poise
		body.lastPoiseHit = now
		if body.poise <= 0 then
			broke = true
			body.poise = body.maxPoise
		end
	end
	return { dealt = before - body.hp, critical = critical, broke = broke, killed = body.hp <= 0 }
end

-- 경직이 시작될 때(강인도 붕괴·패리) 부른다: 다음 한 번은 치명타
function Damage.openCritical(body: Body)
	body.critReady = true
end

return Damage
