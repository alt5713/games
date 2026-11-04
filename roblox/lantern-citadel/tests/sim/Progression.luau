--!nonstrict
--[[
	첫 세션 진행 시뮬레이터(밸런스 검증용). CombatSim 으로 실제 전투를 돌리고, 길을 걷는 시간·쓰러짐·
	불씨 그림자 회수·등불 휴식(잡몹 재등장)·강해지기를 진짜 규칙 모듈(Embers·Lantern·Fighter)로 계산한다.

	경로(Route): 등불·잡몹·문·보스를 진행 순서대로 늘어놓은 목록. 거리는 Layout 좌표에서 잰 스터드.
	플레이어 정책(실력 프로필별):
	  - 쓰러지면 RESPAWN_DELAY 뒤 마지막 등불에서 깨어나 다시 걸어간다(가는 길에 불씨 그림자를 지나면 회수).
	  - 깨어난 등불에서 강해지기 비용이 모이면 쉬고(잡몹 재등장) 올릴 수 있는 만큼 레벨을 올린다.
	  - 처음 보는 등불에서는 한 번 쉰다(체크포인트 저장).
	결과: 분 단위 타임라인(도달 구역·레벨·불씨·쓰러짐·보스 시도/처치)과 이정표 시각.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Cheer = require(Shared.Game.Cheer)
local CombatSim = require(script.Parent.CombatSim)
local Embers = require(Shared.Game.Embers)
local Fighter = require(Shared.Combat.Fighter)
local Hash = require(Shared.Engine.Util.Hash)
local Lantern = require(Shared.Game.Lantern)
local Layout = require(Shared.Game.Layout)
local MobDefs = require(Shared.Enemies.MobDefs)
local ProfileTemplate = require(Shared.Game.Data.ProfileTemplate)
local Tuning = require(Shared.Game.Config.Tuning)

local Progression = {}

local function dist2(a, b)
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

--[[
	Layout 에서 경로를 만든다. 각 칸: { kind, id, x, z, zone }
	kind: "lantern" | "mob" | "door" | "boss" | "point"
]]
function Progression.route(): { any }
	local list = {}
	local function add(kind, id, x, z, zone, branch)
		table.insert(list, { kind = kind, id = id, x = x, z = z, zone = zone, branch = branch })
	end
	local spawn = Layout.lantern.respawn
	add("point", "spawn", spawn.x, spawn.z, "zone.courtyard")
	for _, step in Layout.route do
		if step.kind == "lantern" then
			local spot = Layout.lanternById[step.id]
			add("lantern", step.id, spot.x, spot.z, spot.zone, step.branch)
		elseif step.kind == "mob" then
			for _, m in Layout.mobs do
				if m.id == step.id then
					add("mob", m.id, m.x, m.z, step.zone, step.branch)
				end
			end
		elseif step.kind == "door" then
			add("door", step.id, step.x, step.z, step.zone)
		elseif step.kind == "boss" then
			add("boss", "boss", Layout.fogGate.x, Layout.fogGate.z, "zone.arena")
		end
	end
	return list
end

local function walkSeconds(distance, skill)
	return distance / Tuning.WALK_SPEED * skill.walkFactor
end

--[[
	한 번의 첫 세션. 반환: { timeline = { [minute] = snapshot }, milestones = {...}, final = snapshot }
]]
function Progression.run(profileKey: string, seed: number, minutes: number?)
	local limit = (minutes or 10) * 60
	local skill = CombatSim.newSkill(CombatSim.profiles[profileKey])
	local rng = Hash.rng(seed)
	local route = Progression.route()
	local slot = ProfileTemplate.newSlot()
	local fighter = Fighter.new(Fighter.statsForLevel(1), 0)
	local t = 0
	local index = 1 -- 지금 서 있는 경로 칸
	local furthest = 1
	local deadMobs: { [string]: boolean } = {}
	local lanternIndex = 1
	local deaths, bossAttempts, bossWon = 0, 0, false
	local milestones = {}
	local timeline = {}
	local nextMinute = 60
	local shadowIndex: number? = nil
	local seenLantern: { [string]: boolean } = {}
	local deathsByZone: { [string]: number } = {} -- 품질 Phase 4: 같은 구간에서 몇 번 잠들었나(막힘 검사)
	local maxZoneDeaths = 0
	local cheer = Cheer.new() -- 등불의 응원(서버 CombatService 와 같은 규칙)
	local function stats()
		return Cheer.stats(Cheer.level(cheer), Fighter.statsForLevel(slot.level))
	end

	local function snapshot()
		return {
			t = t,
			zone = route[furthest].zone,
			furthest = furthest,
			level = slot.level,
			embers = Embers.total(slot) + (if slot.shadow then slot.shadow.amount else 0),
			deaths = deaths,
			bossAttempts = bossAttempts,
			bossWon = bossWon,
		}
	end
	local function tick(seconds)
		t += seconds
		while t >= nextMinute and nextMinute <= limit do
			timeline[nextMinute // 60] = snapshot()
			nextMinute += 60
		end
	end
	local function mark(name)
		-- 시간 안(limit)에 일어난 것만 센다(마지막 전투가 10분을 넘겨 끝나면 빼기)
		if milestones[name] == nil and t <= limit then
			milestones[name] = t
		end
	end

	local function restAt(lanternId)
		local result = Lantern.rest(slot, fighter, false, t, lanternId)
		if result.ok then
			deadMobs = {} -- 쉬면 잡몹이 돌아온다
			while Lantern.levelUp(slot) do
				mark("first_level_up")
			end
			Fighter.restore(fighter, stats(), t)
		end
	end

	tick(skill.readSeconds) -- 처음 화면 읽기
	while t < limit and not bossWon do
		local nextIndex = index + 1
		if nextIndex > #route then
			break
		end
		local step = route[nextIndex]
		tick(walkSeconds(dist2(route[index], step), skill))
		index = nextIndex
		if index > furthest then
			furthest = index
		end
		if shadowIndex and index >= shadowIndex and slot.shadow then
			Embers.recover(slot)
			shadowIndex = nil
			mark("first_shadow_recovered")
		end

		local died = false
		if step.kind == "lantern" then
			if not seenLantern[step.id] then
				seenLantern[step.id] = true
				Cheer.onProgress(cheer)
				tick(skill.readSeconds)
				restAt(step.id)
				mark("lantern:" .. step.id)
			end
			lanternIndex = index
		elseif step.kind == "mob" and not deadMobs[step.id] then
			local kind
			for _, m in Layout.mobs do
				if m.id == step.id then
					kind = m.kind
				end
			end
			local r = CombatSim.fight(
				fighter,
				skill,
				kind,
				{ seed = Hash.int(rng, 1e9), startAt = t, maxSeconds = 90 }
			)
			tick(r.seconds)
			fighter.stateStart, fighter.stateEnd = t, t
			if r.won then
				deadMobs[step.id] = true
				local def = MobDefs.byKey[kind]
				local amount = def.embers
				if def.miniBoss then
					if not slot.midbossCleared then
						amount += def.firstClearEmbers or 0
						mark("midboss_clear")
					end
					Cheer.onProgress(cheer)
					slot.midbossCleared = true
				end
				Embers.gain(slot, amount)
				mark("first_kill")
			else
				died = true
			end
		elseif step.kind == "door" then
			tick(2)
		elseif step.kind == "boss" then
			bossAttempts += 1
			mark("first_boss_attempt")
			local r = CombatSim.fight(fighter, skill, "boss", {
				seed = Hash.int(rng, 1e9),
				startAt = t,
				maxSeconds = 300,
				bossOptions = { seed = Hash.int(rng, 1e9) },
			})
			tick(r.seconds)
			if r.won then
				bossWon = true
				Cheer.onProgress(cheer)
				Embers.gain(slot, Tuning.BOSS_REWARD_EMBERS)
				mark("boss_clear")
			else
				died = true
			end
			tick(2)
		end

		if died then
			deaths += 1
			local zoneKey = if step.kind == "boss" then "zone.arena" else (step.zone or "zone.unknown")
			deathsByZone[zoneKey] = (deathsByZone[zoneKey] or 0) + 1
			maxZoneDeaths = math.max(maxZoneDeaths, deathsByZone[zoneKey])
			Cheer.onSleep(cheer, zoneKey)
			if Cheer.level(cheer) > 0 then
				mark("cheer")
			end
			CombatSim.learn(skill)
			if slot.shadow then
				-- 그림자를 못 찾고 또 쓰러짐 → 합쳐져 새 자리로
				shadowIndex = nil
			end
			Embers.onDeath(slot, step.x, 0, step.z, t)
			if slot.shadow then
				shadowIndex = index
			end
			tick(Tuning.RESPAWN_DELAY)
			index = lanternIndex
			-- 옆길 등불에서 깨어났는데 쓰러진 곳이 옆길 너머면, 옆길(잡몹·중간 보스)을 다시 지나지 않는다
			local branch = route[lanternIndex].branch
			if branch and not step.branch then
				while route[index + 1] and route[index + 1].branch == branch do
					index += 1
				end
			end
			Fighter.restore(fighter, stats(), t)
			-- 강해지기 비용이 모였으면 쉬고 올린다(잡몹도 돌아옴)
			if Embers.total(slot) >= Lantern.levelCost(slot.level) and slot.level < Tuning.MAX_LEVEL then
				restAt(route[lanternIndex].id)
			end
		elseif fighter.hp < fighter.maxHp * 0.3 and fighter.flasks == 0 and step.kind ~= "lantern" then
			-- 물약도 없고 체력이 낮으면 등불로 돌아가 쉰다(걸어서)
			local back = 0
			for i = index, lanternIndex + 1, -1 do
				back += dist2(route[i], route[i - 1])
			end
			tick(walkSeconds(back, skill))
			index = lanternIndex
			restAt(route[lanternIndex].id)
			local branch = route[lanternIndex].branch
			if branch and not step.branch then
				while route[index + 1] and route[index + 1].branch == branch do
					index += 1
				end
			end
		end
	end
	while nextMinute <= limit do
		timeline[nextMinute // 60] = snapshot()
		nextMinute += 60
	end
	return {
		timeline = timeline,
		milestones = milestones,
		final = snapshot(),
		deathsByZone = deathsByZone,
		maxZoneDeaths = maxZoneDeaths,
		bossAttempts = bossAttempts,
		bossWon = bossWon,
		seconds = t,
	}
end

local function median(values)
	if #values == 0 then
		return nil
	end
	table.sort(values)
	return values[math.ceil(#values / 2)]
end

-- 여러 번 돌려 분별 중앙값과 이정표를 낸다
function Progression.summary(profileKey: string, runs: number, minutes: number?)
	local mins = minutes or 10
	local perMinute = {}
	for m = 1, mins do
		perMinute[m] = { level = {}, embers = {}, deaths = {}, furthest = {}, attempts = {}, won = 0 }
	end
	local milestoneValues = {}
	local clears = 0
	for seed = 1, runs do
		local r = Progression.run(profileKey, seed * 104729, mins)
		for m = 1, mins do
			local s = r.timeline[m]
			local row = perMinute[m]
			table.insert(row.level, s.level)
			table.insert(row.embers, s.embers)
			table.insert(row.deaths, s.deaths)
			table.insert(row.furthest, s.furthest)
			table.insert(row.attempts, s.bossAttempts)
			if s.bossWon then
				row.won += 1
			end
		end
		for name, at in r.milestones do
			milestoneValues[name] = milestoneValues[name] or {}
			table.insert(milestoneValues[name], at)
		end
		if r.timeline[mins].bossWon then
			clears += 1
		end
	end
	local route = Progression.route()
	local rows = {}
	for m = 1, mins do
		local row = perMinute[m]
		local furthest = median(row.furthest)
		table.insert(rows, {
			minute = m,
			zone = route[furthest].zone,
			step = route[furthest].id,
			level = median(row.level),
			embers = median(row.embers),
			deaths = median(row.deaths),
			bossAttempts = median(row.attempts),
			clearRate = row.won / runs,
		})
	end
	local milestones = {}
	for name, values in milestoneValues do
		milestones[name] = { median = median(values), reached = #values / runs }
	end
	return { rows = rows, milestones = milestones, clearRate = clears / runs, runs = runs }
end

return Progression
