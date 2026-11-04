--!strict
--[[
	저장 프로필 형태(버전 2). 슬롯(캐릭터)마다 진행이 따로 있고, 꾸미기·기록·영수증은 계정 공용이다.
	추가 저장 슬롯 게임 패스가 있으면 슬롯을 3개까지 쓴다.
	버전 기록(이전 방법은 ProfileMigrations.steps):
	  v1 프로토타입: 슬롯.lanternLit(등불 하나)
	  v2 폴리싱    : 슬롯.litLanterns·lastLantern(등불 여러 개 + 재접속 시 마지막 등불), playSeconds, pvp
	  v3 콘텐츠    : 슬롯.midbossCleared·midbossKills(등나무 회랑 중간 보스)
	  v4 리텐션    : tutorial(3단계), daily(등불 출석), funnel(분석 퍼널 기록), friendBonus
	  v5 품질      : quests(일일 퀘스트 3개: 날짜·진행·받음, 세 개 다 받은 보너스)
]]

export type Shadow = {
	amount: number,
	x: number,
	y: number,
	z: number,
	droppedAt: number, -- os.time()
}

export type Slot = {
	level: number,
	embers: number, -- 들고 다니는 불씨(쓰러지면 떨어뜨림)
	banked: number, -- 등불에 맡긴 불씨(안 잃음)
	shadow: Shadow?, -- 떨어뜨린 불씨 그림자
	bossCleared: boolean,
	bossKills: number,
	midbossCleared: boolean, -- 풍향계 기사 첫 처치(보너스는 한 번만)
	midbossKills: number,
	deaths: number,
	shortcutOpened: boolean,
	litLanterns: { [string]: boolean }, -- 한 번이라도 켠 등불
	lastLantern: string, -- 마지막으로 쉰 등불(쓰러짐·재접속 시 여기서 깨어남)
	createdAt: number,
}

export type Pvp = {
	enabled: boolean, -- 결투 신청 받기(기본 꺼짐)
	wins: number,
	losses: number,
}

export type Profile = {
	version: number,
	createdAt: number,
	activeSlot: number,
	slots: { Slot },
	cosmetics: {
		owned: { [string]: boolean },
		weapon: string,
		lantern: string,
		cloak: string,
	},
	records: {
		bestTenths: number, -- 개인 최고 타임어택(0.1초 단위, 0 = 없음)
		dailyDay: number,
		dailyBestTenths: number,
	},
	receipts: { string },
	playSeconds: number, -- 누적 플레이 시간(신규 유저 보호 판단)
	pvp: Pvp,
	tutorial: { step: number, done: boolean, lights: number, rolls: number },
	daily: { lastDay: number, stamps: number },
	funnel: { reached: { [string]: boolean }, logged: { [string]: boolean } },
	friendBonus: boolean, -- 친구와 함께 놀아 우정 외형을 받았는지
	quests: Quests, -- (v5) 일일 퀘스트 3개
}

export type Quest = { key: string, progress: number, claimed: boolean }
export type Quests = { day: number, list: { Quest }, bonusClaimed: boolean }

local ProfileTemplate = {}

ProfileTemplate.VERSION = 5

function ProfileTemplate.newSlot(): Slot
	return {
		level = 1,
		embers = 0,
		banked = 0,
		shadow = nil,
		bossCleared = false,
		bossKills = 0,
		midbossCleared = false,
		midbossKills = 0,
		deaths = 0,
		shortcutOpened = false,
		litLanterns = {},
		lastLantern = "gate_lantern",
		createdAt = 0,
	}
end

function ProfileTemplate.new(): Profile
	return {
		version = ProfileTemplate.VERSION,
		createdAt = 0,
		activeSlot = 1,
		slots = { ProfileTemplate.newSlot() },
		cosmetics = {
			owned = {},
			weapon = "default",
			lantern = "default",
			cloak = "default",
		},
		records = {
			bestTenths = 0,
			dailyDay = -1,
			dailyBestTenths = 0,
		},
		receipts = {},
		playSeconds = 0,
		pvp = { enabled = false, wins = 0, losses = 0 },
		tutorial = { step = 1, done = false, lights = 0, rolls = 0 },
		daily = { lastDay = -1, stamps = 0 },
		funnel = { reached = {}, logged = {} },
		friendBonus = false,
		quests = { day = -1, list = {}, bonusClaimed = false },
	}
end

return ProfileTemplate
