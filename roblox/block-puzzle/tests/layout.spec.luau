--[[
	폴리싱 Phase 6 테스트: 모바일 터치 배치(버튼 크기·겹침·화면 안) — 작은 휴대폰부터 태블릿까지.
]]

return function()
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Layout = require(Shared.Game.Layout)

	-- 예시 기기 화면(Roblox 뷰포트 크기, 가로·세로)
	local VIEWPORTS = {
		{ 667, 375 }, -- 작은 휴대폰 가로
		{ 740, 360 }, -- 안드로이드 휴대폰 가로
		{ 844, 390 }, -- 최신 휴대폰 가로
		{ 932, 430 }, -- 큰 휴대폰 가로
		{ 375, 667 }, -- 작은 휴대폰 세로
		{ 390, 844 }, -- 최신 휴대폰 세로
		{ 1024, 768 }, -- 태블릿 가로
		{ 768, 1024 }, -- 태블릿 세로
	}

	local function label(v)
		return ("%dx%d"):format(v[1], v[2])
	end

	describe("touch layout", function()
		for _, v in VIEWPORTS do
			it(("%s: touch targets are big enough"):format(label(v)), function()
				local layout = Layout.touch(v[1], v[2])
				for _, key in Layout.PRIMARY_KEYS do
					local r = layout.buttons[key]
					expect(r.w >= Layout.PRIMARY_MIN and r.h >= Layout.PRIMARY_MIN).to.equal(true)
				end
				for key, r in layout.buttons do
					if not table.find(Layout.PRIMARY_KEYS, key) then
						expect(r.w >= Layout.SECONDARY_MIN and r.h >= Layout.SECONDARY_MIN).to.equal(true)
					end
				end
				for _, r in layout.more do
					expect(r.w >= Layout.SECONDARY_MIN and r.h >= Layout.SECONDARY_MIN).to.equal(true)
				end
				expect(layout.trayCell.w >= 80 and layout.trayCell.h >= 80).to.equal(true)
			end)

			it(("%s: nothing overlaps and everything is on screen"):format(label(v)), function()
				local w, h = v[1], v[2]
				local layout = Layout.touch(w, h)
				local rects = { tray = layout.tray, info = layout.info }
				for key, r in layout.buttons do
					rects[key] = r
				end
				local names = {}
				for key, r in rects do
					table.insert(names, key)
					if not Layout.inside(r, w, h) then
						error(("%s is off screen on %s"):format(key, label(v)))
					end
					expect(r.y >= Layout.TOP_INSET).to.equal(true)
				end
				table.sort(names)
				for i = 1, #names do
					for j = i + 1, #names do
						if Layout.overlaps(rects[names[i]], rects[names[j]]) then
							error(("%s overlaps %s on %s"):format(names[i], names[j], label(v)))
						end
					end
				end
				-- 더보기 패널 안 버튼끼리도 안 겹치고 패널·화면 안에 있다
				local more = {}
				for _, r in layout.more do
					expect(Layout.inside(r, w, h)).to.equal(true)
					table.insert(more, r)
				end
				for i = 1, #more do
					for j = i + 1, #more do
						expect(Layout.overlaps(more[i], more[j])).to.equal(false)
					end
				end
				-- 패널이 열려도 늘 보이는 버튼(놓기·돌리기·위층·되돌리기·더보기 등)과 트레이는 가리지 않는다
				expect(Layout.inside(layout.morePanel, w, h)).to.equal(true)
				for key, r in layout.buttons do
					if Layout.overlaps(layout.morePanel, r) then
						error(("more panel covers %s on %s"):format(key, label(v)))
					end
				end
				expect(Layout.overlaps(layout.morePanel, layout.tray)).to.equal(false)
			end)
		end

		it("place sits in the bottom-right thumb corner", function()
			local layout = Layout.touch(844, 390)
			local place = layout.buttons.place
			for key, r in layout.buttons do
				if key ~= "place" and key ~= "more" then
					expect(place.x + place.w >= r.x + r.w).to.equal(true)
					expect(place.y + place.h >= r.y + r.h).to.equal(true)
				end
			end
		end)

		it("portrait puts the tray across the full width at the bottom", function()
			local layout = Layout.touch(390, 844)
			expect(layout.portrait).to.equal(true)
			expect(layout.tray.w).to.equal(390 - 2 * Layout.MARGIN)
			expect(layout.tray.y > layout.buttons.place.y).to.equal(true)
		end)

		it("bigger screens get bigger (but capped) buttons", function()
			local small = Layout.touch(667, 375)
			local big = Layout.touch(1024, 768)
			expect(big.primary >= small.primary).to.equal(true)
			expect(big.primary <= Layout.PRIMARY_MAX).to.equal(true)
		end)
	end)
end
