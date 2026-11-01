--!strict
--[[
	손맛 판정(순수): 이벤트 이름 → 무엇을 얼마나 연출할지, 숫자 팝업 글자, 펀치 곡선, 피치.
	클라이언트 Effects·Laser·Hud 는 이 결과를 그대로 화면·소리로 옮기기만 한다(Feel.spec 이 판정을 검사).
]]

local Juice = require(script.Parent.Parent.Config.Juice)

export type Popup = { text: string, color: string, big: boolean }

local Feedback = {}

-- 알 수 없는 이벤트는 아무것도 하지 않는다(서버가 새 이벤트를 먼저 보내도 클라이언트가 멈추지 않게)
function Feedback.event(name: string): Juice.EventSpec?
	return Juice.events[name]
end

function Feedback.sound(name: string): Juice.SoundSpec?
	local event = Juice.events[name]
	local key = if event then event.sound else name
	return if key then Juice.sounds[key] else nil
end

-- 파티클 개수는 0 ~ PARTICLE_MAX 로 자른다(모바일 프레임 보호)
function Feedback.particles(name: string): number
	local event = Juice.events[name]
	if event == nil then
		return 0
	end
	return math.clamp(math.floor(event.particles), 0, Juice.PARTICLE_MAX)
end

--[[
	펀치 배율 곡선: t(0~1 진행) → 배율. 0 과 1 에서 정확히 1, 앞쪽 1/3 지점쯤 최대.
	1 + (peak - 1) * sin(pi * t) * (1 - t) / k  (k 는 최대가 peak 가 되도록 맞춘 상수)
]]
local PEAK_SHAPE = 0.57923 -- sin(pi t)(1-t) 의 최댓값(t ≈ 0.354)
function Feedback.punchScale(t: number, peak: number?): number
	local p = peak or Juice.PUNCH_SCALE
	local x = math.clamp(t, 0, 1)
	return 1 + (p - 1) * (math.sin(math.pi * x) * (1 - x)) / PEAK_SHAPE
end

-- 피치: 음 배율 × (1 ± jitter). roll 은 0~1(난수). 0.5~2.5 로 자른다(너무 높거나 낮으면 귀가 아픔)
function Feedback.pitch(note: number, jitter: number, roll: number): number
	local r = math.clamp(roll, 0, 1) * 2 - 1
	return math.clamp(note * (1 + jitter * r), 0.5, 2.5)
end

-- 레이저 충전음 피치: 압력 0 → LOW, 1 이상 → HIGH(과열 쪽으로 갈수록 높아짐)
function Feedback.laserTickPitch(pressure: number): number
	local p = math.clamp(pressure, 0, 1)
	return Juice.LASER_TICK_LOW + (Juice.LASER_TICK_HIGH - Juice.LASER_TICK_LOW) * p
end

--[[
	압력 게이지 구간: 초록 칸 전 / 초록 칸 / 넘침. 바늘 색과 글자를 정한다(색만으로 구분하지 않게 글자 키도 준다).
]]
export type GaugeZone = "low" | "green" | "over"

function Feedback.gaugeZone(pressure: number, lo: number, hi: number): GaugeZone
	if pressure > hi then
		return "over"
	elseif pressure >= lo then
		return "green"
	end
	return "low"
end

Feedback.GAUGE = table.freeze({
	low = table.freeze({ color = "TEXT", textKey = "ui.gauge_low" }),
	green = table.freeze({ color = "GAUGE_GREEN", textKey = "ui.gauge_hint" }),
	over = table.freeze({ color = "BAD", textKey = "ui.gauge_over" }),
})

-- 채굴 판정(서버 LaserResult) → 화면 팝업·소리 이벤트
export type VerdictView = { textKey: string, color: string, big: boolean, event: string }

local VERDICTS: { [string]: VerdictView } = {
	ok = { textKey = "msg.crack", color = "ACCENT", big = true, event = "" }, -- 소리·파티클은 서버 crack 이펙트가 낸다
	too_weak = { textKey = "msg.too_weak", color = "SUB", big = false, event = "fizzle" },
	too_strong = { textKey = "msg.too_strong", color = "BAD", big = false, event = "fizzle" },
	too_hard = { textKey = "msg.too_hard", color = "BAD", big = false, event = "deny" },
}

function Feedback.verdict(verdict: string): VerdictView
	return VERDICTS[verdict] or VERDICTS.too_hard
end

-- 크레딧 변화 → 팝업(증가는 크게, 감소는 작게). nil = 팝업 없음
function Feedback.creditPopup(before: number?, after: number): Popup?
	if before == nil then
		return nil
	end
	local delta = math.floor(after - before)
	if delta == 0 then
		return nil
	end
	if delta > 0 then
		return { text = "+" .. Feedback.compact(delta), color = "ACCENT", big = delta >= 100 }
	end
	return { text = "-" .. Feedback.compact(-delta), color = "SUB", big = false }
end

-- 수거 팝업(월드): 실린 개수
function Feedback.collectPopup(count: number): Popup
	return { text = "+" .. tostring(math.max(1, math.floor(count))), color = "CARGO", big = false }
end

-- 해적에게 빼앗긴 1개(월드)
function Feedback.plunderPopup(): Popup
	return { text = "-1", color = "PIRATE", big = false }
end

-- 1,234 → "1,234" / 12,345 → "12.3K" / 1,234,567 → "1.23M" (팝업은 짧게)
function Feedback.compact(value: number): string
	local v = math.floor(math.abs(value))
	local sign = if value < 0 then "-" else ""
	if v < 10000 then
		local s = tostring(v):reverse():gsub("(%d%d%d)", "%1,"):reverse()
		if s:sub(1, 1) == "," then
			s = s:sub(2)
		end
		return sign .. s
	elseif v < 1000000 then
		return sign .. ("%.1fK"):format(math.floor(v / 100) / 10)
	end
	return sign .. ("%.2fM"):format(math.floor(v / 10000) / 100)
end

--[[
	팝업 합치기: 짧은 시간 안에 같은 종류가 이어지면 하나로 더한다.
	state = { at, amount }. 반환: 합친 뒤 상태, 새 팝업을 띄울지(false 면 기존 것 갱신)
]]
export type MergeState = { at: number, amount: number }

function Feedback.merge(
	state: MergeState?,
	amount: number,
	now: number,
	window: number?
): (MergeState, boolean)
	local w = window or Juice.POPUP_MERGE_SECONDS
	if state and now - state.at <= w then
		return { at = now, amount = state.amount + amount }, false
	end
	return { at = now, amount = amount }, true
end

-- 화면에 쓰는 글자 키(문자열 표 검사용)
Feedback.TEXT_KEYS = table.freeze({
	"ui.gauge_low",
	"ui.gauge_hint",
	"ui.gauge_over",
	"msg.crack",
	"msg.too_weak",
	"msg.too_strong",
	"msg.too_hard",
})

return table.freeze(Feedback)
