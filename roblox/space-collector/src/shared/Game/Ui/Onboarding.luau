--!strict
--[[
	첫 3분 온보딩 안내(순수). 기존 튜토리얼(StepFlow, 서버 판정) 위에 "어디를 누를지"를 덧붙인다.
	입력: 서버 상태 요약(Snapshot 의 일부) + 화면 사정(흡입 중인지, 어떤 창이 열렸는지, 진행이 멈춘 시간).
	출력: 짧은 한 문장(hintKey) + 화면에서 가리킬 곳(focus: 버튼 이름) + 월드에서 가리킬 곳(world) + 화살표 방향.
	문장은 아이가 한눈에 읽게 짧게(한국어 16자, 영어 28자 이하 — Onboarding.spec).

	focus 이름(클라이언트 Tutorial 이 실제 GUI 로 바꾼다):
	  launch          시작 화면 "출발"
	  suck / sell     오른쪽 아래 큰 흡입 버튼 / 판매 버튼
	  menu_upgrades   왼쪽 메뉴 "업그레이드"
	  row_power       업그레이드 창의 "흡입 힘" 버튼
	  menu_starmap    왼쪽 메뉴 "성계 지도"
	  menu_daily      왼쪽 메뉴 "오늘"(수료 뒤 받을 것이 있을 때)
	world: "item"(가까운 물체) | "big_item"(큰 물체) | "pad"(정거장 패드) | nil
]]

export type Input = {
	tutorial: { done: boolean, stepId: string?, progress: number?, count: number? },
	cargoFull: boolean,
	atSellPad: boolean,
	sucking: boolean,
	openMenu: string?, -- 지금 열린 창 이름
	idleSeconds: number, -- 튜토리얼 진행이 마지막으로 바뀐 뒤 지난 시간
	sinceJoin: number, -- 접속 후 지난 시간(초)
	hasClaim: boolean, -- "오늘" 창에 받을 것이 있는지
}

export type Hint = {
	hintKey: string,
	focus: string?,
	world: string?,
	arrow: "left" | "right" | "down" | "up",
	nudge: boolean, -- 오래 멈춰 있음 → 더 크게·더 자주 깜빡
}

local Onboarding = {}

Onboarding.ACTIVE_SECONDS = 180 -- 접속 후 3분 동안 안내(튜토리얼이 그보다 길면 끝날 때까지)
Onboarding.NUDGE_SECONDS = 20 -- 진행 없이 이만큼 지나면 더 눈에 띄게
Onboarding.KO_MAX = 16
Onboarding.EN_MAX = 28

-- 버튼이 화면 어디에 있는지 → 화살표가 버튼을 가리키는 방향
Onboarding.ARROW = table.freeze({
	launch = "down",
	suck = "right",
	sell = "right",
	menu_upgrades = "left",
	menu_starmap = "left",
	menu_daily = "left",
	row_power = "right",
})

local function hint(key: string, focus: string?, world: string?, nudge: boolean): Hint
	return {
		hintKey = key,
		focus = focus,
		world = world,
		arrow = if focus then (Onboarding.ARROW :: any)[focus] or "down" else "down",
		nudge = nudge,
	}
end

function Onboarding.hint(input: Input): Hint?
	local tut = input.tutorial
	local nudge = input.idleSeconds >= Onboarding.NUDGE_SECONDS
	if tut.done then
		-- 수료 뒤 남은 3분 동안: 받을 보상이 있으면 "오늘" 창으로 안내, 없으면 조용히
		if input.sinceJoin <= Onboarding.ACTIVE_SECONDS and input.hasClaim and input.openMenu ~= "daily" then
			return hint("onb.claim", "menu_daily", nil, false)
		end
		return nil
	end
	local step = tut.stepId
	if step == "launch" then
		return hint("onb.launch", "launch", nil, nudge)
	elseif step == "first_suck" then
		-- 흡입 버튼을 먼저 가르치고, 누르고 있으면 물체 쪽을 가리킨다
		if input.sucking then
			return hint("onb.fly_close", nil, "item", nudge)
		end
		return hint("onb.suck", "suck", "item", nudge)
	elseif step == "fill_tank" then
		return hint("onb.fill", if input.sucking then nil else "suck", "item", nudge)
	elseif step == "sell" then
		if input.atSellPad then
			return hint("onb.sell", "sell", nil, nudge)
		end
		return hint("onb.go_pad", nil, "pad", nudge)
	elseif step == "upgrade" then
		if input.openMenu == "upgrades" then
			return hint("onb.buy_power", "row_power", nil, nudge)
		end
		return hint("onb.open_upgrades", "menu_upgrades", nil, nudge)
	elseif step == "big_item" then
		if input.cargoFull then
			return hint("onb.go_pad", nil, "pad", nudge)
		end
		return hint("onb.big", if input.sucking then nil else "suck", "big_item", nudge)
	elseif step == "starmap" then
		return hint("onb.starmap", "menu_starmap", nil, nudge)
	end
	return nil
end

-- 화면에 쓰는 글자 키(문자열 표 검사용)
Onboarding.TEXT_KEYS = table.freeze({
	"onb.launch",
	"onb.suck",
	"onb.fly_close",
	"onb.fill",
	"onb.sell",
	"onb.go_pad",
	"onb.open_upgrades",
	"onb.buy_power",
	"onb.big",
	"onb.starmap",
	"onb.claim",
})

-- 화살표 글자(폰트에 있는 기본 도형 문자)
Onboarding.ARROW_GLYPH = table.freeze({ left = "◀", right = "▶", down = "▼", up = "▲" })

return table.freeze(Onboarding)
