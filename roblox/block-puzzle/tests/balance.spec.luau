return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Balance = require(Shared.Game.Config.Balance)
	local Tuning = require(Shared.Game.Config.Tuning)
	local Pacing = require(Shared.Game.Pacing)
	local Levels = require(Shared.Levels)
	local Difficulty = require(Shared.Levels.Difficulty)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local Snapshot = require(Shared.Game.Snapshot)
	local Stars = require(Shared.Puzzle.Stars)

	local DAY = 86400
	local NOW = 20000 * DAY + 3600

	describe("Balance config is the single source", function()
		it("Tuning and Difficulty read their numbers from Balance", function()
			expect(Tuning.FREE_HINTS_PER_DAY).to.equal(Balance.INCOME.FREE_HINTS_PER_DAY)
			expect(Tuning.DAILY_REWARD_HINTS).to.equal(Balance.INCOME.DAILY_PUZZLE_HINTS)
			expect(Tuning.TUTORIAL_REWARD_HINTS).to.equal(Balance.INCOME.TUTORIAL_HINTS)
			expect(Tuning.FREE_SKIPS_PER_DAY).to.equal(Balance.INCOME.FREE_SKIPS_PER_DAY)
			expect(Difficulty.MAX_JUMP).to.equal(Balance.DIFFICULTY.MAX_JUMP)
			expect(Difficulty.EARLY_MAX_JUMP <= Difficulty.MAX_JUMP).to.equal(true)
		end)

		it("hint star cap matches the star rules (paid hints can't buy 3 stars)", function()
			local score = Stars.compute(
				{ pieces = 1, moves = 9, time = 99 },
				{ pieces = 1, moves = 1, time = 1, hintsUsed = 1 }
			)
			expect(score.stars).to.equal(Balance.COST.HINT_STAR_CAP)
		end)

		it("income is positive and costs are one unit", function()
			for _, value in Balance.INCOME do
				expect(value >= 1).to.equal(true)
			end
			expect(Balance.COST.HINT).to.equal(1)
			expect(Balance.COST.SKIP).to.equal(1)
			expect(Balance.COST.FREE_SKIP_MIN_SECONDS >= 60).to.equal(true)
		end)
	end)

	describe("first session pacing (no 90s stalls, no sudden walls)", function()
		local P = Balance.PACING

		it("the first 15 and 30 minutes have no stall longer than STALL_SECONDS", function()
			for _, minutes in { P.FIRST_SESSION_SHORT, P.FIRST_SESSION_LONG } do
				local session = Pacing.simulate(minutes)
				expect(session.longestGap <= P.STALL_SECONDS).to.equal(true)
				-- 힌트가 필요한 판 수가 첫날 무료 힌트로 충분하다(결제 없이)
				expect(session.hintsUsed <= session.hintBudget).to.equal(true)
			end
		end)

		it("players feel progress: enough levels in 15 and 30 minutes", function()
			expect(#Pacing.simulate(P.FIRST_SESSION_SHORT).levels >= P.MIN_LEVELS_IN_15_MIN).to.equal(true)
			expect(#Pacing.simulate(P.FIRST_SESSION_LONG).levels >= P.MIN_LEVELS_IN_30_MIN).to.equal(true)
		end)

		it("no sharp difficulty wall in the first 30 minutes", function()
			local session = Pacing.simulate(P.FIRST_SESSION_LONG)
			expect(session.maxJump <= Balance.DIFFICULTY.EARLY_MAX_JUMP).to.equal(true)
		end)

		it("without any hints a hard step would stall, so the nudge is what keeps it under 90s", function()
			local hard = 0
			for _, level in Pacing.simulate(P.FIRST_SESSION_LONG).levels do
				if Pacing.needsHint(level) then
					hard += 1
					expect(Pacing.longestGap(level, true) <= P.STALL_SECONDS).to.equal(true)
				end
			end
			expect(hard <= Pacing.firstDayHintBudget()).to.equal(true)
			expect(P.HINT_NUDGE_SECONDS + P.HINT_FOLLOW_SECONDS <= P.STALL_SECONDS).to.equal(true)
		end)

		it("guided first levels and novice model", function()
			expect(Pacing.guided(Levels.list[1])).to.equal(true)
			expect(Pacing.longestGap(Levels.list[1], false)).to.equal(P.GUIDE_SECONDS)
			expect(Pacing.noviceSeconds(Levels.list[1]) > Levels.list[1].stars.time).to.equal(true)
		end)

		it("nudges hint first, then skip only when no hint is ready", function()
			expect(Pacing.nudge(10, true, true)).to.equal("none")
			expect(Pacing.nudge(P.HINT_NUDGE_SECONDS, true, true)).to.equal("hint")
			expect(Pacing.nudge(P.SKIP_NUDGE_SECONDS, false, true)).to.equal("skip")
			expect(Pacing.nudge(P.SKIP_NUDGE_SECONDS - 1, false, true)).to.equal("none")
			expect(Pacing.nudge(999, false, false)).to.equal("none")
		end)
	end)

	describe("free daily skip (game currency only)", function()
		it("needs FREE_SKIP_MIN_SECONDS on the board, then works once a day", function()
			local profile = ProfileTemplate.new()
			profile.levels[Levels.list[1].id] =
				{ stars = 1, bestTime = 1, bestMoves = 1, bestPieces = 1, clears = 1, skipped = false }
			local level = Levels.list[2]
			local ok, reason = Progress.useSkip(profile, level, NOW, 10)
			expect(ok).to.equal(false)
			expect(reason).to.equal("wait")
			ok = Progress.useSkip(profile, level, NOW, Tuning.FREE_SKIP_MIN_SECONDS)
			expect(ok).to.equal(true)
			expect(profile.levels[level.id].skipped).to.equal(true)
			expect(Progress.freeSkipsLeft(profile, NOW)).to.equal(0)
			local nextLevel = Levels.list[3]
			ok, reason = Progress.useSkip(profile, nextLevel, NOW, 999)
			expect(ok).to.equal(false)
			expect(reason).to.equal("no_token")
			expect(Progress.freeSkipsLeft(profile, NOW + DAY)).to.equal(Tuning.FREE_SKIPS_PER_DAY)
		end)

		it("uses a token right away when the free skip is still waiting", function()
			local profile = ProfileTemplate.new()
			profile.skipTokens = 1
			local ok, source = Progress.skipSource(profile, NOW, 0)
			expect(ok).to.equal(true)
			expect(source).to.equal("token")
			expect(Progress.useSkip(profile, Levels.list[1], NOW, 0)).to.equal(true)
			expect(profile.skipTokens).to.equal(0)
			expect(Progress.freeSkipsLeft(profile, NOW)).to.equal(1)
		end)

		it("snapshot tells the client how many free skips and how long to wait", function()
			local state = Snapshot.build(ProfileTemplate.new(), { now = NOW, passes = {} })
			expect(state.skip.free).to.equal(Tuning.FREE_SKIPS_PER_DAY)
			expect(state.skip.minSeconds).to.equal(Tuning.FREE_SKIP_MIN_SECONDS)
		end)
	end)
end
