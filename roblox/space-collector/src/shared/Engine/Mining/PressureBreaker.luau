--!strict
--[[
	[C 확장 구현] 압력 게이지 파쇄 판정기. Extensions/MiningNode 의 Breaker 인터페이스를 구현한다.

	레이저를 누르고 있는 동안 압력이 0 → 1 로 오른다(pressureAt). 손을 뗐을 때 압력이 노드의
	초록 칸(pressureWindow) 안이면 "쩍!" 하고 갈라진다.
	  - 서버 권한: 압력 값은 클라이언트가 보내지 않는다. 서버가 "누르기 시작"과 "뗌" 요청을 받은
	    서버 시각 차이로 계산한다(왕복 지연이 시작·끝에 비슷하게 더해져 거의 상쇄된다).
	  - 레이저 힘이 노드 단단함(hardness)보다 높을수록 초록 칸 시작이 앞당겨져 쉬워진다(widen).
	  - 단단함이 레이저 힘보다 크면 아예 깰 수 없다("too_hard" → 레이저 업그레이드 안내).
	  - 초록 칸을 지나치면 "too_strong"(과열), 못 미치면 "too_weak".
]]

local MiningNode = require(script.Parent.Parent.Extensions.MiningNode)

export type Verdict = "ok" | "too_weak" | "too_strong" | "too_hard"

export type Config = {
	chargeRate: number, -- 초당 압력 증가(기본)
	widenPerPower: number, -- (힘 - 단단함) 1 당 초록 칸 시작을 앞당기는 양
	maxWiden: number,
	overheatAt: number, -- 누르고만 있어도 이 압력을 넘으면 자동 과열
}

export type Roll = () -> number -- [0, 1)

local PressureBreaker = {}

PressureBreaker.DEFAULT = table.freeze({
	chargeRate = 0.5,
	widenPerPower = 0.08,
	maxWiden = 0.2,
	overheatAt = 1.15,
}) :: Config

function PressureBreaker.pressureAt(elapsed: number, chargeRate: number): number
	if elapsed ~= elapsed or elapsed < 0 then
		return 0
	end
	return elapsed * chargeRate
end

-- 이 레이저 힘에서의 초록 칸 { 시작, 끝 }
function PressureBreaker.window(
	node: MiningNode.NodeDef,
	laserPower: number,
	config: Config
): (number, number)
	local lo, hi = node.pressureWindow[1], node.pressureWindow[2]
	local widen = math.clamp((laserPower - node.hardness) * config.widenPerPower, 0, config.maxWiden)
	return math.max(0.05, lo - widen), hi
end

function PressureBreaker.judge(
	node: MiningNode.NodeDef,
	pressure: number,
	laserPower: number,
	config: Config
): Verdict
	if laserPower + 1e-9 < node.hardness then
		return "too_hard"
	end
	local lo, hi = PressureBreaker.window(node, laserPower, config)
	if pressure ~= pressure or pressure < lo then
		return "too_weak"
	elseif pressure > hi then
		return "too_strong"
	end
	return "ok"
end

-- 산출량 굴리기: 각 yield 마다 min..max 정수(같은 아이템은 합친다)
function PressureBreaker.rollYields(node: MiningNode.NodeDef, roll: Roll): { [string]: number }
	local result: { [string]: number } = {}
	for _, yield in node.yields do
		local span = yield.max - yield.min + 1
		local n = yield.min + math.clamp(math.floor(roll() * span), 0, span - 1)
		if n > 0 then
			result[yield.itemId] = (result[yield.itemId] or 0) + n
		end
	end
	return result
end

export type Breaker = MiningNode.Breaker & { config: Config, roll: Roll }

function PressureBreaker.new(config: Config, roll: Roll): Breaker
	local breaker = { config = config, roll = roll }
	function breaker.tryBreak(
		self: any,
		node: MiningNode.NodeDef,
		pressure: number,
		laserPower: number
	): (boolean, { MiningNode.Yield })
		if PressureBreaker.judge(node, pressure, laserPower, self.config) ~= "ok" then
			return false, {}
		end
		local list: { MiningNode.Yield } = {}
		local rolled = PressureBreaker.rollYields(node, self.roll)
		local ids = {}
		for itemId in rolled do
			table.insert(ids, itemId)
		end
		table.sort(ids)
		for _, itemId in ids do
			table.insert(list, { itemId = itemId, min = rolled[itemId], max = rolled[itemId] })
		end
		return true, list
	end
	assert(MiningNode.conformsBreaker(breaker), "PressureBreaker must implement Breaker")
	return (breaker :: any) :: Breaker
end

return PressureBreaker
