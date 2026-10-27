--!strict
--[[
	게임 패스 보유 캐시. UserOwnsGamePassAsync 는 느리고 실패할 수 있으므로
	유저별로 결과를 캐시하고, 실패는 캐시하지 않아 다음 호출에서 다시 시도한다.
	구매 완료(PromptGamePassPurchaseFinished) 시 grant 로 즉시 반영한다.
]]

export type MarketplaceLike = {
	UserOwnsGamePassAsync: (self: any, userId: number, passId: number) -> boolean,
}

export type GamePassCache = {
	marketplace: MarketplaceLike,
	attempts: number,
	wait: (number) -> (),
	cache: { [number]: { [number]: boolean } },
}

local GamePassCache = {}

function GamePassCache.new(options: {
	marketplace: MarketplaceLike,
	attempts: number?,
	wait: ((number) -> ())?,
}): GamePassCache
	return {
		marketplace = options.marketplace,
		attempts = options.attempts or 3,
		wait = options.wait or function() end,
		cache = {},
	}
end

-- 반환: 보유 여부, 확정 여부(false 면 API 실패로 모름)
function GamePassCache.owns(self: GamePassCache, userId: number, passId: number): (boolean, boolean)
	if passId <= 0 then
		return false, true
	end
	local userCache = self.cache[userId]
	if userCache and userCache[passId] ~= nil then
		return userCache[passId], true
	end
	for attempt = 1, self.attempts do
		local ok, result = pcall(function()
			return self.marketplace:UserOwnsGamePassAsync(userId, passId)
		end)
		if ok then
			userCache = self.cache[userId] or {}
			self.cache[userId] = userCache
			userCache[passId] = result == true
			return result == true, true
		end
		if attempt < self.attempts then
			self.wait(attempt)
		end
	end
	return false, false
end

function GamePassCache.grant(self: GamePassCache, userId: number, passId: number)
	if passId <= 0 then
		return
	end
	local userCache = self.cache[userId] or {}
	self.cache[userId] = userCache
	userCache[passId] = true
end

-- API 를 부르지 않는 조회(틱 루프용). 모르면 false.
function GamePassCache.cached(self: GamePassCache, userId: number, passId: number): boolean
	local userCache = self.cache[userId]
	return userCache ~= nil and userCache[passId] == true
end

function GamePassCache.isKnown(self: GamePassCache, userId: number, passId: number): boolean
	local userCache = self.cache[userId]
	return userCache ~= nil and userCache[passId] ~= nil
end

-- 캐시를 무시하고 API 로 다시 확인한다(구매 완료 신호를 그대로 믿지 않기 위해).
-- 반환: 보유 여부, 확정 여부
function GamePassCache.verify(self: GamePassCache, userId: number, passId: number): (boolean, boolean)
	local userCache = self.cache[userId]
	if userCache then
		userCache[passId] = nil
	end
	return GamePassCache.owns(self, userId, passId)
end

function GamePassCache.clear(self: GamePassCache, userId: number)
	self.cache[userId] = nil
end

return GamePassCache
