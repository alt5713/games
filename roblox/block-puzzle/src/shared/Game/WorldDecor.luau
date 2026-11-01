--!strict
--[[
	공방 월드 장식(순수 데이터 + 검사, tests/world.spec.luau). WorldService 가 이 목록대로 파트를 만든다.
	규칙
	  - 원시 도형만: Block(정육면체·직육면체) · Wedge(경사) · Cylinder(원기둥) · Ball(공)
	  - 재질은 SmoothPlastic(매끈) 또는 Neon(빛)만. 윗면·아랫면은 늘 Smooth — 돌기·홈 있는 완구 블록 모양 금지
	  - 실존 인물·다른 회사 캐릭터·브랜드 모양 금지. 회사 표기는 StarRoad 만
	  - 파트 수 상한(PART_BUDGET)과 충돌 없는 장식(CanCollide=false)으로 모바일 성능을 지킨다
	좌표는 Roblox 길이 단위. 바닥 윗면 y = 0.
]]

local Tuning = require(script.Parent.Config.Tuning)

export type Shape = "Block" | "Wedge" | "Cylinder" | "Ball"
export type Decor = {
	name: string,
	shape: Shape,
	size: { number },
	pos: { number },
	yaw: number?, -- y 축 회전(도)
	roll: number?, -- 원기둥을 세울 때 z 축 90도
	color: { number },
	material: "SmoothPlastic" | "Neon",
	collide: boolean?,
}

local WorldDecor = {}

WorldDecor.SHAPES = table.freeze({ Block = true, Wedge = true, Cylinder = true, Ball = true })
WorldDecor.MATERIALS = table.freeze({ SmoothPlastic = true, Neon = true })
WorldDecor.PART_BUDGET = 260

local PALETTE = table.freeze({
	trunk = { 150, 105, 70 },
	leaf = { 110, 190, 120 },
	leaf2 = { 150, 210, 110 },
	pole = { 90, 96, 130 },
	glow = { 255, 226, 150 },
	gate = { 120, 160, 240 },
	gateTop = { 255, 205, 80 },
	flower = { { 255, 140, 170 }, { 255, 210, 90 }, { 170, 150, 255 } },
	trim = { 200, 190, 230 },
	path = { 236, 226, 200 },
})

local function add(list: { Decor }, decor: Decor)
	table.insert(list, decor)
end

-- 둥근 나무: 원기둥 줄기 + 공 두 개(잎)
local function tree(list: { Decor }, name: string, x: number, z: number, scale: number)
	add(list, {
		name = name .. "_Trunk",
		shape = "Cylinder",
		size = { 6 * scale, 1.6 * scale, 1.6 * scale },
		pos = { x, 3 * scale, z },
		roll = 90,
		color = PALETTE.trunk,
		material = "SmoothPlastic",
		collide = true,
	})
	add(list, {
		name = name .. "_Leaf",
		shape = "Ball",
		size = { 7 * scale, 7 * scale, 7 * scale },
		pos = { x, 7.5 * scale, z },
		color = PALETTE.leaf,
		material = "SmoothPlastic",
	})
	add(list, {
		name = name .. "_Leaf2",
		shape = "Ball",
		size = { 4.5 * scale, 4.5 * scale, 4.5 * scale },
		pos = { x + 2 * scale, 10 * scale, z - 1 * scale },
		color = PALETTE.leaf2,
		material = "SmoothPlastic",
	})
end

-- 가로등: 원기둥 기둥 + 빛나는 공(Neon)
local function lamp(list: { Decor }, name: string, x: number, z: number)
	add(list, {
		name = name .. "_Pole",
		shape = "Cylinder",
		size = { 10, 0.8, 0.8 },
		pos = { x, 5, z },
		roll = 90,
		color = PALETTE.pole,
		material = "SmoothPlastic",
		collide = true,
	})
	add(list, {
		name = name .. "_Glow",
		shape = "Ball",
		size = { 2, 2, 2 },
		pos = { x, 10.6, z },
		color = PALETTE.glow,
		material = "Neon",
	})
end

