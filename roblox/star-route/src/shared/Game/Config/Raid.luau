--!strict
--[[
	NPC 해적 습격 이벤트 "꼬리별 해적 드론" (PvE, 예시 데이터).
	  - 서버 시작 FIRST_DELAY 뒤, 그다음 INTERVAL 마다 노랑 성계(노을·심연) 중 플레이어가 가장 많은
	    곳의 채굴 장소에 해적 드론 PIRATES 대가 나타나 맴돈다. 초록 성계(닻별)는 언제나 안전.
	  - 플레이어는 채굴 레이저를 드론에 대고 있으면 레이저 힘 × DAMAGE_PER_POWER(초당)만큼 "방해 전파"를 깎는다.
	  - DURATION 안에 모두 쫓아내면 기여 비율로 POOL 을 나누고, 그 성계 정거장 시세가 +15%(감사 할인 대신 웃돈).
	  - 실패해도 참가 보상. 실패하면 그 정거장 시세가 잠시 -10%. 플레이어는 아무것도 잃지 않는다.
	연출 수위: 드론은 폭발하지 않고 "도망가요"(콘텐츠 성숙도 최소~약함 목표).
]]

return table.freeze({
	FIRST_DELAY = 300,
	INTERVAL = 600,
	DURATION = 150,
	PIRATES = 4,
	HP_PER_PIRATE = 60,
	HP_PER_PLAYER = 30, -- 그 성계에 있는 플레이어 1명당 드론 체력 추가
	DAMAGE_PER_POWER = 6,
	POOL = 1800,
	PARTICIPATION = 150,
	ORBIT_RADIUS = 55,
	ORBIT_SPEED = 0.35, -- 라디안/초
	SYSTEMS = table.freeze({ "sunset", "abyss" }),
	WIN_MARKET_MULTIPLIER = 1.15,
	WIN_MARKET_SECONDS = 600,
	LOSE_MARKET_MULTIPLIER = 0.9,
	LOSE_MARKET_SECONDS = 300,
	COLOR = table.freeze({ 230, 70, 90 }),
})
