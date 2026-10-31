-- Quality Phase 2: 손맛 — 연출 파라미터(Config/Juice), 버튼 상태 판정(Ui/ButtonState), 팝업·펀치 판정(Ui/Feedback).
-- 모든 수치는 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Game = ReplicatedStorage.Shared.Game
	local Juice = require(Game.Config.Juice)
	local Audio = require(Game.Config.Audio)
	local ButtonState = require(Game.Ui.ButtonState)
	local Feedback = require(Game.Ui.Feedback)
	local Strings = require(Game.Locale.Strings)

	-- 서버가 Effect 원격으로 보내는 이름 + 클라이언트가 스스로 내는 이름
	local SERVER_EFFECTS =
		{ "pop", "discovery", "sell", "upgrade", "warp", "boss_appear", "boss_break", "daily", "tank_full" }
	local CLIENT_EFFECTS = { "launch", "click", "deny", "boss_hit" }
	local PUNCH_TARGETS = { credits = true, tank = true, suck = true, objective = true }

	describe("Juice config", function()
		it("has an event spec for every effect the server or client plays", function()
			for _, list in { SERVER_EFFECTS, CLIENT_EFFECTS } do
				for _, name in list do
					expect(Juice.events[name]).to.be.ok()
				end
			end
		end)

		it("only uses Roblox built-in sounds, with sane volume and pitch", function()
			for name, spec in Juice.sounds do
				expect(string.match(spec.id, "^rbxasset://sounds/[%w_]+%.%a+$") ~= nil).to.equal(true)
				expect(spec.volume > 0 and spec.volume <= 1).to.equal(true)
				expect(#spec.notes >= 1).to.equal(true)
				for _, note in spec.notes do
					expect(note >= 0.5 and note <= 2.5).to.equal(true)
				end
				expect(spec.jitter >= 0 and spec.jitter < 0.3).to.equal(true)
				-- 아르페지오는 0.4초 안에 끝난다(동작 순간과 겹치게)
				expect(spec.gap * (#spec.notes - 1) <= 0.4).to.equal(true)
				expect(type(name)).to.equal("string")
			end
			-- 업로드 id 자리(Audio)는 그대로 비어 있거나 rbxassetid (Foundation.spec 과 같은 규칙)
			for _, id in Audio.sounds do
				expect(id == "" or string.match(id, "^rbxassetid://%d+$") ~= nil).to.equal(true)
			end
		end)

		it("links every event to a known sound, color and punch target", function()
			for name, event in Juice.events do
				if event.sound then
					expect(Juice.sounds[event.sound]).to.be.ok()
				end
				expect(#event.color).to.equal(3)
				expect(event.particles >= 0 and event.particles <= 100).to.equal(true)
				if event.punch then
					expect(PUNCH_TARGETS[event.punch]).to.equal(true)
				end
				expect(type(name)).to.equal("string")
			end
		end)

		it("keeps timings short and the pools small", function()
			expect(Juice.PUNCH_SCALE > 1 and Juice.PUNCH_SCALE <= 1.25).to.equal(true)
			expect(Juice.PUNCH_SECONDS > 0 and Juice.PUNCH_SECONDS <= 0.4).to.equal(true)
			expect(Juice.POPUP_SECONDS <= 1.5).to.equal(true)
			expect(Juice.PARTICLE_POOL >= 2 and Juice.PARTICLE_POOL <= 12).to.equal(true)
			expect(Juice.POPUP_MAX >= 2 and Juice.POPUP_MAX <= 12).to.equal(true)
			-- 버튼 쿨다운은 짧아야 아이가 답답하지 않다
			expect(Juice.BUTTON_COOLDOWN > 0 and Juice.BUTTON_COOLDOWN <= 0.6).to.equal(true)
			expect(Juice.MASTER_VOLUME > 0 and Juice.MASTER_VOLUME <= 1).to.equal(true)
		end)
	end)

	describe("ButtonState", function()
		it("ready shows the cost, free says free", function()
			local ready = ButtonState.purchase("ok", 50, 120)
			expect(ready.kind).to.equal("ready")
			expect(ready.enabled).to.equal(true)
			expect(ready.args.cost).to.equal(50)
			expect(ButtonState.purchase("ok", 80, 0, { free = true }).kind).to.equal("free")
		end)

		it("short says exactly how much is missing and is not pressable", function()
			local short = ButtonState.purchase("no_credits", 73, 50)
			expect(short.kind).to.equal("short")
			expect(short.enabled).to.equal(false)
			expect(short.args.need).to.equal(23)
			expect(Strings.format(short.textKey, short.args)).to.equal("23 모자라요")
		end)

		it("cooldown blocks a ready button only", function()
			expect(ButtonState.purchase("ok", 50, 100, { cooldownLeft = 0.2 }).kind).to.equal("cooldown")
			expect(ButtonState.purchase("ok", 50, 100, { cooldownLeft = 0.2 }).enabled).to.equal(false)
			expect(ButtonState.purchase("no_credits", 50, 0, { cooldownLeft = 0.2 }).kind).to.equal("short")
			expect(ButtonState.cooldownLeft(nil, 10, 0.45)).to.equal(0)
			expect(math.abs(ButtonState.cooldownLeft(10, 10.2, 0.45) - 0.25) < 1e-9).to.equal(true)
			expect(ButtonState.cooldownLeft(10, 11, 0.45)).to.equal(0)
		end)

		it("maps every server reason to a readable, non-pressable state", function()
			local cases = {
				max_level = "maxed",
				ship_cap = "locked",
				requires_ship = "locked",
				requires_zone = "locked",
				locked = "locked",
				owned = "done",
				unlocked = "done",
				unknown_axis = "locked",
			}
			for status, kind in cases do
				local view = ButtonState.purchase(status, 10, 0)
				expect(view.kind).to.equal(kind)
				expect(view.enabled).to.equal(false)
			end
			local tier = ButtonState.purchase("requires_ship", 2500, 0, { requiresTier = 2 })
			expect(tier.textKey).to.equal("btn.need_tier")
			expect(tier.args.tier).to.equal(2)
		end)

		it("uses a different color for can / short / cooldown / blocked", function()
			local seen = {}
			for _, kind in { "ready", "short", "cooldown", "locked" } do
				local color = ButtonState.COLORS[kind]
				expect(seen[color]).to.equal(nil)
				seen[color] = true
			end
			for _, color in ButtonState.COLORS do
				expect(type(color)).to.equal("string")
			end
		end)

		it("claim buttons: claim / claimed / progress / wait", function()
			expect(ButtonState.claim(true, false).kind).to.equal("claim")
			expect(ButtonState.claim(true, false).enabled).to.equal(true)
			expect(ButtonState.claim(true, false, nil, nil, 0.1).kind).to.equal("cooldown")
			expect(ButtonState.claim(false, true).kind).to.equal("done")
			local progress = ButtonState.claim(false, false, 3.7, 5)
			expect(progress.kind).to.equal("waiting")
			expect(Strings.format(progress.textKey, progress.args)).to.equal("3 / 5")
			expect(ButtonState.claim(false, false).textKey).to.equal("btn.wait")
		end)

		it("suck button tells the kid what is going on", function()
			expect(ButtonState.suck(false, false, false).textKey).to.equal("btn.suck_board")
			expect(ButtonState.suck(true, true, true).textKey).to.equal("btn.suck_full")
			expect(ButtonState.suck(true, true, false).textKey).to.equal("btn.suck_on")
			expect(ButtonState.suck(true, false, false).textKey).to.equal("ui.suck")
		end)

		it("every button text exists in Korean and English", function()
			for _, key in ButtonState.TEXT_KEYS do
				expect(Strings.has(key)).to.equal(true)
				expect(Strings.getIn("en", key) ~= Strings.getIn("ko", key) or key == "btn.progress").to.equal(
					true
				)
			end
		end)
	end)

	describe("Feedback", function()
		it("punch curve starts and ends at 1 and peaks at PUNCH_SCALE", function()
			expect(Feedback.punchScale(0)).to.equal(1)
			expect(math.abs(Feedback.punchScale(1) - 1) < 1e-9).to.equal(true)
			local peak = 0
			for i = 0, 100 do
				peak = math.max(peak, Feedback.punchScale(i / 100))
			end
			expect(math.abs(peak - Juice.PUNCH_SCALE) < 0.005).to.equal(true)
			expect(Feedback.punchScale(-1)).to.equal(1)
			expect(Feedback.punchScale(5)).to.equal(Feedback.punchScale(1))
		end)

		it("pitch jitters around the note and is clamped", function()
			expect(Feedback.pitch(1, 0.1, 0.5)).to.equal(1)
			expect(math.abs(Feedback.pitch(1, 0.1, 1) - 1.1) < 1e-9).to.equal(true)
			expect(math.abs(Feedback.pitch(1, 0.1, 0) - 0.9) < 1e-9).to.equal(true)
			expect(Feedback.pitch(3, 0, 0.5)).to.equal(2.5)
			expect(Feedback.pitch(0.1, 0, 0.5)).to.equal(0.5)
		end)

		it("credit popup only when credits change, big for 100+", function()
			expect(Feedback.creditPopup(nil, 50)).to.equal(nil)
			expect(Feedback.creditPopup(50, 50)).to.equal(nil)
			local up = Feedback.creditPopup(50, 62) :: any
			expect(up.text).to.equal("+12")
			expect(up.big).to.equal(false)
			expect((Feedback.creditPopup(0, 1500) :: any).text).to.equal("+1,500")
			expect((Feedback.creditPopup(0, 1500) :: any).big).to.equal(true)
			expect((Feedback.creditPopup(100, 50) :: any).text).to.equal("-50")
		end)

		it("compact numbers stay short", function()
			expect(Feedback.compact(7)).to.equal("7")
			expect(Feedback.compact(9999)).to.equal("9,999")
			expect(Feedback.compact(12345)).to.equal("12.3K")
			expect(Feedback.compact(1234567)).to.equal("1.23M")
			expect(Feedback.compact(-2500)).to.equal("-2,500")
		end)

		it("merges quick collect popups and starts fresh after the window", function()
			local state, fresh = Feedback.merge(nil, 1, 10)
			expect(fresh).to.equal(true)
			state, fresh = Feedback.merge(state, 2, 10.2)
			expect(fresh).to.equal(false)
			expect(state.amount).to.equal(3)
			state, fresh = Feedback.merge(state, 1, 11)
			expect(fresh).to.equal(true)
			expect(state.amount).to.equal(1)
			expect(Feedback.collectPopup(2).text).to.equal("+2")
		end)

		it("boss hit popup shows whole damage only when hp drops", function()
			expect(Feedback.bossHitPopup(nil, 100)).to.equal(nil)
			expect(Feedback.bossHitPopup(100, 100)).to.equal(nil)
			expect(Feedback.bossHitPopup(100, 120)).to.equal(nil)
			expect((Feedback.bossHitPopup(100, 93.6) :: any).text).to.equal("-6")
			expect((Feedback.bossHitPopup(100, 70) :: any).big).to.equal(true)
		end)

		it("unknown events are ignored instead of erroring", function()
			expect(Feedback.event("no_such_effect")).to.equal(nil)
			expect(Feedback.sound("no_such_effect")).to.equal(nil)
			expect(Feedback.sound("pop")).to.be.ok()
		end)
	end)
end
