--!strict
--[[
	흡입 판정(서버). 매 틱 반경 안의 후보를 받아 "빨아들이는 중" 진행도를 쌓고,
	pullTime 을 채운 것을 완료로 돌려준다. 큰 물체는 오래 버티다가 "뽁" 하고 들어온다.

	- 거리 ≤ radius 인 후보만, 가까운 순으로 maxTargets 개까지 동시에 당긴다.
	- tier > power 면 당기지 못하고 tooBig 으로 알린다(→ "흡입 힘 업그레이드" 안내).
	- 화물칸에 안 들어가면 당기지 않고 full 로 알린다(→ "판매소로" 안내).
	- 후보에서 빠진 물체는 진행도가 사라진다(반경 밖으로 나가면 처음부터).
	월드·Instance 를 모르는 순수 함수라 C 의 채굴(파쇄 후 조각 수거)에도 그대로 쓴다.
]]

local Types = require(script.Parent.Parent.Types)

export type Candidate = {
	key: string, -- 월드 물체 고유 키
	itemId: string,
	distance: number,
}

export type State = {
	progress: { [string]: number },
}

export type StepResult = {
	completed: { Candidate },
	pulling: { string },
	tooBig: boolean,
	full: boolean,
}

local Suction = {}

Suction.MIN_PULL_TIME = 0.05

function Suction.newState(): State
	return { progress = {} }
end

function Suction.step(
	state: State,
	candidates: { Candidate },
	stats: Types.ShipStats,
	catalog: { [string]: Types.ItemDef },
	dt: number,
	freeCapacity: number
): StepResult
	local result: StepResult = { completed = {}, pulling = {}, tooBig = false, full = false }
	local inRange = {}
	for _, candidate in candidates do
		local def = catalog[candidate.itemId]
		if def and candidate.distance <= stats.radius then
			table.insert(inRange, candidate)
		end
	end
	table.sort(inRange, function(a, b)
		if a.distance == b.distance then
			return a.key < b.key
		end
		return a.distance < b.distance
	end)

	local nextProgress: { [string]: number } = {}
	local room = freeCapacity
	local slots = stats.maxTargets
	local safeDt = math.clamp(dt, 0, 1)
	for _, candidate in inRange do
		if slots <= 0 then
			break
		end
		local def = catalog[candidate.itemId]
		if def.tier > stats.power then
			result.tooBig = true
		elseif def.weight > room then
			result.full = true
		else
			slots -= 1
			local pullTime = math.max(Suction.MIN_PULL_TIME, def.pullTime)
			local progress = (state.progress[candidate.key] or 0) + safeDt * stats.pullSpeed
			if progress >= pullTime then
				room -= def.weight
				table.insert(result.completed, candidate)
			else
				nextProgress[candidate.key] = progress
				table.insert(result.pulling, candidate.key)
			end
		end
	end
	state.progress = nextProgress
	return result
end

-- 0..1 진행률(연출용)
function Suction.ratio(state: State, key: string, def: Types.ItemDef): number
	local progress = state.progress[key]
	if progress == nil then
		return 0
	end
	return math.clamp(progress / math.max(Suction.MIN_PULL_TIME, def.pullTime), 0, 1)
end

return Suction
