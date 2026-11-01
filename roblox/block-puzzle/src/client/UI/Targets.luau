--!strict
--[[
	온보딩 화살표가 가리킬 UI 를 이름으로 등록해 두는 곳(Game/Onboarding.TARGETS 와 같은 이름).
	화면을 다시 만들면(언어 바꾸기) 새 버튼으로 덮어쓴다.
]]

local Targets = {}

local registry: { [string]: GuiObject } = {}

function Targets.set(name: string, gui: GuiObject?)
	if gui then
		registry[name] = gui
	else
		registry[name] = nil
	end
end

function Targets.get(name: string): GuiObject?
	local gui = registry[name]
	if gui and gui.Parent ~= nil and gui.Visible then
		return gui
	end
	return nil
end

function Targets.clear()
	registry = {}
end

return Targets
