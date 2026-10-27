--!strict
--[[
	내 불씨 그림자 표시(내 화면에만). 위치는 서버 StateSync 의 shadow 값.
	회수는 서버가 거리로 판단한다(이 표시를 만져도 클라이언트가 회수를 요청하지 않음).
]]

local Store = require(script.Parent.Parent.Store)

local Strings = require(game:GetService("ReplicatedStorage").Shared.Game.Locale.Strings)

local ShadowMarker = {}

local orb: BasePart? = nil

local function clear()
	if orb then
		orb:Destroy()
		orb = nil
	end
end

local function show(shadow: { amount: number, x: number, y: number, z: number })
	clear()
	local part = Instance.new("Part")
	part.Name = "MyEmberShadow"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(2.2, 2.2, 2.2)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(190, 140, 255)
	part.Transparency = 0.25
	part.CFrame = CFrame.new(shadow.x, shadow.y + 0.5, shadow.z)
	local light = Instance.new("PointLight")
	light.Color = part.Color
	light.Range = 14
	light.Parent = part
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 40)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 300
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = Strings.format("ui.shadow_marker", { amount = shadow.amount })
	label.TextColor3 = Color3.fromRGB(230, 210, 255)
	label.TextStrokeTransparency = 0.2
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.Parent = gui
	gui.Parent = part
	part.Parent = workspace.CurrentCamera
	orb = part
end

function ShadowMarker.start()
	Store.subscribe("state", function(state)
		if state.shadow then
			show(state.shadow)
		else
			clear()
		end
	end)
end

return ShadowMarker
