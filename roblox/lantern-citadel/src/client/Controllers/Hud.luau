--!strict
--[[
	전투 HUD(근거 문서 9-2 UI 구성).
	  좌상단: 체력(빨강)·기력(초록)·물약 수·불씨
	  상단 우측: 협동 동료, 오늘의 태엽, 조작 도움말
	  하단 가운데: 보스 이름 + 체력 막대(보스전에서만, 2페이즈 표시)
	  화면 가운데: 보스 공격 예고(큰 글자 + 색: 노랑 = 막기·쳐내기 / 빨강 = 구르기)
	  쓰러짐: "잠들었어요…" (결제 유도 없음)
	전투 HUD 에는 결제 버튼이 없다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Make = require(script.Parent.Parent.UI.Make)
local Store = require(script.Parent.Parent.Store)
local Theme = require(script.Parent.Parent.UI.Theme)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)
local Throttle = require(ReplicatedStorage.Shared.Engine.Util.Throttle)

local Hud = {}

local player = Players.LocalPlayer

type Bar = { frame: Frame, fill: Frame, label: TextLabel }

local hpBar: Bar
local staminaBar: Bar
local flaskLabel: TextLabel
local emberLabel: TextLabel
local bossFrame: Frame
local bossBar: Bar
local bossName: TextLabel
local banner: TextLabel
local bannerHint: TextLabel
local deathFrame: Frame
local deathSub: TextLabel
local infoLabel: TextLabel
local partyLabel: TextLabel
local controlsLabel: TextLabel
local bannerToken = 0

local function bar(parent: Instance, color: Color3, size: UDim2, position: UDim2): Bar
	local frame = Make.new("Frame", {
		Size = size,
		Position = position,
		BackgroundColor3 = Color3.fromRGB(20, 18, 28),
		BackgroundTransparency = 0.2,
		Parent = parent,
	}, { Make.corner(6) })
	local fill = Make.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		Parent = frame,
	}, { Make.corner(6) })
	local label = Make.label("", {
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Theme.TEXT,
		ZIndex = 3,
		Parent = frame,
	})
	return { frame = frame, fill = fill, label = label }
end

local function setBar(b: Bar, value: number, max: number, text: string)
	local ratio = if max > 0 then math.clamp(value / max, 0, 1) else 0
	b.fill.Size = UDim2.fromScale(ratio, 1)
	b.label.Text = text
end

