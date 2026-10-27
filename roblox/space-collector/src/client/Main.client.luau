--!strict
--[[
	클라이언트 진입점: 화면을 만들고 컨트롤러를 띄운다.
	StarRoad 게임개발센터 · 별가루 청소단(가칭)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Controllers
local Net = require(script.Parent.Net)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.UI.Theme)

local Effects = require(Controllers.Effects)
local Flight = require(Controllers.Flight)
local Hud = require(Controllers.Hud)
local Menus = require(Controllers.Menus)
local Suction = require(Controllers.Suction)
local Toast = require(Controllers.Toast)
local Tutorial = require(Controllers.Tutorial)

local Text = require(ReplicatedStorage.Shared.Game.Locale.Text)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "StardustHud"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = player:WaitForChild("PlayerGui")

Hud.mount(screen)
Menus.mount(screen)
Toast.mount(screen)
Tutorial.mount(screen)

for _, name in { "upgrades", "shipyard", "starmap", "daily", "book", "shop" } do
	Hud.onMenu(name, function()
		Menus.open(name)
	end)
end
Hud.onMenu("invite", Menus.invite)

Net.on("StateSync", function(state)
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
