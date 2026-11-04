--!strict
--[[
	첫 3분 온보딩 안내(순수). 기존 튜토리얼(StepFlow 7걸음 = 3묶음, 서버 판정) 위에 "어디를 누를지"를 덧붙인다.
	입력: 서버 상태 요약(Snapshot 의 일부) + 화면 사정(배에 탔는지, 레이저를 누르는 중인지, 어떤 창이 열렸는지,
	      진행이 멈춘 시간).
	출력: 짧은 한 문장(hintKey) + 화면에서 가리킬 곳(focus: 버튼 이름) + 월드에서 가리킬 곳(world) + 화살표 방향.
	문장은 아이가 한눈에 읽게 짧게(한국어 16자, 영어 28자 이하 — UiOnboarding.spec).

	focus 이름(클라이언트 Tutorial 이 실제 GUI 로 바꾼다):
	  launch           시작 화면 "출항하기"
	  board            아래 가운데 "배에 타기"(내렸을 때)
	  laser            오른쪽 아래 큰 레이저 버튼
	  menu_market      왼쪽 메뉴 "교역소"          row_sell_all   교역소 창 "모두 팔기"
	  menu_upgrades    왼쪽 메뉴 "업그레이드"      row_power      업그레이드 창 "채굴 레이저" 버튼
	  menu_contracts   왼쪽 메뉴 "계약 게시판"     row_contract   계약 창 첫 "받기" 버튼
	  menu_starmap     왼쪽 메뉴 "성계 지도"
	  menu_daily       왼쪽 메뉴 "오늘"(수료 뒤 받을 것이 있을 때)
	world: "rock"(가까운 단단함 1 바위) | "fragment"(내 광석 조각) | "station"(정거장 등) | nil
]]

export type Input = {
	tutorial: { done: boolean, stepId: string?, progress: number?, count: number? },
	seated: boolean,
	holding: boolean, -- 레이저를 누르는 중
	docked: boolean,
	cargoFull: boolean,
	openMenu: string?, -- 지금 열린 창 이름
	idleSeconds: number, -- 튜토리얼 진행이 마지막으로 바뀐 뒤 지난 시간
	sinceJoin: number, -- 접속 후 지난 시간(초)
	hasClaim: boolean, -- "오늘" 창에 받을 것이 있는지
}

export type Arrow = "left" | "right" | "down" | "up"

export type Hint = {
	hintKey: string,
	focus: string?,
	world: string?,
	arrow: Arrow,
	nudge: boolean, -- 오래 멈춰 있음 → 더 크게·더 자주 깜빡
}

local Onboarding = {}

Onboarding.ACTIVE_SECONDS = 180 -- 접속 후 3분 동안 안내(튜토리얼이 그보다 길면 끝날 때까지)
Onboarding.NUDGE_SECONDS = 20 -- 진행 없이 이만큼 지나면 더 눈에 띄게
Onboarding.KO_MAX = 16
Onboarding.EN_MAX = 28

-- 버튼이 화면 어디에 있는지 → 화살표가 버튼을 가리키는 방향(화살표는 버튼 반대편에 선다)
Onboarding.ARROW = table.freeze({
	launch = "down",
	board = "down",
	laser = "right",
	menu_market = "left",
	menu_upgrades = "left",
	menu_contracts = "left",
	menu_starmap = "left",
	menu_daily = "left",
	row_sell_all = "right",
	row_power = "right",
	row_contract = "right",
})

local NEEDS_SEAT: { [string]: boolean } = { first_break = true, scoop = true }

local function hint(key: string, focus: string?, world: string?, nudge: boolean): Hint
	return {
		hintKey = key,
		focus = focus,
		world = world,
		arrow = if focus then (Onboarding.ARROW :: any)[focus] or "down" else "down",
		nudge = nudge,
	}
end

-- 정거장에서 해야 하는 걸음(판매·계약): 정박 전이면 정거장으로, 정박하면 메뉴 → 창 안 버튼 순서로 가리킨다
local function atStation(
	input: Input,
	menu: string,
	row: string,
	openKey: string,
	rowKey: string,
	nudge: boolean
): Hint
	if not input.docked then
		return hint("onb.go_station", nil, "station", nudge)
	end
	if input.openMenu == menu then
		return hint(rowKey, row, nil, nudge)
	end
	return hint(openKey, "menu_" .. menu, nil, nudge)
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
	local step: string? = tut.stepId
	if step == "launch" then
		return hint("onb.launch", "launch", nil, nudge)
	end
	-- 출항 뒤 비행 걸음(첫 파쇄·수거) 중 배에서 내렸으면 먼저 다시 타게(정거장 일은 내려서도 할 수 있음)
	if not input.seated and step ~= nil and NEEDS_SEAT[step] then
		return hint("onb.board", "board", nil, nudge)
	end
	if step == "first_break" then
		if input.holding then
			return hint("onb.let_go", nil, "rock", nudge)
		end
		return hint("onb.laser", "laser", "rock", nudge)
	elseif step == "scoop" then
		if input.cargoFull then
			return hint("onb.go_station", nil, "station", nudge)
		end
		return hint("onb.scoop", nil, "fragment", nudge)
	elseif step == "sell" then
		return atStation(input, "market", "row_sell_all", "onb.open_market", "onb.sell_all", nudge)
	elseif step == "upgrade" then
		if input.openMenu == "upgrades" then
			return hint("onb.buy_power", "row_power", nil, nudge)
		end
		return hint("onb.open_upgrades", "menu_upgrades", nil, nudge)
	elseif step == "contract" then
		return atStation(input, "contracts", "row_contract", "onb.open_contracts", "onb.accept", nudge)
	elseif step == "starmap" then
		return hint("onb.starmap", "menu_starmap", nil, nudge)
	end
	return nil
end

-- 화면에 쓰는 글자 키(문자열 표 검사용)
Onboarding.TEXT_KEYS = table.freeze({
	"onb.launch",
	"onb.board",
	"onb.laser",
	"onb.let_go",
	"onb.scoop",
	"onb.go_station",
	"onb.open_market",
	"onb.sell_all",
	"onb.open_upgrades",
	"onb.buy_power",
	"onb.open_contracts",
	"onb.accept",
	"onb.starmap",
	"onb.claim",
})

-- 화살표 글자(폰트에 있는 기본 도형 문자)
Onboarding.ARROW_GLYPH = table.freeze({ left = "◀", right = "▶", down = "▼", up = "▲" })

return table.freeze(Onboarding)
