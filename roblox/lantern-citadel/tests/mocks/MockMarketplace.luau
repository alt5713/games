--[[
	예시 데이터: 이 목이 다루는 값은 모두 테스트용 예시 데이터다.
	MarketplaceService 목: 보유 패스 목록, 호출 횟수, 실패 주입.
]]

local MockMarketplace = {}
MockMarketplace.__index = MockMarketplace

function MockMarketplace.new(ownership)
	return setmetatable({
		ownership = ownership or {},
		calls = 0,
		failures = 0,
	}, MockMarketplace)
end

function MockMarketplace:failNext(count)
	self.failures = count
end

function MockMarketplace:UserOwnsGamePassAsync(userId, passId)
	self.calls += 1
	if self.failures > 0 then
		self.failures -= 1
		error("MockMarketplace: HTTP 500")
	end
	local owned = self.ownership[userId]
	return owned ~= nil and owned[passId] == true
end

return MockMarketplace
