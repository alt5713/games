--!strict
--[[
	저장 프로필 형태(버전 1). 슬롯(캐릭터)마다 진행이 따로 있고, 꾸미기·기록·영수증은 계정 공용이다.
	추가 저장 슬롯 게임 패스가 있으면 슬롯을 3개까지 쓴다.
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
	deaths: number,
	shortcutOpened: boolean,
	lanternLit: boolean,
	createdAt: number,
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
}

local ProfileTemplate = {}

ProfileTemplate.VERSION = 1

function ProfileTemplate.newSlot(): Slot
	return {
		level = 1,
		embers = 0,
		banked = 0,
		shadow = nil,
		bossCleared = false,
		bossKills = 0,
		deaths = 0,
		shortcutOpened = false,
		lanternLit = false,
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
	}
end

return ProfileTemplate
