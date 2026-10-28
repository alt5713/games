/**
 * StarRoad 오리지널 픽셀아트 (모두 직접 그린 원본).
 * 문자 = 팔레트 인덱스 ('0' 코랄, '1' 오렌지, '2' 옐로, '3' 라임, '4' 민트, '5' 스카이,
 * '6' 블루, '7' 퍼플, '8' 핑크, '9' 화이트, 'a' 브라운, 'b' 그레이), '.' = 빈 칸.
 * 좌우 대칭 그림은 왼쪽 절반만 적고 mirrorHalf 로 완성한다.
 */
import type { LocalizedText } from '../core/level';
import { ARTS2 } from './arts2';

export interface PixelArt {
  key: string;
  name: LocalizedText;
  rows: string[];
}

/** 왼쪽 절반을 좌우 반전해 붙인다. keepLeft 문자는 오른쪽에서 replaceWith 로 바꾼다(하이라이트를 한쪽에만). */
export function mirrorHalf(half: string[], keepLeft = '', replaceWith = ''): string[] {
  return half.map((r) => {
    let right = [...r].reverse().join('');
    if (keepLeft) right = right.split(keepLeft).join(replaceWith);
    return r + right;
  });
}

const heart = mirrorHalf(
  [
    '........',
    '..0000..',
    '.088880.',
    '08998880',
    '08988888',
    '08888888',
    '08888888',
    '.0888888',
    '..088888',
    '...08888',
    '....0888',
    '.....088',
    '......08',
    '.......0',
  ],
  '9',
  '8',
);

const star = mirrorHalf([
  '.......1',
  '.......1',
  '......12',
  '......12',
  '.....122',
  '11111122',
  '.1222222',
  '..1222b2',
  '...12222',
  '...12220',
  '..122222',
  '..122211',
  '.12221..',
  '.1221...',
  '.11.....',
]);

const note = [
  '.....77777777...',
  '.....77777777...',
  '.....7......7...',
  '.....7......7...',
  '.....7......7...',
  '.....7......7...',
  '.....7......7...',
  '.....7......7...',
  '..7777...7777...',
  '.79777...79777..',
  '.77777...77777..',
  '..777.....777...',
];

const mic = [
  '......bbbb......',
  '....bb9bb9bb....',
  '...bb9bb9bb9b...',
  '...b9bb9bb9bb...',
  '...bb9bb9bb9b...',
  '....bb9bb9bb....',
  '....00000000....',
  '.....000000.....',
  '......6666......',
  '......6666......',
  '......6966......',
  '......6666......',
  '......6666......',
  '.......66.......',
];

const headphones = [
  '.....666666.....',
  '...6655555566...',
  '..66........66..',
  '.66..........66.',
  '.6............6.',
  '.6............6.',
  '000..........000',
  '0880........0880',
  '0890........0890',
  '0880........0880',
  '0880........0880',
  '000..........000',
];

const cassette = [
  '1111111111111111',
  '1222222222222221',
  '1299999999999921',
  '1299bb9999bb9921',
  '129b99b99b99b921',
  '1299bb9999bb9921',
  '1299999999999921',
  '1222222222222221',
  '1112aaaaaaaa2111',
  '1112a1aaaa1a2111',
  '1111111111111111',
];

const wand = [
  '......5555......',
  '....55555555....',
  '...5599555555...',
  '..559955555555..',
  '..555555555555..',
  '..555555555555..',
  '...5555555555...',
  '....55555555....',
  '......4444......',
  '......bbbb......',
  '......b9bb......',
  '......bbbb......',
  '......bbbb......',
  '......b0bb......',
  '......bbbb......',
  '.......bb.......',
];

const speaker = [
  'bbbbbbbbbbbb',
  'bbbbb66bbbbb',
  'bbbb6556bbbb',
  'bbbbb66bbbbb',
  'bbbbbbbbbbbb',
  'bbb666666bbb',
  'bb66555566bb',
  'b6655995566b',
  'b6559999556b',
  'b6559999556b',
  'b6655995566b',
  'bb66555566bb',
  'bbb666666bbb',
  'bbbbbbbbbbbb',
  'b0bbbbbbbb2b',
  'bbbbbbbbbbbb',
];

