--!strict
-- 게임 전역 상수. 밸런스 수치는 모두 여기 또는 각 정의 모듈에 모은다.

local GameConfig = {}

GameConfig.MAX_PARTY_SIZE = 4
GameConfig.QUEUE_COUNTDOWN = 10 -- 초: 파티가 1명 이상이면 카운트다운 시작
GameConfig.SIM_TICK = 1 / 20 -- 서버 시뮬레이션 고정 스텝(초)
GameConfig.SNAPSHOT_RATE = 10 -- 클라이언트 스냅샷 전송 Hz
GameConfig.MAX_ENEMIES = 300 -- 안전 상한 (Phase 8 부하 테스트 기준 200체)

export type ModeId = "normal" | "hard" | "endless"
export type MapId = "neon_avenue" | "subway_echo" | "rooftop_fest"

GameConfig.MODES = { "normal", "hard", "endless" } :: { ModeId }
GameConfig.MAPS = { "neon_avenue", "subway_echo", "rooftop_fest" } :: { MapId }

function GameConfig.isMode(v: any): boolean
	return type(v) == "string" and table.find(GameConfig.MODES, v :: any) ~= nil
end

function GameConfig.isMap(v: any): boolean
	return type(v) == "string" and table.find(GameConfig.MAPS, v :: any) ~= nil
end

return GameConfig
