--!nonstrict
--[[
	헤드리스 테스트 진입점:  lune run tests/run_tests.luau [이름패턴]

	test.project.json 을 가상 DataModel 로 마운트하고(공통 엔진은 ../space-collector 경로를 그대로 참조),
	TestEZ 로 ServerStorage.Tests.Specs 아래 *.spec 모듈을 실행한다.
	가상 DataModel 도구(VirtualGame)·TestEZ·목(Mock)은 공통 엔진 폴더의 것을 재사용한다.
	스펙에 들어 있는 프로필·가격·유저 id 는 모두 테스트용 예시 데이터다.
]]

local process = require("@lune/process")
local VirtualGame = require("../../space-collector/tests/lib/VirtualGame")

local root = process.cwd
local startClock = os.clock()

local game, virtualRequire = VirtualGame.create(root, "test.project.json", {
	tick = function()
		return os.clock() - startClock
	end,
})
local testService = game:GetService("TestService")
rawset(testService, "Error", function(_self, message)
	print(message)
end)
rawset(testService, "Message", function(_self, message)
	print(message)
end)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local TestEZ = virtualRequire(ReplicatedStorage.TestEZ)

local pattern = process.args[1]
local results = TestEZ.TestBootstrap:run({ ServerStorage.Tests.Specs }, TestEZ.Reporters.TextReporter, {
	testNamePattern = pattern,
})

if results.failureCount > 0 or #results.errors > 0 then
	print(("\nFAILED: %d failure(s), %d error(s)"):format(results.failureCount, #results.errors))
	process.exit(1)
end
print(("\nOK: %d passed, %d skipped"):format(results.successCount, results.skippedCount))
process.exit(0)
