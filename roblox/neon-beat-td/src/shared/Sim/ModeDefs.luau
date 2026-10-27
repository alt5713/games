--!strict
-- 게임 모드 정의: 일반 / 하드 / 무한 (수치는 예시 데이터)

export type ModeDef = {
	id: string,
	totalWaves: number?, -- nil = 무한
	lives: number,
	startVolts: number,
	hpMult: number,
	speedMult: number,
	waveBonusMult: number,
	gemsPerWave: number,
	gemsOnWin: number,
}

local ModeDefs: { [string]: ModeDef } = {
	normal = {
		id = "normal",
		totalWaves = 20,
		lives = 100,
		startVolts = 600,
		hpMult = 1,
		speedMult = 1,
		waveBonusMult = 1,
		gemsPerWave = 2,
		gemsOnWin = 60,
	},
	hard = {
		id = "hard",
		totalWaves = 25,
		lives = 60,
		startVolts = 500,
		hpMult = 1.6,
		speedMult = 1.15,
		waveBonusMult = 0.9,
		gemsPerWave = 4,
		gemsOnWin = 150,
	},
	endless = {
		id = "endless",
		totalWaves = nil,
		lives = 100,
		startVolts = 600,
		hpMult = 1,
		speedMult = 1,
		waveBonusMult = 1,
		gemsPerWave = 3,
		gemsOnWin = 0,
	},
}

return ModeDefs
