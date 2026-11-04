--!strict
--[[
	일일 타임어택 기록 리더보드(OrderedDataStore 래퍼, 주입식). 값은 0.1초 단위 정수, 작을수록 좋다.
	UpdateAsync 로 "더 좋은 기록일 때만" 덮어쓴다(느린 기록이 빠른 기록을 지우지 않게).
]]

export type OrderedStoreLike = {
	UpdateAsync: (self: any, key: string, transform: (any) -> any) -> any,
	GetSortedAsync: (self: any, ascending: boolean, pageSize: number) -> any,
}

export type Entry = { userId: number, value: number, rank: number }

export type Leaderboard = {
	store: OrderedStoreLike,
	best: { [number]: number },
}

local Leaderboard = {}

function Leaderboard.new(store: OrderedStoreLike): Leaderboard
	return { store = store, best = {} }
end

-- 반환: 기록 시도 여부, 성공 여부
function Leaderboard.submit(self: Leaderboard, userId: number, value: number): (boolean, boolean)
	value = math.floor(value)
	if value <= 0 then
		return false, true
	end
	local known = self.best[userId]
	if known ~= nil and known <= value then
		return false, true
	end
	local ok = pcall(function()
		self.store:UpdateAsync(tostring(userId), function(old)
			if type(old) == "number" and old > 0 and old <= value then
				return nil
			end
			return value
		end)
	end)
	if ok then
		self.best[userId] = value
	end
	return true, ok
end

function Leaderboard.top(self: Leaderboard, count: number): { Entry }?
	local ok, pages = pcall(function()
		return self.store:GetSortedAsync(true, count)
	end)
	if not ok or pages == nil then
		return nil
	end
	local entries = {}
	for index, item in pages:GetCurrentPage() do
		local userId = tonumber(item.key)
		if userId and type(item.value) == "number" and item.value > 0 then
			table.insert(entries, { userId = userId, value = item.value, rank = index })
		end
	end
	return entries
end

return Leaderboard
