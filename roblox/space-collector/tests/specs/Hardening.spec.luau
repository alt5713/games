-- Quality Phase 8: 성능·보안 — 모든 원격 규칙의 상한, 이상한 인자 퍼징, 새 원격 레이트 리밋,
-- 메뉴 다시 그리기 줄이기(Ui/StateDigest), 상태 요약 계산 비용.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Game = ReplicatedStorage.Shared.Game
	local Validate = require(ReplicatedStorage.Shared.Engine.Security.Validate)
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)
	local Remotes = require(Game.Net.Remotes)
	local Snapshot = require(Game.Snapshot)
	local StateDigest = require(Game.Ui.StateDigest)
	local ProfileTemplate = require(Game.Data.ProfileTemplate)
	local Actions = require(Game.Actions)

	local NOW = 1800000000

	describe("Remote rules", function()
		it("every client request has a bounded rate limit", function()
			local count = 0
			for name in Remotes.ToServer do
				local rule = Remotes.Rules[name]
				expect(rule).to.be.ok()
				expect(rule.capacity >= 1 and rule.capacity <= 10).to.equal(true)
				expect(rule.refill > 0 and rule.refill <= 5).to.equal(true)
				count += 1
			end
			expect(count).to.equal(18)
		end)

		it("rejects garbage arguments on every remote", function()
			local long = string.rep("a", 1000)
			local garbage: { any } = {
				0 / 0,
				math.huge,
				-1,
				1.5,
				"",
				long,
				"__index",
				"../../",
				{},
				{ 1, 2, 3 },
				{ key = "value" },
				function() end,
			}
			for name, rule in Remotes.Rules do
				if #rule.args > 0 then
					for _, value in garbage do
						local ok = Validate.args(rule.args, value)
						if ok then
							error(("%s accepted garbage %s"):format(name, tostring(value)))
						end
					end
					-- 빠진 인자
					expect((Validate.args(rule.args))).to.equal(false)
				end
				-- 남는 인자
				local extra = table.create(#rule.args + 1, true)
				expect((Validate.args(rule.args, table.unpack(extra)))).to.equal(false)
			end
		end)

		it("rate-limits the new remotes and kicks only real abuse", function()
			local clock = { t = 0 }
			local kicked = 0
			local guard = RemoteGuard.new({
				now = function()
					return clock.t
				end,
				onAbuse = function()
					kicked += 1
				end,
				rateAbuseThreshold = 1200,
			})
			local calls = 0
			local handler = RemoteGuard.wrap(guard, "SetLanguage", Remotes.Rules.SetLanguage, function()
				calls += 1
			end)
			local player = { UserId = 7 }
			for _ = 1, 20 do
				handler(player, "en")
			end
			expect(calls).to.equal(Remotes.Rules.SetLanguage.capacity)
			expect(kicked).to.equal(0) -- 연타하는 아이는 킥하지 않는다
			-- 1분 안에 이상한 인자 60번(레이트 리밋은 통과하는 속도로) → 킥
			local quest = RemoteGuard.wrap(guard, "ClaimQuest", Remotes.Rules.ClaimQuest, function() end)
			clock.t = 1000
			for _ = 1, 60 do
				clock.t += 0.98
				quest(player, 99)
			end
			expect(kicked).to.equal(1) -- 이상한 인자 60번은 킥
			local ack = RemoteGuard.wrap(guard, "AckWelcome", Remotes.Rules.AckWelcome, function() end)
			expect(ack({ UserId = 8 })).to.equal(true)
			expect(ack({ UserId = 8 }, "extra")).to.equal(false)
		end)
	end)

	describe("Server authority for the new features", function()
		it("the client cannot pick a quest index outside today's three", function()
			for _, bad in { 0, 4, 2.5, -1, 0 / 0 } do
				expect((Validate.args(Remotes.Rules.ClaimQuest.args, bad))).to.equal(false)
			end
		end)

		it("badges and welcome state are computed from server records only", function()
			local p = ProfileTemplate.new()
			-- 클라이언트가 보낼 수 있는 값이 없다: 진행은 서버 기록(수집 수 등)에서만 계산
			expect(#Actions.claimMilestones(p)).to.equal(0)
			p.stats.collected = 25
			expect(#Actions.claimMilestones(p)).to.equal(1)
		end)
	end)

	describe("StateDigest (fewer menu rebuilds)", function()
		local function state()
			local p = ProfileTemplate.new()
			return Snapshot.build(p, { now = NOW, passes = {}, atSellPad = nil })
		end

		it("is stable for the same content", function()
			expect(StateDigest.of(state())).to.equal(StateDigest.of(state()))
		end)

		it("ignores values the menus do not draw (tank, quote, boost seconds)", function()
			local a = state()
			local b = state()
			b.cargo = { used = 9, capacity = 20, items = { stardust = 9 } }
			b.sellQuote = 99
			b.boostSeconds = 30
			b.atSellPad = "meadow"
			expect(StateDigest.of(a)).to.equal(StateDigest.of(b))
		end)

		it("changes when something drawn changes", function()
			local a = state()
			local b = state()
			b.credits = 1
			expect(StateDigest.of(a) ~= StateDigest.of(b)).to.equal(true)
			local c = state()
			c.upgrades[1].level = 3
			expect(StateDigest.of(a) ~= StateDigest.of(c)).to.equal(true)
			expect(StateDigest.of(a, { "shop", "ko" }) ~= StateDigest.of(a, { "shop", "en" })).to.equal(true)
		end)

		it("sees flight time per minute, not per second", function()
			local a = state()
			local b = state()
			a.playtime.seconds = 61
			b.playtime.seconds = 119
			expect(StateDigest.of(a)).to.equal(StateDigest.of(b))
			b.playtime.seconds = 121
			expect(StateDigest.of(a) ~= StateDigest.of(b)).to.equal(true)
		end)
	end)

	describe("Cost of the per-player sync", function()
		it("builds a full snapshot quickly (sent at most 4 times a second per player)", function()
			local p = ProfileTemplate.new()
			p.tutorial.done = true
			p.stats.collected = 500
			local ctx = { now = NOW, passes = {}, atSellPad = "meadow" }
			local runs = 200
			local started = os.clock()
			for _ = 1, runs do
				Snapshot.build(p, ctx)
			end
			local average = (os.clock() - started) / runs
			-- 넉넉한 상한: 한 번에 5ms 미만(서버 한 틱 16ms 중 일부만 씀)
			expect(average < 0.005).to.equal(true)
		end)

		it("computes a menu digest quickly", function()
			local s = Snapshot.build(ProfileTemplate.new(), { now = NOW, passes = {} })
			local started = os.clock()
			for _ = 1, 200 do
				StateDigest.of(s)
			end
			expect((os.clock() - started) / 200 < 0.002).to.equal(true)
		end)
	end)
end
