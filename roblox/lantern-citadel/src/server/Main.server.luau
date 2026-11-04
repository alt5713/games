--!strict
--[[
	서버 진입점. 서비스는 init(준비) → start(이벤트 연결) 순서로 띄우고,
	전투·적·보스·등불은 Heartbeat 한 곳에서 같은 시계(Clock)로 step 한다.
	StarRoad 게임개발센터 · 등불 성채(가칭)
]]

local RunService = game:GetService("RunService")

local Clock = require(script.Parent.Clock)
local Services = script.Parent.Services

local NetService = require(Services.NetService)
local WorldService = require(Services.WorldService)
local DataService = require(Services.DataService)
local MonetizationService = require(Services.MonetizationService)
local CombatService = require(Services.CombatService)
local EnemyService = require(Services.EnemyService)
local PartyService = require(Services.PartyService)
local BossService = require(Services.BossService)
local LanternService = require(Services.LanternService)
local DuelService = require(Services.DuelService)
local AvatarService = require(Services.AvatarService)
local LeaderboardService = require(Services.LeaderboardService)
local RetentionService = require(Services.RetentionService)
local TelemetryService = require(Services.TelemetryService)
local StateService = require(Services.StateService)

local order: { any } = {
	NetService,
	WorldService,
	DataService,
	MonetizationService,
	CombatService,
	EnemyService,
	PartyService,
	BossService,
	LanternService,
	DuelService,
	AvatarService,
	LeaderboardService,
	RetentionService,
	TelemetryService,
	StateService,
}

for _, service in order do
	if service.init then
		service.init()
	end
end
-- 벽 가림 검사는 성채 지형만 본다(몹·보스·예고 표시는 CanQuery 꺼짐).
CombatService.setOccluders({ workspace:WaitForChild(WorldService.ROOT_NAME) })
for _, service in order do
	if service.start then
		service.start()
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local now = Clock.now()
	CombatService.step(now, dt)
	EnemyService.step(now, dt)
	BossService.step(now, dt)
	LanternService.step(now, dt)
	DuelService.step(now, dt)
end)
