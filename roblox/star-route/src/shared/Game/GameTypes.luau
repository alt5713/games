--!strict
--[[
	별광맥 항로 전용 타입. 엔진 타입(Engine/Types)의 필드에 C 에서만 쓰는 필드를 더한 것이다.
	엔진 함수(Cargo, ShipStats, Shipyard, ZoneRules …)는 엔진 타입 부분만 보므로 그대로 쓸 수 있다.
]]

local Types = require(script.Parent.Parent.Engine.Types)
local MiningNode = require(script.Parent.Parent.Engine.Extensions.MiningNode)

export type Rarity = "common" | "uncommon" | "rare" | "epic" | "legendary"

-- ore: 채굴로 얻는 광석 / good: 정거장에서 사고파는 교역품 / contract: 운송 계약 전용 화물(판매 불가)
export type ItemKind = "ore" | "good" | "contract"

-- 엔진 Types.ItemDef 의 모든 필드 + C 필드(넓이 하위 타입이라 엔진 함수에 그대로 넘길 수 있다)
export type ItemDef = {
	id: string,
	nameKey: string,
	zones: { string },
	tier: number,
	weight: number,
	value: number,
	spawnWeight: number,
	pullTime: number,
	shape: Types.Shape,
	size: number,
	color: { number },
	rare: boolean?,
	rarity: Rarity,
	kind: ItemKind,
}

export type ShipRole = "balanced" | "mining" | "cargo" | "fast"

-- 엔진 Types.ShipDef 의 모든 필드 + C 필드
export type ShipDef = {
	id: string,
	nameKey: string,
	tier: number,
	price: number,
	speed: number,
	baseRadius: number,
	baseCapacity: number,
	basePower: number,
	upgradeCap: number,
	requires: { string },
	requiresZone: string?,
	color: { number },
	size: number,
	role: ShipRole,
	fuelCapacity: number,
	warpEfficiency: number, -- 클수록 워프 연료를 덜 씀
	warpSpeed: number, -- 클수록 워프 충전이 빠름
}

export type Safety = "green" | "yellow"

-- 엔진 MiningNode.NodeDef 의 모든 필드 + C 필드
export type NodeDef = {
	id: string,
	hardness: number,
	pressureWindow: { number },
	yields: { MiningNode.Yield },
	respawnSeconds: number,
	nameKey: string,
	rarity: Rarity,
	color: { number },
	size: number,
}

return {}
