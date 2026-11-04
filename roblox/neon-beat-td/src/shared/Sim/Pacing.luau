--!strict
-- 진행 페이싱 시뮬레이션 (순수, 헤드리스). 신규 유저의 첫 15~30분을 흉내 낸다:
--   로비(출석 받기·패드) → 매치(서버와 같은 MatchState, 초보 봇) → 결과 → 로비(퀘스트·소환·장착) → 다음 매치 …
-- 측정
--   - 할 일 공백(idle): 매치 중 "살 수 있는 것이 하나도 없고 웨이브 시작(조기 시작 포함) 버튼도 못 누르는"
--     연속 시간. 기준 ≤ Balance.PACING.MAX_IDLE_SECONDS(90초).
--     (비트 탭은 언제나 가능하지만 의미 있는 결정이 아니라서 세지 않는다)
--   - 구매 공백(purchaseIdle): 조기 시작은 빼고 "살 수 있는 것이 없는" 연속 시간. 기준 ≤ MAX_PURCHASE_GAP.
--   - 난이도 벽: 웨이브 하나에서 잃은 라이프 비율, 패배 여부
-- 기준값은 Config/Balance.PACING. tools/balance_sim.luau --check 와 Balance.spec 이 검사한다.

local Balance = require(script.Parent.Parent.Config.Balance)
local MatchFactory = require(script.Parent.Parent.Match.MatchFactory)
local MatchState = require(script.Parent.Parent.Match.MatchState)
local Placement = require(script.Parent.Parent.Units.Placement)
local UnitDefs = require(script.Parent.Parent.Units.UnitDefs)

local Pacing = {}

Pacing.LOBBY_SECONDS = 25 -- 로비: 출석 받기 + 패드까지 걷기 + 큐 카운트다운(10초)
Pacing.RESULT_SECONDS = 6 -- 결과 화면 + 로비 복귀
Pacing.THINK_INTERVAL = 1.5 -- 초보 봇이 결정하는 간격 (초)

export type Gap = {
	start: number,
	duration: number,
	wave: number,
	match: number,
	cheapest: number, -- 공백이 끝날 때 가장 싼 선택지 비용
	waveTime: number, -- 공백이 시작될 때 웨이브 경과 시간
}
export type MatchReport = {
	index: number,
	mapId: string,
	won: boolean,
	waves: number,
	seconds: number,
	maxWaveLifeLoss: number,
	worstWave: number,
	gems: number,
}
export type Report = {
	minutes: number,
	maxIdle: number,
	maxPurchaseIdle: number,
	gaps: { Gap }, -- 15초 이상 공백만 기록
	matches: { MatchReport },
	summons: number,
	lobbyActions: number,
	timeline: { { t: number, what: string } },
}

-- 배치 후보 자리: 경로를 많이 덮는 순 (맵·사거리별 캐시)
local spotCache: { [string]: { { x: number, z: number } } } = {}
local function spots(mapId: string, range: number): { { x: number, z: number } }
	local key = mapId .. ":" .. range
	local cached = spotCache[key]
	if cached then
		return cached
	end
	local area = MatchFactory.area(mapId)
	local b = area.bounds
	local samples = {}
	local d = 0
	while d <= area.path.length do
		local x, z = area.path:xzAt(d)
		table.insert(samples, { x, z })
		d += 2
	end
	local list = {}
	for x = b.minX + 2, b.maxX - 2, 2 do
		for z = b.minZ + 2, b.maxZ - 2, 2 do
			if Placement.validate(area, {}, x, z, 2) then
				local cover = 0
				for _, s in samples do
					local dx, dz = s[1] - x, s[2] - z
					if dx * dx + dz * dz <= range * range then
						cover += 1
					end
				end
				if cover > 0 then
					table.insert(list, { x = x, z = z, cover = cover })
				end
			end
		end
	end
	table.sort(list, function(a, c)
		return a.cover > c.cover
	end)
	spotCache[key] = list :: any
	return list :: any
end

-- 결정적 난수 (테스트 재현성)
local function lcg(seed: number): () -> number
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function cheapestOption(m: any, uid: number): number?
	local p = m.players[uid]
	local best: number? = nil
	for _, entry in p.loadout do
		local def = UnitDefs.byId[entry.defId]
		if m:_countOwned(uid, def.id) < def.placementLimit then
			local c = def.levels[1].cost
			best = if best == nil then c else math.min(best, c)
		end
	end
	for _, u in m.units do
		if u.ownerId == uid then
			local c = m:upgradeCost(u)
			if c then
				best = if best == nil then c else math.min(best, c)
			end
		end
	end
	return best