function Hud.mount(screen: ScreenGui)
	local stats = Make.new("Frame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 16, 0, 16),
		Size = UDim2.fromScale(0.3, 0.2),
		Parent = screen,
	})
	Make.constrain(stats, 240, 104, 380, 150)
	hpBar = bar(stats, Theme.HP, UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0))
	staminaBar = bar(stats, Theme.STAMINA, UDim2.fromScale(0.86, 0.13), UDim2.fromScale(0, 0.25))
	flaskLabel = Make.label("", {
		Size = UDim2.fromScale(0.6, 0.22),
		Position = UDim2.fromScale(0, 0.43),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = stats,
	})
	emberLabel = Make.label("", {
		Size = UDim2.fromScale(1, 0.22),
		Position = UDim2.fromScale(0, 0.7),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.ACCENT,
		Parent = stats,
	})

	infoLabel = Make.label("", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 16),
		Size = UDim2.fromScale(0.34, 0.045),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.SUB,
		Parent = screen,
	})
	Make.constrain(infoLabel, 200, 22, 420, 30)
	partyLabel = Make.label("", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 48),
		Size = UDim2.fromScale(0.34, 0.045),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = screen,
	})
	Make.constrain(partyLabel, 200, 22, 420, 30)
	local UserInputService = game:GetService("UserInputService")
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	controlsLabel = Make.label(Strings.get(if touch then "ui.controls_touch" else "ui.controls_text"), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromScale(0.45, 0.08),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.SUB,
		TextTransparency = 0.2,
		Parent = screen,
	})
	Make.constrain(controlsLabel, 260, 36, 560, 56)

	bossFrame = Make.new("Frame", {
		Name = "BossBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -70),
		Size = UDim2.fromScale(0.6, 0.1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = screen,
	})
	Make.constrain(bossFrame, 260, 48, 900, 64)
	bossName = Make.label(Strings.get("boss.name"), {
		Size = UDim2.fromScale(1, 0.48),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = bossFrame,
	})
	bossBar = bar(bossFrame, Theme.BOSS, UDim2.fromScale(1, 0.36), UDim2.fromScale(0, 0.56))

	banner = Make.label("", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromScale(0.6, 0.1),
		TextStrokeTransparency = 0.2,
		Visible = false,
		Parent = screen,
	})
	Make.constrain(banner, 260, 40, 900, 64)
	bannerHint = Make.label("", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.38),
		Size = UDim2.fromScale(0.5, 0.055),
		TextStrokeTransparency = 0.3,
		Visible = false,
		Parent = screen,
	})
	Make.constrain(bannerHint, 220, 24, 760, 36)
	deathFrame = Make.new("Frame", {
		Name = "Asleep",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(10, 8, 20),
		BackgroundTransparency = 0.35,
		Visible = false,
		ZIndex = 10,
		Parent = screen,
	})
	Make.label(Strings.get("fx.died"), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(0.6, 0, 0, 70),
		TextColor3 = Color3.fromRGB(200, 210, 255),
		ZIndex = 11,
		Parent = deathFrame,
	})
	deathSub = Make.label("", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.new(0.7, 0, 0, 30),
		TextColor3 = Theme.SUB,
		ZIndex = 11,
		Parent = deathFrame,
	})
end

local function bossModel(): Model?
	local root = workspace:FindFirstChild("Citadel")
	local folder = root and root:FindFirstChild("Boss")
	local model = folder and folder:FindFirstChild("ClockworkWarden")
	return if model and model:IsA("Model") then model else nil
end

-- 가까이서 싸우는 중간 보스(풍향계 기사). 적 폴더를 도는 일이라 0.25초마다만 다시 찾는다(품질 Phase 8).
local miniCache: Model? = nil
local miniCheckedAt = -math.huge
local findMiniBoss: () -> Model?

local function engagedMiniBoss(): Model?
	local now = os.clock()
	if now - miniCheckedAt >= 0.25 or (miniCache and miniCache.Parent == nil) then
		miniCheckedAt = now
		miniCache = findMiniBoss()
	end
	return miniCache
end

findMiniBoss = function(): Model?
	local root = workspace:FindFirstChild("Citadel")
	local folder = root and root:FindFirstChild("Enemies")
	local char = player.Character
	local me = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if folder == nil or me == nil then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("LC_MiniBoss") and model:GetAttribute("LC_Engaged") then
			local pivot = model:GetPivot().Position
			if (pivot - me.Position).Magnitude < 50 then
				return model
			end
		end
	end
	return nil
end

