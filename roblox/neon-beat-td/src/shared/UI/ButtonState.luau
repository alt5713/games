--!strict
-- 버튼 상태 판정 (순수). 가능 / 부족 / 쿨다운 / 최대 / 잠김 을 색 + 기호 + 글자로 함께 보여 준다
-- (색각 이상·어린이도 구분할 수 있게 색만으로 구분하지 않는다).
--   ready    : 누를 수 있음      → 초록 테두리, "✓"
--   short    : 재화 부족          → 빨간 배경, "✕ 120 부족"
--   cooldown : 잠시 기다려야 함   → 회색, "⏳ 2초"
--   maxed    : 더 올릴 수 없음    → 금색 글자, "★ 최대"
--   locked   : 조건 미달          → 회색, "🔒" + 사유
--   done     : 이미 받음/보유     → 회색, "✔"

local Theme = require(script.Parent.Theme)

local ButtonState = {}

export type Kind = "ready" | "short" | "cooldown" | "maxed" | "locked" | "done"

export type Input = {
	cost: number?, -- 필요한 재화
	have: number?, -- 가진 재화
	cooldownLeft: number?, -- 남은 대기(초)
	maxed: boolean?,
	locked: boolean?,
	done: boolean?,
}

export type State = {
	kind: Kind,
	enabled: boolean,
	glyph: string,
	-- 버튼 글자 뒤에 붙일 부가 설명: Strings 키 + 인자 (없으면 nil)
	noteKey: string?,
	noteArgs: { [string]: any }?,
	missing: number, -- 부족한 양 (short 일 때)
}

ButtonState.GLYPH = {
	ready = "✓",
	short = "✕",
	cooldown = "⏳",
	maxed = "★",
	locked = "🔒",
	done = "✔",
} :: { [Kind]: string }

-- 상태별 색 (배경·글자·테두리). 글자/배경 대비 4.5:1 이상 (UI.spec 이 검사)
ButtonState.COLORS = {
	ready = { bg = Theme.panelLight, text = Theme.text, stroke = Theme.good },
	short = { bg = Color3.fromRGB(92, 26, 40), text = Color3.fromRGB(255, 205, 210), stroke = Theme.bad },
	cooldown = { bg = Theme.panel, text = Theme.textDim, stroke = Theme.textDim },
	maxed = { bg = Theme.panel, text = Theme.gold, stroke = Theme.gold },
	locked = { bg = Theme.panel, text = Theme.textDim, stroke = Theme.textDim },
	done = { bg = Theme.panel, text = Theme.textDim, stroke = Theme.textDim },
} :: { [Kind]: { bg: Color3, text: Color3, stroke: Color3 } }

-- 우선순위: 완료 > 최대 > 잠김 > 쿨다운 > 부족 > 가능
function ButtonState.evaluate(input: Input): State
	local function make(
		kind: Kind,
		enabled: boolean,
		noteKey: string?,
		args: { [string]: any }?,
		missing: number?
	)
		return {
			kind = kind,
			enabled = enabled,
			glyph = ButtonState.GLYPH[kind],
			noteKey = noteKey,
			noteArgs = args,
			missing = missing or 0,
		}
	end
	if input.done then
		return make("done", false, nil, nil)
	end
	if input.maxed then
		return make("maxed", false, "state.maxed", nil)
	end
	if input.locked then
		return make("locked", false, nil, nil)
	end
	local cd = input.cooldownLeft
	if cd ~= nil and cd > 0 then
		return make("cooldown", false, "state.cooldown", { sec = math.ceil(cd) })
	end
	local cost, have = input.cost, input.have
	if cost ~= nil and have ~= nil and have < cost then
		local missing = math.ceil(cost - have)
		return make("short", false, "state.short", { n = missing }, missing)
	end
	return make("ready", true, nil, nil)
end

-- 버튼 글자 조립: "✕ 업그레이드 (300)\n120 부족" (translate = Store.t 같은 함수)
function ButtonState.label(
	base: string,
	state: State,
	translate: (string, { [string]: any }?) -> string
): string
	local text = state.glyph .. " " .. base
	if state.noteKey then
		text ..= "\n" .. translate(state.noteKey, state.noteArgs)
	end
	return text
end

-- 지역 쿨다운 (버튼 연타 방지 표시용, 서버 레이트 리밋과 별개). now 를 받아 남은 시간 계산
function ButtonState.cooldownLeft(lastPressedAt: number?, cooldown: number, now: number): number
	if lastPressedAt == nil then
		return 0
	end
	return math.max(0, cooldown - (now - lastPressedAt))
end

return ButtonState
