--!strict
--[[
	클라이언트 진입점: 화면을 만들고 컨트롤러를 띄운다.
	StarRoad 게임개발센터 · 등불 성채(가칭)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Controllers = script.Parent.Controllers
local Net = require(script.Parent.Net)
local Store = require(script.Parent.Store)
local Theme = require(script.Parent.UI.Theme)

local Animator = require(Controllers.Animator)
local DuelPanel = require(Controllers.DuelPanel)
local Hud = require(Controllers.Hud)
local Input = require(Controllers.Input)
local LanternMenu = require(Controllers.LanternMenu)
local LockOn = require(Controllers.LockOn)
local Localizer = require(Controllers.Localizer)
local ShadowMarker = require(Controllers.ShadowMarker)
local Toast = require(Controllers.Toast)
local TouchControls = require(Controllers.TouchControls)
local TutorialPanel = require(Controllers.TutorialPanel)

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local player = Players.LocalPlayer

-- 언어: Roblox 설정 언어(한국어가 아니면 영어). 등불 메뉴의 언어 버튼으로 바꿀 수 있다.
Strings.setLocale(Strings.localeFor(player.LocaleId))

local screen = Instance.new("ScreenGui")
screen.Name = "CitadelHud"
screen.ResetOnSpawn = false
screen.IgnoreGuiInset = false
screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screen.Parent = player:WaitForChild("PlayerGui")

-- 화면 전체를 (다시) 만든다. 언어를 바꾸면 지우고 새로 그린다.
local function mountAll()
	for _, child in screen:GetChildren() do
		child:Destroy()
	end
	Hud.mount(screen)
	LanternMenu.mount(screen)
	DuelPanel.mount(screen)
	TutorialPanel.mount(screen)
	TouchControls.mount(screen)
	Toast.mount(screen)
end
mountAll()

local FX_COLORS: { [string]: Color3 } = {
	dodge = Color3.fromRGB(230, 230, 255),
	parry = Theme.BLUE,
	guard = Theme.SUB,
	guardBreak = Theme.BAD,
	crit = Theme.ACCENT,
	immune = Theme.SUB,
	no_stamina = Theme.STAMINA,
	no_flask = Theme.SUB,
}

Net.on("StateSync", function(state)
	Store.set("state", state)
end)
Net.on("Signs", function(list)
	Store.set("signs", list or {})
end)
Net.on("Ranking", function(ranking)
	Store.set("ranking", ranking)
end)
Net.on("LanternMenu", function(_data)
	LanternMenu.show("main")
end)
Net.on("Notify", function(key: string, args: { [string]: any }?)
	local color = if key:sub(1, 4) == "err." then Theme.BAD else nil
	Toast.show(Strings.format(key, args), color)
end)

Net.on("CombatFx", function(kind: string, data: { [string]: any })
	if kind == "died" then
		LanternMenu.hide()
		Hud.asleep(data.dropped or 0, data.respawnIn or 3)
	elseif kind == "dealt" then
		Hud.fx(tostring(data.amount or 0), if data.broke then Theme.ACCENT else Theme.TEXT)
	elseif kind == "crit" then
		Hud.fx(Strings.get("fx.crit") .. " " .. tostring(data.amount or 0), Theme.ACCENT)
	elseif kind == "embers" or kind == "recovered" then
		Hud.fx(Strings.format("fx.embers", data), Theme.ACCENT)
	elseif kind == "healed" then
		Hud.fx("+" .. tostring(data.amount or 0), Theme.STAMINA)
	elseif kind == "hit" or kind == "dead" then
		Hud.fx("-" .. tostring(data.damage or 0), Theme.HP)
	elseif kind == "guard" then
		Hud.fx(Strings.get("fx.guard") .. " -" .. tostring(data.damage or 0), FX_COLORS.guard)
	else
		if kind == "parry" then
			Input.clearBusy()
		end
		local key = "fx." .. kind
		if Strings.has(key) then
			Hud.fx(Strings.get(key), FX_COLORS[kind])
		end
	end
end)

-- 지금 내가 참가 중인 보스전. 다른(지난) 보스전의 늦은 신호는 버린다.
local currentFightId: string? = nil

Net.on("BossCue", function(cue: { [string]: any })
	local kind = cue.kind
	if kind == "start" then
		currentFightId = cue.fightId
	elseif kind == "sync" then
		currentFightId = if cue.inFight then cue.fightId else nil
		if not cue.inFight then
			Hud.clearBanner()
		end
		return
	elseif kind == "end" then
		if cue.fightId == currentFightId then
			currentFightId = nil
		end
		Hud.clearBanner()
		return
	elseif cue.fightId ~= nil and cue.fightId ~= currentFightId then
		return
	end
	if kind == "imminent" then
		-- 판정 직전 "지금!" — 빨강은 구르기, 노랑은 막기·쳐내기
		local color = if cue.color == "red" then Theme.RED else Theme.YELLOW
		Hud.fx(Strings.get(if cue.color == "red" then "cue.now_roll" else "cue.now_block"), color)
		return
	end
	if kind == "telegraph" then
		local color = if cue.color == "red" then Theme.RED else Theme.YELLOW
		Hud.banner(
			Strings.get("pattern." .. tostring(cue.pattern)),
			Strings.get("hint." .. tostring(cue.color)),
			color,
			(cue.duration or 1) + 0.2
		)
	elseif kind == "start" then
		Hud.banner(
			Strings.get("cue.start"),
			Strings.format("ui.today_mod", { mod = Strings.get("mod." .. tostring(cue.modifier)) }),
			Theme.ACCENT,
			2.2
		)
	elseif kind == "intro" then
		Hud.banner(Strings.get("boss.name"), nil, Theme.BOSS, cue.duration or 2)
	elseif kind == "transition" then
		Hud.banner(Strings.get("cue.transition"), Strings.get("hint.yellow"), Theme.RED, cue.duration or 3)
		Hud.shake(cue.duration or 3)
	elseif kind == "victory" then
		local sub = if cue.time then Strings.format("msg.run_time", { time = cue.time }) else nil
		Hud.banner(Strings.get("cue.victory"), sub, Theme.ACCENT, 4)
	else
		local key = "cue." .. tostring(kind)
		if Strings.has(key) then
			Hud.banner(Strings.get(key), nil, if kind == "phase2" then Theme.RED else Theme.BLUE, 1.4)
		end
	end
end)

Net.on("Duel", function(data: { [string]: any })
	DuelPanel.onDuel(data)
	local kind = data.kind
	if kind == "countdown" then
		Hud.banner(Strings.get("cue.duel_countdown"), Strings.get("hint.duel"), Theme.BLUE, data.seconds or 3)
	elseif kind == "fight" then
		Hud.banner(Strings.get("cue.duel_fight"), nil, Theme.ACCENT, 1.2)
	end
end)

Input.onLockToggle(LockOn.toggle)

Hud.start()
LanternMenu.start()
Input.start()
LockOn.start()
Animator.start()
ShadowMarker.start()
DuelPanel.start()
TutorialPanel.start()
TouchControls.start()
Localizer.start()

Store.subscribe("locale", function(locale: string)
	if locale == Strings.getLocale() then
		return
	end
	Strings.setLocale(locale)
	mountAll()
	Localizer.applyAll(workspace:FindFirstChild("Citadel"))
	if Store.state then
		Store.set("state", Store.state)
	end
end)

Net.send("RequestSync")
