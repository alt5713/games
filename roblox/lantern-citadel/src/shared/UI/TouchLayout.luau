--!strict
--[[
	모바일 터치 버튼 배치(순수 계산, 헤드리스 테스트 가능). 화면 크기(픽셀)를 받아 버튼마다 가운데 좌표와 지름을 준다.

	원칙(폴리싱 Phase 7)
	  - 오른손 엄지 하나로 닿게: 큰 "공격" 버튼을 오른쪽 아래에 두고, 나머지는 그 둘레 두 겹 부채꼴에 놓는다.
	  - 가장 자주 쓰는 회피(구르기)는 공격 바로 왼쪽, 가드·쳐내기는 안쪽 겹 위쪽, 강공격·물약·고정은 바깥 겹.
	  - 버튼 최소 지름 MIN_SIZE(손가락 크기), 공격은 화면 짧은 변의 ATTACK_RATIO 배(최소 ATTACK_MIN).
	  - 버튼끼리 GAP 이상 떨어지고, 화면 가장자리에서 MARGIN 안쪽, 위쪽 HUD(TOP_RESERVED) 와 겹치지 않는다.
	  - 왼쪽 아래(이동 조이스틱 자리: 화면 왼쪽 STICK_ZONE_X 비율, 아래쪽 절반)는 비운다.
	좁은 화면에서는 부채꼴 반지름·버튼 크기를 조금씩 줄여 규칙을 지킬 때까지 다시 계산한다.
]]

export type Button = { name: string, x: number, y: number, size: number }
export type Layout = { buttons: { Button }, byName: { [string]: Button }, scale: number, ok: boolean? } -- ok: 규칙을 다 지켰는지(아주 작은 화면이면 false)

local TouchLayout = {}

TouchLayout.MIN_SIZE = 56
TouchLayout.ATTACK_MIN = 92
TouchLayout.ATTACK_RATIO = 0.22
TouchLayout.GAP = 8
TouchLayout.MARGIN = 14
TouchLayout.TOP_RESERVED = 76 -- 오른쪽 위 정보 줄(오늘의 태엽·협동 동료) 아래부터
TouchLayout.STICK_ZONE_X = 0.4

-- 공격 버튼 둘레 두 겹 부채꼴. angle: 도(0 = 왼쪽, 90 = 위), size: 공격 버튼 지름 대비
TouchLayout.INNER = {
	{ name = "roll", angle = 0, size = 0.72 },
	{ name = "guard", angle = 50, size = 0.66 },
	{ name = "parry", angle = 100, size = 0.66 },
}
TouchLayout.OUTER = {
	{ name = "heavy", angle = 12, size = 0.6 },
	{ name = "flask", angle = 54, size = 0.6 },
	{ name = "lock", angle = 96, size = 0.55 },
}

TouchLayout.NAMES = { "light", "roll", "guard", "parry", "heavy", "flask", "lock" }

-- 같은 겹의 이웃 버튼이 겹치지 않는 최소 반지름(현의 길이 ≥ 지름 + 간격)
local function ringRadius(
	slots: { { name: string, angle: number, size: number } },
	attack: number,
	atLeast: number
): number
	local radius = atLeast
	for i = 2, #slots do
		local a, b = slots[i - 1], slots[i]
		local sa = math.max(TouchLayout.MIN_SIZE, attack * a.size)
		local sb = math.max(TouchLayout.MIN_SIZE, attack * b.size)
		local half = math.rad(b.angle - a.angle) / 2
		radius = math.max(radius, ((sa + sb) / 2 + TouchLayout.GAP) / (2 * math.sin(half)))
	end
	return radius
end

local function largest(slots: { { name: string, angle: number, size: number } }, attack: number): number
	local best = 0
	for _, slot in slots do
		best = math.max(best, math.max(TouchLayout.MIN_SIZE, attack * slot.size))
	end
	return best
end

local function build(width: number, height: number, scale: number): Layout
	local short = math.min(width, height)
	-- 줄여도 공격 버튼은 최소 크기보다 크게(작은 버튼들은 MIN_SIZE 아래로 안 내려감)
	local attack = math.max(
		TouchLayout.MIN_SIZE * 1.2,
		TouchLayout.ATTACK_MIN * scale,
		short * TouchLayout.ATTACK_RATIO * scale
	)
	local margin = TouchLayout.MARGIN
	local cx = width - margin - attack / 2 - 6
	local cy = height - margin - attack / 2 - 6
	local buttons: { Button } = { { name = "light", x = cx, y = cy, size = attack } }
	local inner = largest(TouchLayout.INNER, attack)
	local outer = largest(TouchLayout.OUTER, attack)
	local r1 = ringRadius(TouchLayout.INNER, attack, attack / 2 + TouchLayout.GAP + inner / 2)
	local r2 = ringRadius(TouchLayout.OUTER, attack, r1 + inner / 2 + outer / 2 + TouchLayout.GAP)
	for _, ring in { { slots = TouchLayout.INNER, radius = r1 }, { slots = TouchLayout.OUTER, radius = r2 } } do
		for _, slot in ring.slots do
			local rad = math.rad(slot.angle)
			table.insert(buttons, {
				name = slot.name,
				x = cx - math.cos(rad) * ring.radius,
				y = cy - math.sin(rad) * ring.radius,
				size = math.max(TouchLayout.MIN_SIZE, attack * slot.size),
			})
		end
	end
	local byName = {}
	for _, b in buttons do
		byName[b.name] = b
	end
	return { buttons = buttons, byName = byName, scale = scale }
end

--[[
	규칙을 어긴 점 목록(비면 통과). 테스트와 compute 가 같이 쓴다.
]]
function TouchLayout.problems(layout: Layout, width: number, height: number): { string }
	local out: { string } = {}
	for i, a in layout.buttons do
		local r = a.size / 2
		if a.size < TouchLayout.MIN_SIZE - 1e-6 then
			table.insert(out, a.name .. ": too small")
		end
		if a.x - r < TouchLayout.MARGIN - 1e-6 or a.x + r > width - TouchLayout.MARGIN + 1e-6 then
			table.insert(out, a.name .. ": off screen (x)")
		end
		if a.y - r < TouchLayout.TOP_RESERVED - 1e-6 or a.y + r > height - TouchLayout.MARGIN + 1e-6 then
			table.insert(out, a.name .. ": off screen or under the HUD (y)")
		end
		if a.x - r < width * TouchLayout.STICK_ZONE_X and a.y + r > height * 0.5 then
			table.insert(out, a.name .. ": in the thumbstick zone")
		end
		for j = i + 1, #layout.buttons do
			local b = layout.buttons[j]
			local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
			if d < r + b.size / 2 + TouchLayout.GAP - 1e-6 then
				table.insert(out, a.name .. " overlaps " .. b.name)
			end
		end
	end
	return out
end

-- 화면에 맞는 배치(규칙을 지킬 때까지 크기를 줄여 본다)
function TouchLayout.compute(width: number, height: number): Layout
	local scale = 1
	local layout = build(width, height, scale)
	while #TouchLayout.problems(layout, width, height) > 0 and scale > 0.6 do
		scale -= 0.05
		layout = build(width, height, scale)
	end
	layout.ok = #TouchLayout.problems(layout, width, height) == 0
	return layout
end

return TouchLayout
