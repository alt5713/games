--!strict
--[[
	채굴 레이저(클라이언트): 목표 고르기, 누르고 있기, 압력 게이지, 레이저 빔 연출.
	  - 목표: 레이저 사거리 안의 가장 가까운 바위(또는 해적 드론). 하이라이트와 이름·단단함 표시.
	  - 누르기: 화면 "레이저" 버튼(모바일·마우스), E 키, 게임패드 R2. 누르면 LaserStart(key), 떼면 LaserStop.
	  - 게이지: 서버가 보낸 압력 속도·초록 칸(Store.state.laser)으로 그린다. 판정은 서버가 한다
	    (서버도 같은 계산식으로 "누른 시간"을 재므로 클라이언트 게이지는 보여 주기용일 뿐이다).
	  - 빔: 모든 배의 LaserTarget 속성을 보고 그린다(다른 플레이어의 레이저도 보임).
	  - 손맛(Quality Phase 2): 버튼 색 + 글자(Ui/ButtonState.laser), 게이지 구간 글자(Feedback.gaugeZone),
	    누르는 동안 압력만큼 높아지는 충전음(Effects.laserTick), 판정 팝업·소리(Feedback.verdict).
]]

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Effects = require(script.Parent.Effects)
local Flight = require(script.Parent.Flight)
local Layout = require(script.Parent.Parent.UI.Layout)
local Locale = require(script.Parent.Parent.UI.Locale)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Game = ReplicatedStorage.Shared.Game
local Nodes = require(Game.Config.Nodes)
local Strings = require(Game.Locale.Strings)
local Systems = require(Game.Config.Systems)
local Tuning = require(Game.Config.Tuning)
local ButtonState = require(Game.Ui.ButtonState)
local Feedback = require(Game.Ui.Feedback)

local Laser = {}

local refs: { [string]: any } = {}
local target: BasePart? = nil
local targetKey: string? = nil
local holding = false
local holdNodeId: string? = nil
local holdStarted = 0
local resultText = ""
local resultUntil = 0
local highlight: Highlight
local beams: { [Model]: { beam: Beam, attachment: Attachment } } = {}

local function keyOf(part: Instance): string?
	local node = part:GetAttribute("NodeKey")
	if type(node) == "string" then
		return node
	end
	local parent = part.Parent
	local pirate = parent and parent:GetAttribute("PirateKey")
	return if type(pirate) == "string" then pirate else nil
end

local function findTarget(): BasePart?
	local state = Store.state
	local position = Flight.position()
	if state == nil or position == nil or not Flight.isSeated() then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = Tuning.LASER_RANGE
	local nodes = workspace:FindFirstChild("Nodes")
	local info = Systems.info[state.zone]
	if nodes and info then
		for _, siteId in info.sites do
			local folder = nodes:FindFirstChild(siteId)
			if folder then
				for _, child in folder:GetChildren() do
					if child:IsA("BasePart") then
						local d = (child.Position - position).Magnitude - child.Size.X * 0.5
						if d < bestDist then
							best, bestDist = child, d
						end
					end
				end
			end
		end
	end
	-- 해적 드론이 있으면 드론을 먼저(가까운 경우)
	local pirates = workspace:FindFirstChild("Pirates")
	if pirates then
		for _, model in pirates:GetChildren() do
			local core = model:FindFirstChild("Core") :: BasePart?
			if core then
				local d = (core.Position - position).Magnitude
				if d < Tuning.LASER_RANGE and d < bestDist + 20 then
					best, bestDist = core, d - 20
				end
			end
		end
	end
	return best
end

local function startHold()
	if holding or target == nil or targetKey == nil then
		return
	end
	holding = true
	holdStarted = os.clock()
	local nodeId = (target :: BasePart):GetAttribute("NodeId")
	holdNodeId = if type(nodeId) == "string" then nodeId else nil
	Net.send("LaserStart", targetKey)
end

local function endHold()
	if not holding then
		return
	end
	holding = false
	Net.send("LaserStop")
end

function Laser.isHolding(): boolean
	return holding
end

-- 온보딩 화살표가 가리킬 레이저 버튼
function Laser.button(): GuiObject?
	return refs.button
end

function Laser.target(): BasePart?
	return target
end

