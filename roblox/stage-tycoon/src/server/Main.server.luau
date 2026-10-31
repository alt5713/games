--!strict
--[[
	서버 진입점. 서비스는 init(의존성 준비) → start(이벤트 연결) 순서로 띄운다.
]]

local Services = script.Parent.Services

local order: { any } = {
	require(Services.NetService),
	require(Services.PlayerDataService),
	require(Services.PlotService),
	require(Services.TycoonService),
	require(Services.MonetizationService),
	require(Services.TraineeService),
	require(Services.ShowService),
	require(Services.RewardService),
	require(Services.SocialService),
	require(Services.EngagementService),
	require(Services.QuestService),
	require(Services.WorldService),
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
