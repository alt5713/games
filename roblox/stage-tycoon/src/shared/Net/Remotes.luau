--!strict
--[[
	RemoteEvent 이름 목록. 서버가 ReplicatedStorage.Remotes 아래에 만들고 클라이언트는 기다려 쓴다.
	ToServer: 클라이언트 → 서버 요청(모두 서버에서 검증·레이트 리밋)
	ToClient: 서버 → 클라이언트 알림
]]

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

Remotes.ToServer = table.freeze({
	Purchase = "Purchase",
	Collect = "Collect",
	Rebirth = "Rebirth",
	DrawTrainee = "DrawTrainee",
	SetLineup = "SetLineup",
	PerformShow = "PerformShow",
	ClaimDaily = "ClaimDaily",
	RequestSync = "RequestSync",
})

Remotes.ToClient = table.freeze({
	StateSync = "StateSync",
	Notify = "Notify",
	DrawResult = "DrawResult",
	ShowResult = "ShowResult",
})

return table.freeze(Remotes)
