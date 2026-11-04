--!nonstrict
--[[
	헤드리스 테스트 진입점:  lune run tests/run_tests.luau [이름패턴]

	test.project.json 을 가상 DataModel 로 마운트하고, vendored TestEZ 로
	ServerStorage.Tests 아래 *.spec 모듈(tests/*.spec.luau)을 실행한다.
	하나라도 실패하면 종료 코드 1.
]]

local process = require("@lune/process")
local VirtualGame = require("./lib/VirtualGame")

local startClock = os.clock()

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json", {
	-- 소스 파일을 직접 읽는 정적 검사 스펙용(예: ProcessReceipt 단일 지정)
	LUNE_FS = require("@lune/fs"),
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
local results = TestEZ.TestBootstrap:run({ ServerStorage.Tests }, TestEZ.Reporters.TextReporter, {
	testNamePattern = pattern,
})

if results.failureCount > 0 or #results.errors > 0 then
	print(("\nFAILED: %d failure(s), %d error(s)"):format(results.failureCount, #results.errors))
	process.exit(1)
end
print(
	("\nOK: %d passed, %d skipped (%.1fs)"):format(
		results.successCount,
		results.skippedCount,
		os.clock() - startClock
	)
)
process.exit(0)
