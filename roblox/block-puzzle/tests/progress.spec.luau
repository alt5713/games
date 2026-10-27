return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Levels = require(Shared.Levels)
	local Stars = require(Shared.Puzzle.Stars)
	local Progress = require(Shared.Game.Progress)
	local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
	local ProfileMigrations = require(Shared.Game.Data.ProfileMigrations)
	local Monetization = require(Shared.Game.Config.Monetization)
	local Snapshot = require(Shared.Game.Snapshot)
	local Tuning = require(Shared.Game.Config.Tuning)

	local DAY = 86400
	local NOW = 20000 * DAY + 3600 -- 예시 시각

	local function clear(profile, level, stars)
		local run = { pieces = level.stars.pieces, moves = level.stars.moves, time = 10, hintsUsed = 0 }
		local score = Stars.compute(level.stars, run)
		score.stars = stars or score.stars
		return Progress.recordClear(profile, level, score, run)
	end

	describe("campaign progress", function()
		it("unlocks levels one by one", function()
			local profile = ProfileTemplate.new()
			expect(Progress.isUnlocked(profile, 1)).to.equal(true)
			expect(Progress.isUnlocked(profile, 2)).to.equal(false)
			clear(profile, Levels.list[1])
			expect(Progress.isUnlocked(profile, 2)).to.equal(true)
			expect(Progress.isUnlocked(profile, 3)).to.equal(false)
			expect(Progress.isUnlocked(profile, Levels.count + 1)).to.equal(false)
		end)

		it("keeps the best stars and records", function()
			local profile = ProfileTemplate.new()
			local level = Levels.list[1]
			local first = clear(profile, level, 3)
			expect(first.firstClear).to.equal(true)
			expect(first.gained).to.equal(3)
			local again = clear(profile, level, 1)
			expect(again.firstClear).to.equal(false)
			expect(again.gained).to.equal(0)
			expect(profile.levels[level.id].stars).to.equal(3)
			expect(profile.levels[level.id].clears).to.equal(2)
			expect(Progress.totalStars(profile)).to.equal(3)
		end)

		it("skip tokens open the next level with zero stars", function()
			local profile = ProfileTemplate.new()
			local level = Levels.list[1]
			local ok, reason = Progress.useSkip(profile, level)
			expect(ok).to.equal(false)
			expect(reason).to.equal("no_token")
			expect(Progress.grantProduct(profile, "skip_token")).to.equal(true)
			ok = Progress.useSkip(profile, level)
			expect(ok).to.equal(true)
			expect(profile.skipTokens).to.equal(0)
			expect(Progress.isUnlocked(profile, 2)).to.equal(true)
			expect(Progress.totalStars(profile)).to.equal(0)
			-- 잠긴 레벨·이미 통과한 레벨은 건너뛸 수 없다
			Progress.grantProduct(profile, "skip_token")
			expect(select(2, Progress.useSkip(profile, Levels.list[5]))).to.equal("locked")
			expect(select(2, Progress.useSkip(profile, level))).to.equal("already_passed")
		end)

		it("unlocks sandbox pieces from passed levels", function()
			local profile = ProfileTemplate.new()
			local set = Progress.unlockedPieces(profile)
			expect(set.cube).to.equal(true)
			expect(set.bar2).to.equal(true)
			expect(set.roof2).to.equal(nil)
			for n = 1, 5 do
				clear(profile, Levels.list[n])
			end
			expect(Progress.unlockedPieces(profile).roof2).to.equal(true)
		end)
	end)

	describe("hints", function()
		it("gives free hints per day, then tokens", function()
			local profile = ProfileTemplate.new()
			for _ = 1, Tuning.FREE_HINTS_PER_DAY do
				local ok, source = Progress.consumeHint(profile, NOW, false)
				expect(ok).to.equal(true)
				expect(source).to.equal("free")
			end
			expect(Progress.consumeHint(profile, NOW, false)).to.equal(false)
			Progress.grantProduct(profile, "hint_pack_3")
			expect(profile.hints.tokens).to.equal(3)
			local ok, source = Progress.consumeHint(profile, NOW, false)
			expect(ok).to.equal(true)
			expect(source).to.equal("token")
			expect(profile.hints.tokens).to.equal(2)
			-- 다음 날 무료 힌트가 다시 생긴다
			expect(Progress.freeHintsLeft(profile, NOW + DAY)).to.equal(Tuning.FREE_HINTS_PER_DAY)
		end)

		it("unlimited pass does not use free hints or tokens", function()
			local profile = ProfileTemplate.new()
			profile.hints.tokens = 2
			local ok, source = Progress.consumeHint(profile, NOW, true)
			expect(ok).to.equal(true)
			expect(source).to.equal("pass")
			expect(profile.hints.tokens).to.equal(2)
			expect(Progress.freeHintsLeft(profile, NOW)).to.equal(Tuning.FREE_HINTS_PER_DAY)
		end)
	end)

	describe("daily and weekly", function()
		it("picks the same daily level for the same day", function()
			expect(Progress.dailyLevel(100).id).to.equal(Progress.dailyLevel(100).id)
			local distinct = {}
			for d = 1, 30 do
				distinct[Progress.dailyLevel(d).id] = true
			end
			local count = 0
			for _ in distinct do
				count += 1
			end
			expect(count > 5).to.equal(true)
		end)

		it("counts streaks and rewards the first clear of each day", function()
			local profile = ProfileTemplate.new()
			local a = Progress.recordDaily(profile, NOW)
			expect(a.first).to.equal(true)
			expect(a.streak).to.equal(1)
			expect(profile.hints.tokens).to.equal(Tuning.DAILY_REWARD_HINTS)
			expect(Progress.recordDaily(profile, NOW + 60).first).to.equal(false)
			expect(Progress.recordDaily(profile, NOW + DAY).streak).to.equal(2)
			expect(Progress.recordDaily(profile, NOW + 3 * DAY).streak).to.equal(1)
			expect(profile.daily.best).to.equal(2)
		end)

		it("weekly level comes from the trap stage and keeps the best time per week", function()
			local week = Progress.weekIndex(NOW)
			local level = Progress.weeklyLevel(week)
			expect(level.stage).to.equal("trap")
			local profile = ProfileTemplate.new()
			expect(Progress.recordWeekly(profile, NOW, 50)).to.equal(true)
			expect(Progress.recordWeekly(profile, NOW, 60)).to.equal(false)
			expect(Progress.recordWeekly(profile, NOW, 40.25)).to.equal(true)
			expect(profile.weekly.bestTime).to.equal(402)
			expect(Progress.recordWeekly(profile, NOW + 7 * DAY, 90)).to.equal(true)
			expect(profile.weekly.bestTime).to.equal(900)
		end)

		it("rejects inhumanly fast weekly times", function()
			local level = Levels.list[21]
			expect(Progress.plausibleTime(level, 0.2)).to.equal(false)
			expect(Progress.plausibleTime(level, level.stars.pieces * Tuning.MIN_SECONDS_PER_PIECE)).to.equal(
				true
			)
		end)

		it("weeks start on Monday (UTC)", function()
			-- 1970-01-05 은 월요일
			expect(Progress.weekIndex(4 * DAY)).to.equal(1)
			expect(Progress.weekIndex(4 * DAY - 1)).to.equal(0)
		end)
	end)

	describe("likes and skins", function()
		it("limits likes to once per build per day", function()
			local giver, receiver = ProfileTemplate.new(), ProfileTemplate.new()
			expect(Progress.recordLike(giver, receiver, NOW, 42)).to.equal(true)
			local ok, reason = Progress.recordLike(giver, receiver, NOW, 42)
			expect(ok).to.equal(false)
			expect(reason).to.equal("already")
			expect(receiver.likes.received).to.equal(1)
			expect(Progress.recordLike(giver, receiver, NOW + DAY, 42)).to.equal(true)
		end)

		it("needs the skin pack for paid skins", function()
			local profile = ProfileTemplate.new()
			expect(Progress.setSkin(profile, "pastel", {})).to.equal(true)
			local ok, reason = Progress.setSkin(profile, "neon", {})
			expect(ok).to.equal(false)
			expect(reason).to.equal("need_pass")
			expect(Progress.setSkin(profile, "neon", { skin_pack = true })).to.equal(true)
			-- 패스가 사라지면(환불 등) 기본 스킨으로 보인다
			expect(Progress.skinFor(profile, {})).to.equal("basic")
		end)
	end)

	describe("no pay-to-win / no paid random items", function()
		it("every product has a fixed, non-random effect", function()
			for _, product in Monetization.products do
				local a, b = ProfileTemplate.new(), ProfileTemplate.new()
				expect(Progress.grantProduct(a, product.key)).to.equal(true)
				Progress.grantProduct(b, product.key)
				expect(a.hints.tokens).to.equal(b.hints.tokens)
				expect(a.skipTokens).to.equal(b.skipTokens)
				-- 상품은 별·레벨 기록을 직접 주지 않는다
				expect(Progress.totalStars(a)).to.equal(0)
				expect(next(a.levels)).to.equal(nil)
			end
		end)

		it("all example prices are positive and ids start at 0 (not created yet)", function()
			for _, list in { Monetization.passes, Monetization.products } do
				for _, item in list do
					expect(item.examplePriceRobux > 0).to.equal(true)
					expect(item.id).to.equal(0)
				end
			end
		end)
	end)

	describe("profile migrations", function()
		it("fills defaults for empty and old data", function()
			local data = ProfileMigrations.prepare({})
			expect(data.version).to.equal(ProfileTemplate.VERSION)
			expect(data.hints.tokens).to.equal(0)
			local old = ProfileMigrations.prepare({
				hints = { tokens = 5 },
				levels = { t01_first_piece = { stars = 9 } },
			})
			expect(old.hints.tokens).to.equal(5)
			expect(old.hints.freeUsed).to.equal(0)
			expect(old.levels.t01_first_piece.stars).to.equal(3)
		end)

		it("sanitizes bad numbers, unknown levels and skins", function()
			local data = ProfileMigrations.prepare({
				skipTokens = -5,
				hints = { tokens = 0 / 0 },
				levels = { removed_level = { stars = 3 } },
				skin = "nope",
			})
			expect(data.skipTokens).to.equal(0)
			expect(data.hints.tokens).to.equal(0)
			expect(data.levels.removed_level).to.equal(nil)
			expect(data.skin).to.equal("basic")
		end)

		it("refuses data saved by a newer version", function()
			expect(function()
				ProfileMigrations.prepare({ version = ProfileTemplate.VERSION + 1 })
			end).to.throw()
		end)
	end)

	describe("snapshot", function()
		it("summarizes progress without internal fields", function()
			local profile = ProfileTemplate.new()
			table.insert(profile.receipts, "secret-receipt")
			clear(profile, Levels.list[1])
			local state = Snapshot.build(profile, { now = NOW, passes = {} })
			expect(state.receipts).to.equal(nil)
			expect(state.levels.t01_first_piece.stars > 0).to.equal(true)
			expect(state.levels[Levels.list[2].id].unlocked).to.equal(true)
			expect(state.levels[Levels.list[3].id].unlocked).to.equal(false)
			expect(Levels.byId[state.daily.levelId]).to.be.ok()
			expect(state.hints.free).to.equal(Tuning.FREE_HINTS_PER_DAY)
		end)
	end)
end
