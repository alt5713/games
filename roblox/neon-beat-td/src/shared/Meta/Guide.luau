--!strict
-- 첫 3분 가이드 (순수 판정). 기존 3단계 튜토리얼(Onboarding, 서버 권위) 위에
-- "지금 어디를 누르면 되는지" 를 화살표 · 하이라이트 · 짧은 문장으로 보여 준다.
-- 아이도 읽을 수 있게 문장은 짧게(한국어 16자 이하, 스펙이 검사), 한 번에 한 가지만 시킨다.
--
-- target 종류
--   UI   : "Slot1" | "PlaceButton" | "Upgrade" | "NextWave" | "DailyClaim"  (클라이언트 GUI 이름)
--   월드 : "pad" (튜토리얼 큐 패드) | "unit" (내 첫 유닛)
--   nil  : 화살표 없이 문장만

local Onboarding = require(script.Parent.Onboarding)

local Guide = {}

Guide.PAD = "neon_avenue:normal" -- 첫 매치 패드 (가장 쉬운 맵 · 일반)
Guide.MAX_KO_CHARS = 16

export type Context = {
	tutorial: { step: number, done: boolean }?,
	inMatch: boolean,
	placing: boolean, -- 배치 모드인지
	pointerChosen: boolean, -- (터치) 위치를 골랐는지
	isTouch: boolean,
	hasOwnUnit: boolean,
	unitSelected: boolean,
	canAffordUpgrade: boolean,
	simState: string?, -- "intermission" | "running" | ...
	wavesCleared: number?,
	dailyPopupOpen: boolean?,
}

export type Hint = {
	id: string,
	textKey: string,
	args: { [string]: any }?,
	target: string?,
	world: boolean, -- target 이 월드 위치인지
	arrow: "down" | "up" | "left" | "right",
}

local function hint(id: string, textKey: string, target: string?, arrow: any, args: { [string]: any }?): Hint
	return {
		id = id,
		textKey = textKey,
		args = args,
		target = target,
		world = target == "pad" or target == "unit",
		arrow = arrow,
	}
end

-- 모든 안내 문자열 키 (스펙: 두 언어에 있고 짧은지)
Guide.KEYS = {
	"guide.daily",
	"guide.pad",
	"guide.pickUnit",
	"guide.tapGround",
	"guide.clickGround",
	"guide.confirm",
	"guide.tapUnit",
	"guide.upgrade",
	"guide.waitVolts",
	"guide.startWave",
	"guide.defend",
}

function Guide.evaluate(ctx: Context): Hint?
	local t = ctx.tutorial
	if t == nil or t.done then
		return nil
	end
	-- 출석 팝업이 떠 있으면 그것부터 (팝업이 다른 안내를 가린다)
	if ctx.dailyPopupOpen and not ctx.inMatch then
		return hint("daily", "guide.daily", "DailyClaim", "down")
	end
	if not ctx.inMatch then
		if t.step == 0 then
			return hint("pad", "guide.pad", "pad", "down")
		end
		return nil
	end
	local spec = Onboarding.STEPS[t.step + 1]
	if not spec then
		return nil
	end
	if spec.id == "place" then
		if not ctx.placing then
			return hint("pickUnit", "guide.pickUnit", "Slot1", "down")
		end
		if ctx.isTouch then
			if ctx.pointerChosen then
				return hint("confirm", "guide.confirm", "PlaceButton", "down")
			end
			return hint("tapGround", "guide.tapGround", nil, "down")
		end
		return hint("clickGround", "guide.clickGround", nil, "down")
	elseif spec.id == "upgrade" then
		if not ctx.hasOwnUnit then
			return hint("pickUnit", "guide.pickUnit", "Slot1", "down")
		end
		if not ctx.unitSelected then
			return hint("tapUnit", "guide.tapUnit", "unit", "down")
		end
		if not ctx.canAffordUpgrade then
			return hint("waitVolts", "guide.waitVolts", "Upgrade", "right")
		end
		return hint("upgrade", "guide.upgrade", "Upgrade", "right")
	elseif spec.id == "waves" then
		local cleared = math.min(ctx.wavesCleared or 0, spec.target or 3)
		if ctx.simState == "intermission" then
			return hint("startWave", "guide.startWave", "NextWave", "right")
		end
		return hint("defend", "guide.defend", nil, "down", { n = cleared, max = spec.target or 3 })
	end
	return nil
end

-- 글자 수 (UTF-8 코드포인트, 자리표시자는 2글자로 계산)
function Guide.length(text: string): number
	local stripped = string.gsub(text, "{%w+}", "00")
	return utf8.len(stripped) or #stripped
end

return Guide
