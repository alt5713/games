--!strict
--[[
	플레이어 프로필(DataStore 에 저장되는 값). 버전이 바뀌면 ProfileMigrations 에 단계를 추가한다.
	  v1: 첫 버전
	  v2: tutorialDone(불리언) → tutorial{ step, done }, 진행 중인 판 resume, 세션 지표 stats, 친구 초대 invite
	  v3: 무료 스킵 skips, 일일 퀘스트 quests, 출석 달력 login, 무료 외형 unlocks (품질 개선 Phase 4~6)
]]

export type LevelRecord = {
	stars: number,
	bestTime: number,
	bestMoves: number,
	bestPieces: number,
	clears: number,
	skipped: boolean,
}

export type BuildItem = { piece: string, rot: number, x: number, y: number, z: number }
export type Build = { name: string, items: { BuildItem }, updatedAt: number }

-- 접속이 끊긴 판을 다시 열 때 쓰는 값(캠페인·오늘의 퍼즐만). levelId == "" 이면 없음.
export type Resume = {
	levelId: string,
	mode: string,
	day: number,
	items: { BuildItem },
	moves: number,
	elapsed: number,
	hintsUsed: number,
	savedAt: number,
}

export type Stats = {
	sessions: number,
	playSeconds: number,
	firstDay: number,
	lastDay: number,
	daysPlayed: number,
	todayDay: number,
	todaySeconds: number,
	tenMinuteDays: number,
	onboarding: number, -- 기록한 온보딩 퍼널 단계 비트마스크(단계 n = 2^(n-1)). 순서가 섞여도 단계마다 1번
}

-- 친구 초대 보너스(외형만): rewarded = 우정 스킨 열림
export type Invite = { rewarded: boolean, referrals: number, referredBy: number, friends: { number } }

export type Profile = {
	version: number,
	createdAt: number,
	levels: { [string]: LevelRecord },
	hints: { day: number, freeUsed: number, tokens: number, used: number },
	skipTokens: number,
	skips: { day: number, freeUsed: number }, -- 무료 건너뛰기(하루 Balance.INCOME.FREE_SKIPS_PER_DAY 개)
	daily: { lastDay: number, streak: number, best: number, clears: number },
	weekly: { week: number, bestTime: number },
	versus: { played: number, wins: number },
	sandbox: { builds: { [string]: Build }, published: string },
	likes: { received: number, day: number, given: { number } },
	skin: string,
	tutorial: { step: number, done: boolean },
	resume: Resume,
	stats: Stats,
	invite: Invite,
	quests: { day: number, keys: { string }, progress: { number }, claimed: { boolean } }, -- 일일 퀘스트 3개
	login: { lastDay: number, days: number }, -- 출석 달력(받은 날 수)
	unlocks: { [string]: boolean }, -- 무료로 연 외형(출석 7일째 스킨 등)
	receipts: { string },
}

local ProfileTemplate = {}

ProfileTemplate.VERSION = 3

function ProfileTemplate.emptyResume(): Resume
	return {
		levelId = "",
		mode = "",
		day = -1,
		items = {},
		moves = 0,
		elapsed = 0,
		hintsUsed = 0,
		savedAt = 0,
	}
end

function ProfileTemplate.new(): Profile
	return {
		version = ProfileTemplate.VERSION,
		createdAt = 0,
		levels = {},
		hints = { day = -1, freeUsed = 0, tokens = 0, used = 0 },
		skipTokens = 0,
		skips = { day = -1, freeUsed = 0 },
		daily = { lastDay = -1, streak = 0, best = 0, clears = 0 },
		weekly = { week = -1, bestTime = 0 },
		versus = { played = 0, wins = 0 },
		sandbox = { builds = {}, published = "" },
		likes = { received = 0, day = -1, given = {} },
		skin = "basic",
		tutorial = { step = 0, done = false },
		resume = ProfileTemplate.emptyResume(),
		stats = {
			sessions = 0,
			playSeconds = 0,
			firstDay = -1,
			lastDay = -1,
			daysPlayed = 0,
			todayDay = -1,
			todaySeconds = 0,
			tenMinuteDays = 0,
			onboarding = 0,
		},
		invite = { rewarded = false, referrals = 0, referredBy = 0, friends = {} },
		quests = { day = -1, keys = {}, progress = {}, claimed = {} },
		login = { lastDay = -1, days = 0 },
		unlocks = {},
		receipts = {},
	}
end

return ProfileTemplate
