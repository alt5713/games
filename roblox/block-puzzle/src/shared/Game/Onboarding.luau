--!strict
--[[
	첫 3분 온보딩 안내(순수 상태 기계, tests/onboarding.spec.luau).
	기존 튜토리얼 3단계(Game/Retention: 놓기 → 완성 → 돌려서 놓기) 위에 "어디를 누를지" 화살표·하이라이트·짧은 문장을 얹는다.
	서버 판정(튜토리얼 단계)은 그대로이고, 이 모듈은 지금 화면 상황에서 가리킬 곳만 고른다.

	target(화살표가 가리킬 UI 이름) — 클라이언트 UI/Targets 에 같은 이름으로 등록된다
	  menu.levels   로비의 "레벨" 버튼
	  levels.next   레벨 창에서 다음에 할 레벨 버튼
	  tray          조각 트레이
	  place         "놓기" 버튼(터치) / PC 는 판을 클릭하라는 문장만
	  rotate        "돌리기" 버튼
	  result.next   결과 창 "다음 레벨"
	  nil           화살표 없이 문장만(예: 판을 다 채우기)
]]

export type Context = {
	tutorialStep: number, -- 0..3 (Retention)
	tutorialDone: boolean,
	onBoard: boolean,
	boardMode: string?,
	menuOpen: string?,
	resultOpen: boolean,
	hasNextLevel: boolean,
	selected: boolean,
	touch: boolean,
}

export type Guide = { target: string?, textKey: string }

local Onboarding = {}

Onboarding.TARGETS = table.freeze({ "menu.levels", "levels.next", "tray", "place", "rotate", "result.next" })

function Onboarding.guide(ctx: Context): Guide?
	if ctx.tutorialDone then
		return nil
	end
	if ctx.resultOpen then
		return if ctx.hasNextLevel
			then { target = "result.next", textKey = "onb.next_level" }
			else { target = nil, textKey = "onb.well_done" }
	end
	if not ctx.onBoard then
		if ctx.menuOpen == "levels" then
			return { target = "levels.next", textKey = "onb.pick_level" }
		end
		return { target = "menu.levels", textKey = "onb.open_levels" }
	end
	if ctx.boardMode == "sandbox" then
		return nil -- 자유 모드에서는 방해하지 않는다
	end
	local step = ctx.tutorialStep
	if step <= 0 then
		if not ctx.selected then
			return { target = "tray", textKey = "onb.pick_piece" }
		end
		return if ctx.touch
			then { target = "place", textKey = "onb.place_touch" }
			else { target = nil, textKey = "onb.place_mouse" }
	elseif step == 1 then
		return { target = nil, textKey = "onb.fill_all" }
	end
	return { target = "rotate", textKey = if ctx.touch then "onb.rotate_touch" else "onb.rotate_key" }
end

-- 화살표 위아래 흔들림(초 → px). 클라이언트가 매 갱신마다 부른다.
function Onboarding.bob(t: number): number
	return math.floor(math.sin(t * 6) * 6 + 0.5)
end

return table.freeze(Onboarding)
