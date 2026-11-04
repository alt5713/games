--!strict
-- 밸런스 시뮬레이션: `lune run tools/balance_sim.luau [--check] [--markdown] [--quick]`
-- (프로젝트 루트에서 실행)
--  1) 정적 표: 타워 비용·DPS·효율, 웨이브 난이도 곡선(필요 DPS vs 쓸 수 있는 볼트), 보석 경제
--  2) 동적 검증: 실제 MatchState(서버와 같은 코드)로 봇이 맵×모드×로드아웃×파티 크기를 플레이
--  3) --check: 설계 기준(아래 TARGETS)을 벗어나면 종료 코드 1
-- 모든 수치는 예시 데이터이며, 이 스크립트는 "곡선의 모양"과 상대 비교를 검증한다.

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local Loader = require("../tests/lib/Loader")

local ctx = Loader.new()
local EnemyDefs = ctx:shared("Sim/EnemyDefs")
local MapDefs = ctx:shared("Maps/MapDefs")
local MatchFactory = ctx:shared("Match/MatchFactory")
local MatchState = ctx:shared("Match/MatchState")
local ModeDefs = ctx:shared("Sim/ModeDefs")
local Quests = ctx:shared("Meta/Quests")
local Summon = ctx:shared("Meta/Summon")
local UnitDefs = ctx:shared("Units/UnitDefs")
local Waves = ctx:shared("Sim/Waves")

local args = {}
for _, a in process.args do
	args[a] = true
end
local CHECK = args["--check"]
local QUICK = args["--quick"] or CHECK

local out: { string } = {}
local function emit(line: string)
	table.insert(out, line)
end
local failures: { string } = {}
local function expectThat(cond: boolean, msg: string)
	if not cond then
		table.insert(failures, msg)
	end
end

local function fmt(n: number, digits: number?): string
	return string.format("%." .. tostring(digits or 1) .. "f", n)
end

-- ---------------------------------------------------------------------------
-- 1. 타워 표
-- ---------------------------------------------------------------------------
-- 범위 공격의 기대 타격 수: 웨이브 밀도 기준 간단 근사 (반경 4 → 약 2.2체)
local function splashTargets(splash: number): number
	if splash <= 0 then
		return 1
	end
	return math.min(1 + splash * 0.3, 4)
end

local function effectiveDps(s: any): number
	if s.damage <= 0 then
		return 0
	end
	return s.damage / s.cooldown * splashTargets(s.splash)
end

