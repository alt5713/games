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
local DailyPanel = require(Controllers.DailyPanel)
local DuelPanel = require(Controllers.DuelPanel)
local ActionBar = require(Controllers.ActionBar)
local Guide = require(Controllers.Guide)
local Hud = require(Controllers.Hud)
local Input = require(Controllers.Input)
local Juice = require(Controllers.Juice)
local LanternMenu = require(Controllers.LanternMenu)
local LockOn = require(Controllers.LockOn)
local Localizer = require(Controllers.Localizer)
local ShadowMarker = require(Controllers.ShadowMarker)
local Toast = require(Controllers.Toast)
local TouchControls = require(Controllers.TouchControls)
local TutorialPanel = require(Controllers.TutorialPanel)

local FeelLogic = require(ReplicatedStorage.Shared.Game.Feel)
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
	ActionBar.clear()
	Hud.mount(screen)
	DailyPanel.mount(screen)
	LanternMenu.mount(screen)
	DuelPanel.mount(screen)
	TutorialPanel.mount(screen)
	Guide.mount(screen)
	TouchControls.mount(screen)
	ActionBar.mount(screen)
	Toast.mount(screen)
	Juice.mount(screen)
end
mountAll()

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
	-- 등불 점화·휴식·강해지기 등은 소리와 불씨 조각으로 한 번 더 알려 준다(Phase 2)
	local sound, particles = FeelLogic.notifyCue(key)
	Juice.sound(sound)
	if particles then
		Juice.particles(particles)
	end
	if key == "msg.level_up" then
		Juice.punch(Hud.targets().level, "level_up")
	end
end)

Net.on("CombatFx", function(kind: string, data: { [string]: any })
	if kind == "died" then
		LanternMenu.hide()
		Hud.asleep(data.dropped or 0, data.respawnIn or 3)
		Juice.sound("asleep")
		return
	end
	if kind == "parry" then
		Input.clearBusy()
	end
	-- 숫자 팝업·사운드·HUD 펀치·파티클은 Shared/Game/Feel 이 정한다(tests/feel.spec)
	local plan = FeelLogic.combatFx(kind, data)
	local text = plan.number or ""
	if plan.textKey and Strings.has(plan.textKey) then
		local words = Strings.format(plan.textKey, plan.args)
		text = if plan.number then words .. " " .. plan.number else words
	end
	Juice.playFx(plan, text, Hud.targets())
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
	-- 예고음·흔들림·번쩍임(Phase 2): 노랑 = 칼 뽑는 소리, 빨강 = 낮은 북 두 번, "지금!" = 높은 핑
	local plan = FeelLogic.bossCue(kind, cue)
	if plan.sound then
		Juice.sound(plan.sound)
	end
	if plan.punch then
		Juice.punch(nil, plan.punch)
	end
	if plan.flash then
		Juice.flash(if kind == "victory" then Theme.ACCENT else Theme.RED)
	end
	if kind == "imminent" then
		-- 판정 직전 "지금!" — 빨강은 구르기, 노랑은 막기·쳐내기
		Juice.popup(Strings.get(plan.textKey or "cue.now_block"), plan.popup)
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
DailyPanel.start()
TutorialPanel.start()
Guide.start()
TouchControls.start()
ActionBar.start()
Juice.start()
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
