return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HudModel = require(ReplicatedStorage.Shared.UI.HudModel)

	describe("HudModel", function()
		it("formats the snapshot for display", function()
			local model = HudModel.build({
				fans = 12345,
				perSecond = 2.5,
				multiplier = 1.5,
				rebirths = 2,
				pending = 50,
				collectorCap = 200,
				rebirthCost = 25000000,
				construction = { id = "stage_small_theater", remaining = 65 },
			}, "ko")
			expect(model.fans).to.equal("12.3K")
			expect(model.perSecond).to.equal("2.5/초")
			expect(model.multiplier).to.equal("배수 x1.5")
			expect(model.rebirths).to.equal("리버스 2회")
			expect(model.collectorFill).to.equal(0.25)
			expect(model.construction).to.equal("건설 중: 소극장 (1:05)")
			expect(model.rebirthReady).to.equal(false)
			expect(model.rebirthText).to.equal("리버스까지 25M 팬 필요")
		end)

		it("survives an empty snapshot", function()
			local model = HudModel.build({}, "en")
			expect(model.fans).to.equal("0")
			expect(model.construction).to.equal(nil)
			expect(model.collectorFill).to.equal(0)
		end)
	end)

	describe("HudModel button states", function()
		local snap = {
			fans = 100,
			owned = { "stage_practice", "dropper_mic", "conveyor_basic" },
			available = { "dropper_speaker" },
			lineup = {},
			showCooldown = 0,
			drawCost = 200,
			pending = 0,
		}

		it("marks pads affordable, short, constructing and owned with text", function()
			local ok = HudModel.padState(snap, "dropper_speaker", "ko")
			expect(ok.state).to.equal("affordable")
			expect(ok.enabled).to.equal(true)
			expect(ok.text).to.equal("살 수 있어요!")
			local short = HudModel.padState(snap, "upgrade_mirror", "ko")
			expect(short.state).to.equal("short")
			expect(short.need).to.equal(100)
			expect(short.text).to.equal("팬 100 더 필요")
			expect(HudModel.padState(snap, "conveyor_basic", "en").state).to.equal("owned")
			local building = table.clone(snap)
			building.construction = { id = "stage_small_theater", remaining = 10 }
			building.fans = 1e9
			expect(HudModel.padState(building, "stage_concert_hall", "ko").state).to.equal("constructing")
			-- 무대가 아닌 건물은 건설 중에도 살 수 있다(서버 BuildRules 와 같은 판정)
			expect(HudModel.padState(building, "dropper_speaker", "ko").state).to.equal("affordable")
			expect(HudModel.padState(snap, "nope", "ko").state).to.equal("locked")
		end)

		it("uses a different color for each state", function()
			local a = HudModel.padState(snap, "dropper_speaker", "ko").color
			local b = HudModel.padState(snap, "upgrade_mirror", "ko").color
			expect(a == b).to.equal(false)
		end)

		it("explains show, draw, collect and rebirth buttons", function()
			expect(HudModel.actionState(snap, "show", "ko").text).to.equal("연습생이 필요해요")
			local withTrainee = table.clone(snap)
			withTrainee.lineup = { "dotori" }
			withTrainee.showCooldown = 42
			local cooling = HudModel.actionState(withTrainee, "show", "ko")
			expect(cooling.state).to.equal("cooldown")
			expect(cooling.text).to.equal("0:42 뒤에 다시")
			withTrainee.showCooldown = 0
			expect(HudModel.actionState(withTrainee, "show", "en").enabled).to.equal(true)
			expect(HudModel.actionState(snap, "draw", "en").text).to.equal("Need 100 more fans")
			expect(HudModel.actionState(snap, "collect", "ko").state).to.equal("locked")
			withTrainee.pending = 5
			expect(HudModel.actionState(withTrainee, "collect", "ko").state).to.equal("ready")
			withTrainee.autoCollect = true
			expect(HudModel.actionState(withTrainee, "collect", "ko").state).to.equal("owned")
			expect(HudModel.actionState({ fans = 10, rebirthCost = 10 }, "rebirth", "ko").enabled).to.equal(
				true
			)
			expect(HudModel.actionState({ daily = { canClaim = true } }, "daily", "ko").state).to.equal(
				"ready"
			)
		end)

		it("shows the next build goal with progress", function()
			local goal = HudModel.nextBuild(snap, "ko")
			expect(goal.id).to.equal("dropper_speaker")
			expect(goal.progress).to.equal(1)
			expect(goal.text).to.equal("다음: 스트리트 스피커 · 살 수 있어요!")
			local poor = table.clone(snap)
			poor.fans = 30
			expect(HudModel.nextBuild(poor, "ko").progress).to.equal(0.4)
			expect(HudModel.nextBuild({ available = {} }, "ko")).to.equal(nil)
		end)
	end)
end
