--!strict
--[[
	정육면체 격자의 24가지 회전(정수 3×3 행렬).

	- 1번은 항등 회전이다. 나머지는 X축·Y축 90도 회전을 BFS 로 조합해 결정적 순서로 만든다.
	- 면 방향(축)은 1:+X 2:-X 3:+Y 4:-Y 5:+Z 6:-Z 로 부호화한다(경사 조각의 꽉 찬 면 표시용).
	- yaw(idx)/pitch(idx) 는 "세계 기준"으로 한 번 더 돌린 회전 번호를 준다(R/T 키).
	Roblox API 를 쓰지 않으므로 Lune 에서 그대로 테스트한다.
]]

export type Matrix = { number } -- 행 우선 9칸: m[1..3] = 1행
export type Vec = { x: number, y: number, z: number }

local Rotation = {}

Rotation.COUNT = 24

Rotation.AXES = table.freeze({
	table.freeze({ x = 1, y = 0, z = 0 }),
	table.freeze({ x = -1, y = 0, z = 0 }),
	table.freeze({ x = 0, y = 1, z = 0 }),
	table.freeze({ x = 0, y = -1, z = 0 }),
	table.freeze({ x = 0, y = 0, z = 1 }),
	table.freeze({ x = 0, y = 0, z = -1 }),
})

Rotation.AXIS = table.freeze({ PX = 1, NX = 2, PY = 3, NY = 4, PZ = 5, NZ = 6 })

local function multiply(a: Matrix, b: Matrix): Matrix
	local out = table.create(9, 0)
	for row = 0, 2 do
		for col = 0, 2 do
			local sum = 0
			for k = 0, 2 do
				sum += a[row * 3 + k + 1] * b[k * 3 + col + 1]
			end
			out[row * 3 + col + 1] = sum
		end
	end
	return out
end

local function keyOf(m: Matrix): string
	return table.concat(m, ",")
end

local IDENTITY: Matrix = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
-- 오른손 좌표계, 위에서 볼 때 반시계 90도(Y), 앞으로 90도(X)
local RY: Matrix = { 0, 0, 1, 0, 1, 0, -1, 0, 0 }
local RX: Matrix = { 1, 0, 0, 0, 0, -1, 0, 1, 0 }

local matrices: { Matrix } = {}
local indexByKey: { [string]: number } = {}

do
	local queue = { IDENTITY }
	indexByKey[keyOf(IDENTITY)] = 1
	matrices[1] = IDENTITY
	local head = 1
	while head <= #queue do
		local current = queue[head]
		head += 1
		for _, gen in { RY, RX } do
			local nextM = multiply(gen, current)
			local key = keyOf(nextM)
			if indexByKey[key] == nil then
				table.insert(matrices, nextM)
				indexByKey[key] = #matrices
				table.insert(queue, nextM)
			end
		end
	end
	assert(#matrices == 24, "expected 24 rotations")
end

local yawTable: { number } = {}
local pitchTable: { number } = {}
local composeTable: { { number } } = {}
for i, m in matrices do
	yawTable[i] = indexByKey[keyOf(multiply(RY, m))]
	pitchTable[i] = indexByKey[keyOf(multiply(RX, m))]
	composeTable[i] = {}
	for j, n in matrices do
		composeTable[i][j] = indexByKey[keyOf(multiply(m, n))]
	end
end

function Rotation.isValid(index: any): boolean
	return type(index) == "number" and index % 1 == 0 and index >= 1 and index <= 24
end

function Rotation.matrix(index: number): Matrix
	return table.clone(matrices[index])
end

function Rotation.apply(index: number, x: number, y: number, z: number): (number, number, number)
	local m = matrices[index]
	return m[1] * x + m[2] * y + m[3] * z, m[4] * x + m[5] * y + m[6] * z, m[7] * x + m[8] * y + m[9] * z
end

function Rotation.applyAxis(index: number, axis: number): number
	local v = Rotation.AXES[axis]
	local x, y, z = Rotation.apply(index, v.x, v.y, v.z)
	return Rotation.axisOf(x, y, z)
end

function Rotation.axisOf(x: number, y: number, z: number): number
	if x == 1 then
		return 1
	elseif x == -1 then
		return 2
	elseif y == 1 then
		return 3
	elseif y == -1 then
		return 4
	elseif z == 1 then
		return 5
	elseif z == -1 then
		return 6
	end
	error("not a unit axis")
end

-- 먼저 b, 그다음 a 를 적용한 회전 = a ∘ b
function Rotation.compose(a: number, b: number): number
	return composeTable[a][b]
end

function Rotation.yaw(index: number): number
	return yawTable[index]
end

function Rotation.pitch(index: number): number
	return pitchTable[index]
end

function Rotation.inverse(index: number): number
	for j = 1, 24 do
		if composeTable[index][j] == 1 then
			return j
		end
	end
	error("no inverse")
end

return table.freeze(Rotation)
