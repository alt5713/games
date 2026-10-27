--!strict
-- TeleportService 스텁.
-- MVP 에서는 실제 텔레포트를 하지 않고, 같은 서버에서 매치를 시작하는 콜백(onLocal)을 호출한다.
-- 실제 운영 시: 로비 Place → ReserveServer(MATCH_PLACE_ID) → TeleportAsync(파티, TeleportOptions{ReservedServerAccessCode, TeleportData})
-- 매치 서버는 TeleportData 를 신뢰하지 말고 PartyQueue.parseTeleportData 로 재검증한다.

local PartyQueue = require(game:GetService("ReplicatedStorage").Shared.Lobby.PartyQueue)
local PlaceConfig = require(game:GetService("ReplicatedStorage").Shared.Places.PlaceConfig)

local TeleportStub = {}

TeleportStub.ENABLE_REAL_TELEPORT = false -- 출시 전 제환 확인 후 true (Open questions 참고)

export type LaunchLog = {
	padId: string,
	mapId: string,
	modeId: string,
	userIds: { number },
	data: { [string]: any },
}
TeleportStub.history = {} :: { LaunchLog }

function TeleportStub.launch(
	players: { Player },
	launch: PartyQueue.Launch,
	onLocal: (
		players: { Player },
		data: { mapId: string, modeId: string, party: { number } }
	) -> ()
)
	local data = PartyQueue.buildTeleportData(launch)
	table.insert(TeleportStub.history, {
		padId = launch.padId,
		mapId = launch.mapId,
		modeId = launch.modeId,
		userIds = table.clone(launch.userIds),
		data = data,
	})
	if TeleportStub.ENABLE_REAL_TELEPORT and PlaceConfig.canTeleport() then
		-- 스텁: 실제 텔레포트 경로는 출시 단계에서 구현/검증한다. (배포·출시는 이 브랜치 범위 밖)
		warn(
			"[TeleportStub] 실제 텔레포트는 아직 구현되지 않았습니다. 로컬 매치로 대체합니다."
		)
	end
	print(
		string.format(
			"[TeleportStub] %s → %s/%s (%d명)",
			launch.padId,
			launch.mapId,
			launch.modeId,
			#players
		)
	)
	onLocal(players, PartyQueue.parseTeleportData(data))
end

return TeleportStub
