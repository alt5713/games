--!nonstrict
--[[
	밸런스 시뮬레이션:  lune run scripts/simulate.luau [시드 수=25] [분=10]   (CI·docs/balance.md: 25 30)
	실제 게임 규칙(Game/Actions, 설정 표)으로 첫 N분 진행을 여러 번 돌려 중앙값을 Markdown 표로 출력한다.
	결과는 README "밸런스" 절에 붙여 넣는다. 모든 수치는 예시 데이터다.
]]

local process = require("@lune/process")
local VirtualGame = require("../../space-collector/tests/lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Sim = virtualRequire(ServerStorage.Tests.Balance.BalanceSim)
local Items = virtualRequire(Shared.Game.Config.Items)
local Nodes = virtualRequire(Shared.Game.Config.Nodes)
local Ships = virtualRequire(Shared.Game.Config.Ships)
local Stations = virtualRequire(Shared.Game.Config.Stations)
local Systems = virtualRequire(Shared.Game.Config.Systems)
local Upgrades = virtualRequire(Shared.Game.Config.Upgrades)
local Market = virtualRequire(Shared.Game.Config.Market)
local DynamicMarket = virtualRequire(Shared.Engine.Economy.DynamicMarket)
local ShipStats = virtualRequire(Shared.Engine.Ships.ShipStats)
local UpgradeTree = virtualRequire(Shared.Engine.Upgrades.UpgradeTree)
local PressureBreaker = virtualRequire(Shared.Engine.Mining.PressureBreaker)
local Actions = virtualRequire(Shared.Game.Actions)

local seeds = tonumber(process.args[1]) or 25
local minutes = tonumber(process.args[2]) or 10
local typical = Sim.runMany(seeds, { duration = minutes * 60, efficiency = 0.7, timingError = 0.18 })
local slow = Sim.runMany(seeds, { duration = minutes * 60, efficiency = 0.45, timingError = 0.3 })
local t = Sim.fmtTime

local function row(cells)
	print("| " .. table.concat(cells, " | ") .. " |")
end

print(
	("### 첫 %d분 진행 곡선 (시뮬레이션 %d회 중앙값, 혼자·닻별 → 노을 성계·패스 없음. 보통 = 조종 효율 70%%·타이밍 오차 0.18초, 느림 = 45%%·0.3초)\n"):format(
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
local BALANCE_TARGETS = {
	{ "launch", "출항 버튼", "0:10 이내" },
	{ "firstBreak", "첫 파쇄(쩍!)", "0:45 이내" },
	{ "firstCargoFull", "화물칸 가득", "2:30 이내" },
	{ "firstSale", "첫 판매", "3:00 이내" },
	{ "freeUpgrade", "첫 업그레이드(튜토리얼 무료)", "3:00 이내" },
	{ "tutorialDone", "튜토리얼 끝(계약·성계 지도)", "3:30 이내" },
	{ "firstPaidUpgrade", "첫 유료 업그레이드", "4:00 이내" },
	{ "firstContractDone", "첫 운송 계약 완료", "6:00 이내" },
	{ "starterMaxed", "참새호 업그레이드 상한", "5:00 이후" },
	{ "playtimeBox", "10분 비행 상자", "10:00" },
	{ "ship_mole", "두더지호(2번째 배) 구입", "보통 9~12분, 느림 14분 이내" },
	{ "zone_sunset", "노을 성계 항로 열기", "-" },
	{ "arrive_sunset", "노을 성계 도착", "보통 20분 이내" },
	{ "ship_swallow", "제비호(3번째 배) 구입", "-" },
}
for _, entry in BALANCE_TARGETS do
	local med, n, lo, hi = Sim.milestone(typical, entry[1])
	local slowMed, slowN = Sim.milestone(slow, entry[1])
	row({
		entry[2],
		entry[3],
		t(med),
		if lo then t(lo) .. "~" .. t(hi) else "-",
		t(slowMed),
		("%d/%d · %d/%d"):format(n, seeds, slowN, seeds),
	})
end

local function medianOf(reports, fn)
	local values = {}
	for _, r in reports do
		table.insert(values, fn(r))
	end
	return Sim.median(values) or 0
end
print("")
print(
	("- %d분 동안 번 크레딧(중앙값): 보통 %d · 느림 %d / 출항 횟수 %d · %d / 파쇄 %d · %d / 가장 긴 '살 것 없음' 구간 %s · %s"):format(
		minutes,
		medianOf(typical, function(r)
			return r.totalEarned
		end),
		medianOf(slow, function(r)
			return r.totalEarned
		end),
		medianOf(typical, function(r)
			return r.trips
		end),
		medianOf(slow, function(r)
			return r.trips
		end),
		medianOf(typical, function(r)
			return r.breaks
		end),
		medianOf(slow, function(r)
			return r.breaks
		end),
		t(medianOf(typical, Sim.longestPurchaseGap)),
		t(medianOf(slow, Sim.longestPurchaseGap))
	)
)
local sources = { "sell", "contract", "quest", "daily", "tutorial", "discovery", "playtime", "badge" }
local parts = {}
for _, source in sources do
	table.insert(
		parts,
		("%s %d"):format(
			source,
			medianOf(typical, function(r)
				return r.earnedBySource[source] or 0
			end)
		)
	)
end
print("- 수입 구성(보통, 중앙값): " .. table.concat(parts, " · "))

-- Quality Phase 4: 할 일 공백·구매 기다림·벽(Config/Progression.TARGETS)
local T = Sim.TARGETS
local floor = T.WAIT_JUMP_FLOOR
local function longestWait(r)
	local waits = Sim.purchaseWaits(r)
	local m = 0
	for _, w in waits do
		m = math.max(m, w)
	end
	return m
end
local function jump(r)
	return Sim.worstWaitJump((Sim.purchaseWaits(r)), floor)
end
local function gap(r)
	return (Sim.longestActivityGap(r))
end
local function maxOf(reports, fn)
	local m = 0
	for _, r in reports do
		m = math.max(m, fn(r))
	end
	return m
end
print(
	("\n### 할 일 공백·벽 (첫 %d분, 목표: 할 일 공백 %d초 이하, 구매 기다림 보통 %s·느림 %s 이하, 벽 %.1f배 이하)\n"):format(
		minutes,
		T.MAX_IDLE_GAP,
		t(T.MAX_PURCHASE_WAIT),
		t(T.MAX_PURCHASE_WAIT_SLOW),
		T.MAX_WAIT_JUMP
	)
)
row({ "지표", "보통 중앙값", "보통 최댓값", "느림 중앙값", "느림 최댓값" })
row({ "---", "---", "---", "---", "---" })
row({
	"가장 긴 할 일 공백",
	t(medianOf(typical, gap)),
	t(maxOf(typical, gap)),
	t(medianOf(slow, gap)),
	t(maxOf(slow, gap)),
})
row({
	"다음 구매까지 가장 긴 기다림",
	t(medianOf(typical, longestWait)),
	t(maxOf(typical, longestWait)),
	t(medianOf(slow, longestWait)),
	t(maxOf(slow, longestWait)),
})
row({
	"벽 배수(갑자기 길어진 기다림)",
	("%.2f"):format(medianOf(typical, jump)),
	("%.2f"):format(maxOf(typical, jump)),
	("%.2f"):format(medianOf(slow, jump)),
	("%.2f"):format(maxOf(slow, jump)),
})
row({
	"받은 항해 배지 수",
	tostring(medianOf(typical, function(r)
		local n = 0
		for _ in r.profile.milestones.done do
			n += 1
		end
		return n
	end)),
	"-",
	tostring(medianOf(slow, function(r)
		local n = 0
		for _ in r.profile.milestones.done do
			n += 1
		end
		return n
	end)),
	"-",
})

-- 채굴량 표
print("\n### 채굴량 (노드 1개 = 기대 조각·값, 닻별 정거장 기본 시세)\n")
row({
	"노드",
	"희귀도",
	"단단함",
	"초록 칸(시작 배 힘 1.6)",
	"조각 기대",
	"기대 값",
	"리스폰",
})
row({ "---", "---", "---", "---", "---", "---", "---" })
local market = Market.new()
for _, node in Nodes.list do
	local lo, hi = PressureBreaker.window(node, math.max(node.hardness, 1.6), Actions.BREAKER)
	local pieces, value = 0, 0
	for _, y in node.yields do
		local avg = (y.min + y.max) / 2
		pieces += avg
		value += avg * DynamicMarket.sellPrice(market, "anchor_station", y.itemId)
	end
	row({
		node.id,
		node.rarity,
		tostring(node.hardness),
		("%.2f~%.2f (%.1f~%.1f초)"):format(
			lo,
			hi,
			lo / Actions.BREAKER.chargeRate,
			hi / Actions.BREAKER.chargeRate
		),
		("%.1f"):format(pieces),
		("%d"):format(math.floor(value + 0.5)),
		node.respawnSeconds .. "초",
	})
end

-- 화물칸 표
print("\n### 화물칸 (기본 / 업그레이드 상한 / 화물칸 패스 ×1.5, 광석 무게 1~3)\n")
row({
	"배",
	"역할",
	"가격",
	"기본",
	"상한(단계)",
	"상한 + 패스",
	"속도",
	"레이저 힘(상한)",
	"연료",
})
row({ "---", "---", "---", "---", "---", "---", "---", "---", "---" })
local capAxis = Upgrades.byId.capacity
local powerAxis = Upgrades.byId.power
for _, ship in Ships.list do
	local cap = math.min(capAxis.maxLevel, ship.upgradeCap)
	local maxed = ShipStats.compute(ship, { capacity = cap, power = cap, radius = cap }, Upgrades.byId)
	local withPass = ShipStats.compute(
		ship,
		{ capacity = cap, power = cap, radius = cap },
		Upgrades.byId,
		Actions.modifiers(nil :: any, { now = 0, passes = { cargo_plus = true } } :: any)
	)
	row({
		ship.id,
		ship.role,
		tostring(ship.price),
		tostring(ship.baseCapacity),
		("%d (%d)"):format(maxed.capacity, cap),
		tostring(withPass.capacity),
		tostring(ship.speed),
		("%.1f (%.1f)"):format(ship.basePower, maxed.power),
		tostring(ship.fuelCapacity),
	})
end
print(("\n(레이저 +%.1f/단계, 화물칸 +%d/단계)"):format(powerAxis.perLevel, capAxis.perLevel))

-- 정거장별 시세 표
print(
	"\n### 정거장별 시세 (기본 판매가, 수급 0 · 이벤트 없음. 사는 값은 판매가 +20%)\n"
)
local header = { "품목", "기본가" }
for _, station in Stations.list do
	table.insert(header, station.id)
end
table.insert(header, "가장 비싸게 사는 곳")
row(header)
local sep = {}
for _ = 1, #header do
	table.insert(sep, "---")
end
row(sep)
for _, def in Items.list do
	if def.kind ~= "contract" then
		local cells = { def.id .. (if def.kind == "good" then " (교역품)" else ""), tostring(def.value) }
		local best, bestPrice = "-", 0
		for _, station in Stations.list do
			local sell = DynamicMarket.sellPrice(market, station.id, def.id)
			local buy = DynamicMarket.buyPrice(market, station.id, def.id)
			table.insert(cells, if buy > 0 then ("%d (살 때 %d)"):format(sell, buy) else tostring(sell))
			if sell > bestPrice then
				best, bestPrice = station.id, sell
			end
		end
		table.insert(cells, best)
		row(cells)
	end
end

-- 업그레이드 비용 표
print("\n### 업그레이드 비용 (단계별, 크레딧)\n")
local levels = { 1, 2, 3, 4, 5, 10, 15, 20, 25 }
local h = { "축", "+효과/단계" }
for _, level in levels do
	table.insert(h, tostring(level) .. "단계")
end
table.insert(h, "참새호 상한까지 합계")
row(h)
local s2 = {}
for _ = 1, #h do
	table.insert(s2, "---")
end
row(s2)
for _, axis in Upgrades.list do
	local cells = { axis.id, tostring(axis.perLevel) }
	for _, level in levels do
		table.insert(cells, tostring(UpgradeTree.cost(axis, level - 1)))
	end
	local sum = 0
	for level = 0, Ships.byId.sparrow.upgradeCap - 1 do
		sum += UpgradeTree.cost(axis, level)
	end
	table.insert(cells, tostring(sum))
	row(cells)
end

-- 성계 표
print("\n### 성계 해금\n")
row({ "성계", "안전", "해금 비용", "필요 배 단계" })
row({ "---", "---", "---", "---" })
for _, zone in Systems.list do
	row({ zone.id, Systems.info[zone.id].safety, tostring(zone.unlockCost), tostring(zone.requiresShipTier) })
end
