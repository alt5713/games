--!strict
-- 메모리 DataStore (Studio 전용 대체). Studio 에서 API Services 접근이 꺼져 있거나
-- 미게시 Place 라 DataStore 를 쓸 수 없을 때, 플레이어를 킥하지 않고 저장 없이 테스트할 수 있게 한다.

local MemoryDataStore = {}

function MemoryDataStore.new()
	local stores: { [string]: any } = {}
	local svc = {}
	function svc.GetDataStore(_self, name: string)
		if stores[name] then
			return stores[name]
		end
		local data: { [string]: any } = {}
		local store = {}
		function store.GetAsync(_s, key: string)
			return data[key]
		end
		function store.SetAsync(_s, key: string, value: any)
			data[key] = value
		end
		function store.UpdateAsync(_s, key: string, fn: (any, any) -> any)
			local new = fn(data[key], nil)
			if new ~= nil then
				data[key] = new
			end
			return new
		end
		stores[name] = store
		return store
	end
	return svc
end

-- 실제 DataStore 를 쓸 수 있으면 그것을, Studio 에서 못 쓰면 메모리 대체를 반환
function MemoryDataStore.resolve(dataStoreService: any, isStudio: boolean): (any, boolean)
	local ok = pcall(function()
		dataStoreService:GetDataStore("NBT_Probe"):GetAsync("probe")
	end)
	if ok or not isStudio then
		return dataStoreService, false
	end
	warn(
		"[NeonBeatTD] DataStore 를 쓸 수 없어 메모리 저장소로 대체합니다 (Studio 전용, 저장되지 않음)."
	)
	return MemoryDataStore.new(), true
end

return MemoryDataStore
