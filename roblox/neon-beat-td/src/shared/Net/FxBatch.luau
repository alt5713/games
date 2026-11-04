--!strict
-- 연출용 이벤트 묶음 (서버 → 클라이언트, 스냅샷과 같은 주기 10Hz).
-- 서버는 이미 시뮬레이션 중에 발사(attack)·처치(kill)·골인(leak) 이벤트를 만든다.
-- 이를 매치당 하나의 작은 묶음으로 모아 보내 클라이언트가 섬광·숫자 팝업·소리를 낸다.
-- 게임 상태(볼트·라이프)는 여전히 스냅샷이 권위이고, 이 묶음은 보기 전용이다.
-- 상한을 두어 적이 많아도 패킷이 커지지 않는다 (넘치면 개수만 합산).

local FxBatch = {}
FxBatch.__index = FxBatch

FxBatch.MAX_FIRED = 40 -- 한 묶음에 담는 발사 유닛 수 (같은 유닛은 1번)
FxBatch.MAX_KILLS = 24 -- 한 묶음에 담는 처치 위치 수 (나머지는 소유자별 합계만)

export type Kill = { number } -- { ownerId, reward, distance, defIndex }
export type Payload = {
	type: "fx",
	f: { number }?, -- 발사한 유닛 id
	k: { Kill }?, -- 처치
	x: { [string]: number }?, -- 상한을 넘은 처치 볼트 (소유자 userId 문자열 → 합계)
	l: number?, -- 골인 수
}

type Fields = {
	firedIds: { number },
	firedSet: { [number]: boolean },
	kills: { Kill },
	extra: { [string]: number },
	leaks: number,
}

export type FxBatch = typeof(setmetatable({} :: Fields, FxBatch))

function FxBatch.new(): FxBatch
	local fields: Fields = { firedIds = {}, firedSet = {}, kills = {}, extra = {}, leaks = 0 }
	return setmetatable(fields, FxBatch)
end

function FxBatch.fired(self: FxBatch, unitId: number)
	if self.firedSet[unitId] or #self.firedIds >= FxBatch.MAX_FIRED then
		return
	end
	self.firedSet[unitId] = true
	table.insert(self.firedIds, unitId)
end

function FxBatch.kill(self: FxBatch, ownerId: number, reward: number, distance: number, defIndex: number)
	if #self.kills < FxBatch.MAX_KILLS then
		table.insert(self.kills, { ownerId, reward, math.floor(distance * 10 + 0.5) / 10, defIndex })
	else
		local key = tostring(ownerId)
		self.extra[key] = (self.extra[key] or 0) + reward
	end
end

function FxBatch.leak(self: FxBatch)
	self.leaks += 1
end

function FxBatch.isEmpty(self: FxBatch): boolean
	return #self.firedIds == 0 and #self.kills == 0 and next(self.extra) == nil and self.leaks == 0
end

-- MatchState 이벤트 목록을 반영 (attack / kill / leak 만 사용)
function FxBatch.absorb(self: FxBatch, events: { any })
	for _, e in events do
		local t = e.type
		if t == "attack" then
			self:fired(e.unitId)
		elseif t == "kill" then
			self:kill(e.ownerId, e.reward, e.distance, e.defIndex)
		elseif t == "leak" then
			self:leak()
		end
	end
end

-- 묶음을 꺼내고 비운다. 비어 있으면 nil (보낼 것 없음)
function FxBatch.flush(self: FxBatch): Payload?
	if self:isEmpty() then
		return nil
	end
	local payload: Payload = { type = "fx" }
	if #self.firedIds > 0 then
		payload.f = self.firedIds
	end
	if #self.kills > 0 then
		payload.k = self.kills
	end
	if next(self.extra) ~= nil then
		payload.x = self.extra
	end
	if self.leaks > 0 then
		payload.l = self.leaks
	end
	self.firedIds, self.firedSet, self.kills, self.extra, self.leaks = {}, {}, {}, {}, 0
	return payload
end

-- 클라이언트 쪽 검증: 모양이 이상한 묶음은 버린다 (서버만 보내지만 방어적으로)
function FxBatch.isValid(p: any): boolean
	if type(p) ~= "table" or p.type ~= "fx" then
		return false
	end
	if p.f ~= nil and (type(p.f) ~= "table" or #p.f > FxBatch.MAX_FIRED) then
		return false
	end
	if p.k ~= nil then
		if type(p.k) ~= "table" or #p.k > FxBatch.MAX_KILLS then
			return false
		end
		for _, k in p.k do
			if
				type(k) ~= "table"
				or type(k[1]) ~= "number"
				or type(k[2]) ~= "number"
				or type(k[3]) ~= "number"
			then
				return false
			end
		end
	end
	return true
end

-- 이 플레이어가 받을 처치 볼트 합계 (팝업 합산 검증용)
function FxBatch.voltsFor(p: Payload, userId: number): number
	local total = 0
	local kills: { Kill } = p.k or {}
	for _, k in kills do
		if k[1] == userId then
			total += k[2]
		end
	end
	if p.x then
		total += p.x[tostring(userId)] or 0
	end
	return total
end

return FxBatch
