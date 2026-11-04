--!nonstrict
--[[
	전투 시뮬레이터(밸런스 검증용, 게임에는 들어가지 않음).
	진짜 규칙 모듈(Fighter·Damage·Stamina·BossBrain·MobBrain·Geometry)을 그대로 돌리고,
	플레이어 쪽만 "실력 프로필"을 가진 간단한 AI 가 조작한다.

	플레이어 AI
	  - 적의 예고(telegraph)를 보면 반응 시간(reaction) 뒤에 대응을 정한다:
	      막을 수 없는(빨강) 공격 → 구르기, 노랑 → 쳐내기(parry 확률) / 가드(guard 확률) / 구르기
	    성공 확률 = dodge × (예고 - 반응 시간)/0.35 (예고가 짧을수록 실수가 늘어남). 실패하면 타이밍이 어긋난다.
	  - 적이 빈틈(recover·stagger)이거나 쉬는 중이면 붙어서 약공격(경직이면 강공격)을 한다. 욕심(greed) 확률로
	    예고 중에도 때리다가 맞는다.
	  - 체력이 flaskAt 아래면 안전할 때 물약.
	  - 쓰러질 때마다 learn 만큼 회피 성공률이 오른다(학습 곡선, 상한 0.95).
	시간 단위 초, 고정 dt.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local BossBrain = require(Shared.Enemies.BossBrain)
local BossDefs = require(Shared.Enemies.BossDefs)
local Damage = require(Shared.Combat.Damage)
local Fighter = require(Shared.Combat.Fighter)
local Geometry = require(Shared.Combat.Geometry)
local Hash = require(Shared.Engine.Util.Hash)
local MobBrain = require(Shared.Enemies.MobBrain)
local MobDefs = require(Shared.Enemies.MobDefs)
local Moves = require(Shared.Combat.Moves)
local Tuning = require(Shared.Game.Config.Tuning)

local CombatSim = {}

CombatSim.DT = 1 / 20

-- 실력 프로필(예시 데이터). 근거: 초등학생 테스터를 가정한 반응 시간 0.45초, 보통 0.35초, 숙련 0.25초
CombatSim.profiles = {
	novice = {
		key = "novice",
		label = "처음 해 보는 아이",
		reaction = 0.45,
		dodge = 0.45,
		parry = 0.05,
		guard = 0.55,
		greed = 0.25,
		flaskAt = 0.4,
		staminaReserve = 10,
		learn = 0.05,
		walkFactor = 1.8, -- 길 찾기·구경
		readSeconds = 8, -- 처음 보는 화면을 읽는 시간
	},
	average = {
		key = "average",
		label = "액션 게임을 조금 해 본 아이",
		reaction = 0.35,
		dodge = 0.62,
		parry = 0.15,
		guard = 0.5,
		greed = 0.15,
		flaskAt = 0.45,
		staminaReserve = 20,
		learn = 0.04,
		walkFactor = 1.4,
		readSeconds = 5,
	},
	skilled = {
		key = "skilled",
		label = "액션 게임에 익숙한 플레이어",
		reaction = 0.25,
		dodge = 0.82,
		parry = 0.35,
		guard = 0.35,
		greed = 0.08,
		flaskAt = 0.45,
		staminaReserve = 25,
		learn = 0.02,
		walkFactor = 1.15,
		readSeconds = 3,
	},
}

local function clamp01(x)
	return math.clamp(x, 0, 1)
end

function CombatSim.newSkill(profile)
	local skill = table.clone(profile)
	skill.dodgeNow = profile.dodge
	return skill
end

function CombatSim.learn(skill)
	skill.dodgeNow = math.min(0.95, skill.dodgeNow + skill.learn)
end

local function successChance(skill, available)
	local margin = available - skill.reaction
	return skill.dodgeNow * clamp01(margin / 0.35)
end

-- 예고 하나에 대한 대응 계획을 만든다
local function planFor(skill, rng, fighter, hits, windup, now, plans)
	for _, hit in hits do
		local hitTime = now + windup + hit.at
		local available = windup + hit.at
		local ok = Hash.next(rng) < successChance(skill, available)
		local roll = Hash.next(rng)
		local action
		if hit.parryable and roll < skill.parry then
			action = "parry"
		elseif
			hit.guardable
			and roll < skill.parry + skill.guard
			and fighter.stamina.value > hit.damage * 1.1
		then
			action = "guard"
		else
			action = "roll"
		end
		if ok then
			if action == "parry" then
				table.insert(plans, { at = hitTime - 0.1, action = "parry" })
			elseif action == "guard" then
				table.insert(plans, { at = now + skill.reaction, action = "guardOn" })
				table.insert(plans, { at = hitTime + 0.15, action = "guardOff" })
			else
				table.insert(plans, { at = hitTime - 0.18, action = "roll" })
			end
		elseif Hash.next(rng) < 0.5 then
			-- 타이밍 실수(너무 일찍 누르거나 너무 늦게)
			local offset = if Hash.next(rng) < 0.5 then -0.65 else 0.25
			table.insert(
				plans,
				{ at = hitTime + offset, action = if action == "guard" then "roll" else action }
			)
		end
	end
end

--[[
	한 번의 전투. fighter 는 이어지는 상태(체력·물약)를 그대로 쓴다.
	enemy: "boss" 또는 MobDefs 키. options: { seed, maxSeconds, bossOptions }
	반환: { won, seconds, hitsTaken, dodges, parries, guards, flasksUsed }
]]
function CombatSim.fight(fighter, skill, enemy, options)
	local opts = options or {}
	local rng = Hash.rng(opts.seed or 1)
	local dt = CombatSim.DT
	local now = opts.startAt or 0
	local start = now
	local maxSeconds = opts.maxSeconds or 300
	local isBoss = enemy == "boss"
	local brain, bodyRadius, defHits
	local px, pz
	if isBoss then
		local bo = table.clone(opts.bossOptions or {})
		bo.x, bo.z, bo.yaw = 0, 12, math.pi
		bo.seed = bo.seed or opts.seed
		brain = BossBrain.new(bo)
		BossBrain.wake(brain, now)
		bodyRadius = BossDefs.BODY_RADIUS
		px, pz = 0, -4
	else
		local def = MobDefs.byKey[enemy]
		brain = MobBrain.new("sim", def, 0, 0, math.pi)
		bodyRadius = def.bodyRadius
		defHits = def.attack.hits
		px, pz = 0, -12
	end
	local stats = { hitsTaken = 0, dodges = 0, parries = 0, guards = 0, flasksUsed = 0 }
	local plans = {}
	local function enemyX()
		return brain.x
	end
	local function enemyZ()
		return brain.z
	end
	local function alive()
		if isBoss then
			return brain.state ~= "dead"
		end
		return MobBrain.isAlive(brain)
	end

	while now - start < maxSeconds do
		now += dt
		Fighter.update(fighter, now)
		if Fighter.isDead(fighter) then
			break
		end
		local target = { { id = "p", x = px, z = pz, alive = true } }
		local events = if isBoss
			then BossBrain.step(brain, now, dt, target)
			else MobBrain.step(brain, now, dt, target)
		for _, e in events do
			if e.kind == "telegraph" then
				local hits = if isBoss then e.pattern.hits else (e.attack and e.attack.hits or defHits)
				planFor(skill, rng, fighter, hits, e.duration, now, plans)
			elseif e.kind == "hit" then
				local hit = e.hit
				local origins = {}
				if hit.origin == "marks" then
					origins = e.marks or {}
				else
					origins = { { x = e.x or brain.x, z = e.z or brain.z } }
				end
				local inside = false
				for _, o in origins do
					if Geometry.contains(hit.shape, o.x, o.z, e.yaw or brain.yaw, px, pz, 1.5) then
						inside = true
						break
					end
				end
				if inside then
					local outcome = Damage.resolveOnFighter(fighter, {
						damage = hit.damage,
						poise = hit.poise,
						parryable = hit.parryable,
						guardable = hit.guardable,
						frontal = true,
						hitTime = now,
					}, now)
					if outcome.result == "dodge" then
						stats.dodges += 1
					elseif outcome.result == "parry" then
						stats.parries += 1
						if isBoss then
							BossBrain.parried(brain, now)
						else
							MobBrain.parried(brain, now)
						end
					elseif outcome.result == "guard" then
						stats.guards += 1
					else
						stats.hitsTaken += 1
					end
				end
			elseif e.kind == "dead" then
				break
			end
		end
		if not alive() then
			return {
				won = true,
				seconds = now - start,
				hitsTaken = stats.hitsTaken,
				dodges = stats.dodges,
				parries = stats.parries,
				guards = stats.guards,
				flasksUsed = stats.flasksUsed,
				endAt = now,
			}
		end
		if Fighter.isDead(fighter) then
			break
		end

		-- 계획한 대응 실행
		local keep = {}
		local nextThreat = math.huge
		for _, plan in plans do
			if plan.at <= now then
				if plan.action == "guardOn" then
					Fighter.setGuard(fighter, true, now)
				elseif plan.action == "guardOff" then
					Fighter.setGuard(fighter, false, now)
				else
					Fighter.tryAction(fighter, plan.action, now)
				end
			else
				table.insert(keep, plan)
				nextThreat = math.min(nextThreat, plan.at)
			end
		end
		plans = keep

		-- 이동: 적과 거리 5 정도 유지
		local ex, ez = enemyX(), enemyZ()
		local dist = Geometry.distance(px, pz, ex, ez)
		local busy = fighter.state ~= "idle" or fighter.guardSince ~= nil
		if not busy then
			local want = 5
			if dist > want + 0.5 then
				local step = math.min(Tuning.WALK_SPEED * dt, dist - want)
				px += (ex - px) / dist * step
				pz += (ez - pz) / dist * step
			elseif dist < 3 then
				px -= (ex - px) / math.max(dist, 0.01) * Tuning.WALK_SPEED * dt
				pz -= (ez - pz) / math.max(dist, 0.01) * Tuning.WALK_SPEED * dt
			end
		end
		dist = Geometry.distance(px, pz, ex, ez)

		-- 물약
		if
			fighter.state == "idle"
			and fighter.flasks > 0
			and fighter.hp < fighter.maxHp * skill.flaskAt
			and nextThreat - now > 1.2
		then
			if Fighter.tryAction(fighter, "flask", now) then
				stats.flasksUsed += 1
			end
		end

		-- 공격
		local state = brain.state
		local open = state == "recover" or state == "stagger" or state == "idle" or state == "chase"
		local greedy = (state == "windup" or state == "active") and Hash.next(rng) < skill.greed * dt * 4
		if
			(open or greedy)
			and fighter.state ~= "flask"
			and nextThreat - now > 0.45
			and dist <= 6.5
			and fighter.stamina.value > skill.staminaReserve
		then
			local action = if state == "stagger" and fighter.state == "idle" then "heavy" else "light"
			if fighter.guardSince ~= nil then
				Fighter.setGuard(fighter, false, now)
			end
			Fighter.tryAction(fighter, action, now)
		end

		-- 판정
		local move = Fighter.activeMove(fighter, now)
		if move and dist <= move.range + Tuning.ATTACK_RANGE_TOLERANCE + bodyRadius then
			if Fighter.markHit(fighter, "enemy") then
				if isBoss then
					BossBrain.damage(brain, move.damage, move.poise, now)
				else
					MobBrain.damage(brain, move.damage, move.poise, now, "p")
				end
			end
		end
	end
	return {
		won = false,
		seconds = now - start,
		hitsTaken = stats.hitsTaken,
		dodges = stats.dodges,
		parries = stats.parries,
		guards = stats.guards,
		flasksUsed = stats.flasksUsed,
		endAt = now,
		timedOut = not Fighter.isDead(fighter),
	}
end

-- 보스 시도 N 번의 승률·평균 시간(밸런스 표)
function CombatSim.bossStats(profileKey, level, runs, bossOptions)
	local wins, totalTime, hits = 0, 0, 0
	for seed = 1, runs do
		local skill = CombatSim.newSkill(CombatSim.profiles[profileKey])
		local f = Fighter.new(Fighter.statsForLevel(level), 0)
		local bo = table.clone(bossOptions or {})
		bo.seed = seed
		local r =
			CombatSim.fight(f, skill, "boss", { seed = seed * 7919, bossOptions = bo, maxSeconds = 360 })
		if r.won then
			wins += 1
			totalTime += r.seconds
		end
		hits += r.hitsTaken
	end
	return {
		winRate = wins / runs,
		avgWinSeconds = if wins > 0 then totalTime / wins else 0,
		avgHitsTaken = hits / runs,
	}
end

CombatSim.Moves = Moves
return CombatSim
