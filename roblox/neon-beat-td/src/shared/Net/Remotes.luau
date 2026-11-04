--!strict
-- RemoteEvent/RemoteFunction 이름 목록. 서버 RemoteService 가 ReplicatedStorage.Remotes 에 생성한다.

local Remotes = {}

Remotes.FOLDER = "Remotes"

-- 클라이언트 → 서버 (모두 서버에서 타입 검증 + 레이트 리밋)
Remotes.Events = {
	"JoinQueue", -- (padId: string)
	"LeaveQueue", -- ()
	"PlaceUnit", -- (slot: number, x: number, z: number, req: number?) → MatchEvent placeResult
	"BeatTap", -- (beat: number) 박자 입력 → 하이프 게이지
	"EquipCosmetic", -- (cosmeticId: string) 외형 장착
	"InviteFriends", -- () 초대 창을 열었음 (분석용)
	"LoadoutPreset", -- (action: "save"|"load", index: 1..3) 편의 패스
	"UseConfetti", -- () 축하 폭죽 이펙트 1회 사용 (외형 소모품)
	"UpgradeUnit", -- (unitId: number)
	"SellUnit", -- (unitId: number)
	"SetTargeting", -- (unitId: number, mode: string)
	"StartWave", -- () 다음 웨이브 조기 시작(보너스)
	"ToggleSpeed", -- () 2배속 패스 소유자만
	"UseRevive", -- () 부활 토큰 사용
	"Summon", -- (bannerId: string, count: number)
	"EquipUnit", -- (unitUid: string, slot: number)
	"EvolveUnit", -- (unitUid: string)
	"ClaimQuest", -- (questId: string)
	"ClaimDaily", -- ()
	"PromptPurchase", -- (kind: "pass"|"product"|"premium", key: string)
	"SetSetting", -- (key: "lang"|"reducedMotion"|"textScale", value)
	-- 서버 → 클라이언트
	"Snapshot", -- 매치 상태 (buffer)
	"MatchEvent", -- 단발 이벤트 (웨이브 시작/종료, 결과)
	"ProfileUpdate", -- 인벤토리/재화 변경
	"Notify", -- 토스트 메시지 (문자열 키 + 인자)
}

Remotes.Functions = {
	"GetProfile", -- () -> 공개 프로필
	"GetRates", -- (bannerId) -> 확률표
}

return Remotes
