--!strict
--[[
	게임 전체 조정값 (예시 데이터).
]]

return table.freeze({
	HOVER_HEIGHT = 7, -- 지면 위 비행 높이(평면 비행: 모바일 조작 단순화)
	SELL_RANGE = 34, -- 정거장 패드 중심에서 이 거리 안이면 판매 가능
	SUCTION_TICK = 0.15, -- 서버 흡입 판정 주기(초)
	SPAWN_TICK = 1.5,
	SPAWN_PER_TICK = 6,
	MOVEMENT_CHECK = 0.5,
	SYNC_THROTTLE = 0.25,
	AUTOSAVE_SECONDS = 90,
	LEADERBOARD_SECONDS = 120,
	LEADERBOARD_SIZE = 10,
	WARP_GRACE_SECONDS = 3,
	MAX_FLIGHT_RADIUS_PADDING = 40, -- 행성 반지름 밖으로 이만큼까지 날 수 있음
})
