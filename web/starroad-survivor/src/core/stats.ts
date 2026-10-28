/** 플레이어 능력치. 캐릭터 기본값 → 메타 업그레이드 → 런 중 패시브 순으로 쌓인다. */
export interface PlayerStats {
  maxHp: number;
  /** px/s */
  speed: number;
  /** 피해 배율 */
  might: number;
  /** 쿨다운 배율 (작을수록 빠름) */
  haste: number;
  /** 범위 배율 */
  area: number;
  /** 추가 투사체 수 */
  amount: number;
  /** 보석 끌어당김 반경 px */
  magnet: number;
  /** 초당 회복 */
  regen: number;
  /** 받는 피해 감소(고정) */
  armor: number;
  /** 경험치 배율 */
  xpMult: number;
  /** 런 종료 보상 배율 */
  goldMult: number;
  /** 레벨업 선택지 수 */
  choices: number;
  /** 레벨업 다시 뽑기 횟수 */
  rerolls: number;
  /** 회복·자석 아이템이 떨어질 확률 배율 */
  luck: number;
}

export function baseStats(): PlayerStats {
  return {
    maxHp: 100,
    speed: 150,
    might: 1,
    haste: 1,
    area: 1,
    amount: 0,
    magnet: 85,
    regen: 0,
    armor: 0,
    xpMult: 1,
    goldMult: 1,
    choices: 3,
    rerolls: 0,
    luck: 1,
  };
}

/** 레벨 L → L+1 에 필요한 경험치 */
export function xpToNext(level: number): number {
  const l = level - 1;
  return Math.round(5 + 3.5 * l + 0.25 * l * l);
}
