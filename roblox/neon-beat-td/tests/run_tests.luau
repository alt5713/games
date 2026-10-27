--!strict
-- 헤드리스 테스트 진입점: `lune run tests/run_tests.luau [필터]`
-- 프로젝트 루트(roblox/neon-beat-td)에서 실행한다.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local TestEZLite = require("./lib/TestEZLite")
local Loader = require("./lib/Loader")

local Mocks = {
	Signal = require("./mocks/Signal"),
	Players = require("./mocks/Players"),
	DataStoreService = require("./mocks/DataStoreService"),
	MarketplaceService = require("./mocks/MarketplaceService"),
	Clock = require("./mocks/Clock"),
}

local SPEC_DIR = "tests/specs"
local filter = process.args[1]

local files = fs.readDir(SPEC_DIR)
table.sort(files)

local specs = {}
for _, file in files do
	if not string.match(file, "%.spec%.luau$") then
		continue
	end
	if filter and not string.find(string.lower(file), string.lower(filter), 1, true) then
		continue
	end
	local current: { [string]: any } = {}
	local specEnv: { [string]: any } = {
		Loader = Loader,
		Mocks = Mocks,
		Bench = require("./bench/LoadBench"),
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Instance = roblox.Instance,
	}
	for _, name in { "describe", "it", "itSKIP", "itFOCUS", "beforeEach", "afterEach", "beforeAll", "afterAll", "expect" } do
		specEnv[name] = function(...)
			return current[name](...)
		end
	end
	local path = SPEC_DIR .. "/" .. file
	table.insert(specs, {
		name = file,
		fn = function(env)
			for k, v in env do
				current[k] = v
			end
			local chunk = luau.load(fs.readFile(path), { debugName = path, environment = specEnv })
			local specFn = chunk()
			specFn()
		end,
	})
end

local startTime = os.clock()
local result = TestEZLite.run(specs)
local elapsed = os.clock() - startTime

print(string.rep("-", 60))
print(
	string.format(
		"%d passed, %d failed, %d skipped (%d spec files, %.2fs)",
		result.passed,
		result.failed,
		result.skipped,
		#specs,
		elapsed
	)
)
if result.failed > 0 then
	print("\nFailures:")
	for _, f in result.failures do
		print("  • " .. f)
	end
	process.exit(1)
end
