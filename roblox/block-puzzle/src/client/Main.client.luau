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
local Fx = require(Controllers.Fx)
local Onboarding = require(Controllers.Onboarding)
local Hud = require(Controllers.Hud)
local Menus = require(Controllers.Menus)
local Toast = require(Controllers.Toast)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local player = Players.LocalPlayer

-- 언어: 계정 언어(LocaleId)가 한국어면 한국어, 아니면 영어. 메뉴의 언어 버튼으로 바꿀 수 있다.
Strings.setLanguage(Strings.languageFor(player.LocaleId))

local screen: ScreenGui? = nil

-- 화면 전체를 만든다(언어를 바꾸면 다시 만든다 — 각 컨트롤러의 mount 는 화면만 만든다).
local function build()
	if screen then
		screen:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "WorkshopHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	screen = gui
	Hud.mount(gui)
	Builder.mount(gui)
	Menus.mount(gui)
	Toast.mount(gui)
	Fx.mount(gui)
	Onboarding.mount(gui)
end

build()

for _, name in { "levels", "rewards", "challenges", "versus", "showcase", "skins", "shop" } do
	Hud.onMenu(name, function()
		Menus.open(name)
	end)
end
Hud.onMenu("invite", Menus.inviteFriends)
Hud.onMenu("language", function()
	Strings.setLanguage(if Strings.language() == "ko" then "en" else "ko")
	build()
	Builder.relayout()
	if Store.state then
		Hud.render(Store.state)
	end
	Builder.setBoard(Store.board)
	Hud.setPlaying(Store.board ~= nil)
end)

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
	local isError = key:sub(1, 4) == "err."
	local color = if isError then Theme.BAD else nil
	if isError then
		Fx.sound("error")
	elseif key == "tut.advanced" or key == "tut.done" or key == "msg.daily_reward" then
		Fx.sound("reward")
	end
	-- 서버가 레벨 id 를 같이 보내면 지금 언어의 레벨 이름으로 바꾼다
	if args and type(args.levelId) == "string" and type(args.name) == "string" then
		args.name = Strings.named("level", args.levelId, args.name)
	end
	Toast.show(Strings.format(key, args), color)
end)
Net.on("VersusState", function(state)
	Store.set("versus", state)
end)
Net.on("VersusInvited", function(data)
	Menus.showInvite(data)
end)
Net.on("Welcome", function(data)
	Menus.showWelcome(data)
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
Onboarding.setProvider(function()
	local status = Menus.status()
	return {
		menuOpen = status.menuOpen,
		resultOpen = status.resultOpen,
		hasNextLevel = status.hasNextLevel,
		selected = Builder.hasSelection(),
	}
end)
Onboarding.start()

Net.send("RequestSync")
