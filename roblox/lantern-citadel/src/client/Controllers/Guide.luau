--!strict
--[[
	첫 3분 온보딩 안내 그리기(품질 Phase 3). 무엇을 보여 줄지는 Shared/Game/Onboarding(테스트됨).
	  - 화면 위 가운데: 짧은 한 문장 + 방향 화살표(▲, 카메라 기준으로 돌아감) + 남은 거리
	  - 월드: 목표 위에 통통 튀는 ▼ 표시(벽 너머에서도 보임)
	  - 버튼 하이라이트: 눌러야 할 버튼(터치 버튼·PC 행동 줄) 테두리가 밝게 깜빡임
	5Hz 로만 다시 계산한다. 인스턴스는 처음에 한 번만 만들고 보이기/숨기기만 한다.
	보스전·결투 중에는 숨긴다(Onboarding.next 가 nil).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Make = require(script.Parent.Parent.UI.Make)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Shared = ReplicatedStorage.Shared
local Onboarding = require(Shared.Game.Onboarding)
local Strings = require(Shared.Game.Locale.Strings)
local Throttle = require(Shared.Engine.Util.Throttle)

local Guide = {}

local player = Players.LocalPlayer

local panel: Frame? = nil
local sentence: TextLabel? = nil
local arrow: TextLabel? = nil
local distanceLabel: TextLabel? = nil
local marker: BillboardGui? = nil
local markerAnchor: BasePart? = nil
local screenRef: ScreenGui? = nil
local current: Onboarding.Guide? = nil

function Guide.mount(screen: ScreenGui)
	screenRef = screen
	local frame = Make.new("Frame", {
		Name = "Guide",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70), -- 튜토리얼 띠(위 16~64px) 바로 아래
		Size = UDim2.fromScale(0.36, 0.09),
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.25,
		Visible = false,
		Parent = screen,
	}, { Make.corner(14), Make.padding(6), Make.stroke(Theme.ACCENT, 2) })
	Make.constrain(frame, 240, 48, 460, 64)
	arrow = Make.label("▲", {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromScale(0.16, 1),
		TextColor3 = Theme.ACCENT,
		Parent = frame,
	})
	sentence = Make.label("", {
		Name = "Sentence",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.17, 0.5),
		Size = UDim2.fromScale(0.63, 1),
		TextColor3 = Theme.TEXT,
		Parent = frame,
	})
	distanceLabel = Make.label("", {
		Name = "Distance",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromScale(0.19, 0.8),
		TextColor3 = Theme.SUB,
		Parent = frame,
	})
	panel = frame
end

local function ensureMarker(): BillboardGui?
	if marker and marker.Parent then
		return marker
	end
	local ok = pcall(function()
		local anchor = Instance.new("Part")
		anchor.Name = "LC_GuideAnchor"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.Parent = workspace.CurrentCamera
		local gui = Instance.new("BillboardGui")
		gui.Name = "LC_GuideMarker"
		gui.AlwaysOnTop = true
		gui.Size = UDim2.fromOffset(64, 64)
		gui.StudsOffset = Vector3.new(0, 7, 0)
		gui.MaxDistance = 400
		gui.Parent = anchor
		-- 통통 튀기(클라이언트 트윈 하나, 반복)
		game:GetService("TweenService")
			:Create(
				gui,
				TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ StudsOffset = Vector3.new(0, 8.4, 0) }
			)
			:Play()
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Text = "▼"
		label.TextScaled = true
		label.TextColor3 = Theme.ACCENT
		label.TextStrokeTransparency = 0.2
		label.Font = Theme.FONT
		label.Parent = gui
		markerAnchor = anchor
		marker = gui
	end)
	return if ok then marker else nil
end

-- 하이라이트할 버튼 찾기(터치 버튼 또는 PC 행동 줄)
local function findButton(name: string): GuiObject?
	local screen = screenRef
	if screen == nil then
		return nil
	end
	for _, holder in { "TouchControls", "ActionBar", "DailyDock" } do
		local container = screen:FindFirstChild(holder)
		local button = container and container:FindFirstChild(name)
		if button and button:IsA("GuiObject") then
			return button
		end
	end
	return nil
