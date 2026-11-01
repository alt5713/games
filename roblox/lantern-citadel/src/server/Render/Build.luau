--!strict
--[[
	서버 쪽 파트 생성 도우미(회색 상자 맵·모델·효과 공용).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local Build = {}

export type PartProps = { [string]: any }

function Build.part(props: PartProps): BasePart
	local className = props.ClassName or "Part"
	local part = Instance.new(className) :: BasePart
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		if key ~= "Parent" and key ~= "ClassName" then
			(part :: any)[key] = value
		end
	end
	if props.Parent then
		part.Parent = props.Parent
	end
	return part
end

function Build.folder(name: string, parent: Instance): Folder
	local existing = parent:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function Build.model(name: string, parent: Instance?): Model
	local model = Instance.new("Model")
	model.Name = name
	if parent then
		model.Parent = parent
	end
	return model
end

function Build.rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- 축 정렬 상자(바닥·벽). min/max 는 스터드 좌표
function Build.box(
	parent: Instance,
	name: string,
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
	minZ: number,
	maxZ: number,
	color: Color3,
	material: Enum.Material?
): BasePart
	return Build.part({
		Name = name,
		Size = Vector3.new(maxX - minX, maxY - minY, maxZ - minZ),
		CFrame = CFrame.new((minX + maxX) / 2, (minY + maxY) / 2, (minZ + maxZ) / 2),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Parent = parent,
	})
end

function Build.light(parent: BasePart, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

-- actionKey/objectKey 는 Strings 키. 기본 글자는 한국어, 클라이언트 Localizer 가 자기 언어로 바꾼다.
function Build.prompt(
	parent: Instance,
	actionKey: string,
	objectKey: string,
	distance: number?
): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = Strings.get(actionKey, "ko")
	prompt.ObjectText = Strings.get(objectKey, "ko")
	prompt:SetAttribute("LC_ActionKey", actionKey)
	prompt:SetAttribute("LC_ObjectKey", objectKey)
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = distance or 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

function Build.billboard(parent: Instance, textKey: string, color: Color3, height: number): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 50)
	gui.StudsOffset = Vector3.new(0, height, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 80
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = Strings.get(textKey, "ko")
	label:SetAttribute("LC_TextKey", textKey)
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.Parent = gui
	return gui
end

return Build
