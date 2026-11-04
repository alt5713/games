--!strict
-- 토큰 버킷 레이트 리미터 (플레이어 × 원격 이름). 시계를 주입받아 테스트한다.
-- 짧은 시간에 거부가 너무 많으면 abusive 로 표시 → 서버가 킥할 수 있다.

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type Rule = { capacity: number, refill: number } -- refill: 초당 토큰

RateLimiter.DEFAULT = { capacity = 10, refill = 5 } :: Rule
RateLimiter.ABUSE_WINDOW = 10
RateLimiter.ABUSE_LIMIT = 150 -- 10초 안에 150회 이상 거부되면 악용으로 판단

RateLimiter.RULES = {
	PlaceUnit = { capacity = 8, refill = 4 },
	UpgradeUnit = { capacity = 10, refill = 6 },
	SellUnit = { capacity = 6, refill = 3 },
	SetTargeting = { capacity = 8, refill = 4 },
	StartWave = { capacity = 3, refill = 1 },
	BeatTap = { capacity = 4, refill = 5 },
	EquipCosmetic = { capacity = 5, refill = 2 },
	LoadoutPreset = { capacity = 4, refill = 1 },
	UseConfetti = { capacity = 2, refill = 0.5 },
	InviteFriends = { capacity = 2, refill = 0.2 }, -- 128BPM × 2배속 ≈ 초당 4.3박
	ToggleSpeed = { capacity = 3, refill = 1 },
	UseRevive = { capacity = 3, refill = 1 },
	Summon = { capacity = 3, refill = 0.5 },
	EquipUnit = { capacity = 10, refill = 4 },
	EvolveUnit = { capacity = 3, refill = 1 },
	ClaimQuest = { capacity = 5, refill = 2 },
	ClaimDaily = { capacity = 2, refill = 0.5 },
	PromptPurchase = { capacity = 3, refill = 0.5 },
	SetSetting = { capacity = 5, refill = 1 },
	JoinQueue = { capacity = 5, refill = 2 },
	LeaveQueue = { capacity = 5, refill = 2 },
	GetProfile = { capacity = 3, refill = 1 },
	GetRates = { capacity = 5, refill = 2 },
} :: { [string]: Rule }

function RateLimiter.new(now: () -> number, rules: { [string]: Rule }?)
	local self = setmetatable({}, RateLimiter)
	self.now = now
	self.rules = rules or RateLimiter.RULES
	self.buckets = {} :: { [number]: { [string]: { tokens: number, t: number } } }
	self.denials = {} :: { [number]: { count: number, windowStart: number } }
	return self
end

function RateLimiter:allow(userId: number, name: string): boolean
	local rule = self.rules[name] or RateLimiter.DEFAULT
	local now = self.now()
	local perPlayer = self.buckets[userId]
	if not perPlayer then
		perPlayer = {}
		self.buckets[userId] = perPlayer
	end
	local bucket = perPlayer[name]
	if not bucket then
		bucket = { tokens = rule.capacity, t = now }
		perPlayer[name] = bucket
	end
	bucket.tokens = math.min(rule.capacity, bucket.tokens + (now - bucket.t) * rule.refill)
	bucket.t = now
	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	local d = self.denials[userId]
	if not d or now - d.windowStart > RateLimiter.ABUSE_WINDOW then
		local fresh = { count = 0, windowStart = now }
		self.denials[userId] = fresh
		d = fresh
	end
	assert(d).count += 1
	return false
end

function RateLimiter:isAbusive(userId: number): boolean
	local d = self.denials[userId]
	if d == nil then
		return false
	end
	local now: number = self.now()
	return d.count >= RateLimiter.ABUSE_LIMIT and now - d.windowStart <= RateLimiter.ABUSE_WINDOW
end

function RateLimiter:forget(userId: number)
	self.buckets[userId] = nil
	self.denials[userId] = nil
end

return RateLimiter
