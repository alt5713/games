--!strict
--[[
	건설 규칙(서버 권위). 클라이언트는 결과만 보고, 판정은 항상 서버가 이 모듈로 한다.
	state 는 ProfileTemplate.Profile 의 부분집합(fans, owned, construction)이다.
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)

export type BuildState = {
	fans: number,
	owned: { [string]: boolean },
	construction: { id: string, finishAt: number }?,
}

export type Reason = "unknown" | "owned" | "locked" | "constructing" | "funds"

local BuildRules = {}

-- 아이템이 완공되어 사용 가능한지(건설 중이면 false)
function BuildRules.isOwned(state: BuildState, id: string): boolean
	return state.owned[id] == true
end

function BuildRules.isUnlocked(state: BuildState, id: string): boolean
	local building = Buildings.get(id)
	if building == nil then
		return false
	end
	return building.requires == nil or state.owned[building.requires] == true
end

function BuildRules.check(state: BuildState, id: string): (boolean, Reason?)
	local building = Buildings.get(id)
	if building == nil then
		return false, "unknown"
	end
	if state.owned[id] then
		return false, "owned"
	end
	if state.construction ~= nil then
		if state.construction.id == id then
			return false, "owned"
		end
		if building.kind == "stage" then
			return false, "constructing"
		end
	end
	if not BuildRules.isUnlocked(state, id) then
		return false, "locked"
	end
	if state.fans < building.cost then
		return false, "funds"
	end
	return true, nil
end

--[[
	구매를 적용한다. 무대(stage)는 buildSeconds 동안 건설 상태가 되고, 나머지는 즉시 소유된다.
	반환: 성공 여부, 실패 사유, 즉시 완공 여부
]]
function BuildRules.purchase(state: BuildState, id: string, now: number): (boolean, Reason?, boolean)
	local ok: boolean, reason: Reason? = BuildRules.check(state, id)
	if not ok then
		return false, reason, false
	end
	local building = Buildings.byId[id]
	state.fans -= building.cost
	local seconds = building.buildSeconds or 0
	if seconds > 0 then
		state.construction = { id = id, finishAt = now + seconds }
		return true, nil, false
	end
	state.owned[id] = true
	return true, nil, true
end

-- 완공 시각이 지났으면 소유로 옮긴다. 반환: 방금 완공된 id
function BuildRules.updateConstruction(state: BuildState, now: number): string?
	local construction = state.construction
	if construction and now >= construction.finishAt then
		state.owned[construction.id] = true
		state.construction = nil
		return construction.id
	end
	return nil
end

-- 즉시 건설 부스트(개발자 상품)용. 반환: 완공된 id (건설 중이 아니면 nil)
function BuildRules.finishNow(state: BuildState): string?
	local construction = state.construction
	if construction == nil then
		return nil
	end
	state.owned[construction.id] = true
	state.construction = nil
	return construction.id
end

-- 현재 건설 버튼으로 보여줄 아이템(선행 조건 충족 + 미소유 + 건설 중 아님), 카탈로그 순서
function BuildRules.available(state: BuildState): { string }
	local result = {}
	for _, building in Buildings.list do
		local id = building.id
		local constructingThis = state.construction ~= nil and state.construction.id == id
		if not state.owned[id] and not constructingThis and BuildRules.isUnlocked(state, id) then
			table.insert(result, id)
		end
	end
	return result
end

-- 소유한 무대 중 가장 높은 단계 (공연 보상 배수에 쓰임)
function BuildRules.stageTier(owned: { [string]: boolean }): number
	local tier = 0
	for id in owned do
		local building = Buildings.get(id)
		if building and building.kind == "stage" and building.tier > tier then
			tier = building.tier
		end
	end
	return tier
end

return BuildRules
