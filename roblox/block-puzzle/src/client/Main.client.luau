--!strict
--[[
	클라이언트 진입점: 화면을 만들고 컨트롤러를 띄운다.
	StarRoad 게임개발센터 · 쌓아쌓아 공방(가칭)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Controllers
local Net = require(script.Parent.Net)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.UI.Theme)

local Builder = require(Controllers.Builder)
local CameraRig = require(Controllers.CameraRig)
local Hud = require(Controllers.Hud)
local Menus = require(Controllers.Menus)
local Toast = require(Controllers.Toast)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local player = Players.LocalPlayer

local screen = Instance.new("ScreenGui")
screen.Name = "WorkshopHud"
screen.ResetOnSpawn = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = player:WaitForChild("PlayerGui")

Hud.mount(screen)
Builder.mount(screen)
Menus.mount(screen)
Toast.mount(screen)

for _, name in { "levels", "challenges", "versus", "showcase", "skins", "shop" } do
	Hud.onMenu(name, function()
		Menus.open(name)
	end)
end
Hud.onMenu("invite", Menus.inviteFriends)

Net.on("StateSync", function(state)
	Store.set("state", state)
end)
Net.on("BoardSync", function(board)
	Store.set("board", board)
	Builder.setBoard(board)
	Hud.setPlaying(board ~= nil)
end)
Net.on("Hint", function(hint)
	Builder.showHint(hint)
end)
Net.on("Result", function(result)
	Menus.showResult(result)
end)
Net.on("Notify", function(key: string, args: { [string]: any }?)
	local color = if key:sub(1, 4) == "err." then Theme.BAD else nil
	Toast.show(Strings.format(key, args), color)
end)
Net.on("VersusState", function(state)
	Store.set("versus", state)
end)
Net.on("VersusInvited", function(data)
	Menus.showInvite(data)
end)
Net.on("Showcase", function(list)
	Store.set("showcase", list or {})
end)
Net.on("Leaderboard", function(board)
	Store.set("leaderboard", board)
end)

CameraRig.start()
Builder.start()
Hud.start()
Menus.start()

Net.send("RequestSync")
