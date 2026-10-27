--!strict
--[[
	전투·진행 수치. 모든 숫자는 플레이 테스트 전 예시 데이터다.
	시간 단위는 초, 거리 단위는 스터드.
]]

return table.freeze({
	-- 저장
	AUTOSAVE_SECONDS = 90,

	-- 플레이어 기본 능력치
	BASE_HP = 120,
	HP_PER_LEVEL = 6,
	BASE_STAMINA = 100,
	STAMINA_PER_LEVEL = 3,
	MAX_LEVEL = 10,
	LEVEL_COST_BASE = 60,
	LEVEL_COST_STEP = 30,

	-- 스태미나
	STAMINA_REGEN = 38, -- 초당
	STAMINA_REGEN_DELAY = 0.6, -- 마지막 소모 뒤 회복 시작까지
	STAMINA_GUARD_REGEN_SCALE = 0.4, -- 가드 중 회복 비율

	-- 구르기(무적 프레임)
	ROLL_COST = 20,
	ROLL_DURATION = 0.6,
	ROLL_IFRAME_START = 0.04,
	ROLL_IFRAME_END = 0.42,
	ROLL_SPEED = 34, -- 클라이언트 이동 속도(서버 이동 검사 허용치에도 쓰임)

	-- 가드
	GUARD_DAMAGE_TAKEN = 0.2, -- 막으면 받는 비율
	GUARD_STAMINA_PER_DAMAGE = 1.1,
	GUARD_BREAK_STAGGER = 1.1,
	GUARD_WALK_SPEED = 8,

	-- 패리(쳐내기)
	PARRY_COST = 10,
	PARRY_WINDOW_START = 0.03,
	PARRY_WINDOW_END = 0.24,
	PARRY_DURATION = 0.55, -- 실패하면 이 시간 동안 무방비
	RIPOSTE_WINDOW = 2.0, -- 쳐내기 성공 뒤 치명타 가능 시간
	RIPOSTE_MULTIPLIER = 2.5,

	-- 네트워크 지연 보정: 맞는 판정은 이만큼 늦게 확정하고, 그사이 누른 구르기·패리도 인정한다.
	LATENCY_GRACE = 0.1,

	-- 물약
	FLASK_MAX = 4,
	FLASK_HEAL_RATIO = 0.45,
	FLASK_DRINK_TIME = 1.0,
	FLASK_HEAL_AT = 0.6, -- 마시기 시작 후 회복이 들어가는 순간

	-- 경직
	PLAYER_POISE = 20,
	PLAYER_STAGGER = 0.45,

	-- 이동·검사
	WALK_SPEED = 16,
	MAX_MOVE_SPEED = 48, -- 이보다 빠르면 의심(구르기 포함 허용치)
	MOVE_STRIKES = 6, -- 연속 의심 횟수가 이만큼이면 되돌림
	ATTACK_RANGE_TOLERANCE = 1.5,
	ATTACK_HEIGHT_TOLERANCE = 7,

	-- 전투 상태(등불 휴식 금지 등)
	COMBAT_TAG_SECONDS = 6,

	-- 사망·부활
	RESPAWN_DELAY = 3.5,
	SHADOW_PICKUP_RADIUS = 6,
	SHADOW_RETURN_SECONDS = 24 * 3600, -- 불씨 그림자가 자동으로 맡긴 불씨로 돌아가는 시간
	EMBER_CAP = 999999,

	-- 협동
	MAX_HELPERS = 2,
	BOSS_HP_PER_HELPER = 0.6, -- 도우미 1명당 보스 체력 +60%
	HELPER_REWARD_SCALE = 0.5,

	-- 일일 타임어택
	LEADERBOARD_SIZE = 10,
	LEADERBOARD_REFRESH = 120,
	MIN_RUN_SECONDS_FLOOR = 15,
})
