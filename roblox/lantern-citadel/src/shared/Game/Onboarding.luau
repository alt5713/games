--!strict
--[[
	첫 3분 온보딩 안내(품질 Phase 3). 기존 튜토리얼 3단계(Game/Retention, 서버가 진행을 정함) 위에
	"어디로 가야 하는지(화살표)·무엇을 누르면 되는지(버튼 하이라이트)·짧은 한 문장"을 더한다.
	순수 함수라 헤드리스 테스트 가능(tests/onboarding.spec). 클라이언트 Controllers/Guide 가 그린다.

	우선순위(위에서부터 하나만 보여 준다 — 아이가 헷갈리지 않게)
	  0. 보스전·결투 중이면 안내 없음(전투 화면을 가리지 않음)
	  1. 체력이 적고 물약이 있으면 → 물약 버튼 하이라이트
	  2. 튜토리얼 ① 등불로(화살표) ② 공격 버튼 → 구르기 버튼(하이라이트) ③ 가장 가까운 적(화살표)
	  3. 떨어뜨린 불씨 그림자가 있으면 → 그 자리(화살표)
	  4. 다음 추천 목표(회랑 등불 → 풍향계 기사 → 대기실 등불 → 빛의 장막)
	문장은 Readability.MAX_GUIDE_CHARS 글자 이하(테스트가 검사).
]]

local Layout = require(script.Parent.Layout)

export type Point = { x: number, y: number, z: number }

export type Mob = { x: number, y: number?, z: number, alive: boolean, mini: boolean? }

export type Context = {
	pos: Point?, -- 내 캐릭터 위치
	hp: number,
	maxHp: number,
	flasks: number,
	touch: boolean, -- 터치 기기(문장이 "누르기"로 바뀜)
	mobs: { Mob }?, -- 보이는 적(클라이언트가 Enemies 폴더에서 모음)
}

export type Guide = {
	id: string,
	textKey: string,
	args: { [string]: any }?,
	target: Point?, -- 화살표가 가리킬 곳
	highlight: string?, -- 반짝일 버튼 이름(TouchLayout.NAMES / ActionBar)
}

local Onboarding = {}

Onboarding.LOW_HP = 0.35 -- 체력이 이 비율 아래면 물약 안내
Onboarding.ARRIVED = 8 -- 목표에 이만큼(스터드) 가까우면 화살표를 숨긴다
Onboarding.METERS_PER_STUD = 0.28

local function lanternPoint(id: string): Point
	local spot = Layout.lanternById[id]
	return { x = spot.x, y = spot.y, z = spot.z }
end

local function mobPoint(id: string): Point
	for _, m in Layout.mobs do
		if m.id == id then
			return { x = m.x, y = Layout.floorY(m.x, m.z), z = m.z }
		end
	end
	return lanternPoint(Layout.DEFAULT_LANTERN)
end

-- 추천 목표 키 → 화살표 대상과 짧은 문장
Onboarding.GOAL_TARGETS = {
	["goal.cloister"] = { textKey = "guide.cloister", point = lanternPoint("cloister_lantern") },
	["goal.midboss"] = { textKey = "guide.midboss", point = mobPoint("mb1") },
	["goal.ante"] = { textKey = "guide.ante", point = lanternPoint("ante_lantern") },
	["goal.boss"] = {
		textKey = "guide.boss",
		point = { x = Layout.fogGate.x, y = Layout.fogGate.y, z = Layout.fogGate.z },
	},
	-- 품질 Phase 5: 추천 목표를 다 하면 다음 목표가 늘 하나 있다
	["goal.quest_claim"] = { textKey = "guide.quest_claim", highlight = "daily" },
	["goal.quests"] = { textKey = "guide.quests", highlight = "daily" },
	["goal.time_attack"] = {
		textKey = "guide.time_attack",
		point = { x = Layout.fogGate.x, y = Layout.fogGate.y, z = Layout.fogGate.z },
	},
} :: { [string]: { textKey: string, point: Point?, highlight: string? } }

