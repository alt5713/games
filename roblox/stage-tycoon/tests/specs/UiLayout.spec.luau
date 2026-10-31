-- Phase 6: 모바일 터치 크기·화면 배율·월드 문구 현지화
return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local TouchTarget = require(ReplicatedStorage.Shared.UI.TouchTarget)
	local WorldText = require(ReplicatedStorage.Shared.Locale.WorldText)

	describe("TouchTarget", function()
		it("keeps buttons at least 48px on the smallest scale", function()
			expect(TouchTarget.isLargeEnough(TouchTarget.SIZE)).to.equal(true)
			expect(TouchTarget.isLargeEnough(56)).to.equal(false)
			expect(TouchTarget.physical(TouchTarget.SIZE, TouchTarget.MIN_SCALE) >= 48).to.equal(true)
		end)

		it("scales for common screens within bounds", function()
			-- 휴대폰 가로(844x390), 태블릿(1024x768), 데스크톱(1920x1080)
			expect(TouchTarget.scaleFor(Vector2.new(844, 390))).to.equal(TouchTarget.MIN_SCALE)
			expect(TouchTarget.scaleFor(Vector2.new(1024, 768))).to.be.near(0.8)
			expect(TouchTarget.scaleFor(Vector2.new(1920, 1080))).to.equal(TouchTarget.MAX_SCALE)
		end)

		it("wraps the 7-button bar onto two rows only on narrow screens", function()
			local width, gap = TouchTarget.SIZE + 30, 6
			expect(TouchTarget.barRows(7, width, gap, 844, 0.75)).to.equal(1)
			expect(TouchTarget.barRows(7, width, gap, 390, 0.75)).to.equal(2)
		end)
	end)

	describe("WorldText", function()
		local function fakeLabel()
			local attributes = {}
			return {
				Text = "",
				SetAttribute = function(_, name, value)
					attributes[name] = value
				end,
				GetAttribute = function(_, name)
					return attributes[name]
				end,
			}
		end

		it("composes names with cost and level", function()
			expect(WorldText.compose("en", "b.dropper_mic")).to.equal("Busking Mic")
			expect(WorldText.compose("ko", "b.conveyor_basic", 25)).to.equal("응원 레일\n25 팬")
			expect(WorldText.compose("en", "t.dotori", nil, 3)).to.equal("Acorn Lv.3")
		end)

		it("relocalizes a server-built label for each viewer", function()
			local label = fakeLabel()
			WorldText.apply(label, "ko", "b.conveyor_basic", 25)
			expect(label.Text).to.equal("응원 레일\n25 팬")
			expect(WorldText.relocalize(label, "en")).to.equal(true)
			expect(label.Text).to.equal("Cheer Rail\n25 Fans")
			expect(WorldText.relocalize(fakeLabel(), "en")).to.equal(false)
		end)

		it("appends the local pad state line (Phase 2 quality)", function()
			local label = fakeLabel()
			WorldText.apply(label, "ko", "b.conveyor_basic", 25)
			label:SetAttribute(WorldText.STATE, "팬 5 더 필요")
			WorldText.relocalize(label, "ko")
			expect(label.Text).to.equal("응원 레일\n25 팬\n팬 5 더 필요")
		end)
	end)
end
