--!strict
--[[
	월드(3D) 라벨 현지화. 서버는 라벨을 기본 언어(ko)로 만들면서 속성(WorldTextKey 등)을 남기고,
	각 클라이언트가 자기 언어로 다시 쓴다(EffectsController). 서버가 만든 텍스트는 모든 플레이어에게
	같은 값으로 복제되므로, 언어별 문구는 클라이언트에서 로컬로만 바꾼다.
	  WorldTextKey   : Strings 키 (필수)
	  WorldTextCost  : 비용(숫자) → "이름\n비용 팬"
	  WorldTextLevel : 레벨(숫자) → "이름 Lv.N"
	  WorldTextState : 상태 문구(문자열, 클라이언트 로컬) → 마지막 줄에 붙음 (예: 건설 패드 "팬 300 더 필요")
]]

local Format = require(script.Parent.Parent.Economy.Format)
local Strings = require(script.Parent.Strings)

local WorldText = {}

WorldText.KEY = "WorldTextKey"
WorldText.COST = "WorldTextCost"
WorldText.LEVEL = "WorldTextLevel"
WorldText.STATE = "WorldTextState"

function WorldText.compose(
	language: string,
	key: string,
	cost: number?,
	level: number?,
	state: string?
): string
	local text = Strings.get(key, language)
	if cost then
		text ..= ("\n%s %s"):format(Format.short(cost), Strings.get("ui.fans", language))
	end
	if level then
		text ..= " " .. Strings.format("ui.level", language, { level = level })
	end
	if state and state ~= "" then
		text ..= "\n" .. state
	end
	return text
end

-- 라벨에 속성을 남기고 주어진 언어로 텍스트를 채운다(서버·클라이언트 공용).
function WorldText.apply(label: any, language: string, key: string, cost: number?, level: number?)
	label:SetAttribute(WorldText.KEY, key)
	label:SetAttribute(WorldText.COST, cost)
	label:SetAttribute(WorldText.LEVEL, level)
	label.Text = WorldText.compose(language, key, cost, level)
end

-- 속성이 있는 라벨을 다시 현지화한다. 반환: 바꿨는지
function WorldText.relocalize(label: any, language: string): boolean
	local key = label:GetAttribute(WorldText.KEY)
	if type(key) ~= "string" then
		return false
	end
	local cost = label:GetAttribute(WorldText.COST)
	local level = label:GetAttribute(WorldText.LEVEL)
	local state = label:GetAttribute(WorldText.STATE)
	label.Text = WorldText.compose(
		language,
		key,
		if type(cost) == "number" then cost else nil,
		if type(level) == "number" then level else nil,
		if type(state) == "string" then state else nil
	)
	return true
end

return WorldText
