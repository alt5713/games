--!strict
-- 부하 벤치마크 모듈: 적 N체 + 유닛 M개 매치를 만들고 고정 스텝 처리 시간을 잰다.
-- CLI: lune run tests/bench/run.luau   /  테스트: specs/Performance.spec.luau
local Loader = require("../lib/Loader")
local Vector3 = require("@lune/roblox").Vector3

local ctx = Loader.new()
local MatchFactory = ctx:shared("Match/MatchFactory")
local UnitDefs = ctx:shared("Units/UnitDefs")
local MapDefs = ctx:shared("Maps/MapDefs")

local Bench = {}

function Bench.setup(enemyCount: number, unitCount: number)
	local loadout = {}
	for _, def in UnitDefs.list do
		if def.levels[1].damage > 0 then
			table.insert(loadout, { defId = def.id, evolved = false })
		end
		if #loadout >= 6 then
			break
		end
	end
	local players = {}
	for uid = 1, 4 do
		table.insert(players, { userId = uid, loadout = loadout })
	end
	local m = MatchFactory.create("rooftop_fest", "endless", players, { maxEnemies = 400 })
	local def = MapDefs.rooftop_fest
	local area = MatchFactory.area("rooftop_fest")
	-- 유닛 배치: 길 근처 격자
	local placed = 0
	local attempt = 0
	for x = def.bounds.minX, def.bounds.maxX, 3 do
		for z = def.bounds.minZ, def.bounds.maxZ, 3 do
			if placed >= unitCount then
				break
			end
			if area.path:distanceToPoint(Vector3.new(x, 0, z)) < 16 then
				attempt += 1
				local uid = attempt % 4 + 1
				m.players[uid].volts = 1e6
				local ok = m:place(uid, (attempt // 4) % #loadout + 1, x, z)
				if ok then
					placed += 1
				end
			end
		end
	end
	-- 적 200체를 경로 전체에 분산 (체력 매우 높게 → 측정 중 죽지 않음)
	m.sim.state = "running"
	m.sim.spawnQueue = {}
	for i = 1, enemyCount do
		local e = m.sim:_spawn({ enemy = "static_blob", hpMult = 1e6, speedMult = 0.2, wave = 1 })
		e.distance = (i / enemyCount) * area.path.length * 0.95
	end
	return m, placed
end

function Bench.run(enemyCount: number, unitCount: number, steps: number)
	local m, placed = Bench.setup(enemyCount, unitCount)
	local t0 = os.clock()
	for _ = 1, steps do
		m:_fixedStep(1 / 20)
	end
	local elapsed = os.clock() - t0
	return { avgMs = elapsed / steps * 1000, placed = placed, enemies = #m.sim.enemies, match = m }
end

return Bench
