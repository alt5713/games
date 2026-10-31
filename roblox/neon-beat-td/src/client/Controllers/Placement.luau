--!strict
-- 배치 프리뷰: 반투명 유닛 + 사거리 원. 가능/불가를 색 + 기호(✓/✕) + 문구로 함께 표시.
-- PC: 클릭 배치, 우클릭/Q/Esc 취소, Shift 누른 채 클릭하면 연속 배치.
-- 모바일: 탭으로 위치 선택 → 배치/취소 버튼.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local PlacementPreview = require(ReplicatedStorage.Shared.Match.PlacementPreview)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Placement = {}

local fxFolder = workspace:FindFirstChild("ClientFX")
	or Make.new("Folder", { Name = "ClientFX", Parent = workspace })
local ghostFolder = Make.new("Folder", { Name = "PlacementGhost", Parent = fxFolder })

local ghost: Part = Make.new("Part", {
	Name = "Ghost",
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	Shape = Enum.PartType.Cylinder,
	Material = Enum.Material.Neon,
	Transparency = 1,
	Size = Vector3.new(3, 3, 3),
})
local ring: Part = Make.new("Part", {
	Name = "Range",
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	Shape = Enum.PartType.Cylinder,
	Material = Enum.Material.ForceField,
	Transparency = 1,
	Size = Vector3.new(0.2, 1, 1),
})
ghost.Parent = ghostFolder
ring.Parent = ghostFolder

local hint = Make.label({
	Name = "PlacementHint",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -130),
	Size = UDim2.new(0.5, 0, 0, 34),
	BackgroundTransparency = 0.2,
	BackgroundColor3 = Theme.panel,
	Visible = false,
	Parent = Root.gui,
})
local touchBar = Make.new("Frame", {
	Name = "TouchPlacement",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -170),
	Size = UDim2.fromOffset(312, 64),
	Visible = false,
	Parent = Root.gui,
}, {
	Make.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
	}),
})
local placeBtn = Make.button({
	Name = "PlaceButton",
	Size = UDim2.fromOffset(150, Layout.BUTTON_H),
	BackgroundColor3 = Theme.good,
	TextColor3 = Theme.background,
	Parent = touchBar,
})
local cancelBtn = Make.button({ Size = UDim2.fromOffset(150, Layout.BUTTON_H), Parent = touchBar })

local current: { slot: number, defId: string, evolved: boolean }? = nil
local pointer: Vector2? = nil
local placeRequest = 0
local pointerIsScreen = false
local lastResult: PlacementPreview.Result? = nil
local lastWorld: Vector3? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function setVisible(on: boolean)
	ghost.Transparency = if on then 0.45 else 1
	ring.Transparency = if on then 0.6 else 1
	hint.Visible = on
	touchBar.Visible = on and Root.isTouch
end

function Placement.isActive(): boolean
	return current ~= nil
end

-- (터치) 배치할 위치를 이미 골랐는지 — 가이드가 "✓ 배치를 눌러요" 로 넘어가는 기준
function Placement.hasPointer(): boolean
	return current ~= nil and pointer ~= nil
end

function Placement.cancel()
	current = nil
	lastResult = nil
	setVisible(false)
	Store.set("placing", nil)
end

function Placement.begin(slot: number, entry: { defId: string, evolved: boolean })
	if Store.get("match") == nil then
		return
	end
	current = { slot = slot, defId = entry.defId, evolved = entry.evolved }
	pointer = nil
	Store.set("pointer", false)
	setVisible(true)
	hint.Text = Store.t(if Root.isTouch then "placement.hintTouch" else "placement.hintPc")
	placeBtn.Text = "✓ " .. Store.t("unit.place")
	cancelBtn.Text = "✕ " .. Store.t("unit.cancel")
	Store.set("placing", current)
end

function Placement.confirm(): boolean
	local result = lastResult
	if not current or not result or not lastWorld then
		return false
	end
	if not result.ok then
		return false
	end
	placeRequest = (placeRequest % 65535) + 1 -- 서버가 placeResult 로 같은 번호를 돌려준다
	Net.fire("PlaceUnit", current.slot, lastWorld.X, lastWorld.Z, placeRequest)
	return true
end

local function update()
	if not current then
		return
	end
	local match = Store.get("match")
	local camera = workspace.CurrentCamera
	if not match or not camera then
		Placement.cancel()
		return
	end
	local screen = pointer
	if not Root.isTouch then
		screen = UserInputService:GetMouseLocation()
		pointerIsScreen = false
	end
	if not screen then
		return
	end
	local ray = if pointerIsScreen
		then camera:ScreenPointToRay(screen.X, screen.Y)
		else camera:ViewportPointToRay(screen.X, screen.Y)
	local exclude: { Instance } = { fxFolder }
	local character = game:GetService("Players").LocalPlayer.Character
	if character then
		table.insert(exclude, character)
	end
	rayParams.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 600, rayParams)
	if not hit then
		return
	end
	local x = math.floor(hit.Position.X * 2 + 0.5) / 2
	local z = math.floor(hit.Position.Z * 2 + 0.5) / 2
	local snap = Store.get("snapshot")
	local result = PlacementPreview.evaluate(
		match.mapId,
		match.origin,
		Store.get("units"),
		x,
		z,
		current.defId,
		current.evolved,
		if snap then snap.volts else 0
	)
	lastResult = result
	lastWorld = Vector3.new(x, hit.Position.Y, z)
	local color = if result.ok then Theme.good else Theme.bad
	ghost.Color = color
	ring.Color = color
	ghost.Size = Vector3.new(0.6, result.radius * 2, result.radius * 2)
	ghost.CFrame = CFrame.new(x, hit.Position.Y + 0.3, z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Size = Vector3.new(0.15, result.range * 2, result.range * 2)
	ring.CFrame = CFrame.new(x, hit.Position.Y + 0.1, z) * CFrame.Angles(0, 0, math.rad(90))
	local status = if result.ok
		then "✓ " .. Store.t("unit.valid")
		else "✕ " .. Store.t(if result.reason then "reason." .. result.reason else "unit.invalid")
	hint.Text = status
		.. "  ·  "
		.. Store.t(if Root.isTouch then "placement.hintTouch" else "placement.hintPc")
	hint.TextColor3 = color
	placeBtn.AutoButtonColor = result.ok
	placeBtn.BackgroundTransparency = if result.ok then 0 else 0.5
end

function Placement.init()
	RunService.RenderStepped:Connect(update)
	placeBtn.Activated:Connect(function()
		if Placement.confirm() then
			Placement.cancel()
		end
	end)
	cancelBtn.Activated:Connect(Placement.cancel)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not current then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch and not processed then
			pointer = Vector2.new(input.Position.X, input.Position.Y)
			pointerIsScreen = true
			Store.set("pointer", true)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not processed then
			if Placement.confirm() and not UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
				Placement.cancel()
			end
		elseif
			input.UserInputType == Enum.UserInputType.MouseButton2
			or input.KeyCode == Enum.KeyCode.Q
			or input.KeyCode == Enum.KeyCode.Escape
		then
			Placement.cancel()
		end
	end)
	Store.on("match", function(m)
		if m == nil then
			Placement.cancel()
		end
	end)
end

return Placement
