--!strict
-- 웨이브 HUD: 웨이브/라이프/볼트/몬스터 수, 다음 웨이브(조기 시작), 배속, 부활, 결과 화면.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.UI.Format)
local Layout = require(ReplicatedStorage.Shared.UI.Layout)
local Theme = require(ReplicatedStorage.Shared.UI.Theme)
local Make = require(script.Parent.Parent.UI.Make)
local Net = require(script.Parent.Parent.Net)
local Root = require(script.Parent.Parent.UI.Root)
local Store = require(script.Parent.Parent.Store)

local Hud = {}

local bar = Make.panel({
	Name = "Hud",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.fromOffset(640, 56),
	Visible = false,
	Parent = Root.gui,
})
Make.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 12),
	Parent = bar,
})

local function stat(name: string, color: Color3): TextLabel
	return Make.label({ Name = name, Size = UDim2.fromOffset(140, 36), TextColor3 = color, Parent = bar })
end

local waveLabel = stat("Wave", Theme.text)
local livesLabel = stat("Lives", Theme.bad)
local voltsLabel = stat("Volts", Theme.gold)
local enemyLabel = stat("Enemies", Theme.accent2)

local controls = Make.new("Frame", {
	Name = "Controls",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 72),
	Size = UDim2.fromOffset(200, 3 * Layout.BUTTON_H + 16),
	Visible = false,
	Parent = Root.gui,
}, {
	Make.new(
		"UIListLayout",
		{ Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right }
	),
})

local nextWaveBtn =
	Make.button({ Name = "NextWave", Size = UDim2.fromOffset(200, Layout.BUTTON_H), Parent = controls })
local speedBtn =
	Make.button({ Name = "Speed", Size = UDim2.fromOffset(200, Layout.BUTTON_H), Parent = controls })
nextWaveBtn.Activated:Connect(function()
	Net.fire("StartWave")
end)
speedBtn.Activated:Connect(function()
	local profile = Store.get("profile")
	local snap = Store.get("snapshot")
	local isFast = snap ~= nil and snap.speed == 2
	-- 끄기는 누구나, 켜기는 패스 보유자만 (패스가 없으면 상점 안내)
	if not isFast and profile and profile.passes and not profile.passes.speed2x then
		Net.fire("PromptPurchase", "pass", "speed2x")
	else
		Net.fire("ToggleSpeed")
	end
end)
local confettiBtn = Make.button({
	Name = "Confetti",
	Size = UDim2.fromOffset(200, Layout.BUTTON_H),
	Visible = false,
	Parent = controls,
})
confettiBtn.Activated:Connect(function()
	Net.fire("UseConfetti")
end)

-- 축하 폭죽 이펙트 (외형 소모품, 게임 상태와 무관). 움직임 줄이기 설정이면 생략
function Hud.confetti(_e: any)
	local match = Store.get("match")
	if not match or Store.get("reducedMotion") then
		return
	end
	local colors = { Theme.accent, Theme.accent2, Theme.gold, Theme.good }
	for i = 1, 24 do
		local part = Make.new("Part", {
			Anchored = true,
			CanCollide = false,
			CastShadow = false,
			Shape = Enum.PartType.Ball,
			Material = Enum.Material.Neon,
			Size = Vector3.new(0.6, 0.6, 0.6),
			Color = colors[(i % #colors) + 1],
			Position = match.origin
				+ Vector3.new(math.random(-20, 20), 6 + math.random() * 4, math.random(-15, 15)),
			Parent = workspace,
		})
		task.delay(1.5 + math.random(), function()
			part:Destroy()
		end)
	end
end

-- 부활 오버레이
local reviveFrame = Make.panel({
	Name = "Revive",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.fromOffset(420, 170),
	Visible = false,
	Parent = Root.gui,
})
local reviveLabel = Make.label({ Size = UDim2.new(1, 0, 0, 40), Parent = reviveFrame })
local reviveBtn = Make.button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.fromOffset(360, Layout.BUTTON_H),
	BackgroundColor3 = Theme.good,
	TextColor3 = Theme.background,
	Parent = reviveFrame,
})
reviveBtn.Activated:Connect(function()
	local profile = Store.get("profile")
	-- 부활 토큰은 무료 보상(신규 1개, 출석 4일째)으로만 얻는다. 판매하지 않는다.
	if profile and profile.reviveTokens > 0 then
		Net.fire("UseRevive")
	end
end)

-- 결과 화면
local resultFrame = Make.panel({
	Name = "Result",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.fromOffset(440, 200),
	Visible = false,
	Parent = Root.gui,
})
local resultLabel = Make.label({ Size = UDim2.new(1, 0, 0, 60), Parent = resultFrame })
local resultBtn = Make.button({
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -8),
	Size = UDim2.fromOffset(260, Layout.BUTTON_H),
	Parent = resultFrame,
})
resultBtn.Activated:Connect(function()
	resultFrame.Visible = false
end)

local function render()
	local snap = Store.get("snapshot")
	local match = Store.get("match")
	local active = match ~= nil and snap ~= nil
	bar.Visible = active
	controls.Visible = active
	if not active then
		reviveFrame.Visible = false
		return
	end
	local t = Store.t
	waveLabel.Text = if snap.totalWaves
		then t("hud.waveOf", { n = snap.wave, total = snap.totalWaves })
		else t("hud.wave", { n = snap.wave })
	livesLabel.Text = "♥ " .. t("hud.lives", { n = snap.lives })
	voltsLabel.Text = "⚡ " .. t("hud.volts", { n = Format.short(snap.volts) })
	enemyLabel.Text = t("hud.enemies", { n = snap.enemyCount or 0 })
	if snap.simState == "intermission" then
		nextWaveBtn.Text = t("hud.intermission", { sec = math.ceil(snap.timer) }) .. " ▶"
	else
		nextWaveBtn.Text = t("hud.nextWave") .. " ▶"
	end
	speedBtn.Text = if snap.speed == 2 then "⏩ " .. t("hud.speed2") else "▶ " .. t("hud.speed1")
	local profile = Store.get("profile")
	local confetti = if profile and profile.charges then profile.charges.confetti else 0
	confettiBtn.Visible = confetti > 0
	confettiBtn.Text = t("hud.confetti", { n = confetti })

	local reviving = snap.status == "reviveWindow"
	reviveFrame.Visible = reviving
	if reviving then
		local tokens = if profile then profile.reviveTokens else 0
		reviveLabel.Text = t("hud.reviveCountdown", { sec = math.max(0, math.ceil(snap.timer)) })
		reviveBtn.Text = if tokens > 0 then t("hud.revive", { n = tokens }) else t("hud.reviveNone")
	end
end

function Hud.init()
	Store.on("snapshot", render)
	Store.on("profile", render)
	Store.on("lang", render)
	Store.on("match", render)
	Net.on("MatchEvent", function(e)
		if e.type == "result" then
			reviveFrame.Visible = false
			resultLabel.Text = if e.victory
				then Store.t("result.victory", { gems = e.gems })
				else Store.t("result.defeat", { gems = e.gems })
			resultLabel.TextColor3 = if e.victory then Theme.gold else Theme.text
			resultBtn.Text = Store.t("result.close")
			resultFrame.Visible = true
		end
	end)
end

return Hud
