--!strict
--[[
	수집 노트(도감). 아이템 id 별 누적 수집 수. 처음 수집하면 "새 발견".
]]

local Discovery = {}

-- 반환: 처음 발견인지
function Discovery.record(book: { [string]: number }, itemId: string, count: number?): boolean
	local before = book[itemId] or 0
	book[itemId] = before + (count or 1)
	return before == 0
end

function Discovery.progress(book: { [string]: number }, catalog: { [string]: any }): (number, number)
	local found, total = 0, 0
	for itemId in catalog do
		total += 1
		if (book[itemId] or 0) > 0 then
			found += 1
		end
	end
	return found, total
end

return Discovery
