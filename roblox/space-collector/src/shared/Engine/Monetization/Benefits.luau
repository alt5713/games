--!strict
--[[
	게임 패스·부스트 → 능력치 배율(Modifiers).
	원칙: 패스 효과는 설정 표(effects)로만 정의한다. 엔진은 어떤 패스가 있는지 모른다.
	페이투윈 방지: 판매 배율(sellMultiplier)은 패스로 올릴 수 없다(validateEffects 에서 거부).
]]

local Types = require(script.Parent.Parent.Types)

export type PassEffect = {
	capacityMultiplier: number?,
	autoSell: boolean?,
	vip: boolean?,
	autoRoute: boolean?, -- C 확장(편의): 자동 항로. Benefits.compute 는 무시하고 게임이 직접 읽는다
}

export type BoostEffect = {
	pullSpeedMultiplier: number?,
}

local Benefits = {}

function Benefits.compute(
	ownedPasses: { [string]: boolean },
	passEffects: { [string]: PassEffect },
	activeBoosts: { [string]: boolean },
	boostEffects: { [string]: BoostEffect },
	extraSellMultiplier: number?
): Types.Modifiers
	local mods: Types.Modifiers = {
		capacityMultiplier = 1,
		pullSpeedMultiplier = 1,
		sellMultiplier = extraSellMultiplier or 1,
		autoSell = false,
		vip = false,
	}
	for passKey, owned in ownedPasses do
		local effect = passEffects[passKey]
		if owned and effect then
			mods.capacityMultiplier *= effect.capacityMultiplier or 1
			mods.autoSell = mods.autoSell or effect.autoSell == true
			mods.vip = mods.vip or effect.vip == true
		end
	end
	for boostKey, active in activeBoosts do
		local effect = boostEffects[boostKey]
		if active and effect then
			mods.pullSpeedMultiplier *= effect.pullSpeedMultiplier or 1
		end
	end
	return mods
end

-- 어떤 게임도 패스로 팔 수 없는 효과(판매가·전투/채굴 능력치·확률). extraAllowed 로도 풀 수 없다.
Benefits.FORBIDDEN = table.freeze({
	sellMultiplier = true,
	power = true,
	speed = true,
	radius = true,
	damage = true,
	luck = true,
	dropChance = true,
	pullSpeedMultiplier = true,
})

--[[
	효과 표 검사: 알 수 없는 필드(예: 판매가·능력치 직접 판매)를 거부한다.
	extraAllowed(선택, C 확장): 게임이 직접 처리하는 편의·꾸미기 효과 이름(예: autoRoute).
	FORBIDDEN 에 있는 이름은 extraAllowed 에 넣어도 거부한다.
]]
function Benefits.validateEffects(
	passEffects: { [string]: any },
	extraAllowed: { [string]: boolean }?
): { string }
	local allowed: { [string]: boolean } = { capacityMultiplier = true, autoSell = true, vip = true }
	local extra: { [string]: boolean } = extraAllowed or {}
	for field, ok in extra do
		if ok and not Benefits.FORBIDDEN[field] then
			allowed[field] = true
		end
	end
	local problems = {}
	for passKey, effect in passEffects do
		for field in effect do
			if not allowed[field] then
				table.insert(problems, ("pass %s has disallowed effect %s"):format(passKey, tostring(field)))
			end
		end
	end
	return problems
end

return Benefits
