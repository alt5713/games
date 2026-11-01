--!strict
--[[
	보스급 대형 잔해 이벤트 "떠돌이 거대 잔해" (예시 데이터).
	주기적으로 플레이어가 있는 행성 하나에 나타난다. 근처에서 흡입을 켜고 있으면
	흡입 힘만큼 잔해가 깎인다. 다 깎으면 조각이 쏟아지고, 기여만큼 크레딧을 나눠 받는다.
	실패해도 참가 보상은 받는다. 전투가 아니라 "다 같이 청소" 연출이다.
]]

local Progression = require(script.Parent.Progression)

return table.freeze({
	INTERVAL_SECONDS = 8 * 60,
	FIRST_DELAY_SECONDS = 3 * 60,
	DURATION_SECONDS = 120,
	BASE_HP = Progression.BOSS_BASE_HP,
	HP_PER_PLAYER = Progression.BOSS_HP_PER_PLAYER,
	REACH_MULTIPLIER = 2.5, -- 배 흡입 반경 × 이 값 안이면 깎을 수 있음
	DAMAGE_PER_SECOND_PER_POWER = 1,
	REWARD_POOL = Progression.BOSS_REWARD_POOL,
	PARTICIPATION_REWARD = Progression.BOSS_PARTICIPATION_REWARD,
	FRAGMENT_COUNT = 14,
	SIZE = 22,
	COLOR = { 150, 110, 200 },
})
