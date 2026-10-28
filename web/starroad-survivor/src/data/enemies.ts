/**
 * 적 정의. 모두 오리지널: '잡음(노이즈)'이 형체를 얻은 존재들이라는 설정.
 * 수치는 런 시작 기준이며 시간 경과에 따라 hpScale 이 곱해진다.
 */
import type { StringKey } from '../core/i18n';

export type EnemyKind = 'drop' | 'wing' | 'hulk' | 'wisp' | 'thick' | 'piper' | 'split' | 'crown' | 'conductor' | 'metronome';

export interface EnemyDef {
  id: EnemyKind;
  nameKey: StringKey;
  hp: number;
  speed: number;
  radius: number;
  damage: number;
  xp: number;
  /** 넉백 저항 0..1 (1 이면 밀리지 않음) */
  weight: number;
  color: number;
  boss?: boolean;
}

export const ENEMIES: Record<EnemyKind, EnemyDef> = {
  drop: { id: 'drop', nameKey: 'enemy.drop', hp: 7, speed: 52, radius: 12, damage: 5, xp: 1, weight: 0, color: 0x7d6bff },
  wing: { id: 'wing', nameKey: 'enemy.wing', hp: 5, speed: 92, radius: 10, damage: 4, xp: 1, weight: 0, color: 0x4fd1c5 },
  wisp: { id: 'wisp', nameKey: 'enemy.wisp', hp: 16, speed: 68, radius: 13, damage: 7, xp: 2, weight: 0.2, color: 0xff7aa8 },
  hulk: { id: 'hulk', nameKey: 'enemy.hulk', hp: 45, speed: 40, radius: 20, damage: 10, xp: 4, weight: 0.6, color: 0x5a6a8a },
  thick: { id: 'thick', nameKey: 'enemy.thick', hp: 110, speed: 58, radius: 22, damage: 14, xp: 8, weight: 0.7, color: 0xb04bd6 },
  // 폴리싱 P5 오리지널 적 2종 (스테이지 2)
  // 삑사리 피리: 거리를 두고 맴돌며 느린 음표 탄을 쏜다
  piper: { id: 'piper', nameKey: 'enemy.piper', hp: 14, speed: 64, radius: 13, damage: 6, xp: 3, weight: 0.1, color: 0x7ee081 },
  // 갈라진 화음: 쓰러지면 엇박 날개 둘로 갈라진다
  split: { id: 'split', nameKey: 'enemy.split', hp: 20, speed: 56, radius: 15, damage: 7, xp: 2, weight: 0.3, color: 0xffa25e },
  crown: { id: 'crown', nameKey: 'enemy.crown', hp: 1100, speed: 62, radius: 40, damage: 18, xp: 60, weight: 1, color: 0xffb347, boss: true },
  conductor: { id: 'conductor', nameKey: 'enemy.conductor', hp: 2800, speed: 46, radius: 46, damage: 22, xp: 120, weight: 1, color: 0x9be7ff, boss: true },
  // 스테이지 2 보스: 폭주 메트로놈 (좌우로 흔들리며 다가와 부채꼴 탄, 분노 시 나선 탄막 + 분열 소환)
  metronome: { id: 'metronome', nameKey: 'enemy.metronome', hp: 2600, speed: 70, radius: 44, damage: 22, xp: 150, weight: 1, color: 0xe6c27a, boss: true },
};

export const ENEMY_KINDS = Object.keys(ENEMIES) as EnemyKind[];

/** 원거리 적 행동 수치 */
export const PIPER = { keepMin: 190, keepMax: 260, shotEvery: 3.2, shotSpeed: 150, shotDamage: 0.7 } as const;
