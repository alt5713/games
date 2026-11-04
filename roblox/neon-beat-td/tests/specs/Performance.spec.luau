return function()
	local ctx = Loader.new()
	local SnapshotCodec = ctx:shared("Net/SnapshotCodec")

	describe("Server load (200 enemies)", function()
		it("a fixed 1/20s step with 200 enemies and 40 units stays well under budget", function()
			local r = Bench.run(200, 40, 100)
			expect(r.enemies).to.equal(200)
			expect(r.placed >= 40).to.equal(true)
			-- 20Hz 예산 50ms. 여러 매치 동시 실행·Roblox 서버 편차를 고려해 5ms 이하를 목표로 한다.
			expect(r.avgMs < 5).to.equal(true)
		end)
		it("300 enemies (hard cap) still fits the budget", function()
			local r = Bench.run(300, 60, 50)
			expect(r.avgMs < 10).to.equal(true)
		end)
	end)

	describe("SnapshotCodec", function()
		it("round-trips match state", function()
			local r = Bench.run(200, 10, 1)
			local m = r.match
			m.sim.wave = 17
			m.sim.lives = 42
			m.sim.timer = 3.5
			local buf = SnapshotCodec.encode(m)
			local snap = SnapshotCodec.decode(buf)
			expect(snap.wave).to.equal(17)
			expect(snap.lives).to.equal(42)
			expect(snap.totalWaves).to.equal(nil) -- 무한 모드
			expect(snap.timer).to.near(3.5, 1e-6)
			expect(snap.status).to.equal(m.status)
			expect(#snap.enemies).to.equal(200)
			local e = m.sim.enemies[7]
			expect(snap.enemies[7][1]).to.equal(e.id)
			expect(snap.enemies[7][2]).to.equal(e.def.index)
			expect(snap.enemies[7][3]).to.near(e.distance, 1e-3)
			expect(snap.enemies[7][4] > 0 and snap.enemies[7][4] <= 1).to.equal(true)
		end)
		it("200 enemies fit in about 2 KB", function()
			local r = Bench.run(200, 0, 1)
			local size = buffer.len(SnapshotCodec.encode(r.match))
			expect(size).to.equal(SnapshotCodec.HEADER + 200 * SnapshotCodec.PER_ENEMY)
			expect(size <= 2100).to.equal(true)
		end)
		it("encoding is cheap enough to run every 100ms for many matches", function()
			local r = Bench.run(200, 0, 1)
			local t0 = os.clock()
			for _ = 1, 200 do
				SnapshotCodec.encode(r.match)
			end
			local avgMs = (os.clock() - t0) / 200 * 1000
			expect(avgMs < 1).to.equal(true)
		end)
		it("decode rejects malformed buffers", function()
			expect(SnapshotCodec.decode(nil)).to.equal(nil)
			expect(SnapshotCodec.decode("abc")).to.equal(nil)
			expect(SnapshotCodec.decode(buffer.create(3))).to.equal(nil)
			local b = buffer.create(16)
			buffer.writeu8(b, 0, 1)
			buffer.writeu16(b, 14, 500) -- 적 500체라고 거짓 표기
			expect(SnapshotCodec.decode(b)).to.equal(nil)
		end)
	end)
end
