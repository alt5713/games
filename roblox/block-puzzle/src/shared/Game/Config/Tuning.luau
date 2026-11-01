--!strict
--[[
	게임 수치 — 모두 예시 데이터(플레이테스트 후 조정).
]]

-- 힌트·스킵 수입·비용은 Config/Balance 한곳에서 정한다(여기 이름은 예전 코드·테스트 호환용 별칭).
local Balance = require(script.Parent.Balance)

return table.freeze({
	CELL = 3, -- 칸 하나의 크기(Roblox 길이 단위)
	FREE_HINTS_PER_DAY = Balance.INCOME.FREE_HINTS_PER_DAY,
	DAILY_REWARD_HINTS = Balance.INCOME.DAILY_PUZZLE_HINTS, -- 오늘의 퍼즐 첫 완성 보상(무료 지급)
	TUTORIAL_REWARD_HINTS = Balance.INCOME.TUTORIAL_HINTS, -- 튜토리얼 3단계를 마치면 무료 지급
	FREE_SKIPS_PER_DAY = Balance.INCOME.FREE_SKIPS_PER_DAY,
	FREE_SKIP_MIN_SECONDS = Balance.COST.FREE_SKIP_MIN_SECONDS,
	PLAYTIME_TICK = 30, -- 플레이 시간 집계 간격(초)
	AUTOSAVE_SECONDS = 90,
	SYNC_THROTTLE = 0.2,

	SANDBOX_SIZE = table.freeze({ x = 8, y = 8, z = 8 }),
	SANDBOX_MAX_PIECES = 60,
	SANDBOX_BIG_SIZE = table.freeze({ x = 14, y = 12, z = 14 }),
	SANDBOX_BIG_MAX_PIECES = 200,
	SANDBOX_SLOTS = 3, -- 기본 저장 칸
	SANDBOX_MAX_SLOTS = 7, -- 기본 3 + 편의 패스 3 + Premium 1
	BUILD_NAME_MAX = 20,

	LIKES_PER_DAY = 20,

	VERSUS_COUNTDOWN = 3,
	VERSUS_TIME_LIMIT = 300,
	VERSUS_INVITE_SECONDS = 30,

	WEEKLY_LEADERBOARD_SIZE = 10,
	MIN_SECONDS_PER_PIECE = 0.6, -- 이보다 빠른 주간 기록은 순위에 넣지 않음(자동 입력 방지)
	REPORTS_TO_HIDE = 2, -- 한 서버에서 서로 다른 신고가 이만큼 모이면 그 서버에서 전시를 숨김
	LEADERBOARD_REFRESH = 60,

	PLOT_COUNT = 10,
	PLOT_SPACING = 70,
})
