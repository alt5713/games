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
	stats: { shows: number, draws: number, collects: number },
}

local Buildings = require(script.Parent.Parent.Config.Buildings)

local ProfileTemplate = {}

ProfileTemplate.VERSION = 1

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
		stats = { shows = 0, draws = 0, collects = 0 },
	}
end

return ProfileTemplate
