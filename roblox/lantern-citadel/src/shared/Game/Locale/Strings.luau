--!strict
--[[
	화면 문구(한국어). 서버는 키만 보내고 클라이언트가 문구로 바꾼다. {name} 자리에 값을 넣는다.
	레퍼런스 게임 이름·고유 용어는 쓰지 않는다. 쓰러짐은 "잠들었어요"로 순화한다.
]]

local Strings = {}

Strings.GAME_TITLE = "등불 성채"
Strings.STUDIO = "StarRoad 게임개발센터"

local texts: { [string]: string } = {
	-- 공통 알림
	["err.rate_limited"] = "조금 천천히 눌러 주세요.",
	["err.need_lantern"] = "등불 가까이에서만 할 수 있어요.",
	["err.in_fight"] = "보스와 싸우는 중에는 할 수 없어요.",
	["err.shortcut_wrong_side"] = "이 문은 안쪽에서만 열 수 있어요. 다른 길로 돌아가 보세요!",
	["msg.door_opened"] = "태엽 문이 천천히 열렸어요.",
	["msg.shortcut_opened"] = "지름길이 열렸어요! 이제 등불에서 바로 올 수 있어요.",
	["msg.purchase_thanks"] = "고마워요! 바로 적용했어요.",
	["shop.busy"] = "보스전이 끝난 뒤 등불에서 볼 수 있어요.",
	["shop.owned"] = "이미 가지고 있어요.",
	["shop.not_ready"] = "아직 준비 중인 상품이에요.",

	-- 등불
	["msg.lantern_first"] = "등불이 다시 켜졌어요! 쓰러지면 여기서 깨어나요.",
	["msg.rested"] = "등불 곁에서 쉬었어요. 체력과 물약이 가득 찼어요.",
	["err.rest_dead"] = "지금은 쉴 수 없어요.",
	["err.rest_boss"] = "보스와 싸우는 중에는 쉴 수 없어요.",
	["err.rest_combat"] = "적과 싸우는 중이에요. 잠깐 떨어진 뒤 쉬어요.",
	["err.rest_unknown"] = "등불 가까이에서만 쉴 수 있어요.",
	["msg.level_up"] = "더 강해졌어요! 등불지기 레벨 {level}",
	["err.level_max"] = "이미 최고 레벨이에요.",
	["err.level_embers"] = "불씨가 모자라요.",
	["msg.banked"] = "불씨 {amount}개를 등불에 맡겼어요. 쓰러져도 안 잃어요.",
	["msg.shadow_recovered"] = "불씨 그림자를 되찾았어요! +{amount}",
	["msg.slot_selected"] = "{slot}번 등불지기로 바꿨어요.",
	["err.slot_locked"] = "추가 저장 슬롯이 필요해요.",
	["err.slot_range"] = "없는 슬롯이에요.",
	["err.slot_party"] = "협동 중에는 슬롯을 바꿀 수 없어요.",
	["err.cosmetic_unknown"] = "알 수 없는 외형이에요.",
	["err.cosmetic_not_owned"] = "아직 없는 외형이에요.",

	-- 협동
	["msg.sign_placed"] = "도움 표식을 놓았어요. 누군가 부르면 그 사람 곁으로 가요.",
	["msg.sign_removed"] = "도움 표식을 거뒀어요.",
	["err.party_in_party"] = "이미 다른 등불지기를 돕는 중이에요.",
	["err.party_hosting"] = "도우미를 부른 상태에서는 표식을 놓을 수 없어요.",
	["err.party_self"] = "나를 부를 수는 없어요.",
	["err.party_no_sign"] = "그 등불지기는 지금 부를 수 없어요.",
	["err.party_full"] = "도우미는 2명까지 부를 수 있어요.",
	["err.party_host_is_helper"] = "다른 사람을 돕는 중에는 부를 수 없어요.",
	["msg.summoned_helper"] = "{name}님이 도우러 왔어요!",
	["msg.summoned_by"] = "{name}님의 부름을 받았어요. 함께 보스를 쓰러뜨려요!",
	["msg.helper_left"] = "{name}님이 돌아갔어요.",
	["msg.party_ended"] = "협동이 끝났어요.",
	["msg.helper_sent_home"] = "잠들어서 내 등불로 돌아왔어요. 도와줘서 고마워요!",
	["msg.helper_no_reward"] = "이번에는 보스를 거의 못 때려서 불씨 보상이 없어요. 다음엔 함께 싸워요!",

	-- 첫 세션(튜토리얼·추천 목표·출석·친구)
	["tutorial.light"] = "튜토리얼 1/3 · 등불에 다가가 E 를 눌러 쉬어요",
	["tutorial.moves"] = "튜토리얼 2/3 · 약공격 {lights}/{needLights} · 구르기 {rolls}/{needRolls}",
	["tutorial.fight"] = "튜토리얼 3/3 · 회랑의 적 하나를 쓰러뜨려요 (노랑은 막기, 빨강은 구르기)",
	["msg.tutorial_step"] = "튜토리얼 {step}단계 끝! 잘했어요.",
	["msg.tutorial_done"] = "튜토리얼 완료! 불씨 +{amount}",
	["goal.cloister"] = "다음 목표 · 안뜰 서쪽 등나무 회랑의 등불을 켜요",
	["goal.midboss"] = "다음 목표 · 등나무 회랑의 풍향계 기사를 쓰러뜨려요",
	["goal.ante"] = "다음 목표 · 종탑 위 태엽 문을 지나 대기실 등불을 켜요",
	["goal.boss"] = "다음 목표 · 빛의 장막 너머 태엽 파수꾼에게 도전해요",
	["msg.daily_claimed"] = "등불 출석 {slot}번째 도장! 불씨 +{amount}",
	["msg.daily_claimed_cosmetic"] = "등불 출석 7번째 도장! 불씨 +{amount}, 등불 도장 망토를 받았어요",
	["msg.friend_bonus"] = "친구와 함께 왔어요! 우정 별빛 망토를 받았어요(외형만)",
	["ui.daily"] = "등불 출석 {stamps}번 · 다음 도장 {next}/{total}칸",
	["ui.daily_today"] = "오늘 도장을 받았어요. 내일 또 와요!",
	["ui.invite"] = "친구 초대",
	["ui.invite_note"] = "친구와 같이 놀면 둘 다 우정 별빛 망토(외형)를 받아요.",

	-- 결투(동의 구역 PvP)
	["msg.pvp_on"] = "결투 신청을 받아요. 결투장 안에서만 겨룰 수 있어요.",
	["msg.pvp_off"] = "결투 신청을 받지 않아요.",
	["err.pvp_new_player"] = "결투는 조금 더 모험한 뒤에 켤 수 있어요.",
	["err.pvp_need_boss"] = "태엽 파수꾼을 한 번 쓰러뜨리면 결투를 켤 수 있어요.",
	["msg.duel_sent"] = "{name}님에게 결투를 신청했어요.",
	["msg.duel_declined"] = "{name}님이 지금은 결투를 원하지 않아요.",
	["msg.duel_win"] = "결투에서 이겼어요! 잃은 것은 없어요.",
	["msg.duel_lose"] = "결투에서 졌어요. 잃은 것은 없어요. 좋은 승부였어요!",
	["msg.duel_draw"] = "결투가 무승부로 끝났어요.",
	["err.duel_self"] = "나와는 결투할 수 없어요.",
	["err.duel_busy"] = "지금은 결투를 신청할 수 없어요.",
	["err.duel_off"] = "먼저 등불 메뉴에서 결투 받기를 켜 주세요.",
	["err.duel_new_player"] = "결투는 조금 더 모험한 뒤에 할 수 있어요.",
	["err.duel_need_boss"] = "태엽 파수꾼을 한 번 쓰러뜨리면 결투할 수 있어요.",
	["err.duel_ring"] = "결투장 안에서만 신청할 수 있어요.",
	["err.duel_target_unavailable"] = "그 등불지기는 지금 결투를 받을 수 없어요.",
	["err.duel_level_gap"] = "레벨 차이가 너무 커서 결투할 수 없어요.",
	["err.duel_cooldown"] = "같은 등불지기에게는 잠시 뒤에 다시 신청할 수 있어요.",
	["err.duel_blocked"] = "그 등불지기는 지금 결투를 원하지 않아요.",
	["err.duel_no_request"] = "받은 결투 신청이 없어요.",

	-- 보스
	["boss.name"] = "태엽 파수꾼",
	["boss.phase2_name"] = "끝까지 감긴 태엽 파수꾼",
	["err.boss_busy"] = "다른 등불지기가 태엽 홀에서 싸우는 중이에요.",
	["err.boss_resetting"] = "태엽 파수꾼이 다시 감기는 중이에요. 잠시만요!",
	["err.boss_dead"] = "지금은 들어갈 수 없어요.",
	["msg.boss_first_clear"] = "태엽 파수꾼을 처음 쓰러뜨렸어요! 보상: 태엽 망토",
	["msg.boss_clear"] = "태엽 파수꾼을 또 쓰러뜨렸어요!",
	["msg.daily_best"] = "오늘의 최고 기록! {time}초",
	["msg.run_time"] = "기록 {time}초",
	["msg.run_coop"] = "기록 {time}초 (협동 기록은 순위에 안 올라가요)",

	["pattern.pendulum_sweep"] = "진자 휘두르기",
	["pattern.gear_slam"] = "톱니 내려찍기",
	["pattern.spring_charge"] = "태엽 돌진",
	["pattern.chime_wave"] = "종소리 파동",
	["pattern.needle_jabs"] = "바늘 세 번 찌르기",
	["pattern.falling_cogs"] = "톱니 비",
	["pattern.overwound_spin"] = "풀린 태엽 회전",
	["pattern.double_sweep"] = "진자 두 번 휘두르기",

	["hint.yellow"] = "노란 빛: 막거나 쳐낼 수 있어요",
	["hint.red"] = "빨간 빛: 굴러서 피하세요!",

	["cue.start"] = "태엽 홀에 들어왔어요",
	["cue.opening"] = "지금이 기회!",
	["cue.now_roll"] = "지금 굴러요!",
	["cue.now_block"] = "지금 막거나 쳐내요!",
	["cue.stagger"] = "휘청! 강하게 때려 보세요",
	["cue.parried"] = "쳐내기 성공! 치명타 기회",
	["cue.transition"] = "태엽이 끝까지 감긴다!",
	["cue.phase2"] = "태엽 파수꾼이 빨라졌어요!",
	["cue.victory"] = "태엽 파수꾼이 멈췄어요!",
	["cue.reset"] = "태엽 파수꾼이 다시 잠들었어요",

	["mod.steady"] = "보통 태엽",
	["mod.quick_gears"] = "빠른 톱니 (공격이 조금 빨라요)",
	["mod.iron_spring"] = "단단한 태엽 (잘 안 휘청여요)",
	["mod.early_overwind"] = "일찍 감기는 태엽 (2페이즈가 빨리 와요)",

	["zone.courtyard"] = "성문 안뜰",
	["zone.corridor"] = "무너진 회랑",
	["zone.stairs"] = "종탑 계단",
	["zone.landing"] = "층계참",
	["zone.arena"] = "태엽 홀",
	["zone.cloister"] = "등나무 회랑",
	["zone.antechamber"] = "태엽 홀 대기실",

	["mob.straw_soldier"] = "허수아비 병사",
	["mob.rust_pikeman"] = "녹슨 창병",
	["mob.ember_moth"] = "불씨 나방",
	["mob.weathervane_knight"] = "풍향계 기사",

	["pattern.vane_slash"] = "바람개비 베기",
	["pattern.gust_lunge"] = "돌풍 찌르기",
	["pattern.whirl_gust"] = "회오리 바람",
	["pattern.feather_volley"] = "깃털 화살",
	["msg.midboss_first_clear"] = "풍향계 기사를 처음 쓰러뜨렸어요! 보너스 불씨 + 바람결 불꽃",
	["msg.midboss_clear"] = "풍향계 기사가 다시 멈췄어요. 등불에서 쉬면 또 나타나요.",

	-- 전투 효과 문구
	["fx.dodge"] = "회피!",
	["fx.parry"] = "쳐내기!",
	["fx.guard"] = "막음",
	["fx.guardBreak"] = "가드가 깨졌어요!",
	["fx.crit"] = "치명타!",
	["fx.immune"] = "지금은 안 통해요",
	["fx.no_stamina"] = "기력이 없어요",
	["fx.no_flask"] = "물약이 없어요. 등불에서 쉬면 다시 차요",
	["fx.died"] = "잠들었어요…",
	["fx.died_sub"] = "등불에서 깨어나요. 불씨 {dropped}개는 쓰러진 자리에 남았어요.",
	["fx.embers"] = "불씨 +{amount}",

	-- 화면
	["ui.hp"] = "체력",
	["ui.stamina"] = "기력",
	["ui.flasks"] = "물약",
	["ui.embers"] = "불씨",
	["ui.banked"] = "맡김",
	["ui.lock"] = "고정",
	["ui.lantern_menu"] = "등불",
	["ui.level_up"] = "강해지기",
	["ui.bank"] = "불씨 맡기기",
	["ui.signs"] = "협동",
	["ui.place_sign"] = "도움 표식 놓기",
	["ui.remove_sign"] = "표식 거두기",
	["ui.summon"] = "부르기",
	["ui.leave_party"] = "협동 끝내기",
	["ui.slots"] = "저장 슬롯",
	["ui.looks"] = "외형",
	["ui.shop"] = "상점",
	["ui.ranking"] = "오늘의 순위",
	["ui.close"] = "닫기",
	["ui.controls"] = "조작",
	["ui.duel"] = "결투장",
	["ui.pvp_on"] = "결투 받기 켜기",
	["ui.pvp_off"] = "결투 받기 끄기",
	["ui.accept"] = "수락",
	["ui.decline"] = "거절",
	["ui.duel_request"] = "{name}님에게 결투 신청",
	["ui.duel_incoming"] = "{name}님이 결투를 신청했어요",
	["cue.duel_countdown"] = "결투 준비!",
	["cue.duel_fight"] = "시작!",
	["hint.duel"] = "결투장 밖으로 나가면 기권이에요. 잃는 것은 없어요.",
	["ui.equip"] = "장착",
	["ui.equipped"] = "장착 중",
	["ui.locked"] = "잠김",
	["ui.buy"] = "고르기",
	["ui.owned"] = "보유",
	["ui.not_ready"] = "준비 중",
	["ui.no_signs"] = "지금 도움 표식을 놓은 사람이 없어요.",
	["ui.today_mod"] = "오늘의 태엽: {mod}",
	["ui.best"] = "내 최고 {best}초 · 오늘 {today}초",
	["ui.price_example"] = "R$ {price} (예시 가격)",
	["ui.price_final"] = "R$ {price}",
	["ui.shop_note"] = "외형만 바뀌어요. 능력치는 팔지 않아요. (가격은 예시 데이터)",
	["ui.controls_text"] = "약공격 왼쪽 클릭 · 강공격 F · 구르기 Space · 가드 Shift(누르기) · 쳐내기 Q\n물약 R · 대상 고정 Tab/가운데 클릭 · 상호작용 E",
}

function Strings.get(key: string): string
	return texts[key] or key
end

function Strings.format(key: string, args: { [string]: any }?): string
	local text = Strings.get(key)
	if args then
		text = text:gsub("{(%w+)}", function(name)
			local value = args[name]
			if value == nil then
				return "{" .. name .. "}"
			end
			if type(value) == "number" and value % 1 ~= 0 then
				return ("%.1f"):format(value)
			end
			return tostring(value)
		end)
	end
	return text
end

function Strings.has(key: string): boolean
	return texts[key] ~= nil
end

return Strings