const vinyl = [
  '.....bbbbbb.....',
  '...bbbbbbbbbb...',
  '..bb9bbbbbbbbb..',
  '.bb9bbbbbbbbbbb.',
  '.b9bbbbbbbbbbbb.',
  'bbbbbb0000bbbbbb',
  'bbbbb000000bbbbb',
  'bbbbb00..00bbbbb',
  'bbbbb00..00bbbbb',
  'bbbbb000000bbbbb',
  'bbbbbb0000bbbbbb',
  '.bbbbbbbbbbbb9b.',
  '.bbbbbbbbbbb9bb.',
  '..bbbbbbbbb9bb..',
  '...bbbbbbbbbb...',
  '.....bbbbbb.....',
];

const crown = [
  '.2.....22.....2.',
  '.22...2222...22.',
  '.222.222222.222.',
  '.22222222222222.',
  '.22222222222222.',
  '.22022266222022.',
  '.22222222222222.',
  '.11111111111111.',
  '.22222222222222.',
];

const trophy = [
  '..2222222222..',
  '22229922222222',
  '2.2299222222.2',
  '2.2292222222.2',
  '.222922222222.',
  '..2222222222..',
  '...22222222...',
  '.....2222.....',
  '......22......',
  '......22......',
  '.....2222.....',
  '...aaaaaaaa...',
  '...a222222a...',
  '...aaaaaaaa...',
];

const drum = [
  '....99999999....',
  '..999999999999..',
  '.99999999999999.',
  '.b999999999999b.',
  '.00bb999999bb00.',
  '.0000bbbbbb0000.',
  '.20020020020020.',
  '.02202202202202.',
  '.00000000000000.',
  '.00000000000000.',
  '..000000000000..',
  '....00000000....',
];

const ticket = [
  '8888888888888888',
  '8999999998.88888',
  '8992299998888888',
  '.992222998.8888.',
  '..9922999888888.',
  '.992222998.8888.',
  '8992299998888888',
  '8999999998.88888',
  '8888888888888888',
];

const piano = [
  '9bb9bb99bb9bb9bb',
  '9bb9bb99bb9bb9bb',
  '9bb9bb99bb9bb9bb',
  '9bb9bb99bb9bb9bb',
  '9bb9bb99bb9bb9bb',
  '9999999999999999',
  '9999999999999999',
  '9999999999999999',
  '7777777777777777',
];

const mascot = [
  '..........7.....',
  '..........77....',
  '..........7.7...',
  '..........7.....',
  '........777.....',
  '...7777777777...',
  '..777777777777..',
  '..7bbbbbbbbbb7..',
  '..7b99bbbb99b7..',
  '..7b99bbbb99b7..',
  '..7bbbbbbbbbb7..',
  '..777777777777..',
  '..778777777877..',
  '..777777777777..',
  '...7777777777...',
  '....66....66....',
];

const moon = [
  '......2222......',
  '....22222.......',
  '...2222.........',
  '..2222.......9..',
  '..222.....9.999.',
  '.2222.........9.',
  '.2222...........',
  '.2222...........',
  '.22222..........',
  '..22222.........',
  '..2222222.......',
  '...222222222....',
  '.....2222222....',
  '........5.......',
];

