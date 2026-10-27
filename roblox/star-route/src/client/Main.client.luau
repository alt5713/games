--!strict
--[[
	클라이언트 진입점: 화면을 만들고 컨트롤러를 띄운다.
	StarRoad 게임개발센터 · 별광맥 항로(가칭)
	Net·Store·UI/Make·Controllers/Toast 는 공통 엔진 폴더(roblox/space-collector)의 파일을 재사용한다.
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
local Laser = require(Controllers.Laser)
local Menus = require(Controllers.Menus)
local Toast = require(Controllers.Toast)
local Tutorial = require(Controllers.Tutorial)

local Text = require(ReplicatedStorage.Shared.Game.Locale.Text)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "StarRouteHud"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = player:WaitForChild("PlayerGui")

Hud.mount(screen)
Laser.mount(screen)
Menus.mount(screen)
Toast.mount(screen)
Tutorial.mount(screen)

for _, name in Menus.NAMES do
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
Net.on("LaserResult", function(verdict: string, pressure: number)
	Laser.showResult(verdict, pressure)
end)
Net.on("RaidState", function(raid)
	(Store :: any).raid = raid
	Hud.renderRaid(raid)
end)
Net.on("Leaderboard", function(rows)
	Store.leaderboard = rows or {}
end)

Flight.start()
Laser.start()
Hud.start()
Menus.start()
Tutorial.start()
Effects.start()

player.CameraMinZoomDistance = 16
Net.send("RequestSync")
