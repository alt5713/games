--!strict
-- 게임 모드 정의: 일반 / 하드 / 무한 (수치는 예시 데이터)

local Balance = require(script.Parent.Parent.Config.Balance)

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

-- 수치는 Config/Balance.MODES 에 모여 있다 (한곳에서 조정)
local ModeDefs: { [string]: ModeDef } = Balance.MODES :: any

return ModeDefs
