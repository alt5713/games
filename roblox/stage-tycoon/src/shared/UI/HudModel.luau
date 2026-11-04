--!strict
--[[
	HUD 뷰 모델: 서버 스냅샷 → 화면 문자열. UI 코드와 분리해 헤드리스 테스트한다.
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)
local Format = require(script.Parent.Parent.Economy.Format)
local Strings = require(script.Parent.Parent.Locale.Strings)

local HudModel = {}

export type Model = {
	fans: string,
	perSecond: string,
	multiplier: string,
	rebirths: string,
	collectorFill: number,
	collectorText: string,
	construction: string?,
	rebirthReady: boolean,
	rebirthText: string,
	autoCollect: boolean,
}

local function multiplierText(value: number): string
	local text = string.format("%.2f", value):gsub("0+$", ""):gsub("%.$", "")
	return text
end

function HudModel.build(snapshot: { [string]: any }, language: string?): Model
	local fans = snapshot.fans or 0
	local pending = snapshot.pending or 0
	local cap = math.max(1, snapshot.collectorCap or 1)
	local construction = nil
	if snapshot.construction then
		local building = Buildings.get(snapshot.construction.id)
		construction = Strings.format("ui.constructing", language, {
			name = building and Strings.get(building.nameKey, language) or "?",
			time = Format.duration(snapshot.construction.remaining or 0),
		})
	end
	local rebirthCost = snapshot.rebirthCost or math.huge
	return {
		fans = Format.short(fans),
		perSecond = Strings.format(
			"ui.per_second",
			language,
			{ value = Format.rate(snapshot.perSecond or 0) }
		),
		multiplier = Strings.format(
			"ui.multiplier",
			language,
			{ value = multiplierText(snapshot.multiplier or 1) }
		),
		rebirths = Strings.format("ui.rebirths", language, { count = snapshot.rebirths or 0 }),
		collectorFill = math.clamp(pending / cap, 0, 1),
		collectorText = ("%s / %s"):format(Format.short(pending), Format.short(cap)),
		construction = construction,
		rebirthReady = fans >= rebirthCost,
		rebirthText = if fans >= rebirthCost
			then Strings.format(
				"ui.rebirth_confirm",
				language,
				{ next = multiplierText(snapshot.rebirthNextMultiplier or 1) }
			)
			else Strings.format("ui.rebirth_need", language, { cost = Format.short(rebirthCost) }),
		autoCollect = snapshot.autoCollect == true,
	}
end

--[[
	버튼·건설 패드 상태 (Phase 2 품질). 색과 글자를 함께 정해 색만으로 정보를 전달하지 않는다.
	  affordable   : 지금 살 수 있음 (초록, "살 수 있어요!")
	  short        : 팬 부족 (회색, "팬 N 더 필요")
	  constructing : 다른 무대 건설 중이라 무대를 살 수 없음 (주황, "무대 짓는 중")
	  cooldown     : 쉬는 시간 (회색, "M:SS 뒤에")
	  ready        : 누를 수 있음 (공연 등)
	  locked       : 조건 부족 (예: 연습생 없음)
	  owned        : 이미 가짐
]]
export type ButtonState = {
	state: string,
	text: string,
	color: Color3,
	enabled: boolean,
	need: number?,
}

local Effects = require(script.Parent.Parent.Config.Effects)

local function stateOf(state: string, text: string, enabled: boolean, need: number?): ButtonState
	return { state = state, text = text, color = Effects.color(state), enabled = enabled, need = need }
end

-- 건설 패드(건물 id) 상태. 판정은 서버 BuildRules 와 같은 순서(소유 → 건설 중 → 잠김 → 팬)다.
function HudModel.padState(snapshot: { [string]: any }, id: string, language: string?): ButtonState
	local building = Buildings.get(id)
	if building == nil then
		return stateOf("locked", Strings.get("state.locked", language), false)
	end
	for _, ownedId in snapshot.owned or {} do
		if ownedId == id then
			return stateOf("owned", Strings.get("ui.owned", language), false)
		end
	end
	local construction = snapshot.construction
	if construction and (construction.id == id or building.kind == "stage") then
		return stateOf("constructing", Strings.get("state.constructing", language), false)
	end
	local fans = snapshot.fans or 0
	if fans >= building.cost then
		return stateOf("affordable", Strings.get("state.affordable", language), true)
	end
	local need = building.cost - fans
	return stateOf(
		"short",
		Strings.format("state.short", language, { need = Format.short(math.ceil(need)) }),
		false,
		need
	)
end

-- 하단 행동 버튼 상태: "show" | "draw" | "collect" | "rebirth" | "daily"
function HudModel.actionState(snapshot: { [string]: any }, action: string, language: string?): ButtonState
	if action == "show" then
		local cooldown = snapshot.showCooldown or 0
		if #(snapshot.lineup or {}) == 0 then
			return stateOf("locked", Strings.get("state.need_trainee", language), false)
		elseif cooldown > 0 then
			return stateOf(
				"cooldown",
				Strings.format("state.cooldown", language, { time = Format.duration(cooldown) }),
				false
			)
		end
		return stateOf("ready", Strings.get("state.ready", language), true)
	elseif action == "draw" then
		local cost = snapshot.drawCost or 0
		local fans = snapshot.fans or 0
		if fans >= cost then
			return stateOf("affordable", Strings.get("state.affordable", language), true)
		end
		return stateOf(
			"short",
			Strings.format("state.short", language, { need = Format.short(math.ceil(cost - fans)) }),
			false,
			cost - fans
		)
	elseif action == "collect" then
		if snapshot.autoCollect == true then
			return stateOf("owned", Strings.get("ui.auto_collect_on", language), false)
		elseif (snapshot.pending or 0) > 0 then
			return stateOf("ready", Strings.get("state.ready", language), true)
		end
		return stateOf("locked", Strings.get("state.empty", language), false)
	elseif action == "rebirth" then
		local cost = snapshot.rebirthCost or math.huge
		local fans = snapshot.fans or 0
		if fans >= cost then
			return stateOf("ready", Strings.get("state.ready", language), true)
		end
		return stateOf(
			"short",
			Strings.format("state.short", language, { need = Format.short(math.ceil(cost - fans)) }),
			false,
			cost - fans
		)
	elseif action == "daily" then
		local daily = snapshot.daily
		if daily and daily.canClaim then
			return stateOf("ready", Strings.get("state.ready", language), true)
		end
		return stateOf("cooldown", Strings.get("ui.claimed", language), false)
	end
	return stateOf("locked", Strings.get("state.locked", language), false)
end

export type NextBuild = { id: string, name: string, text: string, progress: number, state: string }

-- HUD "다음 목표" 칩: 다음에 살 건물(카탈로그 순서 첫 번째 사용 가능 항목)과 진행도. 없으면 nil
function HudModel.nextBuild(snapshot: { [string]: any }, language: string?): NextBuild?
	local available = snapshot.available
	if type(available) ~= "table" or #available == 0 then
		return nil
	end
	local id = available[1]
	local building = Buildings.get(id)
	if building == nil then
		return nil
	end
	local pad = HudModel.padState(snapshot, id, language)
	local fans = snapshot.fans or 0
	local name = Strings.get(building.nameKey, language)
	return {
		id = id,
		name = name,
		text = Strings.format("ui.next_build", language, { name = name, state = pad.text }),
		progress = if building.cost <= 0 then 1 else math.clamp(fans / building.cost, 0, 1),
		state = pad.state,
	}
end

return HudModel
