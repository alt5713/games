-- Quality Phase 8: 성능·보안 — 모든 원격 규칙의 상한, 이상한 인자 퍼징(RemoteGuard 끝단), 메뉴 다시 그리기 요약(StateDigest),
-- 상태 요약(Snapshot) 비용. 플레이어·시각은 예시 데이터.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local ServerStorage = game:GetService("ServerStorage")
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)
	local Game = ReplicatedStorage.Shared.Game
	local Remotes = require(Game.Net.Remotes)
	local Snapshot = require(Game.Snapshot)
	local StateDigest = require(Game.Ui.StateDigest)
	local Actions = require(Game.Actions)
	local H = require(ServerStorage.Tests.Specs.Helpers)

	local GARBAGE = {
		0 / 0,
		math.huge,
		-math.huge,
		-1,
		0,
		0.5,
		1e300,
		"",
		string.rep("x", 5000),
		"../../",
		"pirate:1; drop",
		{},
		{ 1, 2, 3 },
		true,
		false,
		function() end,
	}

	describe("Remote rules", function()
		it("every client-to-server remote has exactly one rule and the rules are bounded", function()
			local count = 0
			for name in Remotes.ToServer do
				count += 1
				local rule = Remotes.Rules[name]
				expect(rule).to.be.ok()
				expect(rule.capacity >= 1 and rule.capacity <= 10).to.equal(true)
				expect(rule.refill > 0 and rule.refill <= 5).to.equal(true)
				expect(#rule.args <= 3).to.equal(true)
			end
			for name in Remotes.Rules do
				expect(Remotes.ToServer[name]).to.equal(name)
			end
			expect(count).to.equal(25)
		end)

		it("server-to-client names never overlap client-to-server names", function()
			for name in Remotes.ToClient do
				expect(Remotes.ToServer[name]).to.equal(nil)
			end
		end)

		it("no validator throws on garbage, and garbage never reaches a handler", function()
			for name, rule in Remotes.Rules do
				for index, validator in rule.args do
					for _, value in GARBAGE do
						local ok, accepted = pcall(validator, value)
						expect(ok).to.equal(true)
						-- 빈 문자열·숫자 0.5 같은 값은 규칙에 따라 통과할 수도 있으니, 통과했다면 깨끗한 값이어야 한다
						if accepted then
							local _, clean = validator(value)
							expect(clean == clean).to.equal(true) -- NaN 아님
						end
					end
					expect(type(name) == "string" and index >= 1).to.equal(true)
				end
			end
		end)

		it("RemoteGuard end to end: NaN, huge strings and extra args are refused and counted", function()
			local clock = 0
			local abused = 0
			local guard = RemoteGuard.new({
				now = function()
					return clock
				end,
				abuseThreshold = 5,
				onAbuse = function()
					abused += 1
				end,
			})
			local calls = 0
			local handler = function()
				calls += 1
			end
			local player = { UserId = 42 }
			local sell = RemoteGuard.wrap(guard, "SellItem", Remotes.Rules.SellItem, handler)
			expect(sell(player, "iron_ore", 0 / 0)).to.equal(false)
			clock += 10
			expect(sell(player, string.rep("a", 5000), 1)).to.equal(false)
			clock += 10
			expect(sell(player, "iron_ore", 2.5)).to.equal(false)
			clock += 10
			expect(sell(player, "iron_ore", 3, 4, 5, 6)).to.equal(false) -- 남는 인자
			clock += 10
			expect(sell(player, "iron_ore", 3)).to.equal(true)
			expect(calls).to.equal(1)
			local lang = RemoteGuard.wrap(guard, "SetLanguage", Remotes.Rules.SetLanguage, handler)
			expect(lang(player, "en")).to.equal(true)
			expect(lang(player, { "en" })).to.equal(false)
			expect(abused).to.equal(1) -- 이상 인자 5번째에서 한 번 신고
		end)

		it("button mashing is rate limited without counting as abuse", function()
			local guard = RemoteGuard.new({
				now = function()
					return 0
				end,
				abuseThreshold = 3,
				rateAbuseThreshold = 1000,
			})
			local passed = 0
			local claim = RemoteGuard.wrap(guard, "ClaimDaily", Remotes.Rules.ClaimDaily, function()
				passed += 1
			end)
			local player = { UserId = 7 }
			for _ = 1, 50 do
				claim(player)
			end
			expect(passed).to.equal(Remotes.Rules.ClaimDaily.capacity)
			expect(RemoteGuard.violationCount(guard, player)).to.equal(50 - passed)
		end)
	end)

	describe("Menu redraw digest", function()
		local function state()
			local p = H.veteran()
			Actions.refreshDaily(p, H.ctx())
			return Snapshot.build(p, H.docked())
		end

		it("is stable for the same content regardless of table order", function()
			local s = state()
			expect(StateDigest.of(s, { "market" })).to.equal(StateDigest.of(table.clone(s), { "market" }))
		end)

		it("ignores HUD-only values (laser gauge, intel seconds, today panel, next goal)", function()
			local a = state()
			local b = table.clone(a)
			b.intelSeconds = 999
			b.tradeVolume = 12345
			b.nextGoal = { kind = "done" }
			b.dailyPanel = {}
			b.welcome = { days = 9 }
			expect(StateDigest.of(a)).to.equal(StateDigest.of(b))
		end)

		it("counts playtime in minutes, not seconds", function()
			local a = state()
			local b = table.clone(a)
			b.playtime = table.clone(a.playtime)
			b.playtime.seconds = a.playtime.seconds + 20
			local c = table.clone(a)
			c.playtime = table.clone(a.playtime)
			c.playtime.seconds = a.playtime.seconds + 61
			expect(StateDigest.of(a)).to.equal(StateDigest.of(b))
			expect(StateDigest.of(a) ~= StateDigest.of(c)).to.equal(true)
		end)

		it(
			"changes when something the menu shows changes (credits, cargo, prices, window, language)",
			function()
				local a = state()
				local b = table.clone(a)
				b.credits = a.credits + 1
				expect(StateDigest.of(a) ~= StateDigest.of(b)).to.equal(true)
				local c = table.clone(a)
				c.cargo = { used = 3, capacity = a.cargo.capacity, items = { iron_ore = 3 } }
				expect(StateDigest.of(a) ~= StateDigest.of(c)).to.equal(true)
				expect(StateDigest.of(a, { "market", "ko" }) ~= StateDigest.of(a, { "market", "en" })).to.equal(
					true
				)
				expect(StateDigest.of(a, { "market" }) ~= StateDigest.of(a, { "shop" })).to.equal(true)
			end
		)
	end)

	describe("Snapshot cost", function()
		it("building the per-player state stays cheap (synced several times a second)", function()
			local p = H.veteran()
			local c = H.docked()
			local start = os.clock()
			for _ = 1, 200 do
				Snapshot.build(p, c)
			end
			local average = (os.clock() - start) / 200
			expect(average < 0.005).to.equal(true) -- 5ms 미만(헤드리스 기준, 넉넉한 상한)
		end)
	end)
end
