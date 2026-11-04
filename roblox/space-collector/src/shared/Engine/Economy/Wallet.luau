--!strict
--[[
	크레딧 지갑. 프로필의 credits / totalEarned 를 바꾸는 유일한 길이다.
	모든 금액은 0 이상의 정수여야 하며 NaN·무한대·음수는 거부한다(복제·마이너스 버그 방지).
	totalEarned 는 리더보드용 누적 획득량으로 쓰는 돈에 줄지 않는다.
]]

export type WalletHolder = {
	credits: number,
	totalEarned: number,
}

local Wallet = {}

Wallet.MAX_CREDITS = 1e15

function Wallet.isValidAmount(amount: any): boolean
	return type(amount) == "number"
		and amount == amount
		and amount >= 0
		and amount <= Wallet.MAX_CREDITS
		and amount % 1 == 0
end

-- 반환: 실제로 더해진 양(상한에 걸리면 줄어든다)
function Wallet.earn(holder: WalletHolder, amount: number): number
	if not Wallet.isValidAmount(amount) then
		return 0
	end
	local room = Wallet.MAX_CREDITS - holder.credits
	local added = math.min(amount, math.max(0, room))
	holder.credits += added
	holder.totalEarned = math.min(Wallet.MAX_CREDITS, holder.totalEarned + added)
	return added
end

-- 구매·선물로 받은 크레딧: 쓸 수는 있지만 누적 획득(리더보드)에는 넣지 않는다(돈으로 순위를 사지 못하게).
function Wallet.grant(holder: WalletHolder, amount: number): number
	if not Wallet.isValidAmount(amount) then
		return 0
	end
	local added = math.min(amount, math.max(0, Wallet.MAX_CREDITS - holder.credits))
	holder.credits += added
	return added
end

function Wallet.canAfford(holder: WalletHolder, amount: number): boolean
	return Wallet.isValidAmount(amount) and holder.credits >= amount
end

function Wallet.spend(holder: WalletHolder, amount: number): boolean
	if not Wallet.canAfford(holder, amount) then
		return false
	end
	holder.credits -= amount
	return true
end

return Wallet
