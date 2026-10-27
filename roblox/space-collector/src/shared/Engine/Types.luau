--!strict
--[[
	우주 수집 공통 엔진의 데이터 타입.
	게임(A 별가루 청소단, C 별광맥 항로)은 이 타입에 맞춘 설정 표를 엔진에 넘긴다.
	엔진 모듈은 Game/ 폴더를 require 하지 않는다(의존 방향: Game → Engine).
]]

export type Shape = "Ball" | "Block" | "Cylinder" | "Wedge"

-- 수집 대상(흡입·채굴로 얻어 화물칸에 싣는 것)
export type ItemDef = {
	id: string,
	nameKey: string,
	zones: { string }, -- 등장 구역 id 목록(빈 목록 = 이벤트 전용)
	tier: number, -- 크기 단계 1..N. 흡입 힘이 tier 이상이어야 빨아들일 수 있다
	weight: number, -- 화물칸 차지량
	value: number, -- 기본 판매가(크레딧)
	spawnWeight: number, -- 구역 안 등장 가중치(0 = 자연 등장 안 함)
	pullTime: number, -- 흡입 완료까지 걸리는 기본 초
	shape: Shape,
	size: number, -- 월드 표시 크기(스터드 단위가 아닌 Roblox 길이 단위)
	color: { number }, -- RGB 0..255
	rare: boolean?,
}

export type ShipDef = {
	id: string,
	nameKey: string,
	tier: number,
	price: number,
	speed: number, -- 최대 이동 속도
	baseRadius: number,
	baseCapacity: number,
	basePower: number,
	upgradeCap: number, -- 이 배에서 효과가 나는 업그레이드 최대 레벨
	requires: { string }, -- 먼저 가지고 있어야 하는 배
	requiresZone: string?, -- 먼저 열어야 하는 구역
	color: { number },
	size: number,
}

export type UpgradeAxisId = "radius" | "capacity" | "power"

export type UpgradeAxis = {
	id: UpgradeAxisId,
	nameKey: string,
	maxLevel: number,
	baseCost: number,
	growth: number, -- 레벨당 비용 배율
	perLevel: number, -- 레벨당 증가량
}

export type ZoneDef = {
	id: string,
	nameKey: string,
	order: number,
	unlockCost: number,
	requiresShipTier: number,
	requiresZone: string?,
	valueMultiplier: number,
	pvp: boolean, -- 엔진 규칙상 현재는 항상 false(PvE 전용). RaidHooks 참고
	maxItems: number,
}

export type ShipStats = {
	radius: number,
	capacity: number,
	power: number,
	speed: number,
	pullSpeed: number, -- 1 = 기본 흡입 속도
	maxTargets: number,
}

-- 패스·부스트·친구 보너스 등을 합친 배율
export type Modifiers = {
	capacityMultiplier: number,
	pullSpeedMultiplier: number,
	sellMultiplier: number,
	autoSell: boolean,
	vip: boolean,
}

export type Cargo = {
	items: { [string]: number },
	used: number,
}

return {}
