--!strict
--[[
	서버의 작업대 그리기. 서버가 그린 조각이 진짜 상태라 다른 플레이어도 같은 판을 본다.
	  Plate      : 놓을 수 있는 범위 바닥(레이캐스트용)
	  Blueprint  : 바닥에 깔리는 설계도 그림자(실루엣 바닥면)
	  Silhouette : 반투명 목표 칸. 조각이 들어간 칸은 숨긴다.
	  Pieces     : 놓인 조각(Model 하나 = 조각 하나, PlacementId 속성). 실루엣에 안 맞으면 빨간 테두리.
	Board 모델 속성: Origin, BoundsMin, BoundsMax, Owner, Mode — 클라이언트 미리보기가 읽는다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Board = require(Shared.Puzzle.Board)
local Shape = require(Shared.Puzzle.Shape)
local Skins = require(Shared.Game.Config.Skins)
local Visual = require(Shared.Game.Visual)

export type Handle = {
	model: Model,
	origin: Vector3,
	silhouette: { [number]: BasePart },
	pieces: { [number]: Model },
	skin: string,
}

local BoardRenderer = {}

local CELL = Visual.CELL

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function BoardRenderer.create(
	owner: Player,
	origin: Vector3,
	board: Board.Board,
	mode: string,
	skin: string,
	parent: Instance
): Handle
	local model = Instance.new("Model")
	model.Name = "Board_" .. owner.UserId
	model:SetAttribute("Owner", owner.UserId)
	model:SetAttribute("Mode", mode)
	model:SetAttribute("Origin", origin)
	local b = board.bounds
	model:SetAttribute("BoundsMin", Vector3.new(b.minX, b.minY, b.minZ))
	model:SetAttribute("BoundsMax", Vector3.new(b.maxX, b.maxY, b.maxZ))

	local plate = Instance.new("Part")
	plate.Name = "Plate"
	plate.Anchored = true
	plate.CanCollide = true
	plate.Material = Enum.Material.SmoothPlastic
	plate.TopSurface = Enum.SurfaceType.Smooth
	plate.Color = Visual.rgb(Skins.FLOOR)
	local w, d = (b.maxX - b.minX + 1) * CELL, (b.maxZ - b.minZ + 1) * CELL
	plate.Size = Vector3.new(w, 0.4, d)
	plate.Position = origin + Vector3.new(b.minX * CELL + w / 2, -0.2, b.minZ * CELL + d / 2)
	plate.Parent = model

	local handle: Handle = { model = model, origin = origin, silhouette = {}, pieces = {}, skin = skin }

	local target = board.target
	if target then
		local blueprint = folder("Blueprint", model)
		local footprint: { [string]: boolean } = {}
		for _, c in target.cells do
			local key = c.x .. "," .. c.z
			if not footprint[key] then
				footprint[key] = true
				local tile = Instance.new("Part")
				tile.Anchored = true
				tile.CanCollide = false
				tile.CanQuery = false
				tile.Material = Enum.Material.SmoothPlastic
				tile.Color = Visual.rgb(Skins.BLUEPRINT)
				tile.Transparency = 0.35
				tile.Size = Vector3.new(CELL - 0.3, 0.05, CELL - 0.3)
				tile.Position = origin + Vector3.new((c.x + 0.5) * CELL, 0.03, (c.z + 0.5) * CELL)
				tile.Parent = blueprint
			end
		end
		local silhouette = folder("Silhouette", model)
		for _, c in target.cells do
			local part = Visual.makeCell(origin, c, {
				color = Visual.rgb(Skins.SILHOUETTE),
				transparency = 0.72,
				material = Enum.Material.SmoothPlastic,
				gap = 0.25,
			})
			part.Name = "S"
			part.Parent = silhouette
			handle.silhouette[Shape.key(c.x, c.y, c.z)] = part
		end
	end
	folder("Pieces", model)
	model.Parent = parent
	return handle
end

function BoardRenderer.update(handle: Handle, board: Board.Board, skin: string)
	local piecesFolder = handle.model:FindFirstChild("Pieces") :: Folder
	if skin ~= handle.skin then
		for id, pieceModel in handle.pieces do
			pieceModel:Destroy()
			handle.pieces[id] = nil
		end
		handle.skin = skin
	end
	-- 사라진 조각 지우기
	for id, pieceModel in handle.pieces do
		if board.placements[id] == nil then
			pieceModel:Destroy()
			handle.pieces[id] = nil
		end
	end
	-- 새 조각 그리기 + 맞음/틀림 표시
	for id, placed in board.placements do
		local existing: Model? = handle.pieces[id]
		local pieceModel: Model
		if existing then
			pieceModel = existing
		else
			pieceModel = Visual.buildPiece(handle.origin, placed.piece, placed.cells, skin)
			pieceModel.Name = "p_" .. id
			pieceModel:SetAttribute("PlacementId", id)
			for _, part in pieceModel:GetChildren() do
				part:SetAttribute("PlacementId", id)
			end
			pieceModel.Parent = piecesFolder
			handle.pieces[id] = pieceModel
		end
		local wrong = board.target ~= nil and not Board.fitsTarget(board, placed)
		local box = pieceModel:FindFirstChild("Wrong") :: SelectionBox?
		if wrong and box == nil then
			local newBox = Instance.new("SelectionBox")
			newBox.Name = "Wrong"
			newBox.Color3 = Visual.rgb(Skins.WRONG)
			newBox.LineThickness = 0.12
			newBox.Adornee = pieceModel
			newBox.Parent = pieceModel
		elseif not wrong and box then
			box:Destroy()
		end
	end
	-- 차 있는 칸의 실루엣은 숨긴다
	for key, part in handle.silhouette do
		local filled = board.occupied[key] ~= nil
		part.Transparency = if filled then 1 else 0.72
		part.CanQuery = not filled
	end
end

function BoardRenderer.celebrate(handle: Handle)
	for _, pieceModel in handle.pieces do
		for _, part in pieceModel:GetChildren() do
			if part:IsA("BasePart") then
				local sparkle = Instance.new("Sparkles")
				sparkle.SparkleColor = Color3.fromRGB(255, 240, 150)
				sparkle.Parent = part
				task.delay(2.5, function()
					sparkle:Destroy()
				end)
				break
			end
		end
	end
end

function BoardRenderer.destroy(handle: Handle)
	handle.model:Destroy()
end

return BoardRenderer
