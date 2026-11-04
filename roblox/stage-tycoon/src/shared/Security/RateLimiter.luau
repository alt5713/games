--!strict
--[[
	토큰 버킷 레이트 리미터. key(예: 유저+원격 이름)마다 capacity 개의 토큰이 있고
	초당 refillPerSecond 개씩 다시 찬다. 시계는 주입한다(테스트·서버 공용).
]]

export type Bucket = { tokens: number, updatedAt: number }

export type RateLimiter = {
	capacity: number,
	refillPerSecond: number,
	now: () -> number,
	buckets: { [any]: Bucket },
}

local RateLimiter = {}

function RateLimiter.new(capacity: number, refillPerSecond: number, now: () -> number): RateLimiter
	assert(capacity >= 1 and refillPerSecond > 0, "invalid rate limit")
	return {
		capacity = capacity,
		refillPerSecond = refillPerSecond,
		now = now,
		buckets = {},
	}
end

function RateLimiter.allow(self: RateLimiter, key: any): boolean
	local now = self.now()
	local bucket = self.buckets[key]
	if bucket == nil then
		bucket = { tokens = self.capacity, updatedAt = now }
		self.buckets[key] = bucket
	else
		local elapsed = math.max(0, now - bucket.updatedAt)
		bucket.tokens = math.min(self.capacity, bucket.tokens + elapsed * self.refillPerSecond)
		bucket.updatedAt = now
	end
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

function RateLimiter.reset(self: RateLimiter, key: any)
	self.buckets[key] = nil
end

return RateLimiter
