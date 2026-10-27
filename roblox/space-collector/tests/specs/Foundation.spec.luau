-- Phase 1 보강: 그동안 직접 테스트가 없던 기반 모듈(이전 엔진, 테이블 유틸, 메모리 저장소, 원격 규칙, 설정 표).
-- 모든 수치는 테스트용 예시 데이터다.
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")
	local Engine = ReplicatedStorage.Shared.Engine
	local Game = ReplicatedStorage.Shared.Game
	local Migrations = require(Engine.Data.Migrations)
	local Table = require(Engine.Util.Table)
	local Validate = require(Engine.Security.Validate)
	local MemoryDataStore = require(ServerScriptService.Server.Engine.MemoryDataStore)
	local SessionStore = require(ServerScriptService.Server.Engine.SessionStore)
	local Remotes = require(Game.Net.Remotes)
	local Tuning = require(Game.Config.Tuning)
	local Boss = require(Game.Config.Boss)
	local Audio = require(Game.Config.Audio)

	describe("Engine/Data/Migrations", function()
		it("runs each step once, in order, and stamps the version", function()
			local order = {}
			local steps = {
				[0] = function(d)
					table.insert(order, 0)
					d.a = 1
				end,
				[1] = function(d)
					table.insert(order, 1)
					d.b = d.a + 1
				end,
			}
			local data = Migrations.run({}, steps, 2, { a = 0, b = 0, c = 3 })
			expect(table.concat(order, ",")).to.equal("0,1")
			expect(data.version).to.equal(2)
			expect(data.b).to.equal(2)
			expect(data.c).to.equal(3)
		end)

		it("skips steps that are already applied", function()
			local ran = false
			local data = Migrations.run({ version = 2 }, {
				[0] = function()
					ran = true
				end,
			}, 2, {})
			expect(ran).to.equal(false)
			expect(data.version).to.equal(2)
		end)

		it("refuses data written by a newer server (rollback safety)", function()
			expect(function()
				Migrations.run({ version = 9 }, {}, 2, {})
			end).to.throw()
		end)

		it("treats a missing or garbage version as 0", function()
			local data = Migrations.run({ version = "x" }, {}, 1, { k = true })
			expect(data.version).to.equal(1)
			expect(data.k).to.equal(true)
		end)
	end)

	describe("Engine/Util/Table", function()
		it("fillDefaults fills nested gaps without touching existing values", function()
			local target = { a = 5, nested = { x = 1 } }
			Table.fillDefaults(target, { a = 0, b = 2, nested = { x = 0, y = 9 }, list = { 1, 2 } })
			expect(target.a).to.equal(5)
			expect(target.b).to.equal(2)
			expect(target.nested.x).to.equal(1)
			expect(target.nested.y).to.equal(9)
			expect(#target.list).to.equal(2)
		end)

		it("fillDefaults copies template tables instead of sharing them", function()
			local template = { list = { 1 } }
			local a, b = {}, {}
			Table.fillDefaults(a, template)
			Table.fillDefaults(b, template)
			table.insert(a.list, 2)
			expect(#b.list).to.equal(1)
			expect(#template.list).to.equal(1)
		end)

		it("deepCopy, count and replaceContents keep table identity rules", function()
			local src = { a = { b = 1 }, c = 2 }
			local copy = Table.deepCopy(src)
			copy.a.b = 99
			expect(src.a.b).to.equal(1)
			expect(Table.count(src)).to.equal(2)
			local target = { old = true }
			local keep = target
			Table.replaceContents(target, { new = 1 })
			expect(keep).to.equal(target)
			expect(target.old).to.equal(nil)
			expect(target.new).to.equal(1)
		end)
	end)

	describe("Server/Engine/MemoryDataStore", function()
		it("stores copies and treats a nil transform result as 'no write'", function()
			local store = MemoryDataStore.new()
			local value = { n = 1 }
			store:SetAsync("k", value)
			value.n = 2
			expect(store:GetAsync("k").n).to.equal(1)
			store:UpdateAsync("k", function()
				return nil
			end)
			expect(store:GetAsync("k").n).to.equal(1)
			local result = store:UpdateAsync("k", function(old)
				old.n += 10
				return old
			end)
			expect(result.n).to.equal(11)
		end)

		it("works as the backing store of a SessionStore (Studio fallback)", function()
			local store = SessionStore.new({ store = MemoryDataStore.new(), jobId = "studio", now = os.time })
			local session = SessionStore.load(store, "player_1", function()
				return { credits = 0 }
			end)
			expect(session).to.be.ok()
			session.data.credits = 7
			expect(SessionStore.save(store, session, true)).to.equal(true)
			local again = SessionStore.load(store, "player_1", function()
				return { credits = 0 }
			end)
			expect(again.data.credits).to.equal(7)
		end)

		it("sorts numeric values for the leaderboard fallback", function()
			local store = MemoryDataStore.new()
			store:SetAsync("1", 5)
			store:SetAsync("2", 50)
			store:SetAsync("3", 20)
			local page = store:GetSortedAsync(false, 2):GetCurrentPage()
			expect(#page).to.equal(2)
			expect(page[1].value).to.equal(50)
			expect(page[2].value).to.equal(20)
		end)
	end)

	describe("Engine/Security/Validate (strings and arrays)", function()
		it("bounds string length", function()
			expect((Validate.string(4)("abcd"))).to.equal(true)
			expect((Validate.string(4)("abcde"))).to.equal(false)
			expect((Validate.string()(""))).to.equal(false)
			expect((Validate.string()(12))).to.equal(false)
		end)

		it("accepts only dense arrays of valid items", function()
			local v = Validate.array(Validate.number(0, 10, true), 3)
			expect((v({ 1, 2, 3 }))).to.equal(true)
			expect((v({ 1, 2, 3, 4 }))).to.equal(false)
			expect((v({ 1, nil, 3 }))).to.equal(false)
			expect((v({ a = 1 }))).to.equal(false)
			expect((v({ 1, 2.5 }))).to.equal(false)
		end)
	end)

	describe("Remotes rule table", function()
		it("has exactly one sane rule per client-to-server remote", function()
			for name in Remotes.ToServer do
				local rule = Remotes.Rules[name]
				expect(rule).to.be.ok()
				expect(rule.capacity >= 1).to.equal(true)
				expect(rule.refill > 0).to.equal(true)
			end
			for name in Remotes.Rules do
				expect(Remotes.ToServer[name]).to.equal(name)
			end
		end)

		it("never overlaps server-to-client names", function()
			for name in Remotes.ToClient do
				expect(Remotes.ToServer[name]).to.equal(nil)
			end
		end)
	end)

	describe("Config sanity (Tuning, Boss, Audio)", function()
		it("uses positive timings and sensible save cadence", function()
			for key, value in Tuning do
				if type(value) == "number" then
					expect(value > 0).to.equal(true)
				else
					expect(type(key)).to.equal("string")
				end
			end
			-- 자동 저장은 Roblox DataStore 키당 쓰기 제한(6초)보다 충분히 길어야 한다
			expect(Tuning.AUTOSAVE_SECONDS >= 30).to.equal(true)
			expect(Tuning.SUCTION_TICK < Tuning.MOVEMENT_CHECK).to.equal(true)
		end)

		it("keeps the boss event short, rewarding and repeatable", function()
			expect(Boss.FIRST_DELAY_SECONDS < Boss.INTERVAL_SECONDS).to.equal(true)
			expect(Boss.DURATION_SECONDS < Boss.INTERVAL_SECONDS).to.equal(true)
			expect(Boss.PARTICIPATION_REWARD > 0).to.equal(true)
			expect(Boss.REWARD_POOL > Boss.PARTICIPATION_REWARD).to.equal(true)
		end)

		it("only lists blank or rbxassetid sound ids (no borrowed audio)", function()
			for _, id in Audio.sounds do
				expect(id == "" or string.match(id, "^rbxassetid://%d+$") ~= nil).to.equal(true)
			end
			for _, color in Audio.effects do
				expect(#color).to.equal(3)
			end
		end)
	end)
end
