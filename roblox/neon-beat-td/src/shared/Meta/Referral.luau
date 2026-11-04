--!strict
-- 친구 초대 보너스 (외형만). Roblox 초대(SocialService)로 들어온 신규 유저는 JoinData.ReferredByPlayerId 를 가진다.
-- - 초대받은 신규 유저: 환영 외형 1개
-- - 초대한 유저: 초대 인원 1/3/5명 달성 시 외형 (전투력·재화 보상 없음 → 초대 스팸 유인 최소화)
-- - 중복 방지: 초대받은 유저는 한 번만 인정(referredBy), 초대한 유저는 같은 친구를 한 번만 셈(credited)

local Cosmetics = require(script.Parent.Cosmetics)

local Referral = {}

Referral.WELCOME_COSMETIC = "glow_gold"
Referral.TIERS = {
	{ count = 1, cosmetic = "glow_gold" },
	{ count = 3, cosmetic = "trail_prism" },
	{ count = 5, cosmetic = "tag_star" },
}
Referral.MAX_TRACKED = 50
Referral.NEW_USER_WINDOW = 24 * 3600 -- 처음 접속 후 이 시간 안에 들어온 초대만 신규로 인정

function Referral.defaultState(): { referredBy: number, count: number, credited: { number } }
	return { referredBy = 0, count = 0, credited = {} }
end

-- 이 유저를 "초대받아 온 신규 유저"로 인정할 수 있는지
function Referral.canBeReferred(data: any, selfId: number, referrerId: any, now: number): boolean
	if type(referrerId) ~= "number" or referrerId ~= math.floor(referrerId) or referrerId <= 0 then
		return false
	end
	if referrerId == selfId or data.invites.referredBy ~= 0 then
		return false
	end
	if data.stats.matches > 0 then
		return false -- 이미 플레이해 본 유저는 신규 유입이 아님
	end
	return now - (data.createdAt or now) <= Referral.NEW_USER_WINDOW
end

-- 초대받은 유저 처리. 반환: 새로 얻은 외형 id 목록
function Referral.markReferred(data: any, referrerId: number): { string }
	data.invites.referredBy = referrerId
	local got = {}
	if Cosmetics.grant(data, Referral.WELCOME_COSMETIC) then
		table.insert(got, Referral.WELCOME_COSMETIC)
	end
	return got
end

-- 초대한 유저 쪽 집계 (같은 친구 중복 무시). 반환: 새로 얻은 외형 id 목록
function Referral.credit(data: any, refereeId: number): { string }
	local inv = data.invites
	if table.find(inv.credited, refereeId) then
		return {}
	end
	table.insert(inv.credited, refereeId)
	while #inv.credited > Referral.MAX_TRACKED do
		table.remove(inv.credited, 1)
	end
	inv.count += 1
	local got = {}
	for _, tier in Referral.TIERS do
		if inv.count >= tier.count and Cosmetics.grant(data, tier.cosmetic) then
			table.insert(got, tier.cosmetic)
		end
	end
	return got
end

return Referral
