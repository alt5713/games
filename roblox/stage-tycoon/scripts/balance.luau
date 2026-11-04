--[[
	밸런스 리포트:  lune run scripts/balance.luau [초]
	tests/sim/BalanceSim 으로 신규 유저의 첫 세션을 재생하고 README 용 마크다운 표를 출력한다.
	목표를 벗어나면 종료 코드 1.
]]

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local VirtualGame = require("../tests/lib/VirtualGame")

local game, virtualRequire = VirtualGame.create(process.cwd, "test.project.json", {
	Vector2 = roblox.Vector2,
	Vector3 = roblox.Vector3,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
})
local BalanceSim = virtualRequire(game:GetService("ServerStorage").Tests.Sim.BalanceSim)
local Format = virtualRequire(game:GetService("ReplicatedStorage").Shared.Economy.Format)

local seconds = tonumber(process.args[1]) or 600

local function clock(t: number?): string
	if t == nil then
		return "-"
	end
	return ("%d:%02d"):format(t // 60, t % 60)
end

local run = BalanceSim.run({ seconds = 600 })
local rows = BalanceSim.costTable()

print("### 첫 10분 진행 곡선 (분 단위)\n")
print("| 분 | 초당 팬 | 누적 팬 | 구매 수 | 무대 단계 |")
print("| --- | --- | --- | --- | --- |")
for _, m in run.minutes do
	if m.minute <= 10 then
		print(("| %d | %s | %s | %d | %d |"):format(m.minute, Format.rate(m.perSecond), Format.short(m.lifetime), m.owned, m.tier))
	end
end

print("\n### 구매 타임라인 (첫 10분)\n")
print("| 시각 | 건물 | 비용 | 구매 후 초당 팬 |")
print("| --- | --- | --- | --- |")
for _, p in run.purchases do
	if p.t <= 600 then
		print(("| %s | `%s` | %s | %s |"):format(clock(p.t), p.id, Format.short(p.cost), Format.rate(p.perSecondAfter)))
	end
end

print("\n### 수익/업그레이드 비용 표 (배수 1 기준)\n")
print("| 단계 | 건물 | 종류 | 비용 | 구매 후 초당 팬 | 증가분 | 회수 시간 | 모으는 시간 |")
print("| --- | --- | --- | --- | --- | --- | --- | --- |")
for _, r in rows do
	print(
		("| %d | `%s` | %s | %s | %s | %s | %s | %s |"):format(
			r.tier,
			r.id,
			r.kind,
			Format.short(r.cost),
			Format.rate(r.perSecondAfter),
			Format.rate(r.delta),
			if r.payback then clock(math.floor(r.payback)) else "-",
			if r.saveTime then clock(math.floor(r.saveTime)) else "-"
		)
	)
end

local tiers = {}
local full = BalanceSim.run({ seconds = seconds })
for tier = 2, 5 do
	table.insert(tiers, ("%d단계 %s"):format(tier, clock(full.tierReachedAt[tier])))
end
print(("\n무대 완공 시각(%d초 시뮬레이션): %s"):format(seconds, table.concat(tiers, ", ")))
print(
	("첫 구매 %s · 첫 연습생 %s · 첫 공연 %s · 10분 수입 비중: 생산 %s / 공연 %s / 세션 목표 %s / 출석 %s / 튜토리얼 %s"):format(
		clock(run.purchases[1] and run.purchases[1].t),
		clock(run.firstDrawAt),
		clock(run.firstShowAt),
		Format.short(run.sources.income),
		Format.short(run.sources.shows),
		Format.short(run.sources.goals),
		Format.short(run.sources.daily),
		Format.short(run.sources.tutorial)
	)
)

-- 품질 Phase 4: 첫 리버스까지 (리버스 버튼이 켜지면 바로 누르는 유저)
local untilRebirth = BalanceSim.run({ seconds = 45 * 60, stopAtRebirth = true })
print("\n### 첫 리버스까지 구매 타임라인 (10분 이후)\n")
print("| 시각 | 건물 | 비용 | 간격 |")
print("| --- | --- | --- | --- |")
local previousT = 0
for _, p in untilRebirth.purchases do
	if p.t > 600 then
		print(("| %s | `%s` | %s | %ds |"):format(clock(p.t), p.id, Format.short(p.cost), p.t - previousT))
	end
	previousT = p.t
end
print(
	("\n첫 리버스 가능 %s · 첫 리버스까지 최대 구매 간격 %ds"):format(
		clock(untilRebirth.firstRebirthAt),
		BalanceSim.maxGap(untilRebirth)
	)
)

local problems = BalanceSim.check(run, rows)
for _, problem in BalanceSim.checkRebirth(untilRebirth) do
	table.insert(problems, problem)
end
if #problems > 0 then
	print("\n목표 미달: " .. table.concat(problems, "; "))
	process.exit(1)
end
print("\n모든 목표 충족")
