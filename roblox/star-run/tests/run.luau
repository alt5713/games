local process = require("@lune/process")
local StageData = require("../src/shared/StageData")
local Decor = require("../src/shared/Decor")

local failures = 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		print("  ok   " .. name)
	else
		failures += 1
		print("  FAIL " .. name .. (if detail then (" — " .. detail) else ""))
	end
end

local data = StageData.build()
print("StageData")
check("스테이지 수 10", StageData.STAGE_COUNT == 10)
check("체크포인트 0~10 모두 존재", (function()
	for i = 0, StageData.STAGE_COUNT do
		if data.checkpoints[i] == nil then
			return false
		end
	end
	return true
end)())
local problems = StageData.validate(data)
check("코스 규칙(간격·높이·크기·겹침)", #problems == 0, table.concat(problems, "; "))
check("쉬움 기준 값 그대로(간격 4.5, 높이 2.5, 크기 5, 위아래 9)", StageData.MAX_GAP == 4.5
	and StageData.MAX_RISE == 2.5
	and StageData.MIN_SIZE == 5
	and StageData.CLEARANCE == 9)

-- 체크포인트 번호가 코스 순서대로 1..10 인지
do
	local seen = {}
	for _, p in data.platforms do
		if p.kind == "checkpoint" then
			table.insert(seen, p.index)
		end
	end
	local ok = #seen == StageData.STAGE_COUNT
	for i, index in seen do
		if index ~= i or data.checkpoints[i] == nil or data.checkpoints[i].index ~= i then
			ok = false
		end
	end
	check("체크포인트 번호 1..10 순서", ok, table.concat(seen, ","))
	local last = data.platforms[#data.platforms]
	check("마지막 발판이 체크포인트 10(정상)", last.kind == "checkpoint" and last.index == StageData.STAGE_COUNT)
	local rising = true
	for i = 1, StageData.STAGE_COUNT do
		if data.checkpoints[i].y <= data.checkpoints[i - 1].y then
			rising = false
		end
	end
	check("체크포인트가 갈수록 높아짐", rising)
end

-- 이동 속도·점프력이 프로젝트 파일에 그대로인지
do
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local props = project.tree.StarterPlayer["$properties"]
	check("이동 속도 18 · 점프력 55", props.CharacterWalkSpeed == 18 and props.CharacterJumpPower == 55
		and props.CharacterUseJumpPower == true)
end

print("Decor")
local decor = Decor.build(data)
local parts = decor.parts
check("꾸밈 파트 수가 모바일에 무리 없음(≤ 260)", #parts <= 260, tostring(#parts))
print(string.format("  info 꾸밈 파트 %d개", #parts))

do
	local bad = {}
	for _, p in parts do
		if p.collide == true then
			table.insert(bad, p.name)
		end
	end
	check("꾸밈 파트는 모두 충돌 끔", #bad == 0, table.concat(bad, ", "))
end

-- 꾸밈이 머리 위 공간·점프 통로를 침범하지 않는지
do
	local volumes = Decor.playVolumes(data, false)
	local plazaVolumes = Decor.playVolumes(data, true)
	local bad = {}
	for _, p in parts do
		local list = if p.role == "plaza" then volumes else plazaVolumes
		for _, v in list do
			if Decor.overlaps(p, v) then
				table.insert(bad, string.format("%s(%.0f,%.0f,%.0f)↔%s", p.name, p.cx, p.cy, p.cz, v.label))
				break
			end
		end
	end
	check("꾸밈이 머리 위 공간·점프 통로 밖", #bad == 0, table.concat(bad, "; "))
end

-- 광장 꾸밈이 출발 길·스폰을 막지 않는지
do
	local bad = {}
	for _, p in parts do
		if p.role == "plaza" and Decor.overlaps(p, decor.startLane) then
			table.insert(bad, p.name)
		end
	end
	check("광장 꾸밈이 출발 길 밖", #bad == 0, table.concat(bad, ", "))
end

-- 테두리: 윗면보다 낮게, 발판보다 살짝 넓게(밟는 높이가 바뀌지 않음)
do
	local bad = {}
	for _, p in parts do
		if p.role == "skirt" then
			local owner = data.platforms[p.owner]
			local top = p.cy + p.sy / 2
			if owner == nil or top > owner.y - 0.2 or p.sx < owner.size then
				table.insert(bad, tostring(p.owner))
			end
		end
	end
	check("테두리가 발판 윗면보다 아래", #bad == 0, table.concat(bad, ", "))
	local count = 0
	for _, p in parts do
		if p.role == "skirt" then
			count += 1
		end
	end
	check("발판마다 테두리 하나", count == #data.platforms, tostring(count))
end

-- 깃발: 체크포인트 1..9 마다 하나씩, 번호 순서
do
	local flags = {}
	for _, p in parts do
		if p.name == "Flag" then
			table.insert(flags, p.index)
		end
	end
	local ok = #flags == StageData.STAGE_COUNT - 1
	for i, index in flags do
		if index ~= i then
			ok = false
		end
	end
	check("깃발 1..9 순서", ok, table.concat(flags, ","))
end

local top = data.checkpoints[StageData.STAGE_COUNT]
print(string.format("  info 발판 %d개, 마지막 체크포인트 높이 %.0f, 위치 (%.0f, %.0f)", #data.platforms, top.y, top.x, top.z))

if failures > 0 then
	print(failures .. "개 실패")
	process.exit(1)
end
print("모두 통과")