end

-- 초보 봇의 한 번 결정: 살 수 있는 것 중 하나 (배치 우선, 가끔 업그레이드). 반환: 무언가 했는지
local function think(m: any, uid: number, mapId: string, rand: () -> number): boolean
	local p = m.players[uid]
	local options: { any } = {}
	for slot, entry in p.loadout do
		local def = UnitDefs.byId[entry.defId]
		local cost = def.levels[1].cost
		if cost <= p.volts and m:_countOwned(uid, def.id) < def.placementLimit then
			table.insert(options, { kind = "place", slot = slot, def = def, cost = cost })
		end
	end
	for _, u in m.units do
		if u.ownerId == uid then
			local c = m:upgradeCost(u)
			if c and c <= p.volts then
				table.insert(options, { kind = "upgrade", unit = u, cost = c })
			end
		end
	end
	if #options == 0 then
		return false
	end
	local pick = options[math.floor(rand() * #options) + 1]
	if pick.kind == "upgrade" then
		return (m:upgrade(uid, pick.unit.id))
	end
	local list = spots(mapId, math.max(pick.def.levels[1].range, 8))
	local start = math.floor(rand() * math.min(#list, 40)) + 1
	for i = start, #list do
		local s = list[i]
		if m:place(uid, pick.slot, s.x, s.z) then
			return true
		end
	end
	return false
end

export type Options = {
	minutes: number?,
	maps: { string }?, -- 매치마다 돌아가며 (기본: 튜토리얼 맵)
	seed: number?,
	step: number?, -- 시뮬레이션 간격 (기본 MatchState.STEP)
}

function Pacing.run(opts: Options?): Report
	local o: any = opts or {}
	local minutes = o.minutes or Balance.PACING.MAX_MINUTES
	local limit = minutes * 60
	local maps = o.maps or { "neon_avenue" }
	local rand = lcg(o.seed or 7)
	local step = o.step or MatchState.STEP
	local report: Report = {
		minutes = minutes,
		maxIdle = 0,
		maxPurchaseIdle = 0,
		gaps = {},
		matches = {},
		summons = 0,
		lobbyActions = 0,
		timeline = {},
	}
	local function log(t: number, what: string)
		table.insert(report.timeline, { t = math.floor(t), what = what })
	end

	-- 메타 상태 (프로필 일부)
	local gems = Balance.ECONOMY.STARTING_GEMS
	local loadout =
		{ { defId = "kick_drummer", evolved = false }, { defId = "hihat_sprite", evolved = false } }
	local owned: { [string]: number } = { kick_drummer = 1, hihat_sprite = 1 }
	local tutorialDone = false
	local t = 0
	local matchIndex = 0

	-- 로비: 출석(첫날 1일째), 소환 가능하면 소환, 새 유닛 장착
	local function lobby(first: boolean)
		if first then
			gems += Balance.ECONOMY.DAILY_REWARDS[1]
			report.lobbyActions += 1
			log(t, "daily")
		end
		while gems >= Balance.ECONOMY.SUMMON_ONE do
			gems -= Balance.ECONOMY.SUMMON_ONE
			report.summons += 1
			report.lobbyActions += 1
			-- 확률표대로 등급 → 등급 안 첫 유닛 (결정적)
			local r = rand()
			local acc = 0
			local rarity = "common"
			for _, rate in Balance.ECONOMY.SUMMON_RATES do
				acc += rate.weight
				if r <= acc then
					rarity = rate.rarity
					break
				end
			end
			local pool = {}
			for _, def in UnitDefs.list do
				if def.rarity == rarity then
					table.insert(pool, def.id)
				end
			end
			local id = pool[math.floor(rand() * #pool) + 1]
			owned[id] = (owned[id] or 0) + 1
			local equipped = false
			for _, e in loadout do
				if e.defId == id then
					equipped = true
				end
			end
			if not equipped and #loadout < 4 then
				table.insert(loadout, { defId = id, evolved = false })
				report.lobbyActions += 1
			end
			log(t, "summon:" .. id)
		end
		t += Pacing.LOBBY_SECONDS
	end

	lobby(true)
	while t < limit do
		matchIndex += 1
		local mapId = maps[(matchIndex - 1) % #maps + 1]
		local m: any = MatchFactory.create(mapId, "normal", { { userId = 1, loadout = loadout } })
		log(t, "match:" .. mapId)
		local startT = t
		local idle = 0
		local buyIdle = 0
		local idleStart = t
		local idleWaveTime = 0
		local thinkAcc = Pacing.THINK_INTERVAL -- 시작하자마자 한 번 결정
		local waveStartLives = m.sim.lives
		local maxLoss, worstWave = 0, 0
		local lastWave = m.sim.wave
		while not m:isOver() and t < limit do
			m:tick(step)
			t += step
			thinkAcc += step
			if thinkAcc >= Pacing.THINK_INTERVAL then
				thinkAcc = 0
				for _ = 1, 3 do
					if not think(m, 1, mapId, rand) then
						break
					end
				end
			end
			-- 할 일이 있는지: 살 수 있는 것 / 인터미션(웨이브 시작 버튼)
			local cheapest = cheapestOption(m, 1)
			local canBuy = cheapest ~= nil and cheapest <= m.players[1].volts
			if canBuy then
				report.maxPurchaseIdle = math.max(report.maxPurchaseIdle, buyIdle)
				buyIdle = 0
			else
				buyIdle += step
			end
			local actionable = canBuy
				or m.sim.state == "intermission"
				or m.sim.state == "idle"
				or m.sim:canStartNextWave()
			if actionable then
				if idle > report.maxIdle then
					report.maxIdle = idle
				end
				if idle >= 15 then
					table.insert(report.gaps, {
						start = math.floor(idleStart),
						duration = math.floor(idle * 10) / 10,
						wave = m.sim.wave,
						match = matchIndex,
						cheapest = cheapest or 0,
						waveTime = math.floor(idleWaveTime),
					})
				end
				idle = 0
				idleStart = t
				idleWaveTime = m.sim.waveTime
			else
				idle += step
			end
			-- 웨이브별 라이프 손실 (웨이브가 바뀔 때 정산)
			if m.sim.wave ~= lastWave then
				local loss = (waveStartLives - m.sim.lives) / m.sim.maxLives
				if loss > maxLoss then
					maxLoss, worstWave = loss, lastWave
				end
				waveStartLives = m.sim.lives
				lastWave = m.sim.wave
			end
			if m.status == "reviveWindow" then
				break -- 초보 봇은 부활하지 않음 (패배로 기록)
			end
		end
		if idle > report.maxIdle then
			report.maxIdle = idle
		end
		report.maxPurchaseIdle = math.max(report.maxPurchaseIdle, buyIdle)
		local finalLoss = (waveStartLives - m.sim.lives) / m.sim.maxLives
		if finalLoss > maxLoss then
			maxLoss, worstWave = finalLoss, m.sim.wave
		end
		local earned = m:resultGems(true)
		if not tutorialDone and m.wavesCleared >= 3 then
			tutorialDone = true
			earned += Balance.ECONOMY.TUTORIAL_GEMS
		end
		gems += earned
		table.insert(report.matches, {
			index = matchIndex,
			mapId = mapId,
			won = m.status == "victory",
			waves = m.wavesCleared,
			seconds = math.floor(t - startT),
			maxWaveLifeLoss = math.floor(maxLoss * 1000) / 1000,
			worstWave = worstWave,
			gems = earned,
		})
		log(t, if m.status == "victory" then "victory" else "end")
		t += Pacing.RESULT_SECONDS
		if t < limit then
			lobby(false)
		end
	end
	return report
end

-- 기준 검사: 위반 목록 (빈 목록 = 통과)
function Pacing.violations(report: Report): { string }
	local out = {}
	local P = Balance.PACING
	if report.maxIdle > P.MAX_IDLE_SECONDS then
		table.insert(out, string.format("할 일 공백 %.0f초 > %d초", report.maxIdle, P.MAX_IDLE_SECONDS))
	end
	if report.maxPurchaseIdle > P.MAX_PURCHASE_GAP then
		table.insert(
			out,
			string.format("구매 공백 %.0f초 > %d초", report.maxPurchaseIdle, P.MAX_PURCHASE_GAP)
		)
	end
	for _, m in report.matches do
		if m.maxWaveLifeLoss > P.MAX_WAVE_LIFE_LOSS then
			table.insert(
				out,
				string.format(
					"매치 %d 웨이브 %d 에서 라이프 %.0f%% 손실 (난이도 벽, 기준 %.0f%%)",
					m.index,
					m.worstWave,
					m.maxWaveLifeLoss * 100,
					P.MAX_WAVE_LIFE_LOSS * 100
				)
			)
		end
	end
	if #report.matches == 0 then
		table.insert(out, "매치를 한 번도 시작하지 못함")
	end
	return out
end

return Pacing
