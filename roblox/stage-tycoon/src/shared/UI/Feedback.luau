--!strict
--[[
	연출 이벤트 판정: 직전 스냅샷과 새 스냅샷을 비교해 "무엇이 방금 일어났는지"를 돌려준다.
	서버에 새 원격을 만들지 않고, 클라이언트가 받은 StateSync 만으로 구매·완공·수집·업그레이드 연출을 고른다.
	순수 함수라 헤드리스로 테스트한다(Feedback.spec).

	kind
	  purchase  : 즉시 소유된 건물 구매 (id)
	  upgrade   : 업그레이드(수집기 배수) 구매 (id)
	  construct : 무대 건설 시작 (id)
	  built     : 무대 완공 (id)
	  collect   : 수집기 비움 (amount)
	  autoIncome: 자동 수집 입금 (amount) — 클라이언트가 모아서 표시
	  rebirth   : 리버스 (다른 이벤트는 내지 않는다)
]]

local Buildings = require(script.Parent.Parent.Config.Buildings)

export type Event = { kind: string, id: string?, amount: number? }

local Feedback = {}

local function toSet(list: any): { [string]: boolean }
	local set = {}
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "string" then
				set[id] = true
			end
		end
	end
	return set
end

function Feedback.diff(prev: { [string]: any }?, nextSnap: { [string]: any }?): { Event }
	local events: { Event } = {}
	if prev == nil or nextSnap == nil or prev.fans == nil or nextSnap.fans == nil then
		return events -- 첫 스냅샷에는 연출을 내지 않는다
	end
	if (nextSnap.rebirths or 0) > (prev.rebirths or 0) then
		table.insert(events, { kind = "rebirth" })
		return events
	end

	local before = toSet(prev.owned)
	local prevConstruction = prev.construction and prev.construction.id
	local newIds = {}
	for id in toSet(nextSnap.owned) do
		if not before[id] then
			table.insert(newIds, id)
		end
	end
	-- 카탈로그 순서로 정렬해 결과를 결정적으로 만든다.
	table.sort(newIds, function(a, b)
		local ba, bb = Buildings.get(a), Buildings.get(b)
		return (if ba then ba.order else 0) < (if bb then bb.order else 0)
	end)
	for _, id in newIds do
		local building = Buildings.get(id)
		if building then
			if id == prevConstruction then
				table.insert(events, { kind = "built", id = id })
			elseif building.kind == "upgrade" then
				table.insert(events, { kind = "upgrade", id = id })
			else
				table.insert(events, { kind = "purchase", id = id })
			end
		end
	end

	local nextConstruction = nextSnap.construction and nextSnap.construction.id
	if nextConstruction and nextConstruction ~= prevConstruction then
		table.insert(events, { kind = "construct", id = nextConstruction })
	end

	local prevPending = tonumber(prev.pending) or 0
	local nextPending = tonumber(nextSnap.pending) or 0
	local gained = (tonumber(nextSnap.fans) or 0) - (tonumber(prev.fans) or 0)
	if nextSnap.autoCollect == true then
		if gained > 0 and #newIds == 0 then
			table.insert(events, { kind = "autoIncome", amount = gained })
		end
	elseif prevPending > 0 and nextPending < prevPending and gained > 0 then
		table.insert(events, { kind = "collect", amount = prevPending - nextPending })
	end
	return events
end

return Feedback
