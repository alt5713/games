--!strict
-- 웨이브 구성 생성기. 순수 함수: (모드, 웨이브 번호) → 스폰 그룹 목록.
-- 10의 배수 웨이브는 보스(볼륨 킹) 웨이브. 구성 수치는 예시 데이터.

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

Waves.ENDLESS_START_SCALING = 20
Waves.ENDLESS_GROWTH = 1.15

function Waves.hpMultiplier(modeId: string, n: number): number
	local mode = ModeDefs[modeId]
	local m = mode.hpMult * (1 + (n - 1) * 0.12)
	if mode.totalWaves == nil and n > Waves.ENDLESS_START_SCALING then
		m *= Waves.ENDLESS_GROWTH ^ (n - Waves.ENDLESS_START_SCALING)
	end
	return m
end

-- 협동 인원 보정: 플레이어마다 시작 볼트·클리어 보너스를 따로 받으므로 적 HP 도 인원에 따라 늘린다.
-- 4인 = ×2.8 (자원은 ×4 이지만 자리·사거리 제약과 협동 손실을 감안). 예시 데이터, 시뮬레이션으로 검증.
Waves.PARTY_HP_PER_EXTRA = 0.6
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

	-- 기본 잡몹: 웨이브가 오를수록 수 증가, 간격 감소
	table.insert(groups, {
		enemy = "static_blob",
		count = math.min(6 + n * 2, 40),
		interval = math.max(0.35, 1.0 - n * 0.03),
		delay = 0,
	})
	if n >= 3 then
		table.insert(groups, {
			enemy = "howl_bat",
			count = math.min(2 + n, 30),
			interval = math.max(0.3, 0.8 - n * 0.02),
			delay = 2,
		})
	end
	if n >= 5 then
		table.insert(groups, {
			enemy = "distortion_brute",
			count = math.min(1 + (n - 5) // 2, 15),
			interval = 1.6,
			delay = 4,
		})
	end
	if n >= 8 then
		table.insert(groups, {
			enemy = "glitch_wisp",
			count = math.min(2 + (n - 8), 25),
			interval = 0.9,
			delay = 3,
		})
	end
	if n % 10 == 0 then
		table.insert(groups, { enemy = "volume_king", count = 1 + (n // 30), interval = 4, delay = 6 })
	end

	return {
		number = n,
		groups = groups,
		hpMult = Waves.hpMultiplier(modeId, n),
		speedMult = mode.speedMult,
		clearBonus = math.floor((100 + n * 15) * mode.waveBonusMult),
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
