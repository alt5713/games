--!strict
--[[
	버튼 상태 판정(순수 함수, tests/feel.spec.luau). 클라이언트는 결과의 style 을 색으로, textKey 를 글자로 그린다.
	색만 보고는 모를 수 있으니(색약·아이) 상태마다 **글자도 다르게** 보여 준다.
	  ready     : 누를 수 있음        (초록 계열)
	  short     : 재화·횟수 부족       (회색 + "없음/부족")
	  cooldown  : 방금 눌러 잠깐 대기  (회색 + "N초")
	  not_ready : 상품 id 가 아직 없음 (회색 + "준비 중")
	  owned     : 이미 가짐            (회색 + "보유 중")
	  armed     : 결제 2단계 확인 대기  (보라 + "한 번 더 누르기")
	  hidden    : 이 모드에서는 안 보임
]]

export type State = "ready" | "short" | "cooldown" | "not_ready" | "owned" | "armed" | "hidden"
export type View = { state: State, style: string, textKey: string, args: { [string]: any } }

local ButtonState = {}

-- 상태별 색 이름(client/UI/Theme 의 키)
ButtonState.STYLE = table.freeze({
	ready = "GOOD",
	short = "DISABLED",
	cooldown = "DISABLED",
	not_ready = "DISABLED",
	owned = "DISABLED",
	armed = "PAY",
	hidden = "DISABLED",
} :: { [string]: string })

local function view(state: State, textKey: string, args: { [string]: any }?): View
	return { state = state, style = ButtonState.STYLE[state], textKey = textKey, args = args or {} }
end

ButtonState.view = view

function ButtonState.enabled(v: View): boolean
	return v.state == "ready" or v.state == "armed"
end

export type HintInfo = { free: number, tokens: number, unlimited: boolean }

-- 힌트 버튼. allowed = 이 판에서 힌트를 쓸 수 있는지, cooldownLeft = 남은 쿨다운(초)
function ButtonState.hint(hints: HintInfo?, allowed: boolean, cooldownLeft: number): View
	if not allowed then
		return view("hidden", "btn.hint_ready", { count = 0 })
	end
	if cooldownLeft > 0 then
		return view("cooldown", "btn.cooldown", { sec = math.ceil(cooldownLeft) })
	end
	if hints == nil then
		return view("short", "btn.hint_short")
	end
	if hints.unlimited then
		return view("ready", "btn.hint_unlimited")
	end
	local count = math.max(0, hints.free) + math.max(0, hints.tokens)
	if count <= 0 then
		return view("short", "btn.hint_short")
	end
	return view("ready", "btn.hint_ready", { count = count })
end

export type SkipInfo = { tokens: number, free: number, waitLeft: number }

-- 건너뛰기 버튼. free = 오늘 남은 무료 스킵, waitLeft = 무료 스킵을 쓰려면 더 기다려야 하는 초
function ButtonState.skip(skip: SkipInfo?, allowed: boolean, cooldownLeft: number): View
	if not allowed then
		return view("hidden", "btn.skip_ready", { count = 0 })
	end
	if cooldownLeft > 0 then
		return view("cooldown", "btn.cooldown", { sec = math.ceil(cooldownLeft) })
	end
	if skip == nil then
		return view("short", "btn.skip_short")
	end
	if skip.tokens > 0 then
		return view("ready", "btn.skip_ready", { count = skip.tokens + math.max(0, skip.free) })
	end
	if skip.free > 0 then
		if skip.waitLeft > 0 then
			return view("cooldown", "btn.skip_wait", { sec = math.ceil(skip.waitLeft) })
		end
		return view("ready", "btn.skip_free")
	end
	return view("short", "btn.skip_short")
end

export type ProductInfo = { key: string, id: number, enabled: boolean? }

-- 상점 구매 버튼. armedKey = 2단계 확인 중인 상품 키
function ButtonState.purchase(def: ProductInfo, owned: boolean, armedKey: string?): View
	if owned then
		return view("owned", "ui.owned")
	end
	if def.enabled == false or def.id <= 0 then
		return view("not_ready", "btn.not_ready")
	end
	if armedKey == def.key then
		return view("armed", "shop.confirm")
	end
	return view("ready", "ui.buy")
end

-- 보상 받기 버튼(일일 퀘스트·출석). done = 조건 달성, claimed = 이미 받음
function ButtonState.claim(done: boolean, claimed: boolean, cooldownLeft: number): View
	if claimed then
		return view("owned", "btn.claimed")
	end
	if not done then
		return view("short", "btn.not_done")
	end
	if cooldownLeft > 0 then
		return view("cooldown", "btn.cooldown", { sec = math.ceil(cooldownLeft) })
	end
	return view("ready", "btn.claim")
end

return table.freeze(ButtonState)