emit("### 타워 (비트 유닛) — 비용·DPS·효율 (예시 데이터)")
emit("")
emit(
	"| 유닛 | 등급 | 배치 비용 | Lv1 DPS | Lv1 DPS/100볼트 | Lv5 누적 비용 | Lv5 DPS | Lv5 DPS/100볼트 | 사거리 Lv1→5 | 특성 |"
)
emit("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
local effL1: { [string]: number } = {}
for _, def in UnitDefs.list do
	local l1 = def.levels[1]
	local l5 = def.levels[UnitDefs.MAX_LEVEL]
	local total = UnitDefs.totalSpent(def, UnitDefs.MAX_LEVEL)
	local d1, d5 = effectiveDps(l1), effectiveDps(l5)
	local trait = if l1.income > 0
		then string.format("웨이브당 %d 볼트 (Lv5 %d)", l1.income, l5.income)
		elseif l1.slow > 0 then string.format(
			"범위 %g, 감속 %d%%",
			l1.splash,
			math.floor((1 - l1.slow) * 100 + 0.5)
		)
		elseif l1.splash > 0 then string.format("범위 %g", l1.splash)
		else "단일"
	effL1[def.id] = d1 / l1.cost * 100
	emit(
		string.format(
			"| %s | %s | %d | %s | %s | %d | %s | %s | %g→%g | %s |",
			def.name.ko,
			({ common = "일반", rare = "희귀", epic = "영웅", legendary = "전설" } :: any)[def.rarity],
			l1.cost,
			fmt(d1),
			fmt(d1 / l1.cost * 100, 2),
			total,
			fmt(d5),
			fmt(d5 / total * 100, 2),
			l1.range,
			l5.range,
			trait
		)
	)
end
emit("")
emit(
	"범위 유닛 DPS 는 기대 타격 수(1 + 반경×0.3, 최대 4)를 곱한 값. 코러스 엔젤은 공격 대신 수입."
)
emit("")

-- 효율 검사: 공격 유닛 Lv1 DPS/100볼트 가 중앙값의 0.5~2.0배 안
do
	local vals = {}
	for id, v in effL1 do
		if v > 0 and id ~= "echo_sniper" then -- 스나이퍼는 사거리 40 으로 효율을 맞바꾼다
			table.insert(vals, v)
		end
	end
	table.sort(vals)
	local median = vals[(#vals + 1) // 2]
	for id, v in effL1 do
		if v > 0 and id ~= "echo_sniper" then
			expectThat(
				v >= median * 0.5 and v <= median * 2.0,
				string.format("%s Lv1 효율 %.2f 가 중앙값 %.2f 의 0.5~2배 밖", id, v, median)
			)
		end
	end
	-- 농장형 회수 기간: 배치 비용을 3~8 웨이브 안에 회수
	local angel = UnitDefs.byId.chorus_angel.levels[1]
	local payback = angel.cost / angel.income
	expectThat(payback >= 3 and payback <= 8, "코러스 엔젤 회수 기간 " .. payback .. " 웨이브")
end

-- ---------------------------------------------------------------------------
-- 2. 웨이브 난이도 곡선
-- ---------------------------------------------------------------------------
local refPathLength = MatchFactory.area("neon_avenue").path.length

local function waveStats(modeId: string, n: number)
	local w = Waves.generate(modeId, n)
	local hp, reward, span, count = 0, 0, 0, 0
	local slowest = math.huge
	for _, g in w.groups do
		local def = EnemyDefs.byId[g.enemy]
		local ehp = math.floor(def.hp * w.hpMult + 0.5) / (1 - def.armor)
		hp += ehp * g.count
		reward += def.reward * g.count
		count += g.count
		span = math.max(span, g.delay + (g.count - 1) * g.interval)
		slowest = math.min(slowest, def.speed * w.speedMult)
	end
	-- 필요 DPS: 마지막 적이 골인하기 전까지 전체 HP 를 깎아야 한다 (기준 맵 경로)
	local window = span + refPathLength / slowest
	return {
		count = count,
		hp = hp,
		reward = reward + w.clearBonus,
		requiredDps = hp / window,
		boss = n % 10 == 0,
	}
end

-- 웨이브 n 시작 시점에 쓸 수 있는 누적 볼트(솔로) → 기준 효율로 살 수 있는 DPS
local REF_EFF = 0
do
	local best = 0
	for id, v in effL1 do
		if id == "kick_drummer" or id == "hihat_sprite" then
			best = math.max(best, v)
		end
	end
	REF_EFF = best / 100 -- DPS per volt (스타터 유닛 기준)
end

local curves: { [string]: { any } } = {}
for _, modeId in { "normal", "hard" } do
	local total = ModeDefs[modeId].totalWaves :: number
	local volts = ModeDefs[modeId].startVolts
	emit(string.format("### 웨이브 난이도 곡선 — %s (솔로, 기준 맵 네온 애비뉴)", modeId))
	emit("")
	emit(
		"| 웨이브 | 적 수 | 유효 HP 합 | 보상 볼트 | 누적 볼트 | 필요 DPS | 살 수 있는 DPS | 난이도 지수 |"
	)
	emit("| --- | --- | --- | --- | --- | --- | --- | --- |")
	local rows = {}
	for n = 1, total do
		local s = waveStats(modeId, n)
		local affordable = volts * REF_EFF
		local index = s.requiredDps / affordable
		table.insert(rows, { n = n, index = index, boss = s.boss })
		if n <= 3 or n % 5 == 0 or n == total or s.boss then
			emit(
				string.format(
					"| %d%s | %d | %d | %d | %d | %s | %s | %s |",
					n,
					if s.boss then " (보스)" else "",
					s.count,
					math.floor(s.hp),
					s.reward,
					volts,
					fmt(s.requiredDps),
					fmt(affordable),
					fmt(index, 2)
				)
			)
		end
		volts += s.reward
	end
	curves[modeId] = rows
	emit("")
end
emit(
	"난이도 지수 = 필요 DPS ÷ (누적 볼트 × 스타터 유닛 효율). 1 미만이면 스타터 유닛만으로도 이론상 막을 수 있다. 실제 플레이는 아래 봇 시뮬레이션으로 확인."
)
emit("")

-- 곡선 검사: 보스 웨이브를 빼면 급등(직전 대비 +35% 초과) 없음, 하드가 일반보다 어렵다
for modeId, rows in curves do
	for i = 2, #rows do
		local prev, cur = rows[i - 1], rows[i]
		if not cur.boss and not prev.boss then
			expectThat(
				cur.index <= prev.index * 1.35 + 0.02,
				string.format(
					"%s 웨이브 %d 난이도 급등 %.2f → %.2f",
					modeId,
					cur.n,
					prev.index,
					cur.index
				)
			)
		end
	end
end
for n = 1, 20 do
	expectThat(
		curves.hard[n].index > curves.normal[n].index,
		"하드 웨이브 " .. n .. " 가 일반보다 쉬움"
	)
end

-- ---------------------------------------------------------------------------
-- 3. 봇 시뮬레이션 (실제 MatchState)
-- ---------------------------------------------------------------------------
type BotOpts = {
	mapId: string,
	modeId: string,
	loadout: { string },
	players: number,
	skill: "good" | "casual",
	maxWaves: number?,
}

-- 경로를 가장 많이 덮는 자리 순으로 후보 정렬
local spotCache: { [string]: { { x: number, z: number, cover: number } } } = {}
local function spots(mapId: string, range: number): { { x: number, z: number, cover: number } }
	local key = mapId .. ":" .. range
	if spotCache[key] then
		return spotCache[key]
	end
	local area = MatchFactory.area(mapId)
	local b = area.bounds
	local samples = {}
	local d = 0
	while d <= area.path.length do
		table.insert(samples, area.path:positionAt(d))
		d += 2
	end
	local list = {}
	for x = b.minX + 2, b.maxX - 2, 3 do
		for z = b.minZ + 2, b.maxZ - 2, 3 do
			local p = Vector3.new(x, 0, z)
			if area.path:distanceToPoint(p) > area.pathWidth / 2 + 2.5 then
				local cover = 0
				for _, s in samples do
					if (s - p).Magnitude <= range then
						cover += 1
					end
				end
				table.insert(list, { x = x, z = z, cover = cover })
			end
		end
	end
	table.sort(list, function(a, c)
		return a.cover > c.cover
	end)
	spotCache[key] = list
	return list
end

local function runBot(o: BotOpts)
	local players = {}
	for i = 1, o.players do
		local loadout = {}
		for _, id in o.loadout do
			-- "id!" = 진화 유닛
			local evolved = string.sub(id, -1) == "!"
			table.insert(
				loadout,
				{ defId = if evolved then string.sub(id, 1, -2) else id, evolved = evolved }
			)
		end
		table.insert(players, { userId = i, loadout = loadout })
	end
	local m = MatchFactory.create(o.mapId, o.modeId, players, { intermission = 3 })
	local rngState = 17
	local function rand(): number
		rngState = (rngState * 48271) % 2147483647
		return rngState / 2147483647
	end
	local maxWaves = o.maxWaves or (ModeDefs[o.modeId].totalWaves or 40)
	local thinkAcc = 0
	-- 선택지 가치 = 늘어나는 유효 DPS ÷ 비용 (감속은 ×1.6, 수입형은 남은 웨이브 기준 환산)
	local function valueOf(stats: any, prev: any?, cost: number): number
		local function v(st: any): number
			if st == nil then
				return 0
			end
			local dps = effectiveDps(st)
			if st.slow > 0 then
				dps *= 1.6
			end
			if st.income > 0 then
				local remaining = math.max(0, maxWaves - m.sim.wave - 4)
				dps += st.income * remaining / 400
			end
			return dps
		end
		return (v(stats) - v(prev)) / cost
	end
	local function think()
		for uid = 1, o.players do
			local p = m.players[uid]
			for _ = 1, 6 do
				local options = {}
				for slot, entry in p.loadout do
					local def = UnitDefs.byId[entry.defId]
					if m:_countOwned(uid, def.id) < def.placementLimit then
						local cost = def.levels[1].cost
						table.insert(options, {
							kind = "place",
							slot = slot,
							def = def,
							cost = cost,
							value = valueOf(UnitDefs.stats(def, 1, entry.evolved), nil, cost),
						})
					end
				end
				for _, u in m.units do
					if u.ownerId == uid then
						local c = m:upgradeCost(u)
						if c then
							local nextStats = UnitDefs.stats(u.def, u.level + 1, u.evolved)
							table.insert(options, {
								kind = "upgrade",
								unit = u,
								cost = c,
								value = valueOf(nextStats, u.stats, c),
							})
						end
					end
				end
				if #options == 0 then
					break
				end
				local pick
				if o.skill == "casual" then
					-- 캐주얼: 살 수 있는 것 중 아무거나 (가끔은 아무것도 안 함)
					if rand() < 0.5 then
						break
					end
					local affordable = {}
					for _, op in options do
						if op.cost <= p.volts then
							table.insert(affordable, op)
						end
					end
					pick = affordable[math.floor(rand() * #affordable) + 1]
				else
					-- 숙련: 지금 살 수 있는 것 중 볼트당 가치가 가장 큰 것 (과도하게 모으지 않음)
					local best = nil
					for _, op in options do
						if op.cost <= p.volts and (best == nil or op.value > best.value) then
							best = op
						end
					end
					pick = best
				end
				if not pick or pick.cost > p.volts then
					break
				end
				if pick.kind == "upgrade" then
					m:upgrade(uid, pick.unit.id)
				else
					local list = spots(o.mapId, math.max(pick.def.levels[1].range, 8))
					local placed = false
					local start = if o.skill == "casual"
						then math.floor(rand() * math.min(#list, 80)) + 1
						else 1
					for i = start, #list do
						local spot = list[i]
						if m:place(uid, pick.slot, spot.x, spot.z) then
							placed = true
							break
						end
					end
					if not placed then
						break
					end
				end
			end
		end
	end
	local guard = 0
	while not m:isOver() and m.sim.wave <= maxWaves and guard < 200000 do
		guard += 1
		m:tick(MatchState.STEP)
		thinkAcc += MatchState.STEP
		if thinkAcc >= (if o.skill == "good" then 0.5 else 2) then
			thinkAcc = 0
			think()
		end
		if m.status == "reviveWindow" then
			break
		end
		if m.sim.wave >= maxWaves and m.sim.state == "intermission" then
			break
		end
	end
	if args["--debug"] then -- 디버그: 봇의 최종 유닛 구성 출력
		local comp = {}
		for _, u in m.units do
			comp[u.def.id .. "@L" .. u.level] = (comp[u.def.id .. "@L" .. u.level] or 0) + 1
		end
		local parts = {}
		for k, v in comp do
			table.insert(parts, k .. "x" .. v)
		end
		table.sort(parts)
		print(
			o.mapId,
			o.modeId,
			o.players,
			"waves",
			m.wavesCleared,
			"lives",
			m.sim.lives,
			"leaked",
			m.sim.totalLeaked,
			table.concat(parts, " ")
		)
	end
	return {
		won = m.status == "victory",
		waves = m.wavesCleared,
		livesPct = m.sim.lives / m.sim.maxLives,
		units = #m.units,
	}
end

local STARTER = { "kick_drummer", "hihat_sprite" }
local MID = { "kick_drummer", "hihat_sprite", "synth_caster", "bass_golem" }
local FULL = { "prism_diva", "echo_sniper", "synth_caster", "kick_drummer" }
local EVOLVED = { "kick_drummer!", "hihat_sprite!", "synth_caster!", "bass_golem!" }

type Scenario = {
	name: string,
	modeId: string,
	loadout: { string },
	players: number,
	skill: "good" | "casual",
	maxWaves: number?,
	-- 기준: 승리해야 함(minWin=true) / 최소 도달 웨이브 / 최대 도달 웨이브(너무 쉬우면 안 됨)
	mustWin: boolean?,
	mustLose: boolean?,
	minWaves: number?,
}

local scenarios: { Scenario } = {
	{
		name = "신규 유저 · 일반 · 스타터 · 숙련",
		modeId = "normal",
		loadout = STARTER,
		players = 1,
		skill = "good",
		mustWin = true,
	},
	{
		name = "신규 유저 · 일반 · 스타터 · 캐주얼",
		modeId = "normal",
		loadout = STARTER,
		players = 1,
		skill = "casual",
		minWaves = 10,
	},
	{
		name = "중반 · 일반 · 희귀 포함 · 캐주얼",
		modeId = "normal",
		loadout = MID,
		players = 1,
		skill = "casual",
		minWaves = 14,
	},
	{
		name = "하드 · 스타터 · 숙련",
		modeId = "hard",
		loadout = STARTER,
		players = 1,
		skill = "good",
		mustLose = true,
	},
	{
		name = "하드 · 희귀 포함(미진화) · 숙련",
		modeId = "hard",
		loadout = MID,
		players = 1,
		skill = "good",
		minWaves = 11,
	},
	{
		name = "하드 · 진화 유닛 4종 · 숙련",
		modeId = "hard",
		loadout = EVOLVED,
		players = 1,
		skill = "good",
		minWaves = 20,
	},
	{
		name = "하드 · 4인 협동 · 희귀 포함(미진화) · 숙련",
		modeId = "hard",
		loadout = MID,
		players = 4,
		skill = "good",
		minWaves = 13,
	},
	{
		name = "무한 · 전설 포함 · 숙련 (40웨이브 상한)",
		modeId = "endless",
		loadout = FULL,
		players = 1,
		skill = "good",
		maxWaves = 40,
		minWaves = 22,
	},
}

local maps = { "neon_avenue", "subway_echo", "rooftop_fest" }
if QUICK then
	maps = { "neon_avenue" } -- check.sh 용 빠른 검증 (전체 표는 옵션 없이 실행)
end

emit("### 봇 시뮬레이션 (실제 MatchState, 서버와 같은 코드)")
emit("")
emit("| 시나리오 | " .. table.concat(maps, " | ") .. " | 기준 |")
local sep = { "---" }
for _ in maps do
	table.insert(sep, "---")
end
table.insert(sep, "---")
emit("| " .. table.concat(sep, " | ") .. " |")
local t0 = os.clock()
for _, sc in scenarios do
	local cells = {}
	for _, mapId in maps do
		local r = runBot({
			mapId = mapId,
			modeId = sc.modeId,
			loadout = sc.loadout,
			players = sc.players,
			skill = sc.skill,
			maxWaves = sc.maxWaves,
		})
		local cell = if r.won
			then string.format("승리 (라이프 %d%%)", math.floor(r.livesPct * 100))
			else string.format("웨이브 %d", r.waves)
		table.insert(cells, cell)
		local tag = sc.name .. " @ " .. mapId
		if sc.mustWin then
			expectThat(r.won, tag .. ": 승리해야 함 (" .. cell .. ")")
		end
		if sc.mustLose then
			expectThat(not r.won, tag .. ": 너무 쉬움 (" .. cell .. ")")
		end
		if sc.minWaves then
			expectThat(
				r.won or r.waves >= sc.minWaves,
				tag .. ": 웨이브 " .. sc.minWaves .. " 이상 (" .. cell .. ")"
			)
		end
	end
	local rule = if sc.mustWin
		then "승리"
		elseif sc.mustLose then "패배(하드는 수집 필요)"
		elseif sc.minWaves then "웨이브 " .. sc.minWaves .. "+"
		else "-"
	emit("| " .. sc.name .. " | " .. table.concat(cells, " | ") .. " | " .. rule .. " |")
end
emit("")
emit(string.format("(시뮬레이션 %d개, %.1f초)", #scenarios * #maps, os.clock() - t0))
emit("")

-- ---------------------------------------------------------------------------
-- 3-2. 신규 유저 첫 30분 페이싱 (Sim/Pacing: 초보 봇 + 로비 소환·장착 루프)
-- ---------------------------------------------------------------------------
do
	local Pacing = ctx:shared("Sim/Pacing")
	local Balance = ctx:shared("Config/Balance")
	local P = Balance.PACING
	local seeds = if QUICK then { 7, 11 } else { 7, 11, 23 }
	emit(
		"### 신규 유저 첫 "
			.. P.MAX_MINUTES
			.. "분 페이싱 (초보 봇, 결정적 시드 "
			.. #seeds
			.. "개)"
	)
	emit("")
	emit(
		"| 맵 | 할 일 공백 최대 (기준 ≤"
			.. P.MAX_IDLE_SECONDS
			.. "초) | 구매 공백 최대 (기준 ≤"
			.. P.MAX_PURCHASE_GAP
			.. "초) | 웨이브 하나 최대 라이프 손실 (기준 ≤"
			.. math.floor(P.MAX_WAVE_LIFE_LOSS * 100)
			.. "%) | 첫 매치 | 30분 안 소환 |"
	)
	emit("| --- | --- | --- | --- | --- | --- |")
	local t1 = os.clock()
	for _, mapId in maps do
		local idle, buy, loss, summons = 0, 0, 0, math.huge
		local first = ""
		for _, seed in seeds do
			local r = Pacing.run({ minutes = P.MAX_MINUTES, maps = { mapId }, seed = seed })
			idle = math.max(idle, r.maxIdle)
			buy = math.max(buy, r.maxPurchaseIdle)
			summons = math.min(summons, r.summons)
			for _, m in r.matches do
				loss = math.max(loss, m.maxWaveLifeLoss)
			end
			local m1 = r.matches[1]
			if seed == seeds[1] and m1 then
				first = string.format(
					"%s · 웨이브 %d · %d분",
					if m1.won then "승리" else "진행 중/패배",
					m1.waves,
					math.floor(m1.seconds / 60)
				)
			end
			for _, v in Pacing.violations(r) do
				expectThat(false, "페이싱 @ " .. mapId .. " seed " .. seed .. ": " .. v)
			end
		end
		emit(
			string.format(
				"| %s | %s초 | %s초 | %d%% | %s | %d회 이상 |",
				mapId,
				fmt(idle, 0),
				fmt(buy, 0),
				math.floor(loss * 100 + 0.5),
				first,
				summons
			)
		)
		expectThat(summons >= 1, "첫 30분 안에 소환을 한 번도 못 함 @ " .. mapId)
	end
	emit("")
	emit(
		"할 일 = 살 수 있는 유닛·업그레이드가 있거나 웨이브 시작(조기 시작 포함) 버튼을 누를 수 있음. 비트 탭은 세지 않는다."
	)
	emit(string.format("(페이싱 시뮬레이션 %.1f초)", os.clock() - t1))
	emit("")
end

-- ---------------------------------------------------------------------------
-- 4. 보석(무료 재화) 경제
-- ---------------------------------------------------------------------------
local normal, hard = ModeDefs.normal, ModeDefs.hard
local winNormal = normal.gemsPerWave * (normal.totalWaves :: number) + normal.gemsOnWin
local winHard = hard.gemsPerWave * (hard.totalWaves :: number) + hard.gemsOnWin
local weekly = 0
for _, g in Quests.DAILY_REWARDS do
	weekly += g
end
local banner = Summon.banners.standard
emit("### 보석 경제 (무료 재화, 예시 데이터)")
emit("")
emit("| 항목 | 보석 |")
emit("| --- | --- |")
emit(
	string.format(
		"| 일반 승리 1회 (%d웨이브×%d + 승리 %d) | %d |",
		normal.totalWaves,
		normal.gemsPerWave,
		normal.gemsOnWin,
		winNormal
	)
)
emit(string.format("| 하드 승리 1회 | %d |", winHard))
emit(string.format("| 출석 7일 합계 (+7일째 소환권 1장) | %d |", weekly))
emit(string.format("| 소환 1회 / 10회 | %d / %d |", banner.costOne, banner.costTen))
emit(
	string.format(
		"| 천장(%d회) 도달에 필요한 일반 승리 수 (10연 기준) | 약 %d판 |",
		banner.pity,
		math.ceil(banner.pity / 10 * banner.costTen / winNormal)
	)
)
emit("")
expectThat(winNormal >= banner.costOne, "일반 승리 1회로 소환 1회도 못 함")
expectThat(winHard > winNormal, "하드 보상이 일반보다 낮음")

if not CHECK then
	print(table.concat(out, "\n"))
end
if #failures > 0 then
	print("\n기준 위반 " .. #failures .. "건:")
	for _, f in failures do
		print("  ✗ " .. f)
	end
	if CHECK then
		process.exit(1)
	end
else
	print(string.format("밸런스 기준: 모두 통과 (봇 시뮬레이션 %d개)", #scenarios * #maps))
end
