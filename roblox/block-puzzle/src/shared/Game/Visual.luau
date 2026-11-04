--!strict
--[[
	조각 칸을 Roblox 파트로 만드는 공용 도우미(서버 판 렌더링 + 클라이언트 미리보기 고스트).
	블록은 돌기 없는 매끈한 면(SmoothPlastic 등)만 쓴다.
	경사 칸은 WedgePart 를 쓴다. WedgePart 의 꽉 찬 면은 로컬 -Y(바닥)와 +Z(뒤)이고,
	경사면은 앞(-Z)·위(+Y)를 본다. 칸의 꽉 찬 두 면(a, b)에 로컬 -Y, +Z 를 맞춘다
	(두 면은 순서가 없어도 같은 모양이라 a/b 를 바꿔도 결과가 같다).
]]

local Pieces = require(script.Parent.Parent.Puzzle.Pieces)
local Rotation = require(script.Parent.Parent.Puzzle.Rotation)
local Skins = require(script.Parent.Config.Skins)
local Tuning = require(script.Parent.Config.Tuning)

local Visual = {}

Visual.CELL = Tuning.CELL
Visual.GAP = 0.06

local function axisVector(axis: number): Vector3
	local v = Rotation.AXES[axis]
	return Vector3.new(v.x, v.y, v.z)
end

function Visual.rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

function Visual.cellCenter(origin: Vector3, x: number, y: number, z: number): Vector3
	local s = Visual.CELL
	return origin + Vector3.new((x + 0.5) * s, (y + 0.5) * s, (z + 0.5) * s)
end

function Visual.cellCFrame(origin: Vector3, cell: Pieces.Cell): CFrame
	local center = Visual.cellCenter(origin, cell.x, cell.y, cell.z)
	if cell.kind ~= "wedge" then
		return CFrame.new(center)
	end
	local up = -axisVector(cell.a :: number)
	local back = axisVector(cell.b :: number)
	local right = up:Cross(back)
	return CFrame.fromMatrix(center, right, up, back)
end

-- 월드 좌표 → 칸 좌표
function Visual.toCell(origin: Vector3, position: Vector3): (number, number, number)
	local local3 = (position - origin) / Visual.CELL
	return math.floor(local3.X), math.floor(local3.Y), math.floor(local3.Z)
end

function Visual.skin(skinKey: string?): Skins.Skin
	return Skins.byKey[skinKey or Skins.DEFAULT] or Skins.byKey[Skins.DEFAULT]
end

function Visual.pieceColor(pieceKey: string, skinKey: string?): Color3
	local def = Pieces.byKey[pieceKey]
	local skin = Visual.skin(skinKey)
	local entry = skin.palette[if def then def.colorIndex else 1] or skin.palette[1]
	return Visual.rgb(entry)
end

function Visual.material(skinKey: string?): Enum.Material
	local name = Visual.skin(skinKey).material
	local ok, material = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and material then material else Enum.Material.SmoothPlastic
end

export type CellProps = {
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	canQuery: boolean?,
	gap: number?,
}

function Visual.makeCell(origin: Vector3, cell: Pieces.Cell, props: CellProps): BasePart
	local part: BasePart
	if cell.kind == "wedge" then
		part = Instance.new("WedgePart")
	else
		part = Instance.new("Part")
	end
	local size = Visual.CELL - (props.gap or Visual.GAP)
	part.Size = Vector3.new(size, size, size)
	part.CFrame = Visual.cellCFrame(origin, cell)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = props.canQuery ~= false
	part.CastShadow = (props.transparency or 0) < 0.5
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Color = props.color
	part.Transparency = props.transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("Cell", Vector3.new(cell.x, cell.y, cell.z))
	return part
end

-- 조각 하나를 Model 로 만든다. cells 는 세계 칸 좌표(Board.Placed.cells).
function Visual.buildPiece(
	origin: Vector3,
	pieceKey: string,
	cells: { Pieces.Cell },
	skinKey: string?,
	props: { [string]: any }?
): Model
	local model = Instance.new("Model")
	model.Name = pieceKey
	local skin = Visual.skin(skinKey)
	local options: { [string]: any } = props or {}
	for _, cell in cells do
		local part = Visual.makeCell(origin, cell, {
			color = options.color or Visual.pieceColor(pieceKey, skinKey),
			material = options.material or Visual.material(skinKey),
			transparency = options.transparency or skin.transparency,
			canQuery = options.canQuery,
			gap = options.gap,
		})
		part.Parent = model
	end
	return model
end

return Visual
