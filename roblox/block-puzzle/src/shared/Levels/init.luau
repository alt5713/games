--!strict
--[[
	레벨 목록. 각 파일(Tutorial / Rotation / Trap)의 데이터를 순서대로 이어 붙여 번호를 매긴다.

	레벨 데이터 형식
	  id      : 저장 키(바꾸지 말 것 — 진행도가 이 키로 저장됨)
	  name    : 화면 이름
	  layers  : 목표 실루엣 글자 그림(Puzzle/Shape.luau 참고)
	  pieces  : 지급 조각 { [조각 키] = 개수 }
	  stars   : 별점 기준 { pieces = 3별 조각 수(= 솔버 최소), moves = 이동 수 기준, time = 초 }
	  tip     : 처음 열 때 보여 줄 한 줄 안내(선택)

	난이도 곡선(테스트로 검사)
	  1~10  튜토리얼: 회전 없이 풀린다
	  11~20 회전 필수: 회전 없이는 풀 수 없다
	  21~33 함정 조각: 필요 없는 조각이 섞여 있다(지급 칸 수 > 실루엣 칸 수)
	  34~   마스터: 회전 필수 + 함정 조각, 난이도 점수(Levels/Difficulty)가 가장 높다
]]

local Shape = require(script.Parent.Puzzle.Shape)

export type Stars = { pieces: number, moves: number, time: number }

export type Level = {
	id: string,
	number: number,
	name: string,
	stage: string,
	layers: { { string } },
	pieces: { [string]: number },
	stars: Stars,
	tip: string?,
}

local Levels = {}

local list: { Level } = {}
local byId: { [string]: Level } = {}

for _, part in
	{ require(script.Tutorial), require(script.Rotation), require(script.Trap), require(script.Master) }
do
	for _, raw in part.levels do
		local level = table.clone(raw) :: any
		level.stage = part.stage
		level.number = #list + 1
		table.insert(list, level)
		assert(byId[level.id] == nil, "duplicate level id " .. level.id)
		byId[level.id] = level
	end
end

Levels.list = list
Levels.byId = byId
Levels.count = #list

Levels.STAGES = table.freeze({
	tutorial = { first = 1, last = 10, name = "기초 공방" },
	rotation = { first = 11, last = 20, name = "빙글빙글 공방" },
	trap = { first = 21, last = 33, name = "꾀돌이 공방" },
	master = { first = 34, last = #list, name = "마스터 공방" },
})

for _, level in list do
	local stage = Levels.STAGES[level.stage]
	assert(stage and level.number >= stage.first and level.number <= stage.last, "stage range " .. level.id)
end

local targetCache: { [string]: Shape.Target } = {}

function Levels.target(level: Level): Shape.Target
	local cached = targetCache[level.id]
	if cached == nil then
		cached = Shape.parse(level.layers)
		targetCache[level.id] = cached
	end
	return cached
end

function Levels.byNumber(number: number): Level?
	return list[number]
end

return Levels
