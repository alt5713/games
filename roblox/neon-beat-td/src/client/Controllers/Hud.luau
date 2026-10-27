--!strict
-- 웨이브 HUD: 웨이브/라이프/볼트/몬스터 수, 다음 웨이브(조기 시작), 배속, 부활, 결과 화면.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.UI.Format)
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
	Size = UDim2.fromOffset(200, 120),
	Visible = false,
	Parent = Root.gui,
}, { Make.new("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right }) })

local nextWaveBtn = Make.button({ Name = "NextWave", Size = UDim2.fromOffset(200, 52), Parent = controls })
local speedBtn = Make.button({ Name = "Speed", Size = UDim2.fromOffset(200, 52), Parent = controls })
nextWaveBtn.Activated:Connect(function()
	Net.fire("StartWave")
end)
speedBtn.Activated:Connect(function()
	local profile = Store.get("profile")
	if profile and profile.passes and not profile.passes.speed2x then
		Net.fire("PromptPurchase", "pass", "speed2x")
	else
		Net.fire("ToggleSpeed")
	end
end)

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
	Size = UDim2.fromOffset(360, 60),
	BackgroundColor3 = Theme.good,
	TextColor3 = Theme.background,
	Parent = reviveFrame,
})
reviveBtn.Activated:Connect(function()
	local profile = Store.get("profile")
	if profile and profile.reviveTokens > 0 then
		Net.fire("UseRevive")
	else
		Net.fire("PromptPurchase", "product", "revive_token")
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
	Size = UDim2.fromOffset(260, 56),
	Parent = resultFrame,
})
resultBtn.Activated:Connect(function()
	resultFrame.Visible = false
end)

local reviveDeadline = 0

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

	local reviving = snap.status == "reviveWindow"
	reviveFrame.Visible = reviving
	if reviving then
		local profile = Store.get("profile")
		local tokens = if profile then profile.reviveTokens else 0
		reviveLabel.Text = t("hud.reviveCountdown", { sec = math.max(0, math.ceil(reviveDeadline - os.clock())) })
		reviveBtn.Text = if tokens > 0 then t("hud.revive", { n = tokens }) else t("hud.reviveBuy")
	end
end

function Hud.init()
	Store.on("snapshot", render)
	Store.on("profile", render)
	Store.on("lang", render)
	Store.on("match", render)
	Net.on("MatchEvent", function(e)
		if e.type == "defeat" then
			reviveDeadline = os.clock() + 15
		elseif e.type == "result" then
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
