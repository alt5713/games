--!strict
--[[
	플레이어 프로필(DataStore 에 저장되는 값). 버전이 바뀌면 ProfileMigrations 에 단계를 추가한다.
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

export type Profile = {
	version: number,
	createdAt: number,
	levels: { [string]: LevelRecord },
	hints: { day: number, freeUsed: number, tokens: number, used: number },
	skipTokens: number,
	daily: { lastDay: number, streak: number, best: number, clears: number },
	weekly: { week: number, bestTime: number },
	versus: { played: number, wins: number },
	sandbox: { builds: { [string]: Build }, published: string },
	likes: { received: number, day: number, given: { number } },
	skin: string,
	tutorialDone: boolean,
	receipts: { string },
}

local ProfileTemplate = {}

ProfileTemplate.VERSION = 1

function ProfileTemplate.new(): Profile
	return {
		version = ProfileTemplate.VERSION,
		createdAt = 0,
		levels = {},
		hints = { day = -1, freeUsed = 0, tokens = 0, used = 0 },
		skipTokens = 0,
		daily = { lastDay = -1, streak = 0, best = 0, clears = 0 },
		weekly = { week = -1, bestTime = 0 },
		versus = { played = 0, wins = 0 },
		sandbox = { builds = {}, published = "" },
		likes = { received = 0, day = -1, given = {} },
		skin = "basic",
		tutorialDone = false,
		receipts = {},
	}
end

return ProfileTemplate
