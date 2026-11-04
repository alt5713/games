--[[
	별길 달리기 1구역(별밭) 코스 데이터. 순수 계산만 한다(Roblox API 없음) → Lune 으로 테스트 가능.
	발판은 모두 땅과 평행한 정사각형이고, 코스는 동·북·서·남 순서로 꺾이며 위로 올라가는 네모 나선이다.
	"쉬움" 기준: 발판 사이 간격 ≤ MAX_GAP, 한 번에 올라가는 높이 ≤ MAX_RISE (점프력 55 기준 여유 있게).
]]

local StageData = {}

StageData.MAX_GAP = 4.5
StageData.MAX_RISE = 2.5
StageData.MIN_SIZE = 5
StageData.CLEARANCE = 9 -- 다른 구간 발판과 위아래로 이만큼은 떨어져야 한다(머리 부딪힘·겹침 방지)
StageData.PLAZA_SIZE = 60
StageData.CHECKPOINT_SIZE = 14
StageData.THICKNESS = 1

-- 걸음: { 간격, 옆으로 이동, 올라가는 높이, 발판 크기 }
local SPECS = {
	{ name = "첫걸음", steps = { { 2, 0, 0, 10 }, { 3, 0, 0, 10 }, { 3, 0, 0, 8 }, { 3, 0, 1, 8 } } },
	{ name = "한 칸씩", steps = { { 3, 0, 0, 8 }, { 3, 0, 0, 8 }, { 3, 0, 1, 8 }, { 3, 0, 0, 8 }, { 3, 0, 1, 8 } } },
	{ name = "지그재그", steps = { { 3, 0, 0, 8 }, { 3, 3, 0, 8 }, { 3, -3, 0, 8 }, { 3, 0, 1, 8 }, { 3, 0, 0, 8 } } },
	{ name = "계단", steps = { { 3, 0, 2, 8 }, { 3, 0, 2, 8 }, { 3, 0, 2, 8 }, { 3, 0, 2, 8 }, { 3, 0, 2, 8 } } },
	{
		name = "조금 멀리",
		steps = { { 3, 0, 0, 7 }, { 3, 0, 0, 7 }, { 4, 0, 0, 7 }, { 3, 0, 1, 7 }, { 4, 0, 0, 7 }, { 3, 0, 1, 7 } },
	},
	{
		name = "좁은 길",
		steps = { { 3, 0, 0, 5 }, { 3, 0, 0, 5 }, { 3, 0, 0, 5 }, { 3, 0, 1, 5 }, { 3, 0, 0, 5 }, { 3, 0, 0, 5 } },
	},
	{ name = "엇갈린 계단", steps = { { 3, 4, 1, 7 }, { 3, -4, 1, 7 }, { 3, 4, 1, 7 }, { 3, -4, 1, 7 }, { 3, 0, 1, 7 } } },
	{
		name = "점점 멀게",
		steps = { { 4, 0, 0, 6 }, { 4, 0, 1, 6 }, { 4, 0, 0, 6 }, { 4, 0, 1, 6 }, { 4, 0, 0, 6 }, { 4, 0, 1, 6 } },
	},
	{
		name = "구불구불",
		steps = {
			{ 3, 0, 0, 6 },
			{ 3, 5, 0, 6 },
			{ 3, 5, 1, 6 },
			{ 3, 0, 1, 6 },
			{ 3, -5, 0, 6 },
			{ 3, -5, 1, 6 },
			{ 3, 0, 1, 6 },
		},
	},
	{
		name = "별밭 마지막",
		steps = {
			{ 3, 0, 0, 8 },
			{ 3, 0, 1, 6 },
			{ 3, 0, 1, 6 },
			{ 4, 0, 1, 6 },
			{ 4, 0, 1, 6 },
			{ 3, 0, 1, 6 },
			{ 3, 0, 0, 8 },
		},
	},
}

StageData.STAGE_COUNT = #SPECS

local HEADINGS = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } -- 동, 북, 서, 남 (x, z)

function StageData.stageName(index: number): string
	local spec = SPECS[index]
	return if spec then spec.name else ""
end

--[[
	반환:
	  platforms: { {stage, kind="plaza"|"step"|"checkpoint", index?, x, y(윗면), z, size} ... } 코스 순서대로
	  checkpoints: [0..STAGE_COUNT] = 같은 형태(0 은 광장)
]]
function StageData.build()
	local platforms = {}
	local checkpoints = {}
	local plaza = { stage = 0, kind = "plaza", index = 0, x = 0, y = 0, z = 0, size = StageData.PLAZA_SIZE }
	table.insert(platforms, plaza)
	checkpoints[0] = plaza

	local cur = plaza
	for stageIndex, spec in ipairs(SPECS) do
		local heading = HEADINGS[(stageIndex - 1) % 4 + 1]
		local fx, fz = heading[1], heading[2]
		local rx, rz = -fz, fx
		local steps = table.clone(spec.steps)
		table.insert(steps, { 3, 0, spec.cpRise or 2, StageData.CHECKPOINT_SIZE, true })
		for _, step in ipairs(steps) do
			local gap, side, rise, size, isCheckpoint = step[1], step[2], step[3], step[4], step[5]
			local forward = cur.size / 2 + gap + size / 2
			local nextPlatform = {
				stage = stageIndex,
				kind = if isCheckpoint then "checkpoint" else "step",
				index = if isCheckpoint then stageIndex else nil,
				x = cur.x + fx * forward + rx * side,
				y = cur.y + rise,
				z = cur.z + fz * forward + rz * side,
				size = size,
			}
			table.insert(platforms, nextPlatform)
			if isCheckpoint then
				checkpoints[stageIndex] = nextPlatform
			end
			cur = nextPlatform
		end
	end
	return { platforms = platforms, checkpoints = checkpoints }
end

local function rectDistance(a, b): number
	local dx = math.max(0, math.abs(a.x - b.x) - (a.size + b.size) / 2)
	local dz = math.max(0, math.abs(a.z - b.z) - (a.size + b.size) / 2)
	return math.sqrt(dx * dx + dz * dz)
end

-- 문제 목록(문자열). 비어 있으면 통과.
function StageData.validate(data): { string }
	local problems = {}
	local list = data.platforms
	for i = 2, #list do
		local a, b = list[i - 1], list[i]
		local rise = b.y - a.y
		if rectDistance(a, b) > StageData.MAX_GAP + 1e-6 then
			table.insert(problems, string.format("발판 %d→%d 간격 %.2f 가 너무 큼", i - 1, i, rectDistance(a, b)))
		end
		if rise > StageData.MAX_RISE + 1e-6 then
			table.insert(problems, string.format("발판 %d→%d 높이 차 %.2f 가 너무 큼", i - 1, i, rise))
		end
		if rise < 0 then
			table.insert(problems, string.format("발판 %d→%d 내려가는 코스", i - 1, i))
		end
		if b.size < StageData.MIN_SIZE then
			table.insert(problems, string.format("발판 %d 크기 %d 가 너무 작음", i, b.size))
		end
	end
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			if rectDistance(a, b) == 0 and math.abs(a.y - b.y) < StageData.CLEARANCE then
				table.insert(problems, string.format("발판 %d 와 %d 가 위아래로 너무 가깝게 겹침", i, j))
			end
		end
	end
	return problems
end

return StageData
