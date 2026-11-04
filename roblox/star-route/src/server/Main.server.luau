--!strict
--[[
	서버 진입점. 서비스는 init(준비) → start(이벤트 연결) 순서로 띄운다.
	StarRoad 게임개발센터 · 별광맥 항로(가칭)
	Net·Data·Monetization·Friend·Leaderboard·Metrics·Invite 서비스, Progress 와 Bus 는 공통 엔진 폴더(roblox/space-collector)의
	파일을 Rojo 경로로 그대로 재사용한다(default.project.json 참고).
]]

local Services = script.Parent.Services

local order: { any } = {
	require(Services.NetService),
	require(Services.WorldService),
	require(Services.DataService),
	require(Services.MetricsService),
	require(Services.MonetizationService),
	require(Services.FriendService),
	require(Services.MarketService),
	require(Services.ShipService),
	require(Services.StateService),
	require(Services.MiningService),
	require(Services.RaidService),
	require(Services.GameService),
	require(Services.InviteService),
	require(Services.LeaderboardService),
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
