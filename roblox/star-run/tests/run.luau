local process = require("@lune/process")
local StageData = require("../src/shared/StageData")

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
local top = data.checkpoints[StageData.STAGE_COUNT]
print(string.format("  info 발판 %d개, 마지막 체크포인트 높이 %.0f, 위치 (%.0f, %.0f)", #data.platforms, top.y, top.x, top.z))

if failures > 0 then
	print(failures .. "개 실패")
	process.exit(1)
end
print("모두 통과")
