--!nonstrict
--[[
	밸런스 시뮬레이션 보고서:  lune run tests/balance.luau [runs]
	README 의 밸런스 표(예고·회피 창, 스태미나, 물약, 불씨, 보스 승률, 첫 10분 진행 곡선)를 마크다운으로 출력한다.
	같은 표의 목표치는 tests/balance.spec.luau 가 검사한다(여기는 보고서만).
]]

local process = require("@lune/process")
local VirtualGame = require("./lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json", {})
local Tests = game:GetService("ServerStorage").Tests
local Report = virtualRequire(Tests.sim.Report)
local runs = tonumber(process.args[1]) or 60
print(Report.markdown(runs))
