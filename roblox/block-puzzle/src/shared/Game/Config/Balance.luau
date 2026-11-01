--!strict
--[[
	진행 밸런스 한곳 모음 — 비용(무엇을 쓰나)·수입(무엇을 얻나)·난이도 곡선·첫 세션 페이싱.
	모든 수치는 예시 데이터(플레이테스트 후 조정). tests/balance.spec.luau 가 규칙을 검사한다.
	다른 모듈(Tuning·Difficulty·Pacing·DailyQuests·LoginRewards)은 여기 값을 읽는다.

	원칙: 힌트·스킵은 **게임 안에서 얻는 재화**(무료 충전·보상 토큰)로 쓴다. 결제 상품은 같은 효과의 편의일 뿐이고
	      (Config/Monetization), 결제 없이도 첫 30분을 막힘 없이 갈 수 있어야 한다(balance.spec).
]]

local Balance = {}

-- ── 수입(무료로 얻는 것) ──────────────────────────────────
Balance.INCOME = table.freeze({
	FREE_HINTS_PER_DAY = 3, -- UTC 자정 충전
	DAILY_PUZZLE_HINTS = 1, -- 오늘의 퍼즐 하루 첫 완성
	TUTORIAL_HINTS = 1, -- 튜토리얼 3단계 완료
	FREE_SKIPS_PER_DAY = 1, -- 무료 건너뛰기(아래 FREE_SKIP_MIN_SECONDS 이상 그 판을 붙잡고 있었을 때만)
})

-- ── 비용(쓰는 것) ─────────────────────────────────────────
Balance.COST = table.freeze({
	HINT = 1, -- 힌트 1번 = 무료 힌트 1개 또는 힌트 토큰 1개
	SKIP = 1, -- 건너뛰기 1번 = 무료 스킵 1개 또는 스킵 토큰 1개
	FREE_SKIP_MIN_SECONDS = 120, -- 무료 스킵은 그 판을 이만큼 해 본 뒤에만(바로 넘기기 방지)
	HINT_STAR_CAP = 2, -- 힌트를 쓴 판의 별 상한(Puzzle/Stars 와 같아야 함)
})

-- ── 난이도 곡선(Levels/Difficulty 점수 기준) ────────────────
Balance.DIFFICULTY = table.freeze({
	TUTORIAL_MAX = 30, -- 1~10번 점수 상한
	FIRST_TEN_MINUTES = 600, -- 1~10번 기준 시간 합(초)
	MAX_JUMP = 20, -- 앞 판보다 이만큼 넘게 어려워지지 않음
	STAGE_JUMP = 24, -- 단계가 바뀌는 첫 판만 허용
	EARLY_MAX_JUMP = 14, -- 첫 30분(초보 시간 기준) 안에서는 더 엄격하게
})

-- ── 첫 세션 페이싱(Game/Pacing 의 초보 모델) ───────────────
Balance.PACING = table.freeze({
	NOVICE_FACTOR = 1.6, -- 초보(초등학생 첫 플레이)는 3별 기준 시간의 1.6배 걸린다고 본다
	HARD_STEP_FACTOR = 1.5, -- 가장 어려운 한 수는 평균 한 수의 1.5배
	STALL_SECONDS = 90, -- 목표: 이보다 오래 아무 진전 없는 순간이 없어야 한다
	HINT_NUDGE_SECONDS = 45, -- 진전 없이 이만큼 지나면 힌트 버튼이 깜빡인다
	HINT_FOLLOW_SECONDS = 15, -- 힌트를 보고 그 조각을 놓기까지
	SKIP_NUDGE_SECONDS = 150, -- 힌트가 없고 이만큼 막히면 (무료) 건너뛰기를 깜빡인다
	GUIDED_LEVELS = 2, -- 1~2번은 온보딩 화살표가 매 단계를 안내(막힘 없음으로 본다)
	GUIDE_SECONDS = 20, -- 온보딩 안내가 있을 때 한 수에 걸리는 시간
	FIRST_SESSION_SHORT = 15 * 60,
	FIRST_SESSION_LONG = 30 * 60,
	MIN_LEVELS_IN_15_MIN = 8, -- 첫 15분에 이만큼은 깨야 "진행되는 느낌"
	MIN_LEVELS_IN_30_MIN = 14,
})

-- ── 리텐션 보상(전부 게임 안 재화·외형, 결제 없음) ─────────────
Balance.QUESTS = table.freeze({
	PER_DAY = 3,
	REWARD_HINTS = 1, -- 퀘스트 하나 완료 보상(힌트 토큰)
})

-- 출석 달력 7칸. "연속"이 아니라 **받은 날 수**로 칸이 넘어간다(하루 빠져도 잃는 것 없음 — 아이에게 벌 주지 않기).
export type CalendarReward = { hints: number?, skips: number?, unlock: string? }

local calendar: { CalendarReward } = {
	{ hints = 1 },
	{ hints = 1 },
	{ skips = 1 },
	{ hints = 2 },
	{ hints = 1 },
	{ skips = 1 },
	{ hints = 2, unlock = "sunset" }, -- 7일째: 노을빛 스킨(외형)
}
Balance.LOGIN_CALENDAR = table.freeze(calendar)

Balance.RETENTION = table.freeze({
	RETURN_NOTICE_DAYS = 3, -- 이만큼 안 왔다 오면 "다시 왔어요" 안내 창
})

return table.freeze(Balance)
