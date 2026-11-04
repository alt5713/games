--!strict
--[[
	클라이언트 진입점: 화면을 만들고 컨트롤러를 띄운다.
	StarRoad 게임개발센터 · 별가루 청소단(가칭)
]]

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Controllers
local Net = require(script.Parent.Net)
local Store = require(script.Parent.Store)
local Layout = require(script.Parent.UI.Layout)
local Locale = require(script.Parent.UI.Locale)
local Theme = require(script.Parent.UI.Theme)

local Effects = require(Controllers.Effects)
local Flight = require(Controllers.Flight)
local Hud = require(Controllers.Hud)
local Menus = require(Controllers.Menus)
local Suction = require(Controllers.Suction)
local Toast = require(Controllers.Toast)
local Tutorial = require(Controllers.Tutorial)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)
local Text = require(ReplicatedStorage.Shared.Game.Locale.Text)

local player = Players.LocalPlayer

-- 언어: Roblox 로캘이 한국어면 한국어, 아니면 영어(메뉴 창의 언어 버튼으로 바꿀 수 있음)
local localeOk, localeId = pcall(function()
	return LocalizationService.RobloxLocaleId
end)
Locale.detect(if localeOk then localeId else nil)

local screen = Instance.new("ScreenGui")
screen.Name = "StardustHud"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = player:WaitForChild("PlayerGui")

-- 화면 크기에 맞춰 UI 크기(UIScale)와 메뉴 배치를 바꾼다
local function watchViewport()
	local camera = workspace.CurrentCamera
	if camera then
		Layout.update(camera.ViewportSize)
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			Layout.update(camera.ViewportSize)
		end)
	end
end

Effects.mount(screen)
Hud.mount(screen)
Menus.mount(screen)
Toast.mount(screen)
Tutorial.mount(screen)
watchViewport()
Locale.onChanged(function()
	if Store.state then
		Store.set(Store.state)
	end
end)

for _, name in { "upgrades", "shipyard", "starmap", "daily", "book", "shop" } do
	Hud.onMenu(name, function()
		Menus.open(name)
	end)
end
Hud.onMenu("invite", Menus.invite)

-- 저장된 언어(아이가 고른 것)가 있으면 첫 상태를 받을 때 그 언어로 바꾼다(없으면 기기 로캘)
local languageApplied = false
Net.on("StateSync", function(state)
	if not languageApplied and type(state.language) == "string" then
		languageApplied = true
		if state.language ~= "" and state.language ~= Strings.language() then
			Locale.set(state.language)
		end
	end
	Store.set(state)
end)
Net.on("Notify", function(key: string, args: { [string]: any }?)
	local color = if key:sub(1, 4) == "err." then Theme.BAD else nil
	Toast.show(Text.format(key, args), color)
end)
Net.on("Effect", function(name: string, position: Vector3?, extra: { [string]: any }?)
	Effects.play(name, position, extra)
end)
Net.on("BossState", function(boss)
	Store.boss = boss
	Hud.renderBoss(boss)
end)
Net.on("Leaderboard", function(rows)
	Store.leaderboard = rows or {}
end)

Flight.start()
Suction.start()
Hud.start()
Menus.start()
Tutorial.start()
Effects.start()

player.CameraMinZoomDistance = 14
Net.send("RequestSync")