function Laser.mount(screen: ScreenGui)
	local button = Layout.scaled(Make.new("TextButton", {
		Name = "Laser",
		Text = Strings.get("ui.laser"),
		Font = Theme.FONT,
		TextScaled = true,
		TextColor3 = Theme.TEXT,
		BackgroundColor3 = Theme.LASER,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.98, 0.96),
		Size = UDim2.fromOffset(140, 140),
		AutoButtonColor = false,
		Parent = screen,
	}, {
		Make.corner(70),
		Make.stroke(Color3.new(1, 1, 1), 3),
		Make.padding(28),
		Make.new("UITextSizeConstraint", { MinTextSize = Make.TEXT_MIN, MaxTextSize = 30 }),
	}))
	-- 언어를 바꾸면 바로 바뀌고(Locale.bind), 0.1초마다 상태 글자(ButtonState.laser)로 다시 쓴다
	Locale.bind(button, "ui.laser")
	refs.button = button
	Effects.registerPunch("laser", button)
	-- 버튼을 누른 그 입력(손가락)이 떨어질 때만 끈다(조이스틱 손가락과 구분)
	local holdInput: InputObject? = nil
	button.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			holdInput = input
			startHold()
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if holdInput ~= nil and input == holdInput then
			holdInput = nil
			endHold()
		end
	end)

	refs.targetLabel = Make.label("", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.98, 0.58),
		Size = UDim2.fromOffset(220, 30),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = screen,
	})

	-- 압력 게이지(화면 가운데 아래)
	local gauge = Layout.scaled(Make.new("Frame", {
		Name = "Gauge",
		BackgroundColor3 = Theme.BG,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.82),
		Size = UDim2.fromOffset(360, 64),
		Visible = false,
		Parent = screen,
	}, { Make.corner(14), Make.padding(8) }))
	refs.gauge = gauge
	local bar = Make.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(40, 40, 70),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = gauge,
	}, { Make.corner(8) })
	refs.window = Make.new("Frame", {
		BackgroundColor3 = Theme.GAUGE_GREEN,
		Size = UDim2.fromScale(0.2, 1),
		Position = UDim2.fromScale(0.6, 0),
		Parent = bar,
	}, { Make.corner(6) })
	refs.needle = Make.new("Frame", {
		BackgroundColor3 = Theme.TEXT,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 6, 1, 6),
		Position = UDim2.new(0, 0, 0, -3),
		ZIndex = 3,
		Parent = bar,
	}, { Make.corner(3) })
	refs.gaugeText = Locale.bind(
		Make.label(Strings.get("ui.gauge_hint"), {
			Position = UDim2.fromOffset(0, 26),
			Size = UDim2.new(1, 0, 0, 24),
			Parent = gauge,
		}),
		"ui.gauge_hint"
	)

	highlight = Instance.new("Highlight")
	highlight.FillTransparency = 0.7
	highlight.OutlineColor = Theme.ACCENT
	highlight.Enabled = false
	highlight.Parent = screen

	ContextActionService:BindAction("StarRouteLaser", function(_name, inputState)
		if inputState == Enum.UserInputState.Begin then
			startHold()
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			endHold()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonR2)
end

function Laser.showResult(verdict: string, _pressure: number)
	resultUntil = os.clock() + 1.2
	local view = Feedback.verdict(verdict)
	resultText = Strings.get(view.textKey)
	if view.event ~= "" then
		Effects.play(view.event)
	end
	Effects.popup({
		text = if verdict == "ok" then Strings.get("ui.crack_short") else resultText,
		color = view.color,
		big = view.big,
	}, refs.gauge)
end

local function updateGauge()
	local state = Store.state
	local now = os.clock()
	local showResult = now < resultUntil
	local nodeId = holdNodeId
	local info = if state and nodeId then state.laser[nodeId] else nil
	refs.gauge.Visible = (holding and info ~= nil) or showResult
	if info then
		refs.window.Position = UDim2.fromScale(math.clamp(info.lo, 0, 1), 0)
		refs.window.Size = UDim2.fromScale(math.clamp(info.hi - info.lo, 0, 1), 1)
	end
	if holding and info and state then
		local pressure = (now - holdStarted) * state.laserRate
		refs.needle.Position = UDim2.new(math.clamp(pressure, 0, 1), 0, 0, -3)
		-- 구간마다 색 + 글자(초록 칸 전 "조금 더…" / 초록 칸 "떼요!" / 넘침 "넘쳤어요!")
		local zone = Feedback.GAUGE[Feedback.gaugeZone(pressure, info.lo, info.hi)]
		refs.needle.BackgroundColor3 = (Theme :: any)[zone.color] or Theme.TEXT
		refs.gaugeText.Text = Strings.get(zone.textKey)
		if Effects.hasLaserLoop() then
			Effects.setLaserLoop(true)
		else
			Effects.laserTick(pressure)
		end
	elseif showResult then
		refs.gaugeText.Text = resultText
	end
end

