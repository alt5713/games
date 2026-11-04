--!strict
--[[
	버튼 상태 판정(순수). 화면은 이 결과만 보고 색과 글자를 정한다 → 색을 못 보는 아이도 글자로 구분된다.
	  ready    할 수 있음        초록  "70 크레딧" / "팔기" / "워프"
	  free     무료              초록  "무료!"
	  short    모자람            주황  "40 모자라요" / "연료 12 모자라요"
	  cooldown 방금 눌렀음       회청  "잠깐…"
	  maxed    최고 단계         회색  "최고 단계"
	  locked   조건이 먼저 필요  회색  "더 큰 배 필요" 등(사유별 글자)
	  done     이미 함/받음/보유 회색  "받음" / "탑승 중" / "열림"
	  waiting  진행 중(받기 전)  회색  "3 / 5"
	  claim    받을 수 있음      초록  "받기!"
	서버가 보낸 사유 코드(UpgradeTree·Shipyard·ZoneRules·ContractBook)를 그대로 받는다.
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
	not_docked = "btn.need_dock",
	wrong_station = "btn.need_dock",
}

local DONE_TEXT: { [string]: string } = {
	owned = "btn.owned",
	unlocked = "btn.opened",
	same_zone = "btn.here",
	active = "btn.active",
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
	requiresTier: number?, -- 성계: 필요한 배 등급(글자에 표시)
	readyKey: string?, -- 가능할 때 글자(기본 "btn.cost")
}

--[[
	구매형 버튼(업그레이드·배·성계 항로).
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
	if status ~= "ok" then
		return view("locked", "btn.locked")
	end
	if (opts.cooldownLeft or 0) > 0 then
		return view("cooldown", "btn.cooldown")
	end
	if opts.free or cost <= 0 then
		return view("free", "btn.free")
	end
	return view("ready", opts.readyKey or "btn.cost", { cost = cost })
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

--[[
	워프 버튼(성계 지도, 열린 성계). fuelNeed 가 nil 이면 갈 수 없는 항로.
	현재 성계면 "여기", 연료가 모자라면 "연료 N 모자라요"(정거장에서 채우기), 워프 충전 중이면 "워프 중".
]]
function ButtonState.warp(
	current: boolean,
	fuelNeed: number?,
	fuel: number,
	warping: boolean?,
	cooldownLeft: number?
): View
	if current then
		return view("done", "btn.here")
	end
	if fuelNeed == nil then
		return view("locked", "btn.locked")
	end
	if warping then
		return view("waiting", "btn.warping")
	end
	if fuel < fuelNeed then
		return view("short", "btn.short_fuel", { need = math.max(1, math.ceil(fuelNeed - fuel)) })
	end
	if (cooldownLeft or 0) > 0 then
		return view("cooldown", "btn.cooldown")
	end
	return view("ready", "btn.warp", { fuel = fuelNeed })
end

-- 급유 버튼(교역소): 가득 / 크레딧 부족(무료 비상 연료는 서버가 판단) / 가능
function ButtonState.refuel(
	fuel: number,
	capacity: number,
	credits: number,
	unitPrice: number,
	cooldownLeft: number?
): View
	if fuel >= capacity then
		return view("done", "btn.full")
	end
	if (cooldownLeft or 0) > 0 then
		return view("cooldown", "btn.cooldown")
	end
	local cost = math.ceil((capacity - fuel) * unitPrice)
	if credits <= 0 then
		-- 크레딧이 하나도 없어도 누를 수 있다(점프 1번분 무료 비상 연료)
		return view("free", "btn.rescue_fuel")
	end
	return view("ready", "btn.refuel", { cost = math.min(cost, credits) })
end

-- 계약 받기 버튼: ContractBook 사유 → 상태
function ButtonState.contract(status: string, cooldownLeft: number?): View
	if status == "ok" then
		if (cooldownLeft or 0) > 0 then
			return view("cooldown", "btn.cooldown")
		end
		return view("ready", "btn.accept")
	end
	if status == "full" then
		return view("locked", "btn.contracts_full")
	end
	if status == "no_space" then
		return view("short", "btn.no_space")
	end
	if status == "cooldown" then
		return view("waiting", "btn.wait")
	end
	local doneKey = DONE_TEXT[status]
	if doneKey then
		return view("done", doneKey)
	end
	return view("locked", LOCK_TEXT[status] or "btn.locked")
end

--[[
	레이저 버튼(우하단 큰 버튼): 색만이 아니라 글자로도 지금 상태를 알려 준다.
	canBreak = 지금 목표를 이 배 레이저로 깰 수 있는지(해적 드론은 늘 true)
]]
function ButtonState.laser(
	seated: boolean,
	holding: boolean,
	hasTarget: boolean,
	canBreak: boolean,
	cargoFull: boolean
): View
	if not seated then
		return view("locked", "btn.laser_board")
	end
	if holding then
		return { kind = "ready", enabled = true, color = "ACCENT", textKey = "btn.laser_on", args = {} }
	end
	if not hasTarget then
		return {
			kind = "waiting",
			enabled = true,
			color = "DISABLED",
			textKey = "btn.laser_no_target",
			args = {},
		}
	end
	if not canBreak then
		return { kind = "locked", enabled = true, color = "BAD", textKey = "btn.laser_too_hard", args = {} }
	end
	if cargoFull then
		-- 깨는 것은 되지만 실을 자리가 없다 → 주황 + "화물칸 가득"
		return { kind = "short", enabled = true, color = "SHORT", textKey = "btn.laser_full", args = {} }
	end
	return { kind = "ready", enabled = true, color = "LASER", textKey = "ui.laser", args = {} }
end

-- 화면에 쓰는 모든 글자 키(문자열 표 검사용)
ButtonState.TEXT_KEYS = table.freeze({
	"btn.maxed",
	"btn.owned",
	"btn.opened",
	"btn.here",
	"btn.active",
	"btn.need_tier",
	"btn.need_ship",
	"btn.need_prev_ship",
	"btn.need_prev_zone",
	"btn.need_dock",
	"btn.locked",
	"btn.short",
	"btn.short_fuel",
	"btn.cooldown",
	"btn.free",
	"btn.cost",
	"btn.claimed",
	"btn.claim",
	"btn.progress",
	"btn.wait",
	"btn.warp",
	"btn.warping",
	"btn.full",
	"btn.refuel",
	"btn.rescue_fuel",
	"btn.accept",
	"btn.contracts_full",
	"btn.no_space",
	"btn.laser_board",
	"btn.laser_on",
	"btn.laser_no_target",
	"btn.laser_too_hard",
	"btn.laser_full",
	"ui.laser",
})

return table.freeze(ButtonState)
