return function()
	local ServerScriptService = game:GetService("ServerScriptService")
	local Shared = game:GetService("ReplicatedStorage").Shared
	local MoveCheck = require(Shared.Engine.Security.MoveCheck)
	local RemoteGuard = require(ServerScriptService.Server.Engine.RemoteGuard)
	local Remotes = require(Shared.Game.Net.Remotes)

	local function guardWith(clock)
		local violations = {}
		local guard = RemoteGuard.new({
			now = function()
				return clock.t
			end,
			onViolation = function(_player, remote, kind)
				table.insert(violations, remote .. ":" .. kind)
			end,
		})
		return guard, violations
	end

	describe("remote validation", function()
		it("every ToServer remote has a rule", function()
			for name in Remotes.ToServer do
				expect(Remotes.Rules[name]).to.be.ok()
			end
		end)

		it("Action accepts only known action names and nothing extra", function()
			local clock = { t = 0 }
			local guard, violations = guardWith(clock)
			local calls = {}
			local handler = RemoteGuard.wrap(guard, "Action", Remotes.Rules.Action, function(_p, action)
				table.insert(calls, action)
			end)
			local player = { UserId = 1 }
			expect(handler(player, "light")).to.equal(true)
			clock.t += 1
			expect(handler(player, "teleport")).to.equal(false)
			expect(handler(player, 5)).to.equal(false)
			expect(handler(player, "light", { damage = 9999 })).to.equal(false)
			expect(#calls).to.equal(1)
			expect(#violations).to.equal(3)
		end)

		it("rate limits action spam", function()
			local clock = { t = 0 }
			local guard, violations = guardWith(clock)
			local handler = RemoteGuard.wrap(guard, "Action", Remotes.Rules.Action, function() end)
			local player = { UserId = 1 }
			local accepted = 0
			for _ = 1, 50 do
				if handler(player, "light") then
					accepted += 1
				end
			end
			expect(accepted).to.equal(Remotes.Rules.Action.capacity)
			expect(violations[#violations]).to.equal("Action:rate")
		end)

		it("rejects non-integer slots and unknown cosmetics", function()
			local clock = { t = 0 }
			local guard = guardWith(clock)
			local slot = RemoteGuard.wrap(guard, "SelectSlot", Remotes.Rules.SelectSlot, function() end)
			local equip = RemoteGuard.wrap(guard, "Equip", Remotes.Rules.Equip, function() end)
			local player = { UserId = 1 }
			expect(slot(player, 1.5)).to.equal(false)
			expect(slot(player, 4)).to.equal(false)
			expect(slot(player, 2)).to.equal(true)
			expect(equip(player, "cloak", "dawn_cloak")).to.equal(true)
			expect(equip(player, "hat", "dawn_cloak")).to.equal(false)
			expect(equip(player, "cloak", string.rep("a", 500))).to.equal(false)
		end)
	end)

	describe("movement sanity check", function()
		it("allows walking and rolling speed, rewinds sustained teleporting", function()
			local state = MoveCheck.new(0, 0, 0)
			local dt = 1 / 30
			local z = 0
			for _ = 1, 30 do
				z += 34 * dt
				expect(MoveCheck.step(state, 0, 0, z, dt, 48, 6)).to.equal("ok")
			end
			local verdict
			for i = 1, 6 do
				verdict = MoveCheck.step(state, 0, 0, z + i * 20, dt, 48, 6)
			end
			expect(verdict).to.equal("rewind")
			expect(state.goodZ).to.equal(z)
		end)

		it("one lag spike is only suspect and falling is allowed", function()
			local state = MoveCheck.new(0, 50, 0)
			expect(MoveCheck.step(state, 0, 50, 20, 1 / 30, 48, 6)).to.equal("suspect")
			expect(MoveCheck.step(state, 0, 45, 20.5, 1 / 30, 48, 6)).to.equal("ok")
			expect(MoveCheck.step(state, 0, 0, 20.5, 0.25, 48, 6)).to.equal("ok")
		end)

		it("server teleports reset the reference point", function()
			local state = MoveCheck.new(0, 0, 0)
			MoveCheck.teleport(state, 500, 0, 500)
			expect(MoveCheck.step(state, 500, 0, 500.5, 1 / 30, 48, 6)).to.equal("ok")
		end)
	end)
	describe("quality phase 8: every remote guarded, frame loops throttled, duels stay fair", function()
		local Throttle = require(Shared.Engine.Util.Throttle)
		local fs = LUNE_FS

		local function readAll(dir, out)
			out = out or {}
			for _, entry in fs.readDir(dir) do
				local path = dir .. "/" .. entry
				if fs.isDir(path) then
					readAll(path, out)
				elseif entry:match("%.luau$") then
					out[path] = fs.readFile(path)
				end
			end
			return out
		end

		it("each ToServer remote has exactly one server handler and a bounded rate limit", function()
			local handlers = {}
			for _, source in readAll("src/server") do
				for name in source:gmatch('NetService%.on%("(%w+)"') do
					handlers[name] = (handlers[name] or 0) + 1
				end
			end
			for name in Remotes.ToServer do
				expect(handlers[name]).to.equal(1)
				local rule = Remotes.Rules[name]
				expect(rule.capacity >= 1 and rule.capacity <= 10).to.equal(true)
				expect(rule.refill > 0 and rule.refill <= 8).to.equal(true)
			end
			for name in handlers do
				expect(Remotes.ToServer[name]).to.be.ok() -- 목록에 없는 원격 핸들러 없음
			end
		end)

		it("new remotes take no amounts: a quest claim is an index, a wish has no arguments", function()
			local clock = { t = 0 }
			local guard, violations = guardWith(clock)
			local claims, wishes = 0, 0
			local claim = RemoteGuard.wrap(guard, "ClaimQuest", Remotes.Rules.ClaimQuest, function()
				claims += 1
			end)
			local wish = RemoteGuard.wrap(guard, "EmberWish", Remotes.Rules.EmberWish, function()
				wishes += 1
			end)
			local player = { UserId = 9 }
			expect(claim(player, 2)).to.equal(true)
			expect(claim(player, 2, { embers = 9999 })).to.equal(false)
			expect(claim(player, 0)).to.equal(false)
			expect(wish(player)).to.equal(true)
			expect(wish(player, "legendary")).to.equal(false)
			for _ = 1, 20 do
				wish(player)
			end
			expect(wishes >= 1 and wishes <= Remotes.Rules.EmberWish.capacity).to.equal(true) -- 연타는 토큰 버킷이 막음
			expect(claims).to.equal(1)
			expect(#violations > 3).to.equal(true)
		end)

		it("throttle: runs hz times a second, does not pile up after a long frame", function()
			local t = Throttle.new(10)
			local runs = 0
			for _ = 1, 60 do
				if Throttle.tick(t, 1 / 60) then
					runs += 1
				end
			end
			expect(runs >= 9 and runs <= 10).to.equal(true)
			local hits = 0
			if Throttle.tick(t, 5) then
				hits += 1
			end
			for _ = 1, 3 do
				if Throttle.tick(t, 0.001) then
					hits += 1
				end
			end
			expect(hits <= 2).to.equal(true)
		end)

		it("client frame loops are throttled (except the few that must run every frame)", function()
			-- 매 프레임이어야 하는 것: 구르기 속도(Input), 카메라 흔들림(Juice)
			local allowed =
				{ ["src/client/Controllers/Input.luau"] = 1, ["src/client/Controllers/Juice.luau"] = 1 }
			for path, source in readAll("src/client") do
				local loops = 0
				for _ in source:gmatch("Heartbeat:Connect") do
					loops += 1
				end
				for _ in source:gmatch("RenderStepped:Connect") do
					loops += 1
				end
				local throttled = 0
				for _ in source:gmatch("Throttle%.tick") do
					throttled += 1
				end
				if loops - throttled > (allowed[path] or 0) then
					error(path .. ": unthrottled frame loop")
				end
			end
		end)

		it(
			"feel/guide/daily code on the client never sends gameplay numbers; duels ignore the lantern cheer",
			function()
				for _, name in { "Juice", "ActionBar", "Guide" } do
					local source = fs.readFile("src/client/Controllers/" .. name .. ".luau")
					expect(source:find("Net.send", 1, true)).to.equal(nil)
				end
				local daily = fs.readFile("src/client/Controllers/DailyPanel.luau")
				for remote in daily:gmatch('Net%.send%("(%w+)"') do
					expect(remote).to.equal("ClaimQuest")
				end
				local duel = fs.readFile("src/server/Services/DuelService.luau")
				expect(duel:find("Cheer", 1, true)).to.equal(nil)
				expect(duel:find("PVP_DUEL_LEVEL", 1, true) ~= nil).to.equal(true)
				-- 서버 권위 히트 판정: 전투 원격은 행동 이름(문자열 하나)만 받는다
				expect(#Remotes.Rules.Action.args).to.equal(1)
				expect(#Remotes.Rules.Guard.args).to.equal(1)
			end
		)
	end)
end