local function updateBeams()
	local ships = workspace:FindFirstChild("Ships")
	if ships == nil then
		return
	end
	local alive: { [Model]: boolean } = {}
	for _, model in ships:GetChildren() do
		if model:IsA("Model") then
			local key = model:GetAttribute("LaserTarget")
			local hull = model.PrimaryPart
			local muzzle = hull and hull:FindFirstChild("Muzzle") :: Attachment?
			local targetPart: BasePart? = nil
			if type(key) == "string" and muzzle then
				if string.sub(key, 1, 7) == "pirate:" then
					local pirates = workspace:FindFirstChild("Pirates")
					local pirate = pirates and pirates:FindFirstChild(key)
					targetPart = pirate and pirate:FindFirstChild("Core") :: BasePart?
				else
					local siteId = string.match(key, "^([%w_]+):")
					local nodes = workspace:FindFirstChild("Nodes")
					local folder = nodes and siteId and nodes:FindFirstChild(siteId)
					targetPart = folder and folder:FindFirstChild(key) :: BasePart?
				end
			end
			if targetPart and muzzle then
				alive[model] = true
				local old = beams[model]
				if old and old.attachment.Parent == nil then
					-- 이전 목표(바위)가 사라지며 붙어 있던 Attachment 도 지워졌다 → 새로 만든다
					old.beam:Destroy()
					beams[model] = nil
				end
				local entry = beams[model]
				if entry == nil then
					local attachment = Instance.new("Attachment")
					local beam = Instance.new("Beam")
					beam.Color = ColorSequence.new(Theme.LASER)
					beam.LightEmission = 1
					beam.Width0 = 0.6
					beam.Width1 = 1.2
					beam.FaceCamera = true
					beam.Attachment0 = muzzle
					beam.Attachment1 = attachment
					beam.Parent = hull
					entry = { beam = beam, attachment = attachment }
					beams[model] = entry
				end
				local e = entry :: { beam: Beam, attachment: Attachment }
				e.attachment.Parent = targetPart
				e.beam.Attachment0 = muzzle
			end
		end
	end
	for model, entry in beams do
		if not alive[model] then
			entry.beam:Destroy()
			entry.attachment:Destroy()
			beams[model] = nil
		end
	end
end

local function updateTarget()
	local newTarget = if holding then target else findTarget()
	if holding and (target == nil or target.Parent == nil) then
		holding = false
		newTarget = findTarget()
	end
	target = newTarget
	targetKey = if newTarget then keyOf(newTarget) else nil
	highlight.Adornee = newTarget
	highlight.Enabled = newTarget ~= nil
	local state = Store.state
	if newTarget and state then
		local nodeId = newTarget:GetAttribute("NodeId")
		if type(nodeId) == "string" and Nodes.byId[nodeId] then
			local node = Nodes.byId[nodeId]
			local info = state.laser[nodeId]
			local ok = info ~= nil and info.ok
			highlight.FillColor = if ok then Theme.GAUGE_GREEN else Theme.BAD
			refs.targetLabel.Text = Strings.get(node.nameKey)
				.. " · "
				.. Strings.format("ui.hardness", { hardness = node.hardness })
		else
			highlight.FillColor = Theme.PIRATE
			refs.targetLabel.Text = Strings.get("ui.raid")
		end
	else
		refs.targetLabel.Text = if Flight.isSeated() then Strings.get("ui.no_target") else ""
	end
	if not holding then
		Effects.setLaserLoop(false)
	end
	-- 버튼: 색 + 글자로 지금 상태(누르는 중 / 바위 찾기 / 너무 단단 / 화물칸 가득 / 레이저)
	local canBreak = true
	local nodeAttr = newTarget and newTarget:GetAttribute("NodeId")
	if state and type(nodeAttr) == "string" then
		local info = state.laser[nodeAttr]
		canBreak = info ~= nil and info.ok
	end
	local cargoFull = state ~= nil and state.cargo.used >= state.cargo.capacity
	local view = ButtonState.laser(Flight.isSeated(), holding, newTarget ~= nil, canBreak, cargoFull)
	refs.button.BackgroundColor3 = (Theme :: any)[view.color] or Theme.DISABLED
	refs.button.Text = Strings.format(view.textKey, view.args)
	refs.button.Visible = Flight.isSeated()
end

function Laser.start()
	RunService.RenderStepped:Connect(updateGauge)
	task.spawn(function()
		while true do
			task.wait(0.1)
			local ok, err = pcall(function()
				updateTarget()
				updateBeams()
			end)
			if not ok then
				warn("[Laser] " .. tostring(err))
			end
		end
	end)
end

return Laser