local function refresh()
	local hp = (player:GetAttribute("LC_HP") :: number?) or 0
	local maxHp = (player:GetAttribute("LC_MaxHP") :: number?) or 1
	local st = (player:GetAttribute("LC_Stamina") :: number?) or 0
	local maxSt = (player:GetAttribute("LC_MaxStamina") :: number?) or 1
	setBar(hpBar, hp, maxHp, ("%d / %d"):format(hp, maxHp))
	setBar(staminaBar, st, maxSt, "")
	-- 기력이 거의 없으면 막대가 노랑으로 깜빡인다(버튼의 "기력 부족"과 같은 색, 품질 Phase 2)
	local low = maxSt > 0 and st / maxSt < 0.25
	staminaBar.fill.BackgroundColor3 = if low and math.floor(os.clock() * 4) % 2 == 0
		then Theme.YELLOW
		else Theme.STAMINA
	flaskLabel.Text = ("%s %d / %d"):format(
		Strings.get("ui.flasks"),
		(player:GetAttribute("LC_Flasks") :: number?) or 0,
		(player:GetAttribute("LC_MaxFlasks") :: number?) or 0
	)
	local state = Store.state
	local inFight = state ~= nil and state.inFight == true
	local model = bossModel()
	if model and inFight then
		bossFrame.Visible = true
		local phase = (model:GetAttribute("LC_Phase") :: number?) or 1
		bossName.Text = Strings.get(if phase >= 2 then "boss.phase2_name" else "boss.name")
		setBar(
			bossBar,
			(model:GetAttribute("LC_HP") :: number?) or 0,
			(model:GetAttribute("LC_MaxHP") :: number?) or 1,
			""
		)
		bossBar.fill.BackgroundColor3 = if phase >= 2 then Theme.RED else Theme.BOSS
	else
		local mini = engagedMiniBoss()
		if mini then
			bossFrame.Visible = true
			bossName.Text = Strings.get("mob." .. tostring(mini:GetAttribute("LC_Name")))
			setBar(
				bossBar,
				(mini:GetAttribute("LC_HP") :: number?) or 0,
				(mini:GetAttribute("LC_MaxHP") :: number?) or 1,
				""
			)
			bossBar.fill.BackgroundColor3 = Theme.BLUE
		else
			bossFrame.Visible = false
		end
	end
end

function Hud.setState(state: { [string]: any })
	emberLabel.Text = ("%s %d  ·  %s %d  ·  Lv %d"):format(
		Strings.get("ui.embers"),
		state.embers or 0,
		Strings.get("ui.banked"),
		state.banked or 0,
		state.level or 1
	)
	infoLabel.Text = Strings.format("ui.today_mod", { mod = Strings.get("mod." .. tostring(state.modifier)) })
	local names = {}
	for _, member in state.party or {} do
		table.insert(names, (if member.host then "★ " else "") .. member.name)
	end
	partyLabel.Text = table.concat(names, "  ")
	controlsLabel.Visible = not state.inFight
end

function Hud.banner(text: string, hint: string?, color: Color3?, duration: number?)
	bannerToken += 1
	local token = bannerToken
	banner.Text = text
	banner.TextColor3 = color or Theme.TEXT
	banner.Visible = true
	bannerHint.Text = hint or ""
	bannerHint.TextColor3 = color or Theme.SUB
	bannerHint.Visible = hint ~= nil
	task.delay(duration or 1.6, function()
		if token == bannerToken then
			banner.Visible = false
			bannerHint.Visible = false
		end
	end)
end

-- 보스전이 끝나거나 빠졌을 때 남은 예고 글자를 지운다
function Hud.clearBanner()
	bannerToken += 1
	banner.Visible = false
	bannerHint.Visible = false
end

function Hud.asleep(dropped: number, seconds: number)
	deathSub.Text = Strings.format("fx.died_sub", { dropped = dropped })
	deathFrame.Visible = true
	deathFrame.BackgroundTransparency = 1
	pcall(function()
		TweenService:Create(deathFrame, TweenInfo.new(0.8), { BackgroundTransparency = 0.35 }):Play()
	end)
	task.delay(seconds, function()
		deathFrame.Visible = false
	end)
end

-- 손맛 연출(Juice.punch)이 튀게 할 HUD 부분
function Hud.targets(): { [string]: GuiObject }
	return {
		hp = hpBar.frame,
		stamina = staminaBar.frame,
		embers = emberLabel,
		level = emberLabel,
		flask = flaskLabel,
	}
end

function Hud.start()
	-- 막대는 30Hz 면 충분하다(품질 Phase 8: 매 프레임 적 폴더를 돌지 않음)
	local throttle = Throttle.new(30)
	RunService.Heartbeat:Connect(function(dt: number)
		if Throttle.tick(throttle, dt) then
			refresh()
		end
	end)
	Store.subscribe("state", Hud.setState)
end

return Hud
