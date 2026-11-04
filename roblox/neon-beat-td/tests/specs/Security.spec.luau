return function()
	local ctx = Loader.new()
	local RateLimiter = ctx:shared("Security/RateLimiter")
	local Validate = ctx:shared("Security/Validate")
	local Remotes = ctx:shared("Net/Remotes")

	describe("RateLimiter", function()
		it("allows a burst up to capacity then refills over time", function()
			local clock = Mocks.Clock.new(0)
			local rl = RateLimiter.new(clock.now, { X = { capacity = 3, refill = 1 } })
			expect(rl:allow(1, "X")).to.equal(true)
			expect(rl:allow(1, "X")).to.equal(true)
			expect(rl:allow(1, "X")).to.equal(true)
			expect(rl:allow(1, "X")).to.equal(false)
			clock.advance(1)
			expect(rl:allow(1, "X")).to.equal(true)
			expect(rl:allow(1, "X")).to.equal(false)
		end)
		it("tracks players and remotes independently", function()
			local clock = Mocks.Clock.new(0)
			local rl = RateLimiter.new(
				clock.now,
				{ X = { capacity = 1, refill = 0 }, Y = { capacity = 1, refill = 0 } }
			)
			expect(rl:allow(1, "X")).to.equal(true)
			expect(rl:allow(1, "X")).to.equal(false)
			expect(rl:allow(1, "Y")).to.equal(true)
			expect(rl:allow(2, "X")).to.equal(true)
		end)
		it("flags abusive spam and forgets on leave", function()
			local clock = Mocks.Clock.new(0)
			local rl = RateLimiter.new(clock.now, { X = { capacity = 1, refill = 0 } })
			for _ = 1, RateLimiter.ABUSE_LIMIT + 2 do
				rl:allow(9, "X")
			end
			expect(rl:isAbusive(9)).to.equal(true)
			clock.advance(RateLimiter.ABUSE_WINDOW + 1)
			expect(rl:isAbusive(9)).to.equal(false)
			rl:forget(9)
			expect(rl:allow(9, "X")).to.equal(true)
		end)
		it("1000 PlaceUnit calls in one second are capped near capacity", function()
			local clock = Mocks.Clock.new(0)
			local rl = RateLimiter.new(clock.now)
			local allowed = 0
			for _ = 1, 1000 do
				clock.advance(0.001)
				if rl:allow(1, "PlaceUnit") then
					allowed += 1
				end
			end
			expect(allowed <= RateLimiter.RULES.PlaceUnit.capacity + 5).to.equal(true)
		end)
	end)

	describe("Validate", function()
		it("checks ints, numbers, strings, bools, scalars", function()
			expect(Validate.check("int:1:10", 3)).to.equal(true)
			expect(Validate.check("int:1:10", 11)).to.equal(false)
			expect(Validate.check("int", 1.5)).to.equal(false)
			expect(Validate.check("int", 0 / 0)).to.equal(false)
			expect(Validate.check("number", math.huge)).to.equal(false)
			expect(Validate.check("number", 1e9)).to.equal(false)
			expect(Validate.check("number", -12.5)).to.equal(true)
			expect(Validate.check("string:4", "abcd")).to.equal(true)
			expect(Validate.check("string:4", "abcde")).to.equal(false)
			expect(Validate.check("string:8", "\255\254")).to.equal(false) -- 잘못된 UTF-8
			expect(Validate.check("string?:4", nil)).to.equal(true)
			expect(Validate.check("bool", 1)).to.equal(false)
			expect(Validate.check("scalar", {})).to.equal(false)
			expect(Validate.check("scalar", true)).to.equal(true)
			expect(Validate.check("unknownkind", 1)).to.equal(false)
		end)
		it("rejects extra and missing arguments", function()
			local schema = { "int", "number" }
			expect(Validate.args(schema, 1, 2)).to.equal(true)
			expect(Validate.args(schema, 1, 2, 3)).to.equal(false)
			expect(Validate.args(schema, 1)).to.equal(false)
			expect(Validate.args({}, nil)).to.equal(false) -- 명시적 nil 도 인자 수에 포함
			expect(Validate.args({})).to.equal(true)
		end)
		it("rejects instance/table payloads where scalars are expected", function()
			expect(Validate.args(Validate.SCHEMAS.PlaceUnit, { 1 }, 0, 0)).to.equal(false)
			expect(Validate.args(Validate.SCHEMAS.SetSetting, "lang", { "ko" })).to.equal(false)
		end)
	end)

	describe("Remote coverage (static check)", function()
		it("every server-handled remote has a schema and a rate limit rule", function()
			local handled = {}
			for path, src in Loader.sources() do
				if string.find(path, "src/server", 1, true) then
					for name in string.gmatch(src, 'RemoteService%.on%(%s*"(%w+)"') do
						handled[name] = true
					end
					for name in string.gmatch(src, 'RemoteService%.onInvoke%(%s*"(%w+)"') do
						handled[name] = true
					end
				end
			end
			local count = 0
			for name in handled do
				count += 1
				expect(Validate.SCHEMAS[name] ~= nil).to.equal(true)
				expect(RateLimiter.RULES[name] ~= nil).to.equal(true)
				local declared = table.find(Remotes.Events, name) or table.find(Remotes.Functions, name)
				expect(declared ~= nil).to.equal(true)
			end
			expect(count >= 15).to.equal(true)
		end)
		it("no remote lets the client set currency or stats directly", function()
			for _, name in Remotes.Events do
				local lower = string.lower(name)
				for _, bad in { "gem", "volt", "currency", "grant", "give", "setstat", "addunit" } do
					expect(string.find(lower, bad, 1, true)).to.equal(nil)
				end
			end
		end)
		it("server never trusts client-sent prices or receipts", function()
			for path, src in Loader.sources() do
				if string.find(path, "src/client", 1, true) then
					expect(string.find(src, "ProcessReceipt", 1, true)).to.equal(nil)
				end
			end
		end)
	end)
end
