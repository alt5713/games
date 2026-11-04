--!strict
--[[
	증분 렌더 계획 (품질 Phase 8). 예전에는 구매할 때마다 플롯의 모든 건물 모델을 지우고 다시 만들었다.
	이제 "지금 보이는 것"과 "보여야 하는 것"을 이름 → 서명(signature) 표로 비교해 바뀐 것만 만들고 지운다.
	서명이 달라지면(예: 무대 조명 색 변경) 그 모델만 다시 만든다. 순수 함수라 헤드리스 테스트한다.
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)
local BuildRules = require(script.Parent.BuildRules)

local RenderPlan = {}

RenderPlan.SCAFFOLD_PREFIX = "Constructing_"

export type Signatures = { [string]: string }
export type Plan = { add: { string }, remove: { string } }

-- 보여야 할 건물 모델: 소유 건물(같은 자리 무대는 가장 높은 단계만) + 건설 중 비계. accent 는 무대 조명 키.
function RenderPlan.desiredBuildings(
	owned: { [string]: boolean },
	construction: { id: string, finishAt: number }?,
	accent: string?
): Signatures
	local desired: Signatures = {}
	local topTier = BuildRules.stageTier(owned)
	for _, building in Buildings.list do
		if owned[building.id] then
			if building.kind == "stage" then
				if building.tier == topTier then
					desired[building.id] = "stage|" .. (accent or "")
				end
			else
				desired[building.id] = building.kind
			end
		end
	end
	if construction and Buildings.get(construction.id) then
		desired[RenderPlan.SCAFFOLD_PREFIX .. construction.id] = "scaffold"
	end
	return desired
end

-- 보여야 할 건설 패드: 다음 slots 개(카탈로그 순서), 서명 = 칸 번호
function RenderPlan.desiredPads(available: { string }, slots: number): Signatures
	local desired: Signatures = {}
	for index = 1, math.min(slots, #available) do
		desired[available[index]] = tostring(index)
	end
	return desired
end

-- 차이: 새로 만들 것(add)과 지울 것(remove). 서명이 바뀐 것은 둘 다에 들어간다. 결과는 이름순(결정적).
function RenderPlan.diff(current: Signatures, desired: Signatures): Plan
	local add, remove = {}, {}
	for name, signature in current do
		if desired[name] ~= signature then
			table.insert(remove, name)
		end
	end
	for name, signature in desired do
		if current[name] ~= signature then
			table.insert(add, name)
		end
	end
	table.sort(add)
	table.sort(remove)
	return { add = add, remove = remove }
end

return RenderPlan
