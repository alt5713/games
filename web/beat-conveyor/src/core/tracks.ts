/**
 * 오리지널 비트 트랙 (StarRoad 작곡, 프로시저럴 합성용 악보 데이터). 외부 음원·샘플·기존 곡 없음.
 * 한 마디 = 16스텝(16분음표). 드럼 패턴 문자열: 'x' 강하게, 'o' 약하게, '.' 쉼.
 * 베이스/리드는 근음 기준 반음 수 (null = 쉼). 코드 진행은 마디마다 근음 이동(반음).
 * game/audio.ts 가 이 데이터를 Web Audio 오실레이터·노이즈로 연주한다.
 */
import type { LocalizedText } from './level';

export interface Track {
  id: string;
  name: LocalizedText;
  bpm: number;
  /** 기준음(Hz, 베이스 옥타브) */
  rootHz: number;
  /** 마디별 근음 이동(반음). 길이 = 진행 마디 수 */
  progression: number[];
  kick: string;
  snare: string;
  hat: string;
  /** 16스텝 베이스 (반음, null = 쉼) */
  bass: (number | null)[];
  /** 16스텝 리드 (반음, null = 쉼). 리드가 없으면 빈 배열 */
  lead: (number | null)[];
  /** 코드(근음 기준 반음) — 스텝 2/10 에 짧게 */
  chord: number[];
  leadWave: OscillatorType;
  bassWave: OscillatorType;
}

const _ = null;

export const TRACKS: Track[] = [
  {
    // 월드 1 기본 트랙 (MVP 의 배경 비트를 데이터로 옮긴 것)
    id: 'studio',
    name: { ko: '네온 스튜디오', en: 'Neon Studio' },
    bpm: 112,
    rootHz: 65.4,
    progression: [0, -3, -7, -5],
    kick: 'x...o...x...o...',
    snare: '....x.......x...',
    hat: 'x.o.x.o.x.o.x.o.',
    bass: [0, _, 0, _, 7, _, 0, _, 5, _, 5, _, 3, _, 5, _],
    lead: [],
    chord: [12, 16, 19],
    leadWave: 'triangle',
    bassWave: 'triangle',
  },
  {
    id: 'gear-groove',
    name: { ko: '기어 그루브', en: 'Gear Groove' },
    bpm: 104,
    rootHz: 61.7,
    progression: [0, 0, -2, 3],
    kick: 'x..ox...x..ox...',
    snare: '....x.......x..o',
    hat: 'x.o.x.o.x.o.x.oo',
    bass: [0, _, _, 0, 12, _, 10, _, 0, _, _, 3, 5, _, 7, _],
    lead: [24, _, 22, _, 19, _, _, 17, 19, _, _, _, 15, _, 17, _],
    chord: [12, 15, 19],
    leadWave: 'square',
    bassWave: 'sawtooth',
  },
  {
    id: 'night-shift',
    name: { ko: '야간 교대', en: 'Night Shift' },
    bpm: 118,
    rootHz: 55,
    progression: [0, -4, -2, -7],
    kick: 'x.......x.x.....',
    snare: '....x.......x...',
    hat: '..x...x...x...xo',
    bass: [0, 0, _, 0, _, 0, 7, _, 0, 0, _, 0, _, 10, 12, _],
    lead: [_, _, 19, _, 22, _, 24, _, _, _, 22, _, 19, _, 17, _],
    chord: [12, 15, 19, 22],
    leadWave: 'triangle',
    bassWave: 'square',
  },
  {
    id: 'spark-line',
    name: { ko: '스파크 라인', en: 'Spark Line' },
    bpm: 128,
    rootHz: 58.3,
    progression: [0, 5, 3, -2],
    kick: 'x...x...x...x...',
    snare: '....x..o....x...',
    hat: 'oxoxoxoxoxoxoxxx',
    bass: [0, _, 12, _, 0, _, 12, _, 0, _, 12, _, 0, 3, 5, 7],
    lead: [24, 24, _, 27, _, 24, _, 22, 24, _, _, 19, _, 22, _, _],
    chord: [12, 16, 19],
    leadWave: 'sawtooth',
    bassWave: 'triangle',
  },
];

export const DEFAULT_TRACK = 'studio';

export function getTrack(id: string | undefined): Track {
  return TRACKS.find((t) => t.id === id) ?? TRACKS[0];
}

/** 한 스텝에서 울릴 음표 목록 (테스트·오디오 공용, 순수 함수) */
export interface StepNotes {
  kick: 0 | 1 | 2;
  snare: 0 | 1 | 2;
  hat: 0 | 1 | 2;
  bass: number | null;
  lead: number | null;
  chord: boolean;
  /** 이 마디의 근음 이동 */
  root: number;
}

const level = (ch: string | undefined): 0 | 1 | 2 => (ch === 'x' ? 2 : ch === 'o' ? 1 : 0);

export function stepNotes(t: Track, stepIndex: number): StepNotes {
  const step = stepIndex % 16;
  const bar = Math.floor(stepIndex / 16) % t.progression.length;
  return {
    kick: level(t.kick[step]),
    snare: level(t.snare[step]),
    hat: level(t.hat[step]),
    bass: t.bass[step] ?? null,
    lead: t.lead.length ? (t.lead[step] ?? null) : null,
    chord: step === 2 || step === 10,
    root: t.progression[bar],
  };
}