end

local highlighted: GuiObject? = nil

local function setHighlight(name: string?)
	local target = if name then findButton(name) else nil
	if highlighted and highlighted ~= target then
		highlighted:SetAttribute("LC_Guide", nil)
		local ring = highlighted:FindFirstChild("LC_GuideRing")
		if ring then
			ring:Destroy()
		end
	end
	highlighted = target
	if target and target:FindFirstChild("LC_GuideRing") == nil then
		-- 버튼 자체의 테두리(UIStroke)는 ActionBar 가 상태 색으로 칠하므로, 바깥에 따로 고리 틀을 씌운다
		target:SetAttribute("LC_Guide", true)
		Make.new("Frame", {
			Name = "LC_GuideRing",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 10, 1, 10),
			ZIndex = target.ZIndex + 1,
			Parent = target,
		}, { Make.corner(999), Make.stroke(Theme.ACCENT, 4) })
	end
end

local function collectMobs(): { Onboarding.Mob }
	local list: { Onboarding.Mob } = {}
	local root = workspace:FindFirstChild("Citadel")
	local folder = root and root:FindFirstChild("Enemies")
	if folder == nil then
		return list
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") then
			local hp = (model:GetAttribute("LC_HP") :: number?) or 0
			local ok, pivot = pcall(function()
				return model:GetPivot().Position
			end)
			if ok and pivot then
				table.insert(list, {
					x = pivot.X,
					y = pivot.Y,
					z = pivot.Z,
					alive = hp > 0,
					mini = model:GetAttribute("LC_MiniBoss") == true,
				})
			end
		end
	end
	return list
end

-- 지금 상태로 안내를 다시 계산해 그린다(테스트에서도 부른다)
function Guide.refresh()
	local frame, text, arrowLabel, distLabel = panel, sentence, arrow, distanceLabel
	if frame == nil or text == nil or arrowLabel == nil or distLabel == nil then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local pos: Onboarding.Point? = if root
		then { x = root.Position.X, y = root.Position.Y, z = root.Position.Z }
		else nil
	local guide = Onboarding.next(Store.state, {
		pos = pos,
		hp = (player:GetAttribute("LC_HP") :: number?) or 0,
		maxHp = (player:GetAttribute("LC_MaxHP") :: number?) or 1,
		flasks = (player:GetAttribute("LC_Flasks") :: number?) or 0,
		touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled,
		mobs = collectMobs(),
	})
	current = guide
	if guide == nil then
		frame.Visible = false
		setHighlight(nil)
		if marker then
			marker.Enabled = false
		end
		return
	end
	frame.Visible = true
	text.Text = Strings.format(guide.textKey, guide.args)
	setHighlight(guide.highlight)
	local target = guide.target
	if target and pos then
		local m, arrived = Onboarding.distance(pos, target)
		local cam = workspace.CurrentCamera
		local look = if cam then cam.CFrame.LookVector else Vector3.new(0, 0, 1)
		arrowLabel.Visible = not arrived
		arrowLabel.Rotation = Onboarding.arrowAngle(look.X, look.Z, pos, target)
		distLabel.Text = if arrived
			then Strings.get("guide.arrived")
			else Strings.format("guide.distance", { m = m })
		local gui = ensureMarker()
		if gui and markerAnchor then
			gui.Enabled = not arrived
			markerAnchor.CFrame = CFrame.new(target.x, target.y, target.z)
		end
	else
		arrowLabel.Visible = false
		distLabel.Text = ""
		if marker then
			marker.Enabled = false
		end
	end
	-- 하이라이트 깜빡임
	if highlighted then
		local ring = highlighted:FindFirstChild("LC_GuideRing")
		local stroke = ring and ring:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = if math.floor(os.clock() * 4) % 2 == 0 then 0 else 0.6
		end
	end
end

function Guide.current(): Onboarding.Guide?
	return current
end

function Guide.start()
	local throttle = Throttle.new(5)
	RunService.Heartbeat:Connect(function(dt: number)
		if Throttle.tick(throttle, dt) then
			Guide.refresh()
		end
	end)
	Store.subscribe("state", function()
		Guide.refresh()
	end)
end

return Guide
