--!strict
--[[
	플레이어 데이터 기본값. 저장 스키마이므로 필드를 지우거나 의미를 바꿀 때는 VERSION 을 올리고
	Data/Migrations 에 변환을 추가한다.
]]

export type TraineeEntry = { level: number, copies: number }

export type Profile = {
	version: number,
	fans: number,
	pending: number,
	lifetimeFans: number,
	rebirths: number,
	owned: { [string]: boolean },
	construction: { id: string, finishAt: number }?,
	dropperTimers: { [string]: number },
	trainees: { [string]: TraineeEntry },
	lineup: { string },
	lastShowAt: number,
	daily: { lastClaimDay: number, streak: number },
	receipts: { string },
	lastSeen: number,
	stats: { shows: number, draws: number, collects: number, fireworks: number },
	-- v2
	firstJoinAt: number,
	tutorial: { step: number, done: boolean },
	playtime: { sessions: number, seconds: number, lastSessionDay: number, activeDays: number },
	cosmetics: { owned: { [string]: boolean }, equipped: string },
	referredBy: number,
	boostTokens: number,
	-- 품질 Phase 5 (v3): 일일 퀘스트
	quests: { day: number, list: { { id: string, progress: number, claimed: boolean } } },
	-- v3: 플레이어 설정(효과음·움직임 줄이기)
	settings: { sfx: boolean, reducedMotion: boolean },
}

local Buildings = require(script.Parent.Parent.Config.Buildings)

local ProfileTemplate = {}

-- v1: 최초 스키마
-- v2: 튜토리얼·첫 접속 시각·플레이 시간 지표·꾸미기·초대 (기존 진행 유저는 튜토리얼 완료로 이관)
-- v3: 일일 퀘스트·설정 필드, 3단계 건물 곡선 변경(중간에 새 건물 추가) → 소유 건물의 선행 조건을 채워 진행이 막히지 않게
ProfileTemplate.VERSION = 3

function ProfileTemplate.new(): Profile
	local owned = {}
	for _, id in Buildings.STARTER do
		owned[id] = true
	end
	return {
		version = ProfileTemplate.VERSION,
		fans = 0,
		pending = 0,
		lifetimeFans = 0,
		rebirths = 0,
		owned = owned,
		construction = nil,
		dropperTimers = {},
		trainees = {},
		lineup = {},
		lastShowAt = 0,
		daily = { lastClaimDay = -1, streak = 0 },
		receipts = {},
		lastSeen = 0,
		stats = { shows = 0, draws = 0, collects = 0, fireworks = 0 },
		firstJoinAt = 0,
		tutorial = { step = 0, done = false },
		playtime = { sessions = 0, seconds = 0, lastSessionDay = -1, activeDays = 0 },
		cosmetics = { owned = {}, equipped = "default" },
		referredBy = 0,
		boostTokens = 0,
		quests = { day = -1, list = {} },
		settings = { sfx = true, reducedMotion = false },
	}
end

return ProfileTemplate
