--!strict
--[[
	월드·조명 모양(품질 Phase 9). 숫자는 예시 데이터. 서버 WorldService 가 읽어 그린다.
	원칙
	  - 오리지널 원시 도형만: 상자(Block)·쐐기(Wedge)·원기둥(Cylinder)·공(Ball). 메시·이미지·외부 에셋 없음.
	  - 재질은 SmoothPlastic 과 Neon 두 가지만(스터드·벽돌 무늬 없음, 겉면 Smooth). 색으로 성채 분위기를 낸다.
	  - 장식의 네온 색은 보스 예고 색(노랑 = 막기, 빨강 = 구르기)과 멀리 떨어진 색만 쓴다(전투 읽기 방해 금지 — 테스트).
	  - 안개·대기는 예고 바닥 표시가 아레나 끝에서도 보일 만큼만.
]]

export type RGB = { number }

local WorldStyle = {}

WorldStyle.MATERIALS = { "SmoothPlastic", "Neon" }
WorldStyle.KINDS = { "block", "wedge", "cylinder", "ball" }

-- 장식 색(이름 → RGB)
WorldStyle.COLORS = {
	stone = { 150, 146, 160 },
	stoneDark = { 108, 104, 122 },
	brass = { 200, 160, 80 },
	wood = { 110, 84, 62 },
	wisteria = { 186, 150, 236 }, -- 등나무 꽃(연보라 네온)
	wisteriaLeaf = { 96, 150, 110 },
	guide = { 120, 220, 255 }, -- 길 안내 불빛(하늘색 네온)
	trim = { 110, 200, 210 }, -- 성채 테두리(청록 네온)
	lanternHalo = { 255, 236, 200 }, -- 등불 둘레(따뜻한 흰빛 — 노랑·빨강 예고와 충분히 다름, 테스트)
} :: { [string]: RGB }

-- 네온 장식이 피해야 하는 색(예고 색)과 최소 거리(RGB 거리)
WorldStyle.TELEGRAPH = { yellow = { 255, 214, 70 }, red = { 255, 70, 60 } } :: { [string]: RGB }
WorldStyle.MIN_TELEGRAPH_DISTANCE = 90

WorldStyle.LIGHTING = table.freeze({
	clockTime = 18.4,
	brightness = 1.8,
	ambient = { 92, 88, 120 } :: RGB,
	outdoorAmbient = { 120, 110, 142 } :: RGB,
	fogEnd = 700,
	fogColor = { 72, 66, 100 } :: RGB,
	-- Atmosphere(안개 대기)
	density = 0.3,
	offset = 0.12,
	haze = 1.3,
	glare = 0.15,
	atmosphereColor = { 196, 186, 228 } :: RGB,
	decay = { 92, 82, 124 } :: RGB,
	-- Bloom(네온 빛 번짐), ColorCorrection(따뜻한 색감)
	bloomIntensity = 0.55,
	bloomSize = 22,
	bloomThreshold = 0.92,
	saturation = 0.08,
	tint = { 255, 246, 236 } :: RGB,
})

WorldStyle.LANTERN = table.freeze({
	range = 34,
	brightness = 2.4,
	haloRadius = 4.2,
})

WorldStyle.DECOR_BUDGET = 260 -- 장식 파트 상한(성능)

function WorldStyle.distance(a: RGB, b: RGB): number
	local dr, dg, db = a[1] - b[1], a[2] - b[2], a[3] - b[3]
	return math.sqrt(dr * dr + dg * dg + db * db)
end

return WorldStyle
