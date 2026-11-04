--!strict
--[[
	레벨 데이터 파일(Tutorial · Rotation · Trap · Master)이 공통으로 쓰는 타입.
	타입만 있는 모듈이라 순환 require 가 생기지 않는다(init 이 이 파일을 require 하지 않아도 됨).
]]

export type Stars = { pieces: number, moves: number, time: number }

export type RawLevel = {
	id: string,
	name: string,
	tip: string?,
	layers: { { string } },
	pieces: { [string]: number },
	stars: Stars,
}

export type Part = { stage: string, levels: { RawLevel } }

return {}
