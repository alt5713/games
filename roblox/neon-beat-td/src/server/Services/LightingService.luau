--!strict
-- shared/World/LightingConfig 를 Lighting 서비스에 적용 (서버 부팅 시 한 번). 효과는 이름으로 하나씩만 만든다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LightingConfig = require(ReplicatedStorage.Shared.World.LightingConfig)

local LightingService = {}

-- 반환: 적용한 속성 수 (Lighting 이 아닌 대상이면 실패한 속성은 건너뛴다)
function LightingService.apply(lighting: Instance): number
	local applied = 0
	for key, value in LightingConfig.PROPERTIES do
		local target: any = lighting
		local ok = pcall(function()
			target[key] = value
		end)
		if ok then
			applied += 1
		end
	end
	for _, effect in LightingConfig.EFFECTS do
		local inst = lighting:FindFirstChild(effect.name)
		if not inst then
			local ok, created = pcall(Instance.new, effect.className)
			if ok and created then
				created.Name = effect.name
				created.Parent = lighting
				inst = created
			end
		end
		if inst then
			local target: any = inst
			for key, value in effect.props do
				pcall(function()
					target[key] = value
				end)
			end
		end
	end
	return applied
end

return LightingService
