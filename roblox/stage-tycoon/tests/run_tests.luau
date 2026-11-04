--!nonstrict
--[[
	헤드리스 테스트 진입점:  lune run tests/run_tests.luau [이름패턴]

	test.project.json 을 가상 DataModel 로 마운트하고, vendored TestEZ 로
	ServerStorage.Tests.Specs 아래 *.spec 모듈을 실행한다.
	스펙·목에 들어 있는 프로필·가격·유저 id 는 모두 테스트용 예시 데이터다.
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local VirtualGame = require("./lib/VirtualGame")

local root = process.cwd
local startClock = os.clock()

local testServiceMock = {
	Error = function(_self, message)
		print(message)
	end,
	Message = function(_self, message)
		print(message)
	end,
}

local game, virtualRequire = VirtualGame.create(root, "test.project.json", {
	tick = function()
		return os.clock() - startClock
	end,
	-- 순수 계산 모듈이 쓰는 Roblox 데이터 타입(Lune 구현)
	Vector2 = roblox.Vector2,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
})
-- TestEZ TextReporter 가 쓰는 TestService 의 최소 대체
local testService = game:GetService("TestService")
rawset(testService, "Error", testServiceMock.Error)
rawset(testService, "Message", testServiceMock.Message)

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
