--!strict
--[[
	서버 진입점. 서비스는 init(준비) → start(이벤트 연결) 순서로 띄운다.
	StarRoad 게임개발센터 · 쌓아쌓아 공방(가칭)
]]

local Services = script.Parent.Services

local order: { any } = {
	require(Services.NetService),
	require(Services.WorldService),
	require(Services.DataService),
	require(Services.MonetizationService),
	require(Services.PuzzleService),
	require(Services.RetentionService),
	require(Services.SandboxService),
	require(Services.VersusService),
	require(Services.LeaderboardService),
	require(Services.StateService),
}

for _, service in order do
	if (service :: any).init then
		(service :: any).init()
	end
end
for _, service in order do
	if (service :: any).start then
		(service :: any).start()
	end
end
