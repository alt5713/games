--!strict
--[[
	건설 카탈로그 (모든 수치는 예시 데이터 — 밸런싱 전 초안).

	kind
	  stage    : 무대 단계. buildSeconds 동안 건설되며, 다음 단계 아이템의 선행 조건이 된다.
	  dropper  : 일정 주기(interval 초)마다 value 만큼의 팬 티켓을 떨어뜨린다.
	  conveyor : 레일 위 티켓 가치에 multiplier 를 곱한다.
	  upgrade  : 수집기(콜렉터) 배수. conveyor 와 같은 방식으로 곱해진다.

	nameKey 는 Locale/Strings 의 키다. position 은 플롯 중심 기준 스터드 좌표(x, z).
]]

export type Kind = "stage" | "dropper" | "conveyor" | "upgrade"

export type Building = {
	id: string,
	kind: Kind,
	tier: number,
	cost: number,
	requires: string?,
	buildSeconds: number?,
	value: number?,
	interval: number?,
	multiplier: number?,
	nameKey: string,
	position: { x: number, z: number },
	order: number,
}

local Buildings = {}

-- stylua: ignore
local raw: { any } = {
	-- Tier 1 · 연습실
	{ id = "stage_practice", kind = "stage", tier = 1, cost = 0, buildSeconds = 0, nameKey = "b.stage_practice", position = { x = 0, z = -40 } },
	{ id = "dropper_mic", kind = "dropper", tier = 1, cost = 0, requires = "stage_practice", value = 1, interval = 2, nameKey = "b.dropper_mic", position = { x = -40, z = -10 } },
	{ id = "conveyor_basic", kind = "conveyor", tier = 1, cost = 25, requires = "dropper_mic", multiplier = 1.25, nameKey = "b.conveyor_basic", position = { x = -20, z = -10 } },
	{ id = "dropper_speaker", kind = "dropper", tier = 1, cost = 75, requires = "conveyor_basic", value = 3, interval = 2, nameKey = "b.dropper_speaker", position = { x = -40, z = 0 } },
	{ id = "upgrade_mirror", kind = "upgrade", tier = 1, cost = 200, requires = "dropper_speaker", multiplier = 1.5, nameKey = "b.upgrade_mirror", position = { x = 0, z = 10 } },
	{ id = "dropper_dance", kind = "dropper", tier = 1, cost = 450, requires = "upgrade_mirror", value = 8, interval = 2, nameKey = "b.dropper_dance", position = { x = -40, z = 10 } },
	-- Tier 2 · 소극장
	{ id = "stage_small_theater", kind = "stage", tier = 2, cost = 1200, buildSeconds = 20, requires = "dropper_dance", nameKey = "b.stage_small_theater", position = { x = 0, z = -40 } },
	{ id = "dropper_lightstick", kind = "dropper", tier = 2, cost = 1500, requires = "stage_small_theater", value = 25, interval = 2, nameKey = "b.dropper_lightstick", position = { x = 40, z = -10 } },
	{ id = "conveyor_led", kind = "conveyor", tier = 2, cost = 3500, requires = "dropper_lightstick", multiplier = 1.5, nameKey = "b.conveyor_led", position = { x = 20, z = -10 } },
	{ id = "dropper_ticket", kind = "dropper", tier = 2, cost = 7000, requires = "conveyor_led", value = 70, interval = 2, nameKey = "b.dropper_ticket", position = { x = 40, z = 0 } },
	{ id = "upgrade_sound", kind = "upgrade", tier = 2, cost = 18000, requires = "dropper_ticket", multiplier = 1.75, nameKey = "b.upgrade_sound", position = { x = 0, z = 20 } },
	{ id = "dropper_banner", kind = "dropper", tier = 2, cost = 32000, requires = "upgrade_sound", value = 150, interval = 2, nameKey = "b.dropper_banner", position = { x = -40, z = -20 } },
	-- Tier 3 · 콘서트홀 (품질 Phase 4: 10~25분 구매 간격 90초 이내, 첫 리버스 20~30분이 되도록 12단계로 촘촘히)
	{ id = "stage_concert_hall", kind = "stage", tier = 3, cost = 50000, buildSeconds = 30, requires = "dropper_banner", nameKey = "b.stage_concert_hall", position = { x = 0, z = -40 } },
	{ id = "dropper_photo", kind = "dropper", tier = 3, cost = 84000, requires = "stage_concert_hall", value = 77, interval = 2, nameKey = "b.dropper_photo", position = { x = 40, z = -20 } },
	{ id = "upgrade_laser", kind = "upgrade", tier = 3, cost = 100000, requires = "dropper_photo", multiplier = 1.3, nameKey = "b.upgrade_laser", position = { x = 20, z = 0 } },
	{ id = "dropper_fanclub", kind = "dropper", tier = 3, cost = 140000, requires = "upgrade_laser", value = 100, interval = 2, nameKey = "b.dropper_fanclub", position = { x = 40, z = 10 } },
	{ id = "conveyor_moving", kind = "conveyor", tier = 3, cost = 180000, requires = "dropper_fanclub", multiplier = 1.3, nameKey = "b.conveyor_moving", position = { x = 20, z = 10 } },
	{ id = "dropper_radio", kind = "dropper", tier = 3, cost = 240000, requires = "conveyor_moving", value = 130, interval = 2, nameKey = "b.dropper_radio", position = { x = -20, z = 10 } },
	{ id = "dropper_cafe", kind = "dropper", tier = 3, cost = 310000, requires = "dropper_radio", value = 170, interval = 2, nameKey = "b.dropper_cafe", position = { x = -20, z = 0 } },
	{ id = "dropper_broadcast", kind = "dropper", tier = 3, cost = 410000, requires = "dropper_cafe", value = 220, interval = 2, nameKey = "b.dropper_broadcast", position = { x = -40, z = 20 } },
	{ id = "upgrade_spotlight", kind = "upgrade", tier = 3, cost = 480000, requires = "dropper_broadcast", multiplier = 1.3, nameKey = "b.upgrade_spotlight", position = { x = 40, z = -30 } },
	{ id = "upgrade_hologram", kind = "upgrade", tier = 3, cost = 620000, requires = "upgrade_spotlight", multiplier = 1.3, nameKey = "b.upgrade_hologram", position = { x = -15, z = 30 } },
	{ id = "dropper_stream", kind = "dropper", tier = 3, cost = 800000, requires = "upgrade_hologram", value = 290, interval = 2, nameKey = "b.dropper_stream", position = { x = 45, z = 40 } },
	{ id = "dropper_fanmail", kind = "dropper", tier = 3, cost = 1200000, requires = "dropper_stream", value = 370, interval = 2, nameKey = "b.dropper_fanmail", position = { x = -20, z = 20 } },
	-- Tier 4 · 아레나
	{ id = "stage_arena", kind = "stage", tier = 4, cost = 15000000, buildSeconds = 300, requires = "dropper_fanmail", nameKey = "b.stage_arena", position = { x = 0, z = -40 } },
	{ id = "dropper_goods", kind = "dropper", tier = 4, cost = 40000000, requires = "stage_arena", value = 30000, interval = 2, nameKey = "b.dropper_goods", position = { x = 40, z = 20 } },
	{ id = "conveyor_skyway", kind = "conveyor", tier = 4, cost = 100000000, requires = "dropper_goods", multiplier = 2, nameKey = "b.conveyor_skyway", position = { x = 20, z = 20 } },
	{ id = "dropper_worldtour", kind = "dropper", tier = 4, cost = 300000000, requires = "conveyor_skyway", value = 150000, interval = 2, nameKey = "b.dropper_worldtour", position = { x = -40, z = 30 } },
	{ id = "upgrade_fireworks", kind = "upgrade", tier = 4, cost = 800000000, requires = "dropper_worldtour", multiplier = 2.5, nameKey = "b.upgrade_fireworks", position = { x = 15, z = 30 } },
	-- Tier 5 · 돔 공연장
	{ id = "stage_dome", kind = "stage", tier = 5, cost = 2500000000, buildSeconds = 600, requires = "upgrade_fireworks", nameKey = "b.stage_dome", position = { x = 0, z = -40 } },
	{ id = "dropper_dome_screen", kind = "dropper", tier = 5, cost = 6000000000, requires = "stage_dome", value = 2000000, interval = 2, nameKey = "b.dropper_dome_screen", position = { x = 40, z = 30 } },
	{ id = "upgrade_encore", kind = "upgrade", tier = 5, cost = 20000000000, requires = "dropper_dome_screen", multiplier = 3, nameKey = "b.upgrade_encore", position = { x = 0, z = 40 } },
}
local list: { Building } = raw

local byId: { [string]: Building } = {}
for index, building in list do
	building.order = index
	assert(byId[building.id] == nil, "duplicate building id " .. building.id)
	byId[building.id] = building
end

Buildings.list = list
Buildings.byId = byId

function Buildings.get(id: string): Building?
	return byId[id]
end

-- 시작 시 무료로 지급되는 아이템
Buildings.STARTER = { "stage_practice", "dropper_mic" }

return table.freeze(Buildings)