-- 시작 지점 아치 문: 기둥 두 개 + 경사 두 개 + 윗보(빛)
local function gate(list: { Decor }, x: number, z: number)
	for side = -1, 1, 2 do
		add(list, {
			name = "Gate_Pillar" .. (if side < 0 then "L" else "R"),
			shape = "Block",
			size = { 2.5, 12, 2.5 },
			pos = { x + side * 10, 6, z },
			color = PALETTE.gate,
			material = "SmoothPlastic",
			collide = true,
		})
		add(list, {
			name = "Gate_Slope" .. (if side < 0 then "L" else "R"),
			shape = "Wedge",
			size = { 2.5, 3, 5 },
			pos = { x + side * 6.25, 13.5, z },
			yaw = if side < 0 then 90 else -90,
			color = PALETTE.gate,
			material = "SmoothPlastic",
		})
	end
	add(list, {
		name = "Gate_Top",
		shape = "Block",
		size = { 25, 1.5, 2.5 },
		pos = { x, 15.75, z },
		color = PALETTE.gateTop,
		material = "Neon",
	})
end

function WorldDecor.build(): { Decor }
	local list: { Decor } = {}
	local spacing = Tuning.PLOT_SPACING
	local half = (Tuning.PLOT_COUNT + 1) / 2
	gate(list, 0, 104)
	-- 시작 지점 → 전시관 길
	add(list, {
		name = "Path",
		shape = "Block",
		size = { 12, 0.2, 60 },
		pos = { 0, 0.1, 135 },
		color = PALETTE.path,
		material = "SmoothPlastic",
	})
	for index = 1, Tuning.PLOT_COUNT do
		local x = (index - half) * spacing
		-- 작업대 사이 가로등과 나무(작업대 앞쪽 줄)
		lamp(list, "Lamp" .. index, x + spacing / 2, 36)
		if index % 2 == 0 then
			tree(list, "Tree" .. index, x + spacing / 2, -38, 1 + (index % 3) * 0.15)
		end
		-- 작업대 테두리(얇은 판 — 밟고 지나가도 걸리지 않게 충돌 없음)
		add(list, {
			name = "PlotTrim" .. index,
			shape = "Block",
			size = { spacing - 6, 0.3, 1 },
			pos = { x, 1.15, (spacing - 8) / 2 + 0.5 },
			color = PALETTE.trim,
			material = "SmoothPlastic",
		})
		-- 전시관 꽃밭(작은 원기둥 세 개)
		for f = 1, 3 do
			local c = PALETTE.flower[(index + f) % 3 + 1]
			add(list, {
				name = ("Flower%d_%d"):format(index, f),
				shape = "Cylinder",
				size = { 0.6, 2, 2 },
				pos = { x - 12 + f * 6, 1.3, 170 + 19 },
				roll = 90,
				color = c,
				material = "SmoothPlastic",
			})
		end
	end
	-- 전시관 양 끝 큰 나무
	local edge = half * spacing
	tree(list, "HallTreeW", -edge, 175, 1.6)
	tree(list, "HallTreeE", edge, 175, 1.6)
	return list
end

-- 규칙 검사. 반환: 문제 목록(비어 있으면 통과)
function WorldDecor.validate(list: { Decor }, banned: { string }): { string }
	local problems = {}
	if #list > WorldDecor.PART_BUDGET then
		table.insert(problems, ("too many parts: %d"):format(#list))
	end
	local names: { [string]: boolean } = {}
	for _, d in list do
		if not WorldDecor.SHAPES[d.shape] then
			table.insert(problems, d.name .. ": shape " .. tostring(d.shape))
		end
		if not WorldDecor.MATERIALS[d.material] then
			table.insert(problems, d.name .. ": material " .. tostring(d.material))
		end
		for i = 1, 3 do
			if not (d.size[i] and d.size[i] > 0) then
				table.insert(problems, d.name .. ": size")
			end
		end
		if names[d.name] then
			table.insert(problems, d.name .. ": duplicate name")
		end
		names[d.name] = true
		local lower = d.name:lower()
		for _, word in banned do
			if lower:find(word, 1, true) then
				table.insert(problems, d.name .. ": banned word")
			end
		end
	end
	return problems
end

return table.freeze(WorldDecor)
