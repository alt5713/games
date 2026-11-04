-- Quality Phase 2: 손맛 설정(Juice)·버튼 상태 판정(ButtonState)·연출 판정(Feedback). 모두 순수 모듈.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local Juice = require(Game.Config.Juice)
	local ButtonState = require(Game.Ui.ButtonState)
	local Feedback = require(Game.Ui.Feedback)
	local Strings = require(Game.Locale.Strings)

	local THEME_KEYS = {
		GOOD = true,
		SHORT = true,
		COOL = true,
		DISABLED = true,
		ACCENT = true,
		BAD = true,
		LASER = true,
		TEXT = true,
		SUB = true,
		GAUGE_GREEN = true,
		CARGO = true,
		PIRATE = true,
	}
	local PUNCH_TARGETS = { credits = true, cargo = true, fuel = true, objective = true, laser = true }

	describe("Juice config", function()
		it("has an event spec for every effect the server sends and the client plays", function()
			for _, name in Juice.SERVER_EVENTS do
				expect(Juice.events[name]).to.be.ok()
			end
			for _, name in { "launch", "click", "deny", "fizzle" } do
				expect(Juice.events[name]).to.be.ok()
			end
		end)

		it("only uses Roblox built-in sounds, with sane volume and pitch", function()
			for name, spec in Juice.sounds do
				expect(string.sub(spec.id, 1, #"rbxasset://sounds/")).to.equal("rbxasset://sounds/")
				expect(spec.volume > 0 and spec.volume <= 1).to.equal(true)
				expect(#spec.notes >= 1).to.equal(true)
				for _, note in spec.notes do
					expect(note >= 0.5 and note <= 2.5).to.equal(true)
				end
				expect(spec.gap >= 0 and spec.gap <= 0.5).to.equal(true)
				expect(spec.jitter >= 0 and spec.jitter <= 0.2).to.equal(true)
				-- 화음이 너무 길면 다음 동작 소리와 겹친다
				expect(spec.gap * (#spec.notes - 1) <= 1).to.equal(true)
				expect(type(name)).to.equal("string")
			end
		end)

		it("links every event to a known sound, color and punch target", function()
			for _, spec in Juice.events do
				if spec.sound then
					expect(Juice.sounds[spec.sound]).to.be.ok()
				end
				expect(#spec.color).to.equal(3)
				for _, c in spec.color do
					expect(c >= 0 and c <= 255).to.equal(true)
				end
				if spec.punch then
					expect(PUNCH_TARGETS[spec.punch]).to.equal(true)
				end
				expect(spec.particles >= 0 and spec.particles <= Juice.PARTICLE_MAX).to.equal(true)
			end
		end)

		it("keeps timings short and the pools small", function()
			expect(Juice.PUNCH_SECONDS <= 0.4).to.equal(true)
			expect(Juice.PUNCH_SCALE > 1 and Juice.PUNCH_SCALE <= 1.25).to.equal(true)
			expect(Juice.POPUP_SECONDS <= 1.5).to.equal(true)
			expect(Juice.POPUP_MAX <= 10).to.equal(true)
			expect(Juice.PARTICLE_POOL <= 10).to.equal(true)
			expect(Juice.BUTTON_COOLDOWN < 1).to.equal(true)
			expect(Juice.LASER_TICK_SECONDS >= 0.1).to.equal(true)
			expect(Juice.MASTER_VOLUME > 0 and Juice.MASTER_VOLUME <= 1).to.equal(true)
		end)
	end)

	describe("ButtonState", function()
		it("ready shows the cost, free says free", function()
			local ready = ButtonState.purchase("ok", 70, 100)
			expect(ready.kind).to.equal("ready")
			expect(ready.enabled).to.equal(true)
			expect(ready.args.cost).to.equal(70)
			expect(ButtonState.purchase("ok", 70, 100, { free = true }).kind).to.equal("free")
		end)

		it("short says exactly how much is missing and is not pressable", function()
			local short = ButtonState.purchase("no_credits", 1200, 950)
			expect(short.kind).to.equal("short")
			expect(short.enabled).to.equal(false)
			expect(short.args.need).to.equal(250)
			expect(Strings.format(short.textKey, short.args)).to.equal("250 모자라요")
		end)

		it("cooldown blocks a ready button only", function()
			expect(ButtonState.purchase("ok", 70, 100, { cooldownLeft = 0.2 }).kind).to.equal("cooldown")
			expect(ButtonState.purchase("no_credits", 70, 10, { cooldownLeft = 0.2 }).kind).to.equal("short")
			expect(ButtonState.cooldownLeft(nil, 5, 0.45)).to.equal(0)
			expect(math.abs(ButtonState.cooldownLeft(10, 10.2, 0.45) - 0.25) < 1e-9).to.equal(true)
			expect(ButtonState.cooldownLeft(10, 11, 0.45)).to.equal(0)
		end)

		it("maps every server reason to a readable, non-pressable state", function()
			local reasons = {
				max_level = "maxed",
				ship_cap = "locked",
				owned = "done",
				unlocked = "done",
				same_zone = "done",
				requires_ship = "locked",
				requires_zone = "locked",
				locked = "locked",
				not_owned = "locked",
				unknown_axis = "locked",
				unknown_ship = "locked",
				unknown_zone = "locked",
				not_docked = "locked",
				something_new = "locked",
			}
			for reason, kind in reasons do
				local v = ButtonState.purchase(reason, 100, 0)
				expect(v.kind).to.equal(kind)
				expect(v.enabled).to.equal(false)
			end
			expect(ButtonState.purchase("requires_ship", 3000, 0, { requiresTier = 2 }).args.tier).to.equal(2)
		end)

		it("uses a different color for can / short / cooldown / blocked", function()
			local colors = {
				ButtonState.purchase("ok", 1, 10).color,
				ButtonState.purchase("no_credits", 10, 1).color,
				ButtonState.purchase("ok", 1, 10, { cooldownLeft = 1 }).color,
				ButtonState.purchase("max_level", 1, 10).color,
			}
			local seen = {}
			for _, c in colors do
				expect(seen[c]).to.equal(nil)
				seen[c] = true
				expect(THEME_KEYS[c]).to.equal(true)
			end
		end)

		it("claim buttons: claim / claimed / progress / wait", function()
			expect(ButtonState.claim(true, false).kind).to.equal("claim")
			expect(ButtonState.claim(true, false, nil, nil, 0.3).kind).to.equal("cooldown")
			expect(ButtonState.claim(false, true).kind).to.equal("done")
			local waiting = ButtonState.claim(false, false, 3.7, 5)
			expect(waiting.kind).to.equal("waiting")
			expect(waiting.args.progress).to.equal(3)
			expect(ButtonState.claim(false, false).textKey).to.equal("btn.wait")
		end)

		it("warp button: here / short of fuel / warping / ready", function()
			expect(ButtonState.warp(true, 0, 90).kind).to.equal("done")
			local short = ButtonState.warp(false, 30, 18)
			expect(short.kind).to.equal("short")
			expect(short.args.need).to.equal(12)
			expect(ButtonState.warp(false, 30, 90, true).kind).to.equal("waiting")
			expect(ButtonState.warp(false, nil, 90).kind).to.equal("locked")
			local ready = ButtonState.warp(false, 30, 90)
			expect(ready.enabled).to.equal(true)
			expect(ready.args.fuel).to.equal(30)
		end)

		it("refuel button: full / rescue when broke / cost capped by credits", function()
			expect(ButtonState.refuel(90, 90, 100, 1).kind).to.equal("done")
			local rescue = ButtonState.refuel(0, 90, 0, 1)
			expect(rescue.kind).to.equal("free")
			expect(rescue.enabled).to.equal(true)
			expect(ButtonState.refuel(50, 90, 1000, 2).args.cost).to.equal(80)
			expect(ButtonState.refuel(50, 90, 30, 2).args.cost).to.equal(30)
		end)

		it("contract button turns board reasons into short words", function()
			expect(ButtonState.contract("ok").enabled).to.equal(true)
			expect(ButtonState.contract("ok", 0.2).kind).to.equal("cooldown")
			expect(ButtonState.contract("full").textKey).to.equal("btn.contracts_full")
			expect(ButtonState.contract("no_space").kind).to.equal("short")
			expect(ButtonState.contract("active").kind).to.equal("done")
			expect(ButtonState.contract("cooldown").kind).to.equal("waiting")
			expect(ButtonState.contract("wrong_station").enabled).to.equal(false)
		end)

		it("laser button tells the kid what is going on, with words not only color", function()
			expect(ButtonState.laser(false, false, false, true, false).textKey).to.equal("btn.laser_board")
			expect(ButtonState.laser(true, true, true, true, false).textKey).to.equal("btn.laser_on")
			expect(ButtonState.laser(true, false, false, true, false).textKey).to.equal("btn.laser_no_target")
			expect(ButtonState.laser(true, false, true, false, false).textKey).to.equal("btn.laser_too_hard")
			expect(ButtonState.laser(true, false, true, true, true).textKey).to.equal("btn.laser_full")
			expect(ButtonState.laser(true, false, true, true, false).textKey).to.equal("ui.laser")
			-- 상태마다 색이 다르다(같은 색이면 글자가 달라도 헷갈림)
			local seen = {}
			for _, args in
				{
					{ true, true, true, true, false },
					{ true, false, false, true, false },
					{ true, false, true, false, false },
					{ true, false, true, true, true },
					{ true, false, true, true, false },
				}
			do
				local c = ButtonState.laser(table.unpack(args)).color
				expect(seen[c]).to.equal(nil)
				seen[c] = true
			end
		end)

		it("every button and feedback text exists in Korean and English", function()
			local ko, en = Strings.all("ko"), Strings.all("en")
			for _, list in { ButtonState.TEXT_KEYS, Feedback.TEXT_KEYS } do
				for _, key in list do
					expect(ko[key] ~= nil).to.equal(true)
					expect(en[key] ~= nil).to.equal(true)
				end
			end
		end)
	end)

	describe("Feedback", function()
		it("punch curve starts and ends at 1 and peaks at PUNCH_SCALE", function()
			expect(math.abs(Feedback.punchScale(0) - 1) < 1e-9).to.equal(true)
			expect(math.abs(Feedback.punchScale(1) - 1) < 1e-9).to.equal(true)
			local peak = 0
			for i = 0, 100 do
				peak = math.max(peak, Feedback.punchScale(i / 100))
			end
			expect(math.abs(peak - Juice.PUNCH_SCALE) < 0.005).to.equal(true)
			expect(Feedback.punchScale(-1)).to.equal(1)
			expect(Feedback.punchScale(2)).to.equal(1)
		end)

		it("pitch jitters around the note and is clamped", function()
			expect(Feedback.pitch(1, 0.1, 0.5)).to.equal(1)
			expect(math.abs(Feedback.pitch(1, 0.1, 1) - 1.1) < 1e-9).to.equal(true)
			expect(Feedback.pitch(3, 0, 0.5)).to.equal(2.5)
			expect(Feedback.pitch(0.1, 0, 0.5)).to.equal(0.5)
		end)

		it("laser tick rises with pressure and stays in range", function()
			expect(Feedback.laserTickPitch(0)).to.equal(Juice.LASER_TICK_LOW)
			expect(Feedback.laserTickPitch(1)).to.equal(Juice.LASER_TICK_HIGH)
			expect(Feedback.laserTickPitch(5)).to.equal(Juice.LASER_TICK_HIGH)
			expect(Feedback.laserTickPitch(0.5) > Feedback.laserTickPitch(0.25)).to.equal(true)
		end)

		it("gauge zones: before green, green, too far", function()
			expect(Feedback.gaugeZone(0.2, 0.5, 0.8)).to.equal("low")
			expect(Feedback.gaugeZone(0.5, 0.5, 0.8)).to.equal("green")
			expect(Feedback.gaugeZone(0.8, 0.5, 0.8)).to.equal("green")
			expect(Feedback.gaugeZone(0.81, 0.5, 0.8)).to.equal("over")
			for _, zone in { "low", "green", "over" } do
				expect(Strings.has(Feedback.GAUGE[zone].textKey)).to.equal(true)
			end
		end)

		it("mining verdicts: crack is big and gold, misses tell what to do", function()
			local ok = Feedback.verdict("ok")
			expect(ok.big).to.equal(true)
			expect(ok.textKey).to.equal("msg.crack")
			expect(Feedback.verdict("too_weak").event).to.equal("fizzle")
			expect(Feedback.verdict("too_hard").event).to.equal("deny")
			expect(Feedback.verdict("strange").textKey).to.equal("msg.too_hard")
		end)

		it("credit popup only when credits change, big for 100+", function()
			expect(Feedback.creditPopup(nil, 50)).to.equal(nil)
			expect(Feedback.creditPopup(50, 50)).to.equal(nil)
			local small = Feedback.creditPopup(50, 66)
			expect(small.text).to.equal("+16")
			expect(small.big).to.equal(false)
			expect(Feedback.creditPopup(0, 1500).big).to.equal(true)
			local spent = Feedback.creditPopup(100, 30)
			expect(spent.text).to.equal("-70")
			expect(spent.big).to.equal(false)
		end)

		it("compact numbers stay short", function()
			expect(Feedback.compact(7)).to.equal("7")
			expect(Feedback.compact(1234)).to.equal("1,234")
			expect(Feedback.compact(12345)).to.equal("12.3K")
			expect(Feedback.compact(1234567)).to.equal("1.23M")
			expect(Feedback.compact(-450)).to.equal("-450")
		end)

		it("merges quick collect popups and starts fresh after the window", function()
			local s1, fresh1 = Feedback.merge(nil, 1, 10)
			expect(fresh1).to.equal(true)
			local s2, fresh2 = Feedback.merge(s1, 1, 10.2)
			expect(fresh2).to.equal(false)
			expect(s2.amount).to.equal(2)
			local _, fresh3 = Feedback.merge(s2, 1, 11)
			expect(fresh3).to.equal(true)
			expect(Feedback.collectPopup(s2.amount).text).to.equal("+2")
			expect(Feedback.plunderPopup().text).to.equal("-1")
		end)

		it("particles are capped and unknown events are ignored instead of erroring", function()
			expect(Feedback.event("nope")).to.equal(nil)
			expect(Feedback.sound("nope")).to.equal(nil)
			expect(Feedback.particles("nope")).to.equal(0)
			expect(Feedback.particles("raid_win") <= Juice.PARTICLE_MAX).to.equal(true)
			expect(Feedback.sound("daily")).to.equal(Juice.sounds.reward)
			expect(Feedback.sound("laser_tick")).to.equal(Juice.sounds.laser_tick)
		end)
	end)
end
