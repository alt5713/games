--!strict
-- 웨이브 구성 생성기. 순수 함수: (모드, 웨이브 번호) → 스폰 그룹 목록.
-- 10의 배수 웨이브는 보스(볼륨 킹) 웨이브. 구성 수치는 예시 데이터.

local Balance = require(script.Parent.Parent.Config.Balance)
local ModeDefs = require(script.Parent.ModeDefs)

local Waves = {}

export type Group = {
	enemy: string,
	count: number,
	interval: number, -- 같은 그룹 내 스폰 간격(초)
	delay: number, -- 웨이브 시작 후 첫 스폰까지(초)
}
export type Wave = {
	number: number,
	groups: { Group },
	hpMult: number,
	speedMult: number,
	clearBonus: number, -- 웨이브 클리어 시 모든 플레이어 볼트
}

Waves.ENDLESS_START_SCALING = Balance.WAVE.ENDLESS_START_SCALING
Waves.ENDLESS_GROWTH = Balance.WAVE.ENDLESS_GROWTH

function Waves.hpMultiplier(modeId: string, n: number): number
	local mode = ModeDefs[modeId]
	local m = mode.hpMult * (1 + (n - 1) * Balance.WAVE.HP_GROWTH)
	if mode.totalWaves == nil and n > Waves.ENDLESS_START_SCALING then
		m *= Waves.ENDLESS_GROWTH ^ (n - Waves.ENDLESS_START_SCALING)
	end
	return m
end

-- 협동 인원 보정: 플레이어마다 시작 볼트·클리어 보너스를 따로 받으므로 적 HP 도 인원에 따라 늘린다.
-- 4인 = ×2.8 (자원은 ×4 이지만 자리·사거리 제약과 협동 손실을 감안). 예시 데이터, 시뮬레이션으로 검증.
Waves.PARTY_HP_PER_EXTRA = Balance.WAVE.PARTY_HP_PER_EXTRA
function Waves.partyHpMultiplier(partySize: number): number
	return 1 + Waves.PARTY_HP_PER_EXTRA * (math.clamp(partySize, 1, 4) - 1)
end

function Waves.isFinal(modeId: string, n: number): boolean
	local total = ModeDefs[modeId].totalWaves
	return total ~= nil and n >= total
end

function Waves.generate(modeId: string, n: number): Wave
	local mode = assert(ModeDefs[modeId], "unknown mode " .. tostring(modeId))
	assert(n >= 1 and n == math.floor(n), "wave number must be a positive integer")
	local groups: { Group } = {}

	-- 잡몹 그룹: 웨이브가 오를수록 수 증가, 간격 감소 (곡선은 Config/Balance.WAVE.GROUPS)
	for _, g in Balance.WAVE.GROUPS do
		if n >= g.from then
			table.insert(groups, {
				enemy = g.enemy,
				count = Balance.groupCount(g, n),
				interval = Balance.groupInterval(g, n),
				delay = g.delay,
			})
		end
	end
	local boss = Balance.WAVE.BOSS
	if n % Balance.WAVE.BOSS_EVERY == 0 then
		table.insert(groups, {
			enemy = boss.enemy,
			count = 1 + (n // 30) * boss.perThirty,
			interval = boss.interval,
			delay = boss.delay,
		})
	end

	return {
		number = n,
		groups = groups,
		hpMult = Waves.hpMultiplier(modeId, n),
		speedMult = mode.speedMult,
		clearBonus = Balance.clearBonus(modeId, n),
	}
end

function Waves.enemyCount(wave: Wave): number
	local total = 0
	for _, g in wave.groups do
		total += g.count
	end
	return total
end

return Waves
