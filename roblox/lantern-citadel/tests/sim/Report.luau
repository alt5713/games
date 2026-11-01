--!nonstrict
--[[
	밸런스 표(마크다운). tests/balance.luau 가 출력하고 README 에 붙인다.
	숫자는 모두 진짜 설정 모듈(Tuning·Moves·BossDefs·MobDefs)과 시뮬레이터(CombatSim·Progression)에서 나온다.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local BossBrain = require(Shared.Enemies.BossBrain)
local BossDefs = require(Shared.Enemies.BossDefs)
local CombatSim = require(script.Parent.CombatSim)
local Fighter = require(Shared.Combat.Fighter)
local Lantern = require(Shared.Game.Lantern)
local MobDefs = require(Shared.Enemies.MobDefs)
local Moves = require(Shared.Combat.Moves)
local Progression = require(script.Parent.Progression)
local Strings = require(Shared.Game.Locale.Strings)
local TimeAttack = require(Shared.Game.TimeAttack)
local Tuning = require(Shared.Game.Config.Tuning)

local Report = {}

local function f2(x)
	return ("%.2f"):format(x)
end

local function pct(x)
	return ("%d%%"):format(math.floor(x * 100 + 0.5))
end

-- 일일 변형 중 가장 짧은 예고 배율
function Report.fastestWindupScale(): number
	local best = 1
	for _, m in TimeAttack.modifiers do
		best = math.min(best, m.windupScale)
	end
	return best
end

-- 구르기 버튼을 눌러도 되는 시간(판정 순간 기준): 무적 길이 + 지연 보정
function Report.rollInputWindow(): number
	return Tuning.ROLL_IFRAME_END - Tuning.ROLL_IFRAME_START + Tuning.LATENCY_GRACE
end

function Report.parryInputWindow(): number
	return Tuning.PARRY_WINDOW_END - Tuning.PARRY_WINDOW_START + Tuning.LATENCY_GRACE
end

function Report.patternRows()
	local rows = {}
	local fastest = Report.fastestWindupScale()
	for _, p in BossDefs.patterns do
		local p1 = if table.find(p.phases, 1) then BossBrain.windupFor(p, 1, 1) else nil
		local p2 = BossBrain.windupFor(p, 2, 1)
		local worst = BossBrain.windupFor(p, 2, fastest)
		local hit = p.hits[1]
		table.insert(rows, {
			key = p.key,
			name = Strings.get("pattern." .. p.key),
			phases = table.concat(p.phases, "·"),
			color = p.color,
			windup1 = p1,
			windup2 = p2,
			worst = worst,
			hits = #p.hits,
			guardable = hit.guardable,
			parryable = hit.parryable,
			recover1 = p.recover,
			recover2 = p.recover * BossDefs.PHASE2_RECOVER_SCALE,
		})
	end
	return rows
end

function Report.markdown(runs: number): string
	local out = {}
	local function line(s)
		table.insert(out, s)
	end

	line("### 보스 패턴: 예고(텔레그래프)와 회피 창")
	line("")
	line(
		('구르기 입력 창 = 무적 %.2f초 + 지연 보정 %.2f초 = **%.2f초**, 쳐내기 입력 창 = %.2f초 + %.2f초 = **%.2f초**. 판정 %.1f초 전 "지금!" 신호. 예고는 어떤 경우에도 %.2f초 이상.'):format(
			Tuning.ROLL_IFRAME_END - Tuning.ROLL_IFRAME_START,
			Tuning.LATENCY_GRACE,
			Report.rollInputWindow(),
			Tuning.PARRY_WINDOW_END - Tuning.PARRY_WINDOW_START,
			Tuning.LATENCY_GRACE,
			Report.parryInputWindow(),
			BossDefs.IMMINENT_CUE,
			BossDefs.MIN_WINDUP
		)
	)
	line("")
	line(
		"| 패턴 | 페이즈 | 색 | 예고 1P | 예고 2P | 가장 짧은 예고(2P+빠른 톱니) | 판정 수 | 막기 | 쳐내기 | 빈틈 1P / 2P |"
	)
	line("|---|---|---|---|---|---|---|---|---|---|")
	for _, r in Report.patternRows() do
		line(
			("| %s | %s | %s | %s | %s | %s | %d | %s | %s | %s / %s |"):format(
				r.name,
				r.phases,
				if r.color == "red" then "빨강" else "노랑",
				if r.windup1 then f2(r.windup1) else "–",
				f2(r.windup2),
				f2(r.worst),
				r.hits,
				if r.guardable then "○" else "✕",
				if r.parryable then "○" else "✕",
				f2(r.recover1),
				f2(r.recover2)
			)
		)
	end
	line("")

	line("### 스태미나(기력)")
	line("")
	local maxSt = Fighter.statsForLevel(1).maxStamina
	line(
		("레벨 1 기력 %d, 레벨당 +%d. 마지막 사용 %.1f초 뒤부터 초당 %d 회복(가드 중 %d%%). 0 이 아니면 행동 가능(0 아래로 안 감)."):format(
			maxSt,
			Tuning.STAMINA_PER_LEVEL,
			Tuning.STAMINA_REGEN_DELAY,
			Tuning.STAMINA_REGEN,
			math.floor(Tuning.STAMINA_GUARD_REGEN_SCALE * 100)
		)
	)
	line("")
	line("| 행동 | 기력 | 가득 찬 기력으로(레벨 1) | 다 쓰고 가득 차기까지 |")
	line("|---|---|---|---|")
	local actions = {
		{ "약공격 1·2타", Moves.byKey.light1.stamina },
		{ "약공격 3타", Moves.byKey.light3.stamina },
		{ "강공격", Moves.byKey.heavy.stamina },
		{ "구르기", Tuning.ROLL_COST },
		{ "쳐내기", Tuning.PARRY_COST },
	}
	for _, a in actions do
		line(
			("| %s | %d | %d번 | %.1f초 |"):format(
				a[1],
				a[2],
				math.ceil(maxSt / a[2]),
				Tuning.STAMINA_REGEN_DELAY + maxSt / Tuning.STAMINA_REGEN
			)
		)
	end
	line(
		("| 가드로 막기 | 받은 피해 ×%.1f | – | 받는 피해 %d%%, 모자라면 가드 깨짐 %.1f초 |"):format(
			Tuning.GUARD_STAMINA_PER_DAMAGE,
			math.floor(Tuning.GUARD_DAMAGE_TAKEN * 100),
			Tuning.GUARD_BREAK_STAGGER
		)
	)
	line("")

	line("### 회복(물약)")
	line("")
	line("| 항목 | 값 |")
	line("|---|---|")
	line(("| 개수 | %d (등불에서 쉬거나 깨어나면 다시 참) |"):format(Tuning.FLASK_MAX))
	line(
		("| 회복량 | 최대 체력의 %d%% (레벨 1: %d) |"):format(
			math.floor(Tuning.FLASK_HEAL_RATIO * 100),
			math.floor(Fighter.statsForLevel(1).maxHp * Tuning.FLASK_HEAL_RATIO)
		)
	)
	line(
		("| 마시는 시간 | %.1f초 (%.1f초에 회복, 그동안 느리게 걸음) |"):format(
			Tuning.FLASK_DRINK_TIME,
			Tuning.FLASK_HEAL_AT
		)
	)
	line(
		("| 결투 | 물약 %d개, 레벨 %d 능력치로 맞춤 |"):format(
			Tuning.PVP_DUEL_FLASKS,
			Tuning.PVP_DUEL_LEVEL
		)
	)
	line("")

	line("### 불씨 보상과 강해지기")
	line("")
	line("| 얻는 곳 | 불씨 | 비고 |")
	line("|---|---|---|")
	for _, def in MobDefs.list do
		line(
			("| %s | %d | 체력 %d, 강인도 %d |"):format(
				Strings.get("mob." .. def.key),
				def.embers,
				def.hp,
				def.poise
			)
		)
	end
	line(
		("| %s 처치 | %d | 도우미 %d%% (보스 체력 %d%% 이상 깎아야), 첫 처치 외형 보상 |"):format(
			Strings.get("boss.name"),
			Tuning.BOSS_REWARD_EMBERS,
			math.floor(Tuning.HELPER_REWARD_SCALE * 100),
			math.floor(Tuning.HELPER_MIN_DAMAGE_RATIO * 100)
		)
	)
	line("")
	line("| 레벨 | 올리는 비용 | 누적 | 체력 | 기력 |")
	line("|---|---|---|---|---|")
	local total = 0
	for level = 1, Tuning.MAX_LEVEL do
		local stats = Fighter.statsForLevel(level)
		local cost = if level < Tuning.MAX_LEVEL then Lantern.levelCost(level) else 0
		line(
			("| %d | %s | %d | %d | %d |"):format(
				level,
				if cost > 0 then tostring(cost) else "최고",
				total,
				stats.maxHp,
				stats.maxStamina
			)
		)
		total += cost
	end
	line("")

	line(
		("### 보스 한 번 도전 승률(시뮬레이션 %d회씩, 체력 %d)"):format(
			runs,
			BossDefs.MAX_HP
		)
	)
	line("")
	line("| 실력 | 레벨 1 | 레벨 4 | 레벨 6 | 레벨 1 이긴 판 평균 시간 |")
	line("|---|---|---|---|---|")
	for _, key in { "novice", "average", "skilled" } do
		local s1 = CombatSim.bossStats(key, 1, runs)
		local s3 = CombatSim.bossStats(key, 4, runs)
		local s5 = CombatSim.bossStats(key, 6, runs)
		line(
			("| %s | %s | %s | %s | %.0f초 |"):format(
				CombatSim.profiles[key].label,
				pct(s1.winRate),
				pct(s3.winRate),
				pct(s5.winRate),
				s1.avgWinSeconds
			)
		)
	end
	line("")

	line(("### 첫 10분 진행 곡선(시뮬레이션 %d회 중앙값)"):format(runs))
	line("")
	local summaries = {}
	for _, key in { "novice", "average", "skilled" } do
		summaries[key] = Progression.summary(key, runs, 10)
	end
	line(
		"| 분 | 처음 해 보는 아이: 위치 · 레벨 · 불씨 · 쓰러짐 · 보스 처치 | 조금 해 본 아이 | 익숙한 플레이어 |"
	)
	line("|---|---|---|---|")
	for m = 1, 10 do
		local cells = {}
		for _, key in { "novice", "average", "skilled" } do
			local r = summaries[key].rows[m]
			table.insert(
				cells,
				("%s · Lv%d · %d · %d · %s"):format(
					Strings.get(r.zone),
					r.level,
					r.embers,
					r.deaths,
					pct(r.clearRate)
				)
			)
		end
		line(("| %d | %s | %s | %s |"):format(m, cells[1], cells[2], cells[3]))
	end
	line("")
	line(
		"| 이정표(중앙값, 도달 비율) | 처음 해 보는 아이 | 조금 해 본 아이 | 익숙한 플레이어 |"
	)
	line("|---|---|---|---|")
	local names = {
		{ "lantern:gate_lantern", "첫 등불" },
		{ "lantern:cloister_lantern", "등나무 회랑 등불" },
		{ "midboss_clear", "풍향계 기사 첫 처치" },
		{ "lantern:ante_lantern", "대기실 등불(보스 앞)" },
		{ "first_kill", "첫 처치" },
		{ "first_shadow_recovered", "첫 불씨 그림자 회수" },
		{ "first_level_up", "첫 강해지기" },
		{ "first_boss_attempt", "첫 보스 도전" },
		{ "boss_clear", "보스 처치" },
	}
	for _, extra in Report.extraMilestones or {} do
		table.insert(names, extra)
	end
	for _, pair in names do
		local cells = {}
		for _, key in { "novice", "average", "skilled" } do
			local m = summaries[key].milestones[pair[1]]
			table.insert(
				cells,
				if m then ("%d초 (%s)"):format(math.floor(m.median + 0.5), pct(m.reached)) else "–"
			)
		end
		line(("| %s | %s | %s | %s |"):format(pair[2], cells[1], cells[2], cells[3]))
	end

	-- 품질 Phase 4: 구역 곡선과 첫 30분 막힘 검사
	local Curves = require(Shared.Game.Config.Curves)
	local Difficulty = require(Shared.Game.Difficulty)
	local Layout = require(Shared.Game.Layout)
	line("")
	line("### 구역 난이도 곡선(품질 Phase 4)")
	line("")
	line(
		"| 구역 | 깨어나는 등불 | 가장 센 적 체력 | 가장 아픈 한 방 | 위협(체력×한 방) | 잡몹 불씨 합 | 등불에서 걷는 거리 |"
	)
	line("|---|---|---|---|---|---|---|")
	for _, row in Difficulty.zones() do
		line(
			("| %s | %s | %d | %d | %d | %d | %d 스터드(%.0f초) |"):format(
				Strings.get(row.zone, "ko"),
				Strings.get(Layout.lanternById[row.lantern].zone, "ko") .. " 등불",
				row.hp,
				row.maxHit,
				row.threat,
				row.embers,
				row.walk,
				row.walk / Tuning.WALK_SPEED
			)
		)
	end
	line("")
	line(
		("등불의 응원: 같은 구역에서 %d번 잠들면 1단계(최대 %d단계), 단계마다 물약 +%d·최대 체력 +%d%%(무료, 판매 안 함, 결투에는 안 씀)."):format(
			Curves.CHEER.start,
			Curves.CHEER.maxLevel,
			Curves.CHEER.flasksPerLevel,
			math.floor(Curves.CHEER.hpPerLevel * 100 + 0.5)
		)
	)
	line("")
	line(
		("| 첫 %d분(%d회) | 처음 해 보는 아이 | 조금 해 본 아이 | 익숙한 플레이어 |"):format(
			Curves.TARGETS.minutes,
			runs
		)
	)
	line("|---|---|---|---|")
	local rows30 = { worst = {}, reach = {}, clear = {}, attempts = {} }
	for _, key in { "novice", "average", "skilled" } do
		local worst, reach, clear, attempts = 0, 0, 0, {}
		for seed = 1, runs do
			local r = Progression.run(key, seed * 104729, Curves.TARGETS.minutes)
			worst = math.max(worst, r.maxZoneDeaths)
			if r.milestones.first_boss_attempt then
				reach += 1
			end
			if r.bossWon then
				clear += 1
			end
			table.insert(attempts, r.bossAttempts)
		end
		table.sort(attempts)
		table.insert(rows30.worst, tostring(worst))
		table.insert(rows30.reach, pct(reach / runs))
		table.insert(rows30.clear, pct(clear / runs))
		table.insert(rows30.attempts, tostring(attempts[math.ceil(#attempts / 2)]))
	end
	line(
		("| 같은 구역에서 가장 많이 잠든 횟수(목표 ≤ %d) | %s |"):format(
			Curves.TARGETS.maxSleepsPerZone,
			table.concat(rows30.worst, " | ")
		)
	)
	line(("| 첫 보스까지 간 비율 | %s |"):format(table.concat(rows30.reach, " | ")))
	line(("| 30분 안에 보스 처치 | %s |"):format(table.concat(rows30.clear, " | ")))
	line(("| 보스 도전 횟수(중앙값) | %s |"):format(table.concat(rows30.attempts, " | ")))
	return table.concat(out, "\n")
end

return Report
