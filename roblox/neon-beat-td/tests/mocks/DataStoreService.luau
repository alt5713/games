--!strict
-- DataStoreService 모킹: GetAsync/SetAsync/UpdateAsync/RemoveAsync + 실패 주입
local DataStoreService = {}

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
			local v = s.data[k]
			return if type(v) == "table" then table.clone(v) else v
		end
		function store.SetAsync(s, k: string, v: any)
			maybeFail()
			s.data[k] = v
		end
		function store.UpdateAsync(s, k: string, fn: (any, any) -> any)
			maybeFail()
			local old = s.data[k]
			local new = fn(if type(old) == "table" then table.clone(old) else old, nil)
			if new ~= nil then
				s.data[k] = new
			end
			return new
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
