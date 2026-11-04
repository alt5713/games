--[[
	예시 데이터: 이 목이 다루는 값은 모두 테스트용 예시 데이터다.
	DataStore / OrderedDataStore 목. Roblox 처럼 값을 복사해 저장하고,
	failNext 로 다음 N 번의 호출을 실패시켜 재시도 경로를 테스트한다.
]]

local MockDataStore = {}
MockDataStore.__index = MockDataStore

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

function MockDataStore.new()
	return setmetatable({
		data = {},
		calls = 0,
		failures = 0,
	}, MockDataStore)
end

function MockDataStore:failNext(count)
	self.failures = count
end

function MockDataStore:_maybeFail()
	self.calls += 1
	if self.failures > 0 then
		self.failures -= 1
		error("MockDataStore: simulated failure")
	end
end

function MockDataStore:GetAsync(key)
	self:_maybeFail()
	return deepCopy(self.data[key])
end

function MockDataStore:SetAsync(key, value)
	self:_maybeFail()
	self.data[key] = deepCopy(value)
end

-- beforeTransform(key) 를 지정하면 transform 직전에 호출된다(동시 요청 끼워 넣기용).
function MockDataStore:UpdateAsync(key, transform)
	self:_maybeFail()
	local hook = self.beforeTransform
	if hook then
		self.beforeTransform = nil
		hook(key)
	end
	local result = transform(deepCopy(self.data[key]))
	if result == nil then
		return nil
	end
	self.data[key] = deepCopy(result)
	return deepCopy(result)
end

function MockDataStore:RemoveAsync(key)
	self:_maybeFail()
	local old = self.data[key]
	self.data[key] = nil
	return old
end

-- OrderedDataStore: 정수 값만 허용, GetSortedAsync 는 페이지 객체를 돌려준다.
function MockDataStore:GetSortedAsync(ascending, pageSize)
	self:_maybeFail()
	local entries = {}
	for key, value in self.data do
		assert(type(value) == "number" and value % 1 == 0, "OrderedDataStore values must be integers")
		table.insert(entries, { key = key, value = value })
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

return MockDataStore
