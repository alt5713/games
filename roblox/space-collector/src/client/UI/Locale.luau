--!strict
--[[
	화면 고정 글자(버튼 이름 등)를 지금 언어로 다시 쓰기 위한 작은 묶음.
	Locale.bind(버튼, "ui.sell") 로 묶어 두면 Locale.toggle() 때 바로 바뀐다.
	상태에서 그리는 글자(HUD 숫자·메뉴 내용)는 Store 를 다시 그려서 바뀐다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Strings = require(ReplicatedStorage.Shared.Game.Locale.Strings)

local Locale = {}

local bound: { { target: any, key: string } } = {}
local listeners: { () -> () } = {}

function Locale.bind<T>(target: T, key: string): T
	(target :: any).Text = Strings.get(key)
	table.insert(bound, { target = target, key = key })
	return target
end

function Locale.onChanged(fn: () -> ())
	table.insert(listeners, fn)
end

function Locale.set(language: string)
	Strings.setLanguage(language)
	for _, entry in bound do
		if entry.target.Parent ~= nil then
			entry.target.Text = Strings.get(entry.key)
		end
	end
	for _, fn in listeners do
		task.spawn(fn)
	end
end

function Locale.toggle()
	Locale.set(if Strings.language() == "ko" then "en" else "ko")
end

-- Roblox 로캘(LocalizationService.RobloxLocaleId)로 처음 언어를 고른다
function Locale.detect(localeId: string?)
	Strings.setLanguage(Strings.languageFor(localeId))
end

return Locale
