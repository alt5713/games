--!strict
--[[
	NPC 해적 습격 이벤트 "꼬리별 해적 드론" (PvE, 예시 데이터).
	  - 서버 시작 FIRST_DELAY 뒤, 그다음 INTERVAL 마다 노랑 성계(노을·심연) 중 플레이어가 가장 많은
	    곳의 채굴 장소에 해적 드론 PIRATES 대가 나타나 맴돈다. 초록 성계(닻별)는 언제나 안전.
	  - 플레이어는 채굴 레이저를 드론에 대고 있으면 레이저 힘 × DAMAGE_PER_POWER(초당)만큼 "방해 전파"를 깎는다.
	  - DURATION 안에 모두 쫓아내면 기여 비율로 POOL 을 나누고, 그 성계 정거장 시세가 +15%(감사 할인 대신 웃돈).
	  - 실패해도 참가 보상. 실패하면 그 정거장 시세가 잠시 -10%.
	약탈(폴리싱 2단계, 악용·박탈감 방지 규칙):
	  - 드론 가까이(PLUNDER_RANGE) 있으면 PLUNDER_TICK 마다 가장 싼 광석 1개를 "슬쩍"한다. 크레딧·교역품·계약 화물은 안 가져감.
	  - 한 습격에서 한 사람이 잃는 양은 PLUNDER_MAX_UNITS 개, 화물 광석의 PLUNDER_MAX_FRACTION, 값 PLUNDER_MAX_VALUE 중 작은 것까지.
	    광석이 PLUNDER_MIN_ORE 개 미만이면 가져가지 않는다.
	  - 습격을 막으면(성공) 빼앗긴 광석을 모두 돌려준다(화물칸이 차 있으면 기본가 크레딧으로).
	  - 신규 유저 보호: 튜토리얼 중이거나 보호 시간(ProfileTemplate.NEW_PLAYER_PROTECTION, 플레이 시간)이 남으면 약탈 없음.
	  - 안전 구역: 초록 성계 전체, 노랑 성계의 정거장 반경 SAFE_RADIUS 안, 워프 충전 중.
	보상 악용 방지: 기여가 MIN_CONTRIBUTION 미만이면 참가 보상 없음(잠깐 쏘고 빠지기·다중 계정 방지),
	하루 보상 습격 수 REWARDS_PER_DAY 까지(그 뒤에도 참여·되찾기는 됨).
	연출 수위: 드론은 폭발하지 않고 "도망가요"(콘텐츠 성숙도 최소~약함 목표).
]]

local Progression = require(script.Parent.Progression)

return table.freeze({
	FIRST_DELAY = 300,
	INTERVAL = 600,
	DURATION = 150,
	PIRATES = 4,
	HP_PER_PIRATE = Progression.RAID_HP_PER_PIRATE,
	HP_PER_PLAYER = Progression.RAID_HP_PER_PLAYER, -- 그 성계에 있는 플레이어 1명당 드론 체력 추가
	DAMAGE_PER_POWER = 6,
	POOL = Progression.RAID_POOL,
	PARTICIPATION = Progression.RAID_PARTICIPATION,
	ORBIT_RADIUS = 55,
	ORBIT_SPEED = 0.35, -- 라디안/초
	SYSTEMS = table.freeze({ "sunset", "abyss" }),
	WIN_MARKET_MULTIPLIER = 1.15,
	WIN_MARKET_SECONDS = 600,
	LOSE_MARKET_MULTIPLIER = 0.9,
	LOSE_MARKET_SECONDS = 300,
	COLOR = table.freeze({ 230, 70, 90 }),
	-- 약탈·보호(예시 데이터)
	PLUNDER_RANGE = 40,
	PLUNDER_TICK = 6,
	PLUNDER_MAX_UNITS = 5,
	PLUNDER_MAX_FRACTION = 0.2,
	PLUNDER_MAX_VALUE = 400,
	PLUNDER_MIN_ORE = 5,
	SAFE_RADIUS = 140,
	-- 보상 악용 방지
	MIN_CONTRIBUTION = 10,
	REWARDS_PER_DAY = 8,
})