/** 피날레: 32x32 '스타 무대'. 커튼·조명·별·음표 로봇·응원 불빛을 도형으로 그린다. */
export function drawStarStage(): string[] {
  const W = 32;
  const H = 32;
  const g: string[][] = Array.from({ length: H }, () => new Array(W).fill('.'));
  const set = (x: number, y: number, ch: string) => {
    if (x >= 0 && y >= 0 && x < W && y < H) g[y][x] = ch;
  };
  // 위쪽 커튼 장식과 술
  for (let x = 0; x < W; x++) {
    for (let y = 0; y < 3; y++) set(x, y, '0');
    set(x, 3, x % 2 ? '2' : '1');
  }
  // 좌우 커튼 (주름)
  for (let y = 4; y < 24; y++) {
    const w = 5 - Math.floor((y - 4) / 7);
    for (let x = 0; x < w; x++) {
      set(x, y, x % 2 ? '8' : '0');
      set(W - 1 - x, y, x % 2 ? '8' : '0');
    }
  }
  // 큰 별 (중앙 위)
  const bigStar = mirrorHalf(['.....2', '....22', '222222', '.22222', '..2222', '..22.2', '.22...', '.2....']);
  bigStar.forEach((row, dy) => [...row].forEach((ch, dx) => ch !== '.' && set(10 + dx, 5 + dy, ch)));
  // 반짝이
  for (const [x, y] of [[8, 6], [23, 7], [9, 12], [22, 12]]) set(x, y, '9');
  // 음표 로봇 (무대 위)
  const bot = [
    '......7..',
    '......77.',
    '.....77..',
    '.7777777.',
    '777777777',
    '7bbbbbbb7',
    '7b9bbb9b7',
    '7bbbbbbb7',
    '777777777',
    '.66...66.',
  ];
  bot.forEach((row, dy) => [...row].forEach((ch, dx) => ch !== '.' && set(12 + dx, 14 + dy, ch)));
  // 무대 바닥
  for (let x = 0; x < W; x++) {
    set(x, 24, '1');
    for (let y = 25; y < 28; y++) set(x, y, (x + y) % 6 === 0 ? '1' : 'a');
  }
  // 객석 응원 불빛
  for (let x = 1; x < W; x += 3) {
    const head = (x / 3) % 2 < 1 ? '5' : '8';
    set(x, 28 + ((x / 3) % 2 < 1 ? 0 : 1), head);
    for (let y = 29 + ((x / 3) % 2 < 1 ? 0 : 1); y < H; y++) set(x, y, 'b');
  }
  return g.map((r) => r.join(''));
}

export const ARTS: PixelArt[] = [
  { key: 'note', name: { ko: '두 음표', en: 'Twin Notes' }, rows: note },
  { key: 'heart', name: { ko: '두근 하트', en: 'Heartbeat' }, rows: heart },
  { key: 'star', name: { ko: '웃는 별', en: 'Smiling Star' }, rows: star },
  { key: 'mic', name: { ko: '마이크', en: 'Microphone' }, rows: mic },
  { key: 'headphones', name: { ko: '헤드폰', en: 'Headphones' }, rows: headphones },
  { key: 'cassette', name: { ko: '카세트', en: 'Cassette' }, rows: cassette },
  { key: 'wand', name: { ko: '반짝봉', en: 'Glow Wand' }, rows: wand },
  { key: 'speaker', name: { ko: '스피커', en: 'Speaker' }, rows: speaker },
  { key: 'vinyl', name: { ko: '레코드판', en: 'Vinyl' }, rows: vinyl },
  { key: 'crown', name: { ko: '왕관', en: 'Crown' }, rows: crown },
  { key: 'trophy', name: { ko: '트로피', en: 'Trophy' }, rows: trophy },
  { key: 'drum', name: { ko: '북', en: 'Drum' }, rows: drum },
  { key: 'ticket', name: { ko: '공연 티켓', en: 'Show Ticket' }, rows: ticket },
  { key: 'piano', name: { ko: '건반', en: 'Keys' }, rows: piano },
  { key: 'mascot', name: { ko: '음표 로봇', en: 'Note-Bot' }, rows: mascot },
  { key: 'moon', name: { ko: '달밤', en: 'Moonlight' }, rows: moon },
  { key: 'starstage', name: { ko: '스타 무대', en: 'Star Stage' }, rows: drawStarStage() },
  ...ARTS2,
];

export function getArt(key: string): PixelArt {
  const a = ARTS.find((x) => x.key === key);
  if (!a) throw new Error(`unknown art ${key}`);
  return a;
}
