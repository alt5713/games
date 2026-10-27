--!strict
--[[
	누적 획득 크레딧 리더보드 (OrderedDataStore 래퍼, 주입식).
	OrderedDataStore 는 정수만 저장하므로 큰 수를 log10 × SCALE 정수로 인코딩한다(순서 보존).
	구매로 받은 크레딧은 totalEarned 에 들어가지 않으므로 순위에 영향이 없다(Wallet.grant).
]]

export type OrderedStoreLike = {
	SetAsync: (self: any, key: string, value: number) -> any,
	GetSortedAsync: (self: any, ascending: boolean, pageSize: number) -> any,
}

export type Entry = { userId: number, value: number, rank: number }

export type Leaderboard = {
	store: OrderedStoreLike,
	lastSubmitted: { [number]: number },
}

local Leaderboard = {}

Leaderboard.SCALE = 1e9

function Leaderboard.encode(value: number): number
	if value ~= value or value < 1 then
		return 0
	end
	-- +1: 1 도 0(=기록 없음)과 구분되게
	return math.floor(math.log10(math.min(value, 1e308)) * Leaderboard.SCALE) + 1
end

function Leaderboard.decode(encoded: number): number
	if encoded <= 0 then
		return 0
	end
	return 10 ^ ((encoded - 1) / Leaderboard.SCALE)
end

function Leaderboard.new(store: OrderedStoreLike): Leaderboard
	return { store = store, lastSubmitted = {} }
end

-- 값이 바뀌었을 때만 기록한다. 반환: 기록 시도 여부, 성공 여부
function Leaderboard.submit(self: Leaderboard, userId: number, value: number): (boolean, boolean)
	local encoded = Leaderboard.encode(value)
	if encoded <= 0 or self.lastSubmitted[userId] == encoded then
		return false, true
	end
	local ok = pcall(function()
		self.store:SetAsync(tostring(userId), encoded)
	end)
	if ok then
		self.lastSubmitted[userId] = encoded
	end
	return true, ok
end

function Leaderboard.top(self: Leaderboard, count: number): { Entry }?
	local ok, pages = pcall(function()
		return self.store:GetSortedAsync(false, count)
	end)
	if not ok or pages == nil then
		return nil
	end
	local entries = {}
	for index, item in pages:GetCurrentPage() do
		local userId = tonumber(item.key)
		if userId then
			table.insert(
				entries,
				{ userId = userId, value = math.floor(Leaderboard.decode(item.value) + 0.5), rank = index }
			)
		end
	end
	return entries
end

function Leaderboard.forget(self: Leaderboard, userId: number)
	self.lastSubmitted[userId] = nil
end

return Leaderboard
