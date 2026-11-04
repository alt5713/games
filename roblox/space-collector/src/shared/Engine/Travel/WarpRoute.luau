--!strict
--[[
	[C 확장 구현] 성계 사이 워프: 연료·시간 비용과 워프 진행 상태.

	  - 거리: 성계 연결표(links)에서 최소 점프 수(BFS).
	  - 연료: ceil(점프 수 × fuelPerJump ÷ 배 효율). 연료는 출발할 때 한 번에 쓴다.
	  - 시간: baseSeconds + perJump × 점프 수, 배 워프 속도로 나눈다. 그동안 배는 묶여 있다.
	  - 연료 채우기(refuel)는 크레딧으로 하며, 크레딧이 모자라 오도 가도 못하는 상황을 막기 위해
	    "비상 연료"(rescueFuel)를 무료로 1회 점프만큼 채워 준다(아동 대상: 막힘 없음).
	ZoneRules(해금·이동 가능 여부)와 함께 쓴다. 시각은 주입한다(서버 os.clock / 테스트 고정값).
]]

local Wallet = require(script.Parent.Parent.Economy.Wallet)

export type Links = { [string]: { string } }

export type Spec = {
	fuelPerJump: number,
	baseSeconds: number,
	perJumpSeconds: number,
}

export type State = {
	target: string?,
	startedAt: number,
	completesAt: number,
}

export type FuelHolder = {
	credits: number,
	totalEarned: number,
	fuel: number,
}

export type Reason = "ok" | "unknown_route" | "no_fuel" | "busy"

local WarpRoute = {}

function WarpRoute.newState(): State
	return { target = nil, startedAt = 0, completesAt = 0 }
end

-- 최소 점프 수. 같은 곳이면 0, 갈 수 없으면 nil
function WarpRoute.jumps(links: Links, from: string, to: string): number?
	if from == to then
		return 0
	end
	local seen = { [from] = true }
	local frontier = { from }
	local depth = 0
	while #frontier > 0 do
		depth += 1
		local nextFrontier = {}
		for _, node in frontier do
			local neighbors: { string } = links[node] or {}
			for _, neighbor in neighbors do
				if neighbor == to then
					return depth
				end
				if not seen[neighbor] then
					seen[neighbor] = true
					table.insert(nextFrontier, neighbor)
				end
			end
		end
		frontier = nextFrontier
	end
	return nil
end

function WarpRoute.fuelCost(jumps: number, spec: Spec, efficiency: number): number
	return math.ceil(jumps * spec.fuelPerJump / math.max(0.1, efficiency))
end

function WarpRoute.duration(jumps: number, spec: Spec, warpSpeed: number): number
	local seconds = (spec.baseSeconds + spec.perJumpSeconds * jumps) / math.max(0.1, warpSpeed)
	return math.floor(seconds * 10 + 0.5) / 10
end

function WarpRoute.isWarping(state: State): boolean
	return state.target ~= nil
end

-- 워프 시작: 연료를 쓰고 도착 시각을 정한다
function WarpRoute.begin(
	state: State,
	holder: FuelHolder,
	target: string,
	fuelCost: number,
	now: number,
	seconds: number
): Reason
	if state.target ~= nil then
		return "busy"
	end
	if fuelCost < 0 or holder.fuel < fuelCost then
		return "no_fuel"
	end
	holder.fuel -= fuelCost
	state.target = target
	state.startedAt = now
	state.completesAt = now + math.max(0, seconds)
	return "ok"
end

-- 도착했으면 목적지를 돌려주고 상태를 비운다
function WarpRoute.complete(state: State, now: number): string?
	if state.target == nil or now < state.completesAt then
		return nil
	end
	local target = state.target
	state.target = nil
	return target
end

-- 워프 취소(퇴장 등). refundFuel 만큼 돌려준다
function WarpRoute.cancel(state: State, holder: FuelHolder, refundFuel: number)
	if state.target == nil then
		return
	end
	state.target = nil
	holder.fuel += math.max(0, refundFuel)
end

-- 크레딧으로 연료 채우기. 반환: 채운 양, 쓴 크레딧
function WarpRoute.refuel(holder: FuelHolder, capacity: number, pricePerUnit: number): (number, number)
	local missing = math.max(0, math.floor(capacity - holder.fuel))
	if missing <= 0 then
		return 0, 0
	end
	local unitPrice = math.max(0, math.floor(pricePerUnit))
	local affordable = if unitPrice <= 0 then missing else math.floor(holder.credits / unitPrice)
	local units = math.min(missing, affordable)
	if units <= 0 then
		return 0, 0
	end
	local cost = units * unitPrice
	if not Wallet.spend(holder, cost) then
		return 0, 0
	end
	holder.fuel += units
	return units, cost
end

--[[
	비상 연료: 연료가 minimum(보통 1점프 비용) 미만이고 크레딧으로도 그만큼 못 채울 때만
	minimum 까지 무료로 채운다. 반환: 채운 양
]]
function WarpRoute.rescueFuel(holder: FuelHolder, minimum: number, pricePerUnit: number): number
	local missing = math.max(0, math.ceil(minimum - holder.fuel))
	if missing <= 0 then
		return 0
	end
	if holder.credits >= missing * math.max(0, pricePerUnit) then
		return 0
	end
	holder.fuel += missing
	return missing
end

return WarpRoute
