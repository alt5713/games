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

return HudModel