local function dist(a: Point, b: Point): number
	local dx, dz = a.x - b.x, a.z - b.z
	return math.sqrt(dx * dx + dz * dz)
end

-- 가장 가까운 살아 있는 잡몹(중간 보스 제외). 없으면 튜토리얼용 첫 적 자리.
function Onboarding.nearestMob(pos: Point?, mobs: { Mob }?): Point
	local best: Point? = nil
	local bestD = math.huge
	if pos and mobs then
		for _, m in mobs do
			if m.alive and not m.mini then
				local p = { x = m.x, y = m.y or Layout.floorY(m.x, m.z), z = m.z }
				local d = dist(pos, p)
				if d < bestD then
					best, bestD = p, d
				end
			end
		end
	end
	return best or mobPoint("m1")
end

--[[
	지금 보여 줄 안내 하나(없으면 nil). view = 서버 StateSync(Snapshot), ctx = 클라이언트가 모은 값.
]]
function Onboarding.next(view: { [string]: any }?, ctx: Context): Guide?
	if view == nil or view.inFight == true or view.inDuel == true then
		return nil
	end
	if ctx.maxHp > 0 and ctx.hp > 0 and ctx.hp / ctx.maxHp < Onboarding.LOW_HP and ctx.flasks > 0 then
		return { id = "flask", textKey = "guide.flask", highlight = "flask" }
	end
	local tutorial = view.tutorial
	if type(tutorial) == "table" and tutorial.done ~= true then
		local step = tutorial.step
		if step == 1 then
			return {
				id = "tutorial.light",
				textKey = if ctx.touch then "guide.light_touch" else "guide.light",
				target = lanternPoint(Layout.DEFAULT_LANTERN),
			}
		elseif step == 2 then
			local lights = tonumber(tutorial.lights) or 0
			local need = tonumber(tutorial.needLights) or 0
			if lights < need then
				return {
					id = "tutorial.attack",
					textKey = "guide.attack",
					args = { left = need - lights },
					highlight = "light",
				}
			end
			return { id = "tutorial.roll", textKey = "guide.roll", highlight = "roll" }
		elseif step == 3 then
			return {
				id = "tutorial.fight",
				textKey = "guide.fight",
				target = Onboarding.nearestMob(ctx.pos, ctx.mobs),
			}
		end
	end
	local shadow = view.shadow
	if type(shadow) == "table" and type(shadow.x) == "number" and type(shadow.z) == "number" then
		return {
			id = "shadow",
			textKey = "guide.shadow",
			args = { amount = shadow.amount },
			target = { x = shadow.x, y = tonumber(shadow.y) or 0, z = shadow.z },
		}
	end
	local goal = if type(view.goal) == "string" then view.goal else view.nextUp
	if type(goal) == "string" then
		local entry = Onboarding.GOAL_TARGETS[goal]
		if entry then
			return { id = goal, textKey = entry.textKey, target = entry.point, highlight = entry.highlight }
		end
	end
	return nil
end

-- 화살표 각도(도). 0 = 화면 위(카메라 앞), 시계 방향이 +. look = 카메라가 보는 방향(x, z)
function Onboarding.arrowAngle(lookX: number, lookZ: number, from: Point, to: Point): number
	local dx, dz = to.x - from.x, to.z - from.z
	if dx == 0 and dz == 0 then
		return 0
	end
	local forward = math.atan2(lookX, lookZ)
	local toward = math.atan2(dx, dz)
	local deg = math.deg(forward - toward)
	-- -180..180 으로
	deg = (deg + 180) % 360 - 180
	return deg
end

-- 남은 거리(미터, 반올림)와 도착했는지
function Onboarding.distance(from: Point, to: Point): (number, boolean)
	local d = dist(from, to)
	return math.floor(d * Onboarding.METERS_PER_STUD + 0.5), d <= Onboarding.ARRIVED
end

return Onboarding
