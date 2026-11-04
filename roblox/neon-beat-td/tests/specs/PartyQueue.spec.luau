return function()
	local ctx = Loader.new()
	local PartyQueue = ctx:shared("Lobby/PartyQueue")
	local pads = {
		{ id = "a", mapId = "neon_avenue", modeId = "normal" },
		{ id = "b", mapId = "subway_echo", modeId = "hard" },
	}

	describe("PartyQueue", function()
		it("starts countdown on first join and launches when it ends", function()
			local q = PartyQueue.new(pads, 10)
			expect(q:join(1, "a")).to.equal(true)
			expect(q:getPad("a").timer).to.equal(10)
			expect(#q:update(5)).to.equal(0)
			local launches = q:update(5.1)
			expect(#launches).to.equal(1)
			expect(launches[1].mapId).to.equal("neon_avenue")
			expect(launches[1].userIds[1]).to.equal(1)
			expect(#q:getPad("a").members).to.equal(0)
		end)

		it("moves a player between pads and resets empty pads", function()
			local q = PartyQueue.new(pads, 10)
			q:join(1, "a")
			q:join(1, "b")
			expect(#q:getPad("a").members).to.equal(0)
			expect(q:getPad("a").timer).to.equal(nil)
			expect(#q:getPad("b").members).to.equal(1)
		end)

		it("caps party at 4 and shortens the countdown when full", function()
			local q = PartyQueue.new(pads, 10)
			for uid = 1, 4 do
				expect(q:join(uid, "a")).to.equal(true)
			end
			local ok, err = q:join(5, "a")
			expect(ok).to.equal(false)
			expect(err).to.equal("pad_full")
			expect(q:getPad("a").timer).to.equal(3)
		end)

		it("rejects unknown pads", function()
			local q = PartyQueue.new(pads, 10)
			local ok, err = q:join(1, "zzz")
			expect(ok).to.equal(false)
			expect(err).to.equal("bad_pad")
		end)

		it("leave clears membership", function()
			local q = PartyQueue.new(pads, 10)
			q:join(1, "a")
			q:leave(1)
			q:leave(1) -- idempotent
			expect(#q:update(20)).to.equal(0)
		end)
	end)

	describe("TeleportData", function()
		it("round-trips valid data", function()
			local data = PartyQueue.buildTeleportData({
				padId = "b",
				mapId = "subway_echo",
				modeId = "hard",
				userIds = { 7, 8 },
			})
			local parsed = PartyQueue.parseTeleportData(data)
			expect(parsed.mapId).to.equal("subway_echo")
			expect(parsed.modeId).to.equal("hard")
			expect(#parsed.party).to.equal(2)
		end)
		it("sanitizes spoofed data", function()
			local parsed = PartyQueue.parseTeleportData({
				v = 1,
				mapId = "../../evil",
				modeId = "godmode",
				party = { 1, -5, 2.5, "x", 3, 4, 5, 6 },
			})
			expect(parsed.mapId).to.equal("neon_avenue")
			expect(parsed.modeId).to.equal("normal")
			expect(#parsed.party).to.equal(4) -- 유효한 1, 3, 4, 5 (최대 4명)
			expect(parsed.party[4]).to.equal(5)
		end)
		it("handles garbage", function()
			expect(PartyQueue.parseTeleportData(nil).modeId).to.equal("normal")
			expect(PartyQueue.parseTeleportData("x").mapId).to.equal("neon_avenue")
		end)
	end)
end
