--!strict
-- 서버·클라이언트 공통 시계: workspace:GetServerTimeNow() (Roblox 가 클라이언트와 동기화).
-- 엔진 밖(Lune 테스트)에서는 os.clock 으로 대체한다.

local ServerTime = {}

function ServerTime.now(): number
	local ok, t = pcall(function()
		return (workspace :: any):GetServerTimeNow()
	end)
	if ok and type(t) == "number" then
		return t
	end
	return os.clock()
end

return ServerTime
