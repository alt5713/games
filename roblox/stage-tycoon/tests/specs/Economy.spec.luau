-- 품질 Phase 4: 경제 설정 한곳 모음(Config/Economy)과 곡선 도우미
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Shared = ReplicatedStorage.Shared
	local Economy = require(Shared.Config.Economy)
	local Buildings = require(Shared.Config.Buildings)
	local Income = require(Shared.Economy.Income)
	local Offline = require(Shared.Economy.Offline)
	local Rebirth = require(Shared.Economy.Rebirth)
	local Show = require(Shared.Performance.Show)
	local Gacha = require(Shared.Trainees.Gacha)
	local DailyLogin = require(Shared.Rewards.DailyLogin)

	describe("Economy config", function()
		it("is the single source for every module constant", function()
			expect(Income.COLLECTOR_CAP_SECONDS).to.equal(Economy.COLLECTOR.capSeconds)
			expect(Income.MIN_COLLECTOR_CAP).to.equal(Economy.COLLECTOR.minCap)
			expect(Offline.MAX_SECONDS).to.equal(Economy.OFFLINE.maxSeconds)
			expect(Offline.RATE).to.equal(Economy.OFFLINE.rate)
			expect(Rebirth.BASE_COST).to.equal(Economy.REBIRTH.baseCost)
			expect(Rebirth.COST_GROWTH).to.equal(Economy.REBIRTH.growth)
			expect(Show.COOLDOWN).to.equal(Economy.SHOW.cooldown)
			expect(Show.STAGE_STEP).to.equal(Economy.SHOW.stageStep)
			expect(Gacha.STANDARD_COST_SECONDS).to.equal(Economy.GACHA.costSeconds)
			expect(DailyLogin.BASE).to.equal(Economy.DAILY.base)
		end)

		it("keeps the offline cap at 8 hours and 25%", function()
			expect(Economy.OFFLINE.maxSeconds).to.equal(8 * 3600)
			expect(Economy.OFFLINE.rate).to.equal(0.25)
		end)

		it("matches stage build times with the catalog", function()
			for _, b in Buildings.list do
				if b.kind == "stage" then
					expect(b.buildSeconds).to.equal(Economy.STAGE_BUILD_SECONDS[b.tier])
				end
			end
		end)

		it("is frozen so other code cannot change it at runtime", function()
			expect(table.isfrozen(Economy)).to.equal(true)
			expect(table.isfrozen(Economy.REBIRTH)).to.equal(true)
		end)
	end)

	describe("Economy curve helpers", function()
		it("computes payback and save time", function()
			expect(Economy.payback(100, 10)).to.equal(10)
			expect(Economy.payback(100, 0)).to.equal(nil)
			expect(Economy.saveTime(300, 3)).to.equal(100)
			expect(Economy.saveTime(300, 0)).to.equal(nil)
			expect(Economy.perSecondForRebirthWithin(100)).to.equal(10000)
		end)

		it("grows tier 3 costs smoothly (each step at most 2x the previous)", function()
			local last = nil
			for _, b in Buildings.list do
				if b.tier == 3 then
					if last then
						expect(b.cost / last <= 2 or b.id).to.equal(true)
					end
					last = b.cost
				end
			end
		end)

		it("keeps every tier 3 item cheaper than the first rebirth except the last", function()
			local count, over = 0, 0
			for _, b in Buildings.list do
				if b.tier == 3 then
					count += 1
					if b.cost >= Rebirth.cost(0) then
						over += 1
					end
				end
			end
			expect(count >= 10).to.equal(true)
			expect(over <= 1).to.equal(true)
		end)
	end)
end
