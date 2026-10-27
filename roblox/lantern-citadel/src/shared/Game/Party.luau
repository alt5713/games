--!strict
--[[
	협동 소환 기본 구조(같은 서버 안). 근거 문서 4-3 "협동": 등불에서 도움 표식 → 함께 보스전.
	  - 도우미가 되고 싶은 사람은 등불에서 "도움 표식"을 놓는다.
	  - 주인(host)은 표식을 놓은 사람 중에서 최대 MAX_HELPERS(2)명을 부른다.
	  - 협동해도 침입(PvP)에 열리지 않는다(PvP 는 설계 문서만, docs/pvp-consent-design.md).
	  - 도우미가 쓰러지거나 나가면 파티에서 빠진다. 주인이 나가면 파티가 풀린다.
	  - 보스 체력은 도우미 1명당 BOSS_HP_PER_HELPER 만큼 늘어난다.
	키는 UserId 같은 아무 값이나 된다(테스트용 숫자 가능).
]]

local Tuning = require(script.Parent.Config.Tuning)

export type Registry = {
	signs: { [any]: boolean },
	parties: { [any]: { any } }, -- host → helpers
	helperOf: { [any]: any }, -- helper → host
}

local Party = {}

function Party.new(): Registry
	return { signs = {}, parties = {}, helperOf = {} }
end

local function isHosting(self: Registry, id: any): boolean
	local helpers = self.parties[id]
	return helpers ~= nil and #helpers > 0
end

-- 반환: 성공 여부, 이유("in_party" | "hosting")
function Party.placeSign(self: Registry, id: any): (boolean, string?)
	if self.helperOf[id] ~= nil then
		return false, "in_party"
	end
	if isHosting(self, id) then
		return false, "hosting"
	end
	self.signs[id] = true
	return true, nil
end

function Party.removeSign(self: Registry, id: any)
	self.signs[id] = nil
end

function Party.availableSigns(self: Registry, exclude: any): { any }
	local list = {}
	for id in self.signs do
		if id ~= exclude then
			table.insert(list, id)
		end
	end
	table.sort(list, function(a, b)
		return tostring(a) < tostring(b)
	end)
	return list
end

-- 반환: 성공 여부, 이유("self" | "no_sign" | "full" | "host_is_helper")
function Party.summon(self: Registry, hostId: any, helperId: any): (boolean, string?)
	if hostId == helperId then
		return false, "self"
	end
	if not self.signs[helperId] then
		return false, "no_sign"
	end
	if self.helperOf[hostId] ~= nil then
		return false, "host_is_helper"
	end
	local helpers = self.parties[hostId] or {}
	if #helpers >= Tuning.MAX_HELPERS then
		return false, "full"
	end
	table.insert(helpers, helperId)
	self.parties[hostId] = helpers
	self.helperOf[helperId] = hostId
	self.signs[helperId] = nil
	self.signs[hostId] = nil
	return true, nil
end

-- 도우미가 빠짐(쓰러짐·귀환·퇴장). 반환: 원래 주인
function Party.dismiss(self: Registry, helperId: any): any
	local hostId = self.helperOf[helperId]
	if hostId == nil then
		return nil
	end
	self.helperOf[helperId] = nil
	local helpers = self.parties[hostId]
	if helpers then
		local index = table.find(helpers, helperId)
		if index then
			table.remove(helpers, index)
		end
		if #helpers == 0 then
			self.parties[hostId] = nil
		end
	end
	return hostId
end

-- 주인 파티 해산. 반환: 풀려난 도우미 목록
function Party.disband(self: Registry, hostId: any): { any }
	local helpers: { any } = self.parties[hostId] or {}
	self.parties[hostId] = nil
	for _, helperId in helpers do
		self.helperOf[helperId] = nil
	end
	return helpers
end

-- 누가 나가면 부른다: 표식 제거 + 도우미면 빠지고 + 주인이면 해산
function Party.leave(self: Registry, id: any): { any }
	self.signs[id] = nil
	Party.dismiss(self, id)
	return Party.disband(self, id)
end

function Party.hostOf(self: Registry, id: any): any
	return self.helperOf[id] or id
end

-- 주인 포함 구성원(주인이 맨 앞)
function Party.members(self: Registry, hostId: any): { any }
	local list = { hostId }
	local helpers: { any } = self.parties[hostId] or {}
	for _, helperId in helpers do
		table.insert(list, helperId)
	end
	return list
end

function Party.bossHpScale(memberCount: number): number
	return 1 + math.max(0, memberCount - 1) * Tuning.BOSS_HP_PER_HELPER
end

return Party
