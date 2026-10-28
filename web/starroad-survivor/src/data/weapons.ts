/**
 * 자동 공격 무기 8종 (모두 오리지널 명칭·연출). 각 무기는 Lv1~5 표를 가진다.
 * count 에는 플레이어 '추가 투사체(amount)'가 더해지는 무기만 usesAmount=true.
 */
import type { StringKey } from '../core/i18n';

export type WeaponId = 'bolt' | 'orbit' | 'ring' | 'comet' | 'beam' | 'ribbon' | 'aura' | 'spark';
export const WEAPON_IDS: WeaponId[] = ['bolt', 'orbit', 'ring', 'comet', 'beam', 'ribbon', 'aura', 'spark'];

export interface WeaponLevel {
  damage: number;
  /** 발사 간격(초). 오라는 피해 간격, 궤도 별은 사용 안 함 */
  cooldown: number;
  count: number;
  /** 무기별 크기 값 (반경 px 등) */
  area: number;
  /** 무기별 속도 값 */
  speed: number;
  pierce: number;
}

export interface WeaponDef {
  id: WeaponId;
  nameKey: StringKey;
  descKey: StringKey;
  usesAmount: boolean;
  levels: WeaponLevel[];
}

const L = (damage: number, cooldown: number, count: number, area: number, speed: number, pierce = 1): WeaponLevel => ({
  damage, cooldown, count, area, speed, pierce,
});

export const WEAPONS: Record<WeaponId, WeaponDef> = {
  bolt: {
    id: 'bolt', nameKey: 'weapon.bolt.name', descKey: 'weapon.bolt.desc', usesAmount: true,
    levels: [L(10, 0.9, 1, 8, 460, 1), L(12, 0.8, 1, 8, 480, 1), L(14, 0.75, 2, 9, 500, 1), L(17, 0.65, 2, 9, 520, 2), L(21, 0.55, 3, 10, 540, 2)],
  },
  orbit: {
    id: 'orbit', nameKey: 'weapon.orbit.name', descKey: 'weapon.orbit.desc', usesAmount: true,
    // area = 궤도 반경, speed = 회전 속도(rad/s)
    levels: [L(11, 0.45, 2, 70, 3), L(13, 0.45, 3, 75, 3.2), L(16, 0.42, 3, 82, 3.4), L(19, 0.4, 4, 88, 3.6), L(23, 0.38, 5, 96, 4)],
  },
  ring: {
    id: 'ring', nameKey: 'weapon.ring.name', descKey: 'weapon.ring.desc', usesAmount: false,
    // area = 최대 반경, speed = 넉백 세기
    levels: [L(12, 2.4, 1, 110, 260), L(15, 2.2, 1, 125, 280), L(18, 2.0, 1, 140, 300), L(22, 1.8, 1, 155, 320), L(27, 1.6, 1, 175, 340)],
  },
  comet: {
    id: 'comet', nameKey: 'weapon.comet.name', descKey: 'weapon.comet.desc', usesAmount: true,
    // area = 폭발 반경, speed = 낙하 시간(초)
    levels: [L(24, 2.6, 1, 55, 0.55), L(30, 2.4, 2, 60, 0.55), L(36, 2.2, 2, 66, 0.5), L(44, 2.0, 3, 72, 0.5), L(54, 1.8, 4, 80, 0.45)],
  },
  beam: {
    id: 'beam', nameKey: 'weapon.beam.name', descKey: 'weapon.beam.desc', usesAmount: true,
    // area = 빔 반폭, speed = 빔 속도
    levels: [L(16, 1.8, 1, 7, 1000), L(20, 1.6, 1, 8, 1050), L(25, 1.5, 2, 9, 1100), L(30, 1.35, 2, 10, 1150), L(37, 1.2, 3, 12, 1200)],
  },
  ribbon: {
    id: 'ribbon', nameKey: 'weapon.ribbon.name', descKey: 'weapon.ribbon.desc', usesAmount: true,
    // area = 크기 반경, speed = 던지는 속도
    levels: [L(14, 1.6, 1, 13, 420), L(17, 1.5, 1, 14, 440), L(20, 1.4, 2, 15, 460), L(24, 1.3, 2, 16, 480), L(29, 1.2, 3, 18, 500)],
  },
  aura: {
    id: 'aura', nameKey: 'weapon.aura.name', descKey: 'weapon.aura.desc', usesAmount: false,
    // cooldown = 피해 간격, area = 반경
    levels: [L(7, 0.5, 1, 55, 0), L(9, 0.48, 1, 62, 0), L(11, 0.45, 1, 70, 0), L(14, 0.42, 1, 78, 0), L(18, 0.4, 1, 88, 0)],
  },
  spark: {
    id: 'spark', nameKey: 'weapon.spark.name', descKey: 'weapon.spark.desc', usesAmount: true,
    // count = 연쇄 횟수, area = 튀는 거리
    levels: [L(14, 1.5, 3, 140, 0), L(17, 1.4, 4, 145, 0), L(20, 1.3, 5, 150, 0), L(24, 1.2, 6, 155, 0), L(29, 1.1, 8, 165, 0)],
  },
};

export const WEAPON_MAX_LEVEL = 5;
export const MAX_WEAPON_SLOTS = 6;
