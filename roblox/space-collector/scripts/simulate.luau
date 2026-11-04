--!nonstrict
--[[
	밸런스 시뮬레이션:  lune run scripts/simulate.luau [시드 수=25] [분=10]
	실제 게임 규칙(Game/Actions, 설정 표)으로 첫 N분 진행을 여러 번 돌려 중앙값을 Markdown 표로 출력한다.
	결과는 README "밸런스" 절에 붙여 넣는다. 모든 수치는 예시 데이터다.
]]

local process = require("@lune/process")
local VirtualGame = require("../tests/lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Sim = virtualRequire(ServerStorage.Tests.Balance.BalanceSim)
local Items = virtualRequire(ReplicatedStorage.Shared.Game.Config.Items)
local Upgrades = virtualRequire(ReplicatedStorage.Shared.Game.Config.Upgrades)
local Ships = virtualRequire(ReplicatedStorage.Shared.Game.Config.Ships)
local ShipStats = virtualRequire(ReplicatedStorage.Shared.Engine.Ships.ShipStats)
local UpgradeTree = virtualRequire(ReplicatedStorage.Shared.Engine.Upgrades.UpgradeTree)

local seeds = tonumber(process.args[1]) or 25
local minutes = tonumber(process.args[2]) or 15
local reports = Sim.runMany(seeds, { duration = minutes * 60, efficiency = 0.7 })
local slowReports = Sim.runMany(seeds, { duration = minutes * 60, efficiency = 0.45 })
local t = Sim.fmtTime

local function row(cells)
	print("| " .. table.concat(cells, " | ") .. " |")
end

print(
	("### 첫 %d분 진행 곡선 (시뮬레이션 %d회 중앙값, 혼자·풀빛 행성. 보통 = 조종 효율 70%%, 느림 = 45%%)\n"):format(
		minutes,
		seeds
	)
)
row({
	"이정표",
	"목표",
	"보통 중앙값",
	"보통 최소~최대",
	"느림 중앙값",
	"도달(보통/느림)",
})
row({ "---", "---", "---", "---", "---", "---" })
local targets = {
	{ "launch", "출발 버튼", "0:10 이내" },
	{ "firstCollect", "첫 흡입", "0:30 이내" },
	{ "firstTankFull", "탱크 가득", "2:00 이내" },
	{ "firstSale", "첫 판매", "2:45 이내" },
	{ "firstUpgrade", "첫 업그레이드(튜토리얼 무료)", "3:00 이내" },
	{ "firstTier2", "큰 물체(2단계) 흡입", "3:30 이내" },
	{ "tutorialDone", "튜토리얼 끝", "5:00 이내" },
	{ "savingFor_bunny", "참새호 업그레이드 15개 완료", "5:30 이후" },
	{ "playtimeBox", "10분 비행 상자", "10:00" },
	{ "ship_bunny", "토끼호 구입", "보통 9~12분, 느림 13분 이내" },
	{ "zone_frost", "서리 항로 열기(30분 실행)", "보통 20분 이내" },
	{ "ship_bear", "곰돌이호 구입(30분 실행)", "-" },
}
for _, entry in targets do
	local med, n, lo, hi = Sim.milestone(reports, entry[1])
	local slowMed, slowN = Sim.milestone(slowReports, entry[1])
	row({
		entry[2],
		entry[3],
		t(med),
		t(lo) .. "~" .. t(hi),
		t(slowMed),
		("%d/%d · %d/%d"):format(n, #reports, slowN, #slowReports),
	})
end

print("\n### 분 단위 곡선 (중앙값, 보통 / 느림)\n")
row({
	"시각",
	"누적 획득(보통)",
	"업그레이드 수(보통)",
	"누적 획득(느림)",
	"업그레이드 수(느림)",
	"배(보통)",
})
row({ "---", "---", "---", "---", "---", "---" })
local function sampleMedian(list, minute, field)
	local values = {}
	for _, r in list do
		local s = r.samples[minute]
		if s then
			table.insert(values, s[field])
		end
	end
	return Sim.median(values) or 0
end
for minute = 1, minutes do
	local ships = {}
	for _, r in reports do
		local s = r.samples[minute]
		if s then
			ships[s.ship] = (ships[s.ship] or 0) + 1
		end
	end
	local topShip, topCount = "-", 0
	for id, count in ships do
		if count > topCount then
			topShip, topCount = id, count
		end
	end
	row({
		("%d:00"):format(minute),
		tostring(math.floor(sampleMedian(reports, minute, "totalEarned"))),
		tostring(sampleMedian(reports, minute, "upgrades")),
		tostring(math.floor(sampleMedian(slowReports, minute, "totalEarned"))),
		tostring(sampleMedian(slowReports, minute, "upgrades")),
		topShip,
	})
end

local function medianOf(field)
	local values = {}
	for _, r in reports do
		table.insert(values, r[field])
	end
	return math.floor(Sim.median(values) or 0)
end
local gaps, slowGaps = {}, {}
for _, r in reports do
	table.insert(gaps, Sim.longestPurchaseGap(r))
end
for _, r in slowReports do
	table.insert(slowGaps, Sim.longestPurchaseGap(r))
end
print("\n### 첫 " .. minutes .. "분 수입 구성 (보통, 중앙값, 크레딧)\n")
row({
	"판매",
	"첫 발견 보너스",
	"튜토리얼 단계 보상",
	"출석 1일차",
	"오늘의 의뢰",
	"거대 잔해 참가",
	"10분 비행 상자",
	"판매 횟수",
	"수집 개수",
})
row({ "---", "---", "---", "---", "---", "---", "---", "---", "---" })
row({
	tostring(medianOf("saleIncome")),
	tostring(medianOf("discoveryBonus")),
	tostring(medianOf("stageRewards")),
	tostring(medianOf("dailyReward")),
	tostring(medianOf("questRewards")),
	tostring(medianOf("bossReward")),
	tostring(medianOf("playtimeReward")),
	tostring(medianOf("trips")),
	tostring(medianOf("collected")),
})
print(
	("\n살 것이 없는 가장 긴 공백(중앙값): 보통 %s, 느림 %s (목표 4:00 이하)\n"):format(
		t(Sim.median(gaps)),
		t(Sim.median(slowGaps))
	)
)

-- Quality Phase 4: "할 일" 공백·구매 기다림·벽 배수 (Config/Progression.TARGETS)
local T = Sim.TARGETS
local function perRun(list, fn)
	local values = {}
	for _, r in list do
		table.insert(values, fn(r))
	end
	return Sim.median(values) or 0
end
local function maxWait(r)
	local longest = 0
	for _, w in (Sim.purchaseWaits(r)) do
		longest = math.max(longest, w)
	end
	return longest
end
print(("### 할 일 공백·난이도 벽 (첫 %d분, 시드 %d개 중앙값)\n"):format(minutes, seeds))
row({ "지표", "목표", "보통", "느림" })
row({ "---", "---", "---", "---" })
row({
	"가장 긴 할 일 공백(구매·의뢰·배지·발견·보상)",
	("%s 이하"):format(t(T.MAX_IDLE_GAP)),
	t(perRun(reports, function(r)
		return (Sim.longestActivityGap(r))
	end)),
	t(perRun(slowReports, function(r)
		return (Sim.longestActivityGap(r))
	end)),
})
row({
	"다음 구매까지 가장 긴 기다림",
	("보통 %s · 느림 %s 이하"):format(t(T.MAX_PURCHASE_WAIT), t(T.MAX_PURCHASE_WAIT_SLOW)),
	t(perRun(reports, maxWait)),
	t(perRun(slowReports, maxWait)),
})
row({
	"벽 배수(그때까지 가장 긴 기다림 대비)",
	("%.1f배 이하"):format(T.MAX_WAIT_JUMP),
	("%.2f"):format(perRun(reports, function(r)
		return Sim.worstWaitJump((Sim.purchaseWaits(r)), T.WAIT_JUMP_FLOOR)
	end)),
	("%.2f"):format(perRun(slowReports, function(r)
		return Sim.worstWaitJump((Sim.purchaseWaits(r)), T.WAIT_JUMP_FLOOR)
	end)),
})
row({
	"청소 배지 개수 · 배지 크레딧",
	"-",
	("%d · %d"):format(perRun(reports, function(r)
		return r.badges
	end), perRun(reports, function(r)
		return r.badgeReward
	end)),
	("%d · %d"):format(perRun(slowReports, function(r)
		return r.badges
	end), perRun(slowReports, function(r)
		return r.badgeReward
	end)),
})
print("")

print("### 수집물 (풀빛 행성: 처음 10분에 보이는 것)\n")
row({
	"물체",
	"흡입 힘(tier)",
	"탱크 차지(weight)",
	"판매가",
	"칸당 가격",
	"기본 흡입 초",
	"출현 가중치",
})
row({ "---", "---", "---", "---", "---", "---", "---" })
for _, def in Items.list do
	if table.find(def.zones, "meadow") then
		row({
			def.id,
			tostring(def.tier),
			tostring(def.weight),
			tostring(def.value),
			("%.1f"):format(def.value / def.weight),
			tostring(def.pullTime),
			tostring(def.spawnWeight),
		})
	end
end

print("\n### 업그레이드 비용·효과 (참새호 상한 5레벨까지)\n")
row({ "레벨", "반경 비용 → 반경", "탱크 비용 → 용량", "힘 비용 → 힘·흡입 속도" })
row({ "---", "---", "---", "---" })
local sparrow = Ships.byId.sparrow
for level = 0, sparrow.upgradeCap - 1 do
	local levels = { radius = level + 1, capacity = level + 1, power = level + 1 }
	local stats = ShipStats.compute(sparrow, levels, Upgrades.byId)
	row({
		("%d → %d"):format(level, level + 1),
		("%d → %.0f"):format(UpgradeTree.cost(Upgrades.byId.radius, level), stats.radius),
		("%d → %d"):format(UpgradeTree.cost(Upgrades.byId.capacity, level), stats.capacity),
		("%d → %.1f · ×%.2f"):format(
			UpgradeTree.cost(Upgrades.byId.power, level),
			stats.power,
			stats.pullSpeed
		),
	})
end

print("\n### 우주선 (탱크 용량은 업그레이드 0 기준)\n")
row({ "배", "가격", "속도", "반경", "탱크", "힘", "업그레이드 상한" })
row({ "---", "---", "---", "---", "---", "---", "---" })
for _, def in Ships.list do
	row({
		def.id,
		tostring(def.price),
		tostring(def.speed),
		tostring(def.baseRadius),
		tostring(def.baseCapacity),
		tostring(def.basePower),
		tostring(def.upgradeCap),
	})
end
