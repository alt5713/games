--!strict
-- TestEZ 호환 경량 러너 (Lune 헤드리스 실행용).
-- 스펙 파일은 TestEZ 와 동일하게 `return function() describe(...) end` 형태로 작성한다.
-- 지원: describe / it / itSKIP / itFOCUS(무시하고 실행) / beforeEach / afterEach / beforeAll / afterAll / expect
-- expect 체인: to, be, been, have, was, at, a/an(타입), never, equal, ok, near, throw

local TestEZLite = {}

type Block = {
	name: string,
	parent: Block?,
	children: { Block },
	tests: { { name: string, fn: () -> (), skip: boolean } },
	beforeEach: { () -> () },
	afterEach: { () -> () },
	beforeAll: { () -> () },
	afterAll: { () -> () },
}

local function newBlock(name: string, parent: Block?): Block
	return {
		name = name,
		parent = parent,
		children = {},
		tests = {},
		beforeEach = {},
		afterEach = {},
		beforeAll = {},
		afterAll = {},
	}
end

local function fmt(v: any): string
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function makeExpectation(value: any)
	local negated = false
	local expectation = {}

	local function assertCond(cond: boolean, msg: string, negMsg: string)
		if negated then
			cond = not cond
			msg = negMsg
		end
		if not cond then
			error(msg, 3)
		end
	end

	local methods = {}
	function methods.equal(expected: any)
		assertCond(
			value == expected,
			"Expected " .. fmt(expected) .. ", got " .. fmt(value),
			"Expected value not to equal " .. fmt(expected)
		)
		return expectation
	end
	function methods.ok()
		assertCond(
			value ~= nil and value ~= false,
			"Expected value to be ok, got " .. fmt(value),
			"Expected value not to be ok, got " .. fmt(value)
		)
		return expectation
	end
	function methods.near(expected: number, limit: number?)
		local eps = limit or 1e-7
		assertCond(
			type(value) == "number" and math.abs(value - expected) <= eps,
			"Expected " .. fmt(value) .. " to be near " .. fmt(expected) .. " (±" .. eps .. ")",
			"Expected " .. fmt(value) .. " not to be near " .. fmt(expected)
		)
		return expectation
	end
	function methods.a(typeName: string)
		assertCond(
			typeof(value) == typeName,
			"Expected type " .. typeName .. ", got " .. typeof(value),
			"Expected value not to be of type " .. typeName
		)
		return expectation
	end
	methods.an = methods.a
	function methods.throw(substring: string?)
		local ok, err = pcall(value)
		local matched = not ok
		if matched and substring then
			matched = string.find(tostring(err), substring, 1, true) ~= nil
		end
		assertCond(
			matched,
			"Expected function to throw"
				.. (substring and (" containing " .. fmt(substring)) or "")
				.. (ok and "" or (", got: " .. tostring(err))),
			"Expected function not to throw, got: " .. tostring(err)
		)
		return expectation
	end

	local noop = { to = true, be = true, been = true, have = true, was = true, at = true }
	setmetatable(expectation, {
		__index = function(self, key)
			if noop[key] then
				return self
			elseif key == "never" then
				negated = not negated
				return self
			end
			local m = methods[key]
			if m then
				return m
			end
			error("Unknown expectation: " .. tostring(key), 2)
		end,
	})
	return expectation
end

export type Result = { passed: number, failed: number, skipped: number, failures: { string } }

function TestEZLite.run(
	specs: { { name: string, fn: (env: { [string]: any }) -> () } },
	reporter: ((string) -> ())?
): Result
	local out = reporter or print
	local result: Result = { passed = 0, failed = 0, skipped = 0, failures = {} }

	for _, spec in specs do
		local root = newBlock(spec.name, nil)
		local current = root
		local env = {}
		env.describe = function(name: string, fn: () -> ())
			local block = newBlock(name, current)
			table.insert(current.children, block)
			local prev = current
			current = block
			fn()
			current = prev
		end
		env.it = function(name: string, fn: () -> ())
			table.insert(current.tests, { name = name, fn = fn, skip = false })
		end
		env.itFOCUS = env.it
		env.itSKIP = function(name: string, fn: () -> ())
			table.insert(current.tests, { name = name, fn = fn, skip = true })
		end
		env.beforeEach = function(fn)
			table.insert(current.beforeEach, fn)
		end
		env.afterEach = function(fn)
			table.insert(current.afterEach, fn)
		end
		env.beforeAll = function(fn)
			table.insert(current.beforeAll, fn)
		end
		env.afterAll = function(fn)
			table.insert(current.afterAll, fn)
		end
		env.expect = makeExpectation

		local okCollect, errCollect = pcall(spec.fn, env)
		if not okCollect then
			result.failed += 1
			table.insert(result.failures, spec.name .. " (load): " .. tostring(errCollect))
			out("  ✗ " .. spec.name .. " failed to load: " .. tostring(errCollect))
			continue
		end

		local function chain(block: Block): { Block }
			local list = {}
			local b: Block? = block
			while b do
				table.insert(list, 1, b)
				b = b.parent
			end
			return list
		end

		local function runBlock(block: Block, depth: number)
			if block ~= root then
				out(string.rep("  ", depth) .. block.name)
			end
			for _, fn in block.beforeAll do
				fn()
			end
			for _, test in block.tests do
				local label = string.rep("  ", depth + 1)
				if test.skip then
					result.skipped += 1
					out(label .. "- (skip) " .. test.name)
					continue
				end
				local blocks = chain(block)
				local ok, err = pcall(function()
					for _, b in blocks do
						for _, fn in b.beforeEach do
							fn()
						end
					end
					test.fn()
					for i = #blocks, 1, -1 do
						for _, fn in blocks[i].afterEach do
							fn()
						end
					end
				end)
				if ok then
					result.passed += 1
					out(label .. "✓ " .. test.name)
				else
					result.failed += 1
					local path = {}
					for _, b in blocks do
						table.insert(path, b.name)
					end
					table.insert(path, test.name)
					table.insert(result.failures, table.concat(path, " > ") .. "\n      " .. tostring(err))
					out(label .. "✗ " .. test.name .. "\n" .. label .. "    " .. tostring(err))
				end
			end
			for _, child in block.children do
				runBlock(child, depth + 1)
			end
			for _, fn in block.afterAll do
				fn()
			end
		end

		out("[" .. spec.name .. "]")
		runBlock(root, 0)
	end

	return result
end

return TestEZLite
