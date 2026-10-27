--!strict
-- MarketplaceService 모킹
local Signal = require("./Signal")

local MarketplaceService = {}

function MarketplaceService.new()
	local svc = {
		ProcessReceipt = nil :: any,
		PromptGamePassPurchaseFinished = Signal.new(),
		PromptProductPurchaseFinished = Signal.new(),
		PromptPremiumPurchaseFinished = Signal.new(),
		owned = {} :: { [string]: boolean }, -- "userId:passId"
		ownCalls = 0,
		failOwnership = false,
		prompts = {} :: { { kind: string, userId: number, id: number } },
	}
	function svc.UserOwnsGamePassAsync(self, userId: number, passId: number)
		self.ownCalls += 1
		if self.failOwnership then
			error("MockMarketplace: HTTP 500")
		end
		return self.owned[userId .. ":" .. passId] == true
	end
	function svc.PromptGamePassPurchase(self, player, passId: number)
		table.insert(self.prompts, { kind = "pass", userId = player.UserId, id = passId })
	end
	function svc.PromptProductPurchase(self, player, productId: number)
		table.insert(self.prompts, { kind = "product", userId = player.UserId, id = productId })
	end
	function svc.PromptPremiumPurchase(self, player)
		table.insert(self.prompts, { kind = "premium", userId = player.UserId, id = 0 })
	end
	return svc
end

return MarketplaceService
