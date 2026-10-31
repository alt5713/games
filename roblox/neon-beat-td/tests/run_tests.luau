--!strict
-- 헤드리스 테스트 진입점: `lune run tests/run_tests.luau [필터]`
-- 프로젝트 루트(roblox/neon-beat-td)에서 실행한다.
-- 실제 TestEZ(tests/vendor/TestEZ, roblox/testez v0.4.1)의 TestPlanner/TestRunner 로 스펙을 실행한다.
-- `--lite` 를 주면 예전 경량 러너(tests/lib/TestEZLite)로 실행한다.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Loader = require("./lib/Loader")

local Mocks = {
	Signal = require("./mocks/Signal"),
	Players = require("./mocks/Players"),
	DataStoreService = require("./mocks/DataStoreService"),
	MarketplaceService = require("./mocks/MarketplaceService"),
	Clock = require("./mocks/Clock"),
}

local SPEC_DIR = "tests/specs"
local TESTEZ_DIR = "tests/vendor/TestEZ"

local useLite = false
local filter: string? = nil
for _, arg in process.args do
	if arg == "--lite" then
		useLite = true
	else
		filter = arg
	end
end

-- 스펙이 공통으로 쓰는 전역(Loader/Mocks/Roblox 데이터 타입)
local function baseEnv(): { [string]: any }
	return {
		Loader = Loader,
		Mocks = Mocks,
		Bench = require("./bench/LoadBench"),
		ServerHarness = require("./lib/ServerHarness"),
		ClientHarness = require("./lib/ClientHarness"),
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		Instance = roblox.Instance,
	}
end

local files = fs.readDir(SPEC_DIR)
table.sort(files)
local specFiles = {}
for _, file in files do
	if not string.match(file, "%.spec%.luau$") then
		continue
	end
	if filter and not string.find(string.lower(file), string.lower(filter), 1, true) then
		continue
	end
	table.insert(specFiles, file)
end

-- TestEZ 소스는 `require(script.Parent.X)` 를 쓰므로 작은 가짜 Instance 트리로 감싼다.
local function loadTestEZ(): { [string]: any }
	local cache: { [string]: any } = {}
	local nodes: { [string]: any } = {}
	local root = { Name = "TestEZ" }
	-- Lune 의 fs 는 yield 하므로 __index 안에서 쓸 수 없다: 파일 목록을 미리 읽어 둔다.
	local available: { [string]: boolean } = {}
	for _, entry in fs.readDir(TESTEZ_DIR) do
		local name = string.match(entry, "^(.+)%.lua$")
		if name then
			available[name] = true
		end
	end
	local requireModule: (node: any) -> any
	local function nodeFor(name: string): any
		if nodes[name] then
			return nodes[name]
		end
		local node = setmetatable({ Name = name, Parent = root, __name = name }, {
			__index = function(_, key)
				error("TestEZ shim: unknown child " .. tostring(key))
			end,
		})
		nodes[name] = node
		return node
	end
	setmetatable(root, {
		__index = function(_, key)
			if available[key] then
				return nodeFor(key)
			end
			return nil
		end,
	})
	requireModule = function(node: any): any
		local name = rawget(node, "__name")
		if cache[name] ~= nil then
			return cache[name]
		end
		local path = TESTEZ_DIR .. "/" .. name .. ".lua"
		local chunk = luau.load(fs.readFile(path), {
			debugName = path,
			environment = {
				script = node,
				require = requireModule,
				tick = os.clock,
				warn = function(...)
					print("[warn]", ...)
				end,
			},
		})
		local result = chunk()
		cache[name] = result
		return result
	end
	return {
		TestPlanner = requireModule(nodeFor("TestPlanner")),
		TestRunner = requireModule(nodeFor("TestRunner")),
		TestEnum = requireModule(nodeFor("TestEnum")),
	}
end

-- 파일 읽기(Lune fs 는 yield 함)는 모두 실행 전에 끝낸다 → 실행 단계는 yield 없이 돌아야 한다
local sources: { [string]: string } = {}
for _, file in specFiles do
	sources[file] = fs.readFile(SPEC_DIR .. "/" .. file)
end

local function prepareTestEZ(): () -> (number, number, number, { string })
	local TestEZ = loadTestEZ()
	local modules = {}
	for _, file in specFiles do
		local path = SPEC_DIR .. "/" .. file
		local chunk = luau.load(sources[file], { debugName = path, environment = baseEnv() })
		local name = string.gsub(file, "%.spec%.luau$", "")
		table.insert(modules, {
			method = chunk(),
			path = { name },
			pathStringForSorting = name,
		})
	end
	local plan = TestEZ.TestPlanner.createPlan(modules, nil, {})
	return function()
		local results = TestEZ.TestRunner.runPlan(plan)

		local Status = TestEZ.TestEnum.TestStatus
		local SYMBOL = { [Status.Success] = "✓", [Status.Failure] = "✗", [Status.Skipped] = "-" }
		local function visit(node: any, depth: number)
			for _, child in node.children do
				print(
					string.rep("  ", depth) .. (SYMBOL[child.status] or "?") .. " " .. child.planNode.phrase
				)
				visit(child, depth + 1)
			end
		end
		visit(results, 0)

		local failures = {}
		for _, err in results.errors do
			table.insert(failures, tostring(err))
		end
		return results.successCount, results.failureCount, results.skippedCount, failures
	end
end

local function prepareLite(): () -> (number, number, number, { string })
	local TestEZLite = require("./lib/TestEZLite")
	local specs = {}
	for _, file in specFiles do
		local current: { [string]: any } = {}
		local specEnv = baseEnv()
		for _, name in
			{
				"describe",
				"it",
				"itSKIP",
				"itFOCUS",
				"beforeEach",
				"afterEach",
				"beforeAll",
				"afterAll",
				"expect",
			}
		do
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
				local chunk = luau.load(sources[file], { debugName = path, environment = specEnv })
				chunk()()
			end,
		})
	end
	return function()
		local result = TestEZLite.run(specs)
		return result.passed, result.failed, result.skipped, result.failures
	end
end

local startTime = os.clock()
local passed, failed, skipped, failures
-- 테스트가 실수로 메인 스레드를 yield 하면 Lune 은 남은 작업 없이 "성공(0)"으로 끝나 버린다.
-- 코루틴 안에서 실행해, 끝나지 않고 멈추면 실패로 처리한다.
local run = if useLite then prepareLite() else prepareTestEZ()
local runner = coroutine.create(function()
	passed, failed, skipped, failures = run()
end)
local okRun, runErr = coroutine.resume(runner)
if not okRun then
	print("test runner crashed: " .. tostring(runErr))
	process.exit(1)
end
if coroutine.status(runner) ~= "dead" then
	print(
		"test runner FAILED: a spec yielded the main test thread and never resumed (did a mock yield outside a coroutine?)"
	)
	process.exit(1)
end
local elapsed = os.clock() - startTime

print(string.rep("-", 60))
print(
	string.format(
		"%s: %d passed, %d failed, %d skipped (%d spec files, %.2fs)",
		if useLite then "TestEZLite" else "TestEZ 0.4.1",
		passed,
		failed,
		skipped,
		#specFiles,
		elapsed
	)
)
if failed > 0 or #failures > 0 then
	print("\nFailures:")
	for _, f in failures do
		print("  • " .. f)
	end
	process.exit(1)
end
