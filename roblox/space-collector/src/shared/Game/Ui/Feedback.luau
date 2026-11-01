--!strict
--[[
	손맛 판정(순수): 이벤트 이름 → 무엇을 얼마나 연출할지, 숫자 팝업 글자, 펀치 곡선, 피치.
	클라이언트 Effects 는 이 결과를 그대로 화면·소리로 옮기기만 한다(Feel.spec 이 판정을 검사).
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
	local key = if event then event.sound else nil
	return if key then Juice.sounds[key] else nil
end

--[[
	펀치 배율 곡선: t(0~1 진행) → 배율. 0 과 1 에서 정확히 1, 앞쪽 1/3 지점쯤 최대.
	1 + (peak - 1) * sin(pi * t) * (1 - t) * k  (k 는 최대가 peak 가 되도록 맞춘 상수)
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

-- 크레딧 변화 → 팝업(증가만, 너무 작은 변화도 보여 줌). nil = 팝업 없음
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

-- 흡입 1개 팝업(월드): 탱크 차지량
function Feedback.collectPopup(weight: number): Popup
	return { text = "+" .. tostring(math.max(1, math.floor(weight))), color = "TANK", big = false }
end

-- 거대 잔해 깎은 양(정수만)
function Feedback.bossHitPopup(before: number?, after: number): Popup?
	if before == nil or after >= before then
		return nil
	end
	local dealt = math.floor(before - after + 0.5)
	if dealt <= 0 then
		return nil
	end
	return { text = "-" .. tostring(dealt), color = "PAY", big = dealt >= 20 }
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
	state = { at, amount }. 반환: 합친 뒤 보여 줄 양, 새 팝업을 띄울지(false 면 기존 것 갱신)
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

return table.freeze(Feedback)
