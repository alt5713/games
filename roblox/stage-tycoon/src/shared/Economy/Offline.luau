--!strict
--[[
	오프라인 진행 보상 (수치는 예시 데이터).
	자리를 비운 시간(최대 MAX_SECONDS) × 초당 팬 × RATE. 1분 미만은 지급하지 않는다.
]]

local Economy = require(script.Parent.Parent.Config.Economy)

local Offline = {}

Offline.MIN_SECONDS = Economy.OFFLINE.minSeconds
Offline.MAX_SECONDS = Economy.OFFLINE.maxSeconds
Offline.RATE = Economy.OFFLINE.rate

function Offline.reward(perSecond: number, lastSeen: number, now: number): (number, number)
	if lastSeen <= 0 or perSecond <= 0 then
		return 0, 0
	end
	local away = now - lastSeen
	if away < Offline.MIN_SECONDS then
		return 0, 0
	end
	local counted = math.min(away, Offline.MAX_SECONDS)
	return math.floor(counted * perSecond * Offline.RATE), counted
end

export type Summary = {
	amount: number, -- 받은 팬
	away: number, -- 실제로 비운 시간(초)
	counted: number, -- 보상에 센 시간(초, 상한 적용)
	capped: boolean, -- 상한(MAX_SECONDS)에 걸렸는지
	maxHours: number,
	ratePercent: number,
}

-- 복귀 안내 창용 요약 (품질 Phase 5). 보상이 없으면 nil
function Offline.summary(perSecond: number, lastSeen: number, now: number): Summary?
	local amount, counted = Offline.reward(perSecond, lastSeen, now)
	if amount <= 0 then
		return nil
	end
	local away = now - lastSeen
	return {
		amount = amount,
		away = away,
		counted = counted,
		capped = away > Offline.MAX_SECONDS,
		maxHours = Offline.MAX_SECONDS // 3600,
		ratePercent = math.floor(Offline.RATE * 100 + 0.5),
	}
end

return Offline
