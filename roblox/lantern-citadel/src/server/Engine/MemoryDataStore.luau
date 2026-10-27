--!strict
--[[
	메모리 DataStore 대체품. Studio 에서 "API 서비스 접근"이 꺼져 있거나 아직 게시하지 않은 장소일 때
	플레이 테스트가 멈추지 않도록 쓴다(서버가 꺼지면 데이터가 사라진다 — 경고를 출력함).
	실제 서버에서는 쓰지 않는다.
]]

local MemoryDataStore = {}
MemoryDataStore.__index = MemoryDataStore

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

function MemoryDataStore.new()
	return setmetatable({ data = {} :: { [string]: any } }, MemoryDataStore)
end

function MemoryDataStore:GetAsync(key: string): any
	return deepCopy(self.data[key])
end

function MemoryDataStore:SetAsync(key: string, value: any)
	self.data[key] = deepCopy(value)
end

function MemoryDataStore:UpdateAsync(key: string, transform: (any) -> any): any
	local result = transform(deepCopy(self.data[key]))
	if result == nil then
		return nil
	end
	self.data[key] = deepCopy(result)
	return deepCopy(result)
end

function MemoryDataStore:GetSortedAsync(ascending: boolean, pageSize: number): any
	local entries = {}
	for key, value in self.data do
		if type(value) == "number" then
			table.insert(entries, { key = key, value = value })
		end
	end
	table.sort(entries, function(a, b)
		if ascending then
			return a.value < b.value
		end
		return a.value > b.value
	end)
	local page = {}
	for i = 1, math.min(pageSize, #entries) do
		page[i] = entries[i]
	end
	return {
		IsFinished = true,
		GetCurrentPage = function()
			return page
		end,
	}
end

return MemoryDataStore
