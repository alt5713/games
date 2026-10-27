--!strict
-- DataStoreService 모킹: GetAsync/SetAsync/UpdateAsync/RemoveAsync + 실패 주입
local DataStoreService = {}

-- 실제 DataStore 는 값을 직렬화해 저장하므로 서버 메모리와 저장본이 공유되지 않는다 → 깊은 복사
local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end
DataStoreService.deepCopy = deepCopy

function DataStoreService.new()
	local svc = {
		stores = {} :: { [string]: any },
		failNext = 0, -- 다음 N회 호출을 실패시킴
		calls = 0,
	}
	local function maybeFail()
		svc.calls += 1
		if svc.failNext > 0 then
			svc.failNext -= 1
			error("MockDataStore: 502 simulated failure")
		end
	end
	function svc.GetDataStore(self, name: string, scope: string?)
		local key = name .. "/" .. (scope or "global")
		local existing = self.stores[key]
		if existing then
			return existing
		end
		local store = { data = {} :: { [string]: any } }
		function store.GetAsync(s, k: string)
			maybeFail()
			return deepCopy(s.data[k])
		end
		function store.SetAsync(s, k: string, v: any)
			maybeFail()
			s.data[k] = deepCopy(v)
		end
		function store.UpdateAsync(s, k: string, fn: (any, any) -> any)
			maybeFail()
			local new = fn(deepCopy(s.data[k]), nil)
			if new ~= nil then
				s.data[k] = deepCopy(new)
			end
			return deepCopy(new)
		end
		function store.RemoveAsync(s, k: string)
			maybeFail()
			local old = s.data[k]
			s.data[k] = nil
			return old
		end
		self.stores[key] = store
		return store
	end
	return svc
end

return DataStoreService
