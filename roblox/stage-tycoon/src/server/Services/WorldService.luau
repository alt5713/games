--!strict
--[[
	월드 장식·조명 (품질 Phase 9). World/Decor 설계대로 플롯마다 조명 탑·트러스·가로등·턱을, 로비에 작은 무대와
	StarRoad 환영 아치를 만든다. 원시 도형(Part·WedgePart·원기둥)과 Neon·SmoothPlastic 만 쓰고 표면은 모두 Smooth.
	장식은 한 번만 만들고(정적) 충돌·쿼리를 꺼서 물리·레이캐스트 비용을 줄인다.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Decor = require(ReplicatedStorage.Shared.World.Decor)
local PlotLayout = require(ReplicatedStorage.Shared.Plot.PlotLayout)
local Strings = require(ReplicatedStorage.Shared.Locale.Strings)
local WorldText = require(ReplicatedStorage.Shared.Locale.WorldText)

local PlotService = require(script.Parent.PlotService)

local WorldService = {}

local function rgb(color: { number }): Color3
	return Color3.fromRGB(color[1], color[2], color[3])
end

local function build(pieceSpec: Decor.Piece, origin: Vector3, parent: Instance): BasePart
	local part: BasePart
	if pieceSpec.shape == "Wedge" then
		part = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if pieceSpec.shape == "Cylinder" then
			block.Shape = Enum.PartType.Cylinder
		end
		part = block
	end
	part.Name = pieceSpec.name
	part.Anchored = true
	part.CanCollide = pieceSpec.name:find("Curb") ~= nil or pieceSpec.name:find("Plaza") ~= nil
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = pieceSpec.size
	part.Color = rgb(pieceSpec.color)
	part.Material = if pieceSpec.material == "Neon" then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Transparency = pieceSpec.transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	local rotation = pieceSpec.rotation or Vector3.zero
	part.CFrame = CFrame.new(origin + pieceSpec.offset)
		* CFrame.Angles(0, math.rad(rotation.Y), 0)
		* CFrame.Angles(math.rad(rotation.X), 0, math.rad(rotation.Z))
	local light = pieceSpec.light
	if light then
		if light.kind == "Spot" then
			local spot = Instance.new("SpotLight")
			spot.Face = Enum.NormalId.Front
			spot.Angle = light.angle or 45
			spot.Brightness = light.brightness
			spot.Range = light.range
			spot.Color = part.Color
			spot.Shadows = false
			spot.Parent = part
		else
			local point = Instance.new("PointLight")
			point.Brightness = light.brightness
			point.Range = light.range
			point.Color = part.Color
			point.Shadows = false
			point.Parent = part
		end
	end
	part.Parent = parent
	return part
end

local function decoratePlot(plot: Model)
	local base = plot.PrimaryPart :: BasePart
	local origin = base.Position + Vector3.new(0, base.Size.Y / 2, 0)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	for _, pieceSpec in Decor.plotPieces() do
		build(pieceSpec, origin, folder)
	end
	folder.Parent = plot
end

local function decorateLobby()
	local folder = Instance.new("Folder")
	folder.Name = "LobbyDecor"
	local origin = PlotLayout.boardPosition() * Vector3.new(1, 0, 1)
	local beam: BasePart? = nil
	for _, pieceSpec in Decor.lobbyPieces() do
		local part = build(pieceSpec, origin, folder)
		if pieceSpec.name == "ArchBeam" then
			beam = part
		end
	end
	if beam then
		-- 아치 간판: StarRoad 환영 문구(월드 문구 현지화 대상)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 24
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			label.TextColor3 = Color3.fromRGB(255, 230, 160)
			WorldText.apply(label, Strings.DEFAULT_LANGUAGE, Decor.SIGN_KEY)
			label.Parent = gui
			gui.Parent = beam
		end
	end
	folder.Parent = Workspace
end

function WorldService.start()
	local look = Decor.LIGHTING
	Lighting.ClockTime = look.ClockTime
	Lighting.Brightness = look.Brightness
	Lighting.Ambient = rgb(look.Ambient)
	Lighting.OutdoorAmbient = rgb(look.OutdoorAmbient)
	for _, plot in PlotService.plots() do
		decoratePlot(plot)
	end
	decorateLobby()
end

return WorldService
