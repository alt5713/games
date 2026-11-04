--!strict
--[[
	불씨(재화) 규칙. 영구 손실은 없다(근거 문서 5-2 "손실 한도").
	  - 쓰러지면 들고 있던 불씨가 그 자리에 "불씨 그림자"로 남는다.
	  - 그림자를 만지면 되찾는다(서버가 거리 검사).
	  - 그림자를 못 찾고 또 쓰러지면 사라지지 않고 하나로 합쳐져 새 자리로 옮겨진다.
	  - 24시간(예시 데이터) 안에 못 찾으면 맡긴 불씨로 자동으로 돌아온다.
	  - 등불에서 맡기면 쓰러져도 안 떨어진다.
]]

local ProfileTemplate = require(script.Parent.Data.ProfileTemplate)
local Tuning = require(script.Parent.Config.Tuning)

local Embers = {}

local function clampAmount(n: number): number
	return math.clamp(math.floor(n), 0, Tuning.EMBER_CAP)
end

function Embers.gain(slot: ProfileTemplate.Slot, amount: number): number
	local before = slot.embers
	slot.embers = clampAmount(slot.embers + math.max(0, amount))
	return slot.embers - before
end

-- 쓰러짐. 반환: 이번에 떨어뜨린 양(합쳐진 뒤 그림자 전체 양은 slot.shadow.amount)
function Embers.onDeath(slot: ProfileTemplate.Slot, x: number, y: number, z: number, now: number): number
	local dropped = slot.embers
	slot.embers = 0
	local previous = slot.shadow
	if dropped <= 0 and previous == nil then
		return 0
	end
	local total = dropped + (if previous then previous.amount else 0)
	slot.shadow = { amount = clampAmount(total), x = x, y = y, z = z, droppedAt = now }
	return dropped
end

-- 그림자 회수. 반환: 되찾은 양
function Embers.recover(slot: ProfileTemplate.Slot): number
	local shadow = slot.shadow
	if shadow == nil then
		return 0
	end
	slot.shadow = nil
	local before = slot.embers
	slot.embers = clampAmount(slot.embers + shadow.amount)
	return slot.embers - before
end

-- 오래된 그림자는 맡긴 불씨로 돌린다. 반환: 돌린 양
function Embers.expire(slot: ProfileTemplate.Slot, now: number): number
	local shadow = slot.shadow
	if shadow == nil or now - shadow.droppedAt < Tuning.SHADOW_RETURN_SECONDS then
		return 0
	end
	slot.shadow = nil
	slot.banked = clampAmount(slot.banked + shadow.amount)
	return shadow.amount
end

function Embers.bank(slot: ProfileTemplate.Slot): number
	local amount = slot.embers
	slot.embers = 0
	slot.banked = clampAmount(slot.banked + amount)
	return amount
end

function Embers.total(slot: ProfileTemplate.Slot): number
	return slot.embers + slot.banked
end

-- 쓰기: 들고 있는 것부터, 모자라면 맡긴 것에서. 반환: 성공 여부
function Embers.spend(slot: ProfileTemplate.Slot, cost: number): boolean
	if cost < 0 or Embers.total(slot) < cost then
		return false
	end
	local fromCarried = math.min(slot.embers, cost)
	slot.embers -= fromCarried
	slot.banked -= cost - fromCarried
	return true
end

return Embers
