--[[
	저장(DataStore). 최고 체크포인트·이어 할 체크포인트·최고 기록·구역 최고 기록·소리 설정·클리어 횟수.

	안전 규칙
	  - 모든 DataStore 호출은 pcall 로 감싼다. 실패해도 게임은 멈추지 않는다(저장만 안 됨).
	  - 재시도는 최대 maxRetries 번(기다림 1·2·4초 …). 넘으면 포기하고 false.
	  - Studio 에서 API 접근이 꺼져 있거나 DataStore 를 못 쓰면 disabled 가 되어 더 부르지 않는다.
	  - 저장은 UpdateAsync 로 저장된 값과 합친다(최고 기록은 더 좋은 쪽, 진행은 더 먼 쪽).
	DataStoreService·기다리기 함수를 밖에서 넣을 수 있어서 Lune 테스트에서 가짜 서비스로 검사한다.
]]

local Records = require(
	if script and game
		then game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Records")
		else "../shared/Records"
)

local SaveStore = {}
SaveStore.__index = SaveStore

SaveStore.STORE_NAME = "StarRunSave_v1"
SaveStore.MAX_RETRIES = 3

-- 다시 해도 소용없는 오류(Studio API 꺼짐, 권한 없음 등)
local function fatal(err: any): boolean
	local text = string.lower(tostring(err))
	return string.find(text, "studio", 1, true) ~= nil
		or string.find(text, "api access", 1, true) ~= nil
		or string.find(text, "403", 1, true) ~= nil
		or string.find(text, "not allowed", 1, true) ~= nil
		or string.find(text, "cannot write to datastore from studio", 1, true) ~= nil
end

--[[
	opts = { service = DataStoreService?, name?, wait = function(seconds)?, maxRetries?, log = function(msg)? }
]]
function SaveStore.new(opts)
	opts = opts or {}
	local self = setmetatable({}, SaveStore)
	self.wait = opts.wait or function() end
	self.maxRetries = opts.maxRetries or SaveStore.MAX_RETRIES
	self.log = opts.log or function() end
	self.disabled = false
	self.reason = nil
	self.calls = 0
	local service = opts.service
	if service == nil then
		self.disabled = true
		self.reason = "DataStoreService 없음"
		return self
	end
	local ok, store = pcall(function()
		return service:GetDataStore(opts.name or SaveStore.STORE_NAME)
	end)
	if not ok or store == nil then
		self.disabled = true
		self.reason = "GetDataStore 실패: " .. tostring(store)
		self.log("[별길 달리기] 저장 꺼짐 — " .. self.reason)
		return self
	end
	self.store = store
	return self
end

-- fn 을 pcall 로 부르고 실패하면 기다렸다 다시(최대 maxRetries 번). 반환: 성공?, 값
function SaveStore:_try(label: string, fn)
	if self.disabled then
		return false, nil
	end
	local delay = 1
	for attempt = 1, self.maxRetries + 1 do
		self.calls += 1
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if fatal(result) then
			self.disabled = true
			self.reason = tostring(result)
			self.log("[별길 달리기] 저장 꺼짐(" .. label .. ") — " .. self.reason)
			return false, nil
		end
		self.log(string.format("[별길 달리기] %s 실패 %d/%d — %s", label, attempt, self.maxRetries + 1, tostring(result)))
		if attempt <= self.maxRetries then
			self.wait(delay)
			delay *= 2
		end
	end
	return false, nil
end

local function key(userId: number): string
	return "player_" .. tostring(userId)
end

-- 반환: 정리된 데이터, 성공?(실패해도 기본값 데이터를 준다)
function SaveStore:load(userId: number)
	local ok, raw = self:_try("불러오기", function()
		return self.store:GetAsync(key(userId))
	end)
	return Records.sanitize(if ok then raw else nil), ok
end

--[[
	data 를 저장한다(저장된 값과 합침). keepFurther = true 면 이어 할 체크포인트도 더 먼 쪽을 남긴다
	(불러오기에 실패한 채 저장할 때 진행이 지워지지 않게).
]]
function SaveStore:save(userId: number, data, keepFurther: boolean?): boolean
	local current = Records.sanitize(data)
	local ok = self:_try("저장", function()
		return self.store:UpdateAsync(key(userId), function(old)
			local merged = Records.merge(old, current)
			if keepFurther and type(old) == "table" then
				merged.checkpoint = math.max(merged.checkpoint, Records.sanitize(old).checkpoint)
			end
			return merged
		end)
	end)
	return ok
end

return SaveStore
