return function()
	local ctx = Loader.new()
	local BeatClock = ctx:shared("Beat/BeatClock")
	local BeatSync = ctx:shared("Beat/BeatSync")
	local Rng = ctx:shared("Util/Rng")

	describe("BeatClock", function()
		it("integer beat math has no drift over 10 hours", function()
			for _, bpm in { 100, 120, 128 } do
				local steps = 10 * 3600 * BeatClock.STEP_RATE
				-- 실수 누적(예전 방식)은 오차가 쌓이지만 정수 계산은 정확
				local exact = BeatClock.beatIndex(steps, bpm)
				expect(exact).to.equal(math.floor(10 * 3600 * bpm / 60 + 1e-9))
				local acc = 0
				for _ = 1, steps // 1000 do
					acc += (1 / BeatClock.STEP_RATE) * 1000 * (bpm / 60)
				end
				expect(BeatClock.beatPosition(steps, bpm)).to.near(acc, 1e-3)
			end
		end)

		it("marks beat starts exactly once per beat", function()
			local starts = 0
			for steps = 1, 60 * BeatClock.STEP_RATE do
				if BeatClock.isBeatStart(steps, 128) then
					starts += 1
				end
			end
			expect(starts).to.equal(128)
		end)

		it("drops every DROP_EVERY beats, never on beat 0", function()
			expect(BeatClock.isDrop(0)).to.equal(false)
			expect(BeatClock.isDrop(BeatClock.DROP_EVERY)).to.equal(true)
			expect(BeatClock.isDrop(BeatClock.DROP_EVERY + 1)).to.equal(false)
		end)

		it("judges with latency compensation", function()
			-- 120BPM: 박 = 0.5초. 박 10 에 정확히 눌렀고 100ms 뒤 서버 도착
			local pos = 10 + 0.1 / 0.5
			expect((BeatClock.judge(10, pos, 120, 1, 0.1))).to.equal("perfect")
			-- 보정이 없으면 100ms 오차 → good
			expect((BeatClock.judge(10, pos, 120, 1, 0))).to.equal("good")
			-- 200ms 이상 어긋나면 miss
			expect((BeatClock.judge(10, 10 + 0.25 / 0.5, 120, 1, 0))).to.equal("miss")
			-- 지연 보정은 상한이 있다 (거짓 핑으로 창을 늘릴 수 없음)
			expect((BeatClock.judge(10, 10 + 2.0, 120, 1, 5))).to.equal("miss")
		end)
	end)

	describe("BeatSync (client)", function()
		local function simulate(opts)
			local bpm = opts.bpm or 120
			local sync = BeatSync.new(bpm)
			local rng = Rng.new(opts.seed or 7)
			local serverTime = 0
			local clientTime = 0
			local frame = 1 / 60
			local maxErrAfter = 0
			local beats = {}
			local inflight = {}
			local nextSnap = 0
			local speed = opts.speed or 1
			while clientTime < (opts.duration or 20) do
				clientTime += frame
				serverTime = clientTime -- GetServerTimeNow 는 동기화된 시계
				if serverTime >= nextSnap then
					nextSnap += 0.1
					local steps = math.floor(serverTime * BeatClock.STEP_RATE * speed)
					local latency = (opts.minLat or 0.05) + rng:next() * (opts.jitter or 0.2)
					table.insert(inflight, { at = serverTime + latency, steps = steps, sentAt = serverTime })
				end
				local i = 1
				while i <= #inflight do
					local s = inflight[i]
					if s.at <= clientTime then
						sync:onSnapshot(s.steps, s.sentAt, clientTime, speed, true)
						table.remove(inflight, i)
					else
						i += 1
					end
				end
				local pos, newBeat = sync:update(frame)
				if newBeat then
					table.insert(beats, newBeat)
				end
				if clientTime > 3 then
					local truth = clientTime * bpm / 60 * speed
					maxErrAfter = math.max(maxErrAfter, math.abs(pos - truth) * 60 / bpm / speed)
				end
			end
			return maxErrAfter, beats
		end

		it("converges under 50–250ms jittery latency (error < 40ms)", function()
			local err = simulate({ minLat = 0.05, jitter = 0.2 })
			expect(err < 0.04).to.equal(true)
		end)

		it("stays in sync at 2x speed and 128 BPM", function()
			local err = simulate({ bpm = 128, speed = 2, minLat = 0.08, jitter = 0.1 })
			expect(err < 0.04).to.equal(true)
		end)

		it("emits every beat exactly once, in order (no double pulses)", function()
			local _, beats = simulate({ duration = 30, jitter = 0.3 })
			for i = 2, #beats do
				expect(beats[i]).to.equal(beats[i - 1] + 1)
			end
			expect(#beats >= 55).to.equal(true)
		end)

		it("snaps when far off and does not advance while paused", function()
			local sync = BeatSync.new(120)
			sync:onSnapshot(100, 10, 10, 1, true) -- 박 10 (100스텝 = 5초)
			local pos = sync:update(0)
			expect(pos).to.near(10, 1e-6)
			sync:onSnapshot(300, 20, 20, 1, false) -- 박 30, 일시정지
			local p1 = sync:update(1)
			local p2 = sync:update(1)
			expect(p1).to.near(30, 1e-6)
			expect(p2).to.near(30, 1e-6)
		end)

		it("nearestBeat rounds to the closest beat", function()
			local sync = BeatSync.new(120)
			sync:onSnapshot(125, 0, 0, 1, false) -- 12.5
			sync:update(0)
			expect(sync:nearestBeat()).to.equal(13)
		end)
	end)
end
