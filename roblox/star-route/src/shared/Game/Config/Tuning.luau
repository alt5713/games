--!strict
--[[
	게임 전체 조정값 (예시 데이터).
	PROFILE_STORE / LEADERBOARD_*: 재사용하는 A 의 DataService·LeaderboardService 가 읽는다.
]]

return table.freeze({
	PROFILE_STORE = "StarRouteProfiles_v1",
	LEADERBOARD_STORE = "StarRouteTradeBoard_v1",
	LEADERBOARD_FIELD = "stats.tradeVolume", -- 총 거래액
	LEADERBOARD_SECONDS = 120,
	LEADERBOARD_SIZE = 10,
	AUTOSAVE_SECONDS = 90,
	SYNC_THROTTLE = 0.25,

	PLANE_HEIGHT = 10, -- 정거장 갑판 위 비행면 높이(수평 비행: 모바일 조작 단순화)
	SYSTEM_RADIUS = 720, -- 성계 중심에서 이 거리 밖으로 나가면 정거장으로 돌아옴
	DOCK_RANGE = 55, -- 정거장 중심에서 이 거리 안이면 정박(거래·계약·급유)
	LASER_RANGE = 70,
	LASER_COOLDOWN = 1.0, -- 과열 뒤 쉬는 시간
	LASER_TICK = 0.1,
	SCOOP_TICK = 0.15,
	NODE_TICK = 2,
	FRAGMENT_LIFETIME = 90,
	FRAGMENT_OWNER_SECONDS = 12, -- 깬 사람만 수거할 수 있는 시간(가로채기 방지)
	MARKET_TICK = 1,
	MOVEMENT_CHECK = 0.5,
	WARP_GRACE_SECONDS = 3,
	MAX_FRAGMENTS_PER_SYSTEM = 160,
})
