--!strict
--[[
	상점: 게임 패스·개발자 상품·Premium. 편의·외형 상품만 있고 유료 뽑기·재화 판매는 없다.
	가격은 ID 가 설정되면 GetProductInfo 의 실제 가격, 아니면 Config 의 예시 가격에 "(예시)" 라벨.
	구매 창은 Roblox 기본 프롬프트이며, 지급은 서버(ProcessReceipt)가 한다.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Monetization.Config)
local Premium = require(ReplicatedStorage.Shared.Monetization.Premium)

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)
local HudController = require(script.Parent.HudController)
local StateController = require(script.Parent.StateController)

local ShopController = {}

local t = StateController.t
local player = Players.LocalPlayer

local priceCache: { [string]: number } = {}
local sessionStart = os.clock()
local premiumHighlighted = false

local function priceText(kind: "pass" | "product", item: any, onResolved: (string) -> ()): string
	if not Config.isConfigured(item.id) then
		return t("ui.price_sample", { price = item.priceSample })
	end
	local cacheKey = kind .. item.id
	if priceCache[cacheKey] then
		return t("ui.price", { price = priceCache[cacheKey] })
	end
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(
				item.id,
				if kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product
			)
		end)
		if ok and info and info.PriceInRobux then
			priceCache[cacheKey] = info.PriceInRobux
			onResolved(t("ui.price", { price = info.PriceInRobux }))
		end
	end)
	return t("ui.price", { price = item.priceSample })
end

local function sectionTitle(parent: Instance, text: string, order: number)
	Components.label({
		Text = text,
		Size = UDim2.new(1, 0, 0, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.Accent,
		LayoutOrder = order,
		ZIndex = 11,
		Parent = parent,
	})
end

local function itemRow(
	parent: Instance,
	order: number,
	name: string,
	desc: string,
	price: string,
	owned: boolean,
	enabled: boolean,
	onBuy: () -> ()
): TextButton
	local row = Components.row(parent, 84, order)
	Components.padding(8).Parent = row
	Components.label({
		Text = name,
		Size = UDim2.new(1, -150, 0, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = row,
	})
	Components.label({
		Text = desc,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, -150, 0, 36),
		Font = Theme.FontBody,
		MaxTextSize = 18,
		TextColor3 = Theme.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 12,
		Parent = row,
	})
	local button = Components.button(if owned then t("ui.owned") else price, onBuy, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(140, Theme.TouchSize),
		ZIndex = 12,
	})
	Components.setEnabled(button, enabled and not owned, if owned then Theme.Good else Theme.Accent)
	if owned then
		button.BackgroundColor3 = Theme.Good
	end
	button.Parent = row
	return button
end

function ShopController.build(screen: ScreenGui)
	local panel = Components.panel(screen, t("ui.shop"), t("ui.close"))
	HudController.registerPanel("shop", panel)

	local function render()
		local snapshot = StateController.snapshot
		local ownedPasses = {}
		for _, key in snapshot.passes or {} do
			ownedPasses[key] = true
		end
		Components.clear(panel.content)
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end

		sectionTitle(panel.content, t("shop.passes"), nextOrder())
		for _, pass in Config.sorted(Config.GamePasses) do
			local button
			button = itemRow(
				panel.content,
				nextOrder(),
				t(pass.nameKey),
				t(pass.descKey),
				priceText("pass", pass, function(text)
					if button and not ownedPasses[pass.key] then
						button.Text = text
					end
				end),
				ownedPasses[pass.key] == true,
				Config.isConfigured(pass.id),
				function()
					MarketplaceService:PromptGamePassPurchase(player, pass.id)
				end
			)
		end

		sectionTitle(panel.content, t("shop.products"), nextOrder())
		for _, product in Config.sorted(Config.Products) do
			local button
			button = itemRow(
				panel.content,
				nextOrder(),
				t(product.nameKey),
				t(product.descKey),
				priceText("product", product, function(text)
					if button then
						button.Text = text
					end
				end),
				false,
				Config.isConfigured(product.id),
				function()
					MarketplaceService:PromptProductPurchase(player, product.id)
				end
			)
		end

		-- Premium (구독은 Roblox 의 Premium 이며 이 게임이 판매하는 구독 상품은 없다)
		-- Premium Payouts 친화: 혜택(편의·외형)을 목록으로 보여 주고, 조건이 맞으면 세션당 한 번 줄을 강조한다(팝업 없음).
		local tutorial = snapshot.tutorial
		local highlight = Premium.shouldHighlight({
			isPremium = snapshot.premium == true,
			tutorialDone = tutorial ~= nil and not tutorial.active,
			sessionSeconds = os.clock() - sessionStart,
			shownThisSession = premiumHighlighted,
		})
		if highlight then
			premiumHighlighted = true
		end
		local perks = {}
		for _, perk in Premium.PERKS do
			table.insert(perks, "· " .. t(perk.textKey))
		end
		Components.label({
			Text = (if highlight then t("ui.premium_highlight") .. "\n" else "") .. table.concat(perks, "  "),
			Size = UDim2.new(1, -8, 0, if highlight then 56 else 30),
			Font = Theme.FontBody,
			TextColor3 = if highlight then Theme.Warn else Theme.TextDim,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = nextOrder(),
			ZIndex = 11,
			Parent = panel.content,
		})
		local premiumRow = Components.row(panel.content, Theme.TouchSize + 16, nextOrder())
		Components.padding(8).Parent = premiumRow
		Components.label({
			Text = t("ui.premium_perk"),
			Size = UDim2.new(1, -190, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 12,
			Parent = premiumRow,
		})
		local premiumButton = Components.button(
			if snapshot.premium then t("ui.owned") else t("ui.premium_get"),
			function()
				MarketplaceService:PromptPremiumPurchase(player)
			end,
			{
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(180, Theme.TouchSize),
				ZIndex = 12,
			}
		)
		Components.setEnabled(premiumButton, not snapshot.premium, Theme.Warn)
		premiumButton.Parent = premiumRow

		-- 수익화 정책 안내: 유료 뽑기·재화 판매 없음, 가격 미정이면 예시 표시
		local policy = Components.label({
			Text = t("shop.policy"),
			Size = UDim2.new(1, -8, 0, 56),
			Font = Theme.FontBody,
			TextColor3 = Theme.TextDim,
			LayoutOrder = nextOrder(),
			ZIndex = 11,
			Parent = panel.content,
		})
		policy.TextWrapped = true
	end

	local lastPasses = ""
	StateController.changed:Connect(function(snapshot)
		-- 보유 상태가 바뀔 때만 다시 그린다(매초 다시 만들지 않음).
		local key = table.concat(snapshot.passes or {}, ",") .. tostring(snapshot.premium)
		if key ~= lastPasses then
			lastPasses = key
			render()
		end
	end)
	render()
end

return ShopController
