--!strict
--[[
	난이도 곡선 보기(품질 Phase 4). Layout(길·등불)·MobDefs(적)·BossDefs(보스)·Config/Curves(비용)를 읽어
	"구역마다 얼마나 어렵고, 얼마나 벌고, 쓰러지면 얼마나 걸어 돌아가야 하나"를 표로 만든다.
	게임 규칙을 바꾸지 않는 읽기 전용 계산이다(tests/curves.spec 과 README 밸런스 표가 쓴다).
]]

local BossDefs = require(script.Parent.Parent.Enemies.BossDefs)
local Curves = require(script.Parent.Config.Curves)
local Layout = require(script.Parent.Layout)
local MobDefs = require(script.Parent.Parent.Enemies.MobDefs)

export type ZoneRow = {
	zone: string,
	branch: string?,
	order: number, -- 길 위 처음 나오는 순서
	threat: number, -- 가장 센 적의 (체력 × 가장 아픈 한 방)
	maxHit: number,
	hp: number,
	embers: number, -- 그 구역 잡몹을 다 잡으면 얻는 불씨(첫 처치 보너스 제외)
	walk: number, -- 마지막으로 켠 등불에서 그 구역 마지막 적까지 걷는 거리(스터드) = 불씨 회수 거리 상한
	lantern: string, -- 쓰러지면 깨어나는 등불
}

local Difficulty = {}

function Difficulty.maxHit(def: MobDefs.MobDef): number
	local best = 0
	for _, attack in def.attacks do
		for _, hit in attack.hits do
			best = math.max(best, hit.damage)
		end
	end
	return best
end

function Difficulty.bossMaxHit(): number
	local best = 0
	for _, p in BossDefs.patterns do
		for _, hit in p.hits do
			best = math.max(best, hit.damage)
		end
	end
	return best
end

local function mobById(id: string): Layout.Spawn?
	for _, m in Layout.mobs do
		if m.id == id then
			return m
		end
	end
	return nil
end

local function stepPoint(step: Layout.RouteStep): (number, number)
	if step.kind == "lantern" then
		local spot = Layout.lanternById[step.id]
		return spot.x, spot.z
	elseif step.kind == "mob" then
		local m = mobById(step.id)
		if m then
			return m.x, m.z
		end
	elseif step.kind == "boss" then
		return Layout.fogGate.x, Layout.fogGate.z
	end
	return step.x or 0, step.z or 0
end

--[[
	길(Layout.route) 순서대로 구역 표. 옆길(branch) 구역은 그 옆길 등불에서, 본길은 본길의 마지막 등불에서 잰다.
	보스(태엽 홀)는 마지막 줄.
]]
function Difficulty.zones(): { ZoneRow }
	local rows: { ZoneRow } = {}
	local byZone: { [string]: ZoneRow } = {}
	local mainLantern = Layout.DEFAULT_LANTERN
	local branchLantern: { [string]: string } = {}
	-- 걷는 거리: 등불부터 그 칸까지 길을 따라 누적
	local walked: { [string]: number } = {} -- lanternId → 누적 거리
	local lastX: { [string]: number } = {}
	local lastZ: { [string]: number } = {}
	local order = 0
	for _, step in Layout.route do
		local x, z = stepPoint(step)
		if step.kind == "lantern" then
			if step.branch then
				branchLantern[step.branch] = step.id
			else
				mainLantern = step.id
			end
			walked[step.id] = 0
			lastX[step.id], lastZ[step.id] = x, z
		else
			local lantern = if step.branch then branchLantern[step.branch] or mainLantern else mainLantern
			local dx, dz = x - (lastX[lantern] or x), z - (lastZ[lantern] or z)
			walked[lantern] = (walked[lantern] or 0) + math.sqrt(dx * dx + dz * dz)
			lastX[lantern], lastZ[lantern] = x, z
			local zone = if step.kind == "boss" then "zone.arena" else step.zone or "zone.unknown"
			local row = byZone[zone]
			if row == nil then
				order += 1
				row = {
					zone = zone,
					branch = step.branch,
					order = order,
					threat = 0,
					maxHit = 0,
					hp = 0,
					embers = 0,
					walk = 0,
					lantern = lantern,
				}
				byZone[zone] = row
				table.insert(rows, row)
			end
			row.walk = math.max(row.walk, walked[lantern])
			if step.kind == "mob" then
				local spawn = mobById(step.id)
				local def = spawn and MobDefs.byKey[spawn.kind]
				if def then
					local hit = Difficulty.maxHit(def)
					row.maxHit = math.max(row.maxHit, hit)
					row.hp = math.max(row.hp, def.hp)
					row.threat = math.max(row.threat, def.hp * hit)
					row.embers += def.embers
				end
			elseif step.kind == "boss" then
				local hit = Difficulty.bossMaxHit()
				row.maxHit, row.hp, row.threat = hit, BossDefs.MAX_HP, BossDefs.MAX_HP * hit
			end
		end
	end
	return rows
end

-- 보스가 한 공격을 끝내고 다음 예고를 시작하기까지 가장 짧은 시간(빈틈 + 숨 고르기, 페이즈별)
function Difficulty.bossMinGap(phase: number): number
	local best = math.huge
	for _, p in BossDefs.patterns do
		if table.find(p.phases, phase) ~= nil then
			local recover = p.recover * (if phase >= 2 then BossDefs.PHASE2_RECOVER_SCALE else 1)
			best = math.min(best, recover + BossDefs.IDLE_GAP[phase])
		end
	end
	return best
end

-- 레벨 비용 곡선이 한 단계에 가장 크게 뛰는 배수
function Difficulty.maxCostJump(): number
	local worst = 0
	for level = 2, 9 do
		worst = math.max(worst, Curves.levelCost(level) / Curves.levelCost(level - 1))
	end
	return worst
end

return Difficulty
