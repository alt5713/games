--!strict
--[[
	원격 요청 가드: 레이트 리밋 → 인자 검증 → 핸들러.
	위반은 유저별로 세고, 짧은 시간에 너무 많으면 onAbuse(킥 등)를 부른다.
	Roblox API 는 쓰지 않으며 player 는 UserId 필드만 있으면 된다(테스트용 가짜 객체 가능).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RateLimiter = require(ReplicatedStorage.Shared.Engine.Security.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Engine.Security.Validate)

export type Violation = "rate" | "invalid" | "unexpected" | "error"

export type Options = {
	now: () -> number,
	onViolation: ((player: any, remote: string, kind: Violation) -> ())?,
	onAbuse: ((player: any, count: number) -> ())?,
	abuseThreshold: number?,
	abuseWindow: number?,
	-- 레이트 리밋으로 버린 요청은 따로 센다(버튼을 연타하는 아이가 킥되지 않게). 없으면 abuseThreshold
	rateAbuseThreshold: number?,
}

export type Rule = {
	args: { Validate.Validator },
	capacity: number,
	refill: number,
}

export type RemoteGuard = {
	options: Options,
	limiters: { [string]: RateLimiter.RateLimiter },
	violations: { [number]: { count: number, rateCount: number, windowStart: number } },
	abuseThreshold: number,
	abuseWindow: number,
	rateAbuseThreshold: number,
}

local RemoteGuard = {}

function RemoteGuard.new(options: Options): RemoteGuard
	return {
		options = options,
		limiters = {},
		violations = {},
		abuseThreshold = options.abuseThreshold or 60,
		abuseWindow = options.abuseWindow or 60,
		rateAbuseThreshold = options.rateAbuseThreshold or options.abuseThreshold or 60,
	}
end

function RemoteGuard.report(self: RemoteGuard, player: any, remote: string, kind: Violation)
	local now = self.options.now()
	local record = self.violations[player.UserId]
	if record == nil or now - record.windowStart > self.abuseWindow then
		record = { count = 0, rateCount = 0, windowStart = now }
		self.violations[player.UserId] = record
	end
	if self.options.onViolation then
		self.options.onViolation(player, remote, kind)
	end
	local reached = false
	if kind == "rate" then
		record.rateCount += 1
		reached = record.rateCount == self.rateAbuseThreshold
	else
		record.count += 1
		reached = record.count == self.abuseThreshold
	end
	if reached and self.options.onAbuse then
		self.options.onAbuse(player, if kind == "rate" then record.rateCount else record.count)
	end
end

function RemoteGuard.wrap(
	self: RemoteGuard,
	remote: string,
	rule: Rule,
	handler: (any, ...any) -> ()
): (any, ...any) -> boolean
	local limiter = RateLimiter.new(rule.capacity, rule.refill, self.options.now)
	self.limiters[remote] = limiter
	return function(player, ...)
		if not RateLimiter.allow(limiter, player.UserId) then
			RemoteGuard.report(self, player, remote, "rate")
			return false
		end
		local ok, args = Validate.args(rule.args, ...)
		if not ok or args == nil then
			RemoteGuard.report(self, player, remote, "invalid")
			return false
		end
		local handled, err = pcall(handler :: any, player, table.unpack(args, 1, #rule.args))
		if not handled then
			RemoteGuard.report(self, player, remote, "error")
			warn(("[RemoteGuard] %s handler error: %s"):format(remote, tostring(err)))
			return false
		end
		return true
	end
end

function RemoteGuard.forget(self: RemoteGuard, player: any)
	self.violations[player.UserId] = nil
	for _, limiter in self.limiters do
		RateLimiter.reset(limiter, player.UserId)
	end
end

function RemoteGuard.violationCount(self: RemoteGuard, player: any): number
	local record = self.violations[player.UserId]
	return if record then record.count + record.rateCount else 0
end

return RemoteGuard
