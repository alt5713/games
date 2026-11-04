--!strict
--[[
	버튼 상태 판정(순수). 화면은 이 결과만 보고 색과 글자를 정한다 → 색을 못 보는 아이도 글자로 구분된다.
	  ready    살 수 있음        초록  "50 크레딧"
	  free     무료              초록  "무료!"
	  short    크레딧 부족       주황  "40 모자라요"
	  cooldown 방금 눌렀음       회청  "잠깐…"
	  maxed    최고 단계         회색  "최고 단계"
	  locked   조건이 먼저 필요  회색  "더 큰 배 필요" 등(사유별 글자)
	  done     이미 함/받음/보유 회색  "받음" / "탑승 중" 등
	  waiting  진행 중(받기 전)  회색  "3 / 5"
	  claim    받을 수 있음      초록  "받기!"
	서버가 보낸 사유 코드(UpgradeTree·Shipyard·ZoneRules)를 그대로 받는다.
	color 는 클라이언트 UI/Theme 의 키 이름이다.
]]

export type Kind = "ready" | "free" | "short" | "cooldown" | "maxed" | "locked" | "done" | "waiting" | "claim"

export type View = {
	kind: Kind,
	enabled: boolean, -- 눌렀을 때 서버에 요청을 보낼지
	color: string, -- Theme 키
	textKey: string, -- Strings 키
	args: { [string]: any },
}

local ButtonState = {}

ButtonState.COLORS = table.freeze({
	ready = "GOOD",
	free = "GOOD",
	claim = "GOOD",
	short = "SHORT",
	cooldown = "COOL",
	maxed = "DISABLED",
	locked = "DISABLED",
	done = "DISABLED",
	waiting = "DISABLED",
})

-- 사유 코드 → 잠김 글자
local LOCK_TEXT: { [string]: string } = {
	ship_cap = "btn.need_ship",
	requires_ship = "btn.need_prev_ship",
	requires_zone = "btn.need_prev_zone",
	locked = "btn.locked",
	not_owned = "btn.locked",
	unknown_axis = "btn.locked",
	unknown_ship = "btn.locked",
	unknown_zone = "btn.locked",
}

local DONE_TEXT: { [string]: string } = {
	owned = "btn.owned",
	unlocked = "btn.opened",
}

local function view(kind: Kind, textKey: string, args: { [string]: any }?): View
	return {
		kind = kind,
		enabled = kind == "ready" or kind == "free" or kind == "claim",
		color = ButtonState.COLORS[kind],
		textKey = textKey,
		args = args or {},
	}
end

-- 남은 쿨다운(초, 0 이상). lastPress 가 없으면 0
function ButtonState.cooldownLeft(lastPress: number?, now: number, duration: number): number
	if lastPress == nil then
		return 0
	end
	return math.max(0, lastPress + duration - now)
end

export type PurchaseOptions = {
	free: boolean?,
	cooldownLeft: number?,
	requiresTier: number?, -- 행성: 필요한 배 등급(글자에 표시)
}

--[[
	구매형 버튼(업그레이드·배·행성 항로).
	status: 서버 사유 코드("ok" | "no_credits" | "max_level" | "ship_cap" | "owned" | ...)
]]
function ButtonState.purchase(status: string, cost: number, credits: number, options: PurchaseOptions?): View
	local opts: PurchaseOptions = options or {}
	if status == "max_level" then
		return view("maxed", "btn.maxed")
	end
	local doneKey = DONE_TEXT[status]
	if doneKey then
		return view("done", doneKey)
	end
	if status == "requires_ship" and opts.requiresTier then
		return view("locked", "btn.need_tier", { tier = opts.requiresTier })
	end
	local lockKey = LOCK_TEXT[status]
	if lockKey then
		return view("locked", lockKey)
	end
	if status == "no_credits" then
		return view("short", "btn.short", { need = math.max(1, math.ceil(cost - credits)) })
	end
	-- 남은 경우는 "ok": 쿨다운 중이면 잠깐 막는다
	if (opts.cooldownLeft or 0) > 0 then
		return view("cooldown", "btn.cooldown")
	end
	if opts.free or cost <= 0 then
		return view("free", "btn.free")
	end
	return view("ready", "btn.cost", { cost = cost })
end

-- 받기형 버튼(출석·의뢰·비행 상자)
function ButtonState.claim(
	canClaim: boolean,
	claimed: boolean,
	progress: number?,
	target: number?,
	cooldownLeft: number?
): View
	if claimed then
		return view("done", "btn.claimed")
	end
	if canClaim then
		if (cooldownLeft or 0) > 0 then
			return view("cooldown", "btn.cooldown")
		end
		return view("claim", "btn.claim")
	end
	if progress and target then
		return view("waiting", "btn.progress", { progress = math.floor(progress), target = target })
	end
	return view("waiting", "btn.wait")
end

-- 흡입 버튼: 조종 중이 아님 / 탱크 가득 / 흡입 중 / 대기
function ButtonState.suck(seated: boolean, holding: boolean, tankFull: boolean): View
	if not seated then
		return view("locked", "btn.suck_board")
	end
	if tankFull then
		return {
			kind = "short",
			enabled = true,
			color = "BAD",
			textKey = "btn.suck_full",
			args = {},
		}
	end
	if holding then
		return { kind = "ready", enabled = true, color = "ACCENT", textKey = "btn.suck_on", args = {} }
	end
	return { kind = "ready", enabled = true, color = "TANK", textKey = "ui.suck", args = {} }
end

-- 화면에 쓰는 모든 글자 키(문자열 표 검사용)
ButtonState.TEXT_KEYS = table.freeze({
	"btn.maxed",
	"btn.owned",
	"btn.opened",
	"btn.need_tier",
	"btn.need_ship",
	"btn.need_prev_ship",
	"btn.need_prev_zone",
	"btn.locked",
	"btn.short",
	"btn.cooldown",
	"btn.free",
	"btn.cost",
	"btn.claimed",
	"btn.claim",
	"btn.progress",
	"btn.wait",
	"btn.suck_board",
	"btn.suck_full",
	"btn.suck_on",
})

return table.freeze(ButtonState)
