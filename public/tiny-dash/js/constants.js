/**
 * 게임 상수 및 팔레트 설정
 */
const GRID_SIZE = 1;
const LANE_WIDTH = 28;
const VISIBLE_LANES_AHEAD = 26;
const VISIBLE_LANES_BEHIND = 14;

const LANE_TYPES = {
  GRASS: 'grass',
  ROAD: 'road',
  WATER: 'water',
  RAILWAY: 'railway'
};

// 지원 캐릭터 목록
const CHARACTERS = [
  { id: 'frog', name: '개구리', icon: '🐸' },
  { id: 'duckling', name: '노랑 병아리', icon: '🐥' },
  { id: 'hen', name: '갈색 암탉', icon: '🐣' },
  { id: 'pig', name: '아기돼지', icon: '🐷' },
  { id: 'penguin', name: '펭귄', icon: '🐧' }
];

// 다양한 바이옴/스테이지 테마 정의
const THEMES = {
  classic: {
    id: 'classic',
    name: '봄날 초원',
    carSkip: ['#34495e'], // 도로와 거의 같은 색이라 이 테마에선 안 씀 (측정: 품질 1단계 후속)
    skyColor: '#8ae6fc',
    fogNear: 25,
    fogFar: 45,
    grass: '#7bed9f',
    grassDark: '#2ed573',
    road: '#57606f',
    roadLine: '#f1f2f6',
    water: '#48dbfb',
    sleeper: '#8b4513',
    trunk: '#8b4513',
    leaves: ['#2ed573', '#10ac84', '#1dd1a1'],
    log: '#a0522d',
    logTop: '#c88141'
  },
  snow: {
    id: 'snow',
    name: '겨울 설원',
    carSkip: ['#34495e'], // 도로와 거의 같은 색이라 이 테마에선 안 씀 (측정: 품질 1단계 후속)
    skyColor: '#dff9fb',
    fogNear: 22,
    fogFar: 42,
    grass: '#f1f2f6',
    grassDark: '#dfe4ea',
    road: '#4b6584',
    roadLine: '#ffffff',
    water: '#70a1ff',
    sleeper: '#2f3542',
    trunk: '#57606f',
    leaves: ['#c8d6e5', '#a4b0be', '#8395a7'],
    log: '#747d8c',
    logTop: '#ced6e0'
  },
  desert: {
    id: 'desert',
    name: '석양 사막',
    carSkip: ['#34495e'], // 도로와 거의 같은 색이라 이 테마에선 안 씀 (측정: 품질 1단계 후속)
    skyColor: '#f7d794',
    ring: '#3742fa', // 노란 모래 위 대비: 노랑 고리 1.16~1.53 → 파랑 3.17~4.18 (다른 테마는 기본 노랑)
    fogNear: 25,
    fogFar: 46,
    grass: '#f5cd79',
    grassDark: '#e1b12c',
    road: '#3d3d3d',
    roadLine: '#f7f1e3',
    water: '#cf6a87',
    sleeper: '#784212',
    trunk: '#784212',
    leaves: ['#78e08f', '#38ada9', '#079992'],
    log: '#b33939',
    logTop: '#cd6133'
  },
  cyber: {
    id: 'cyber',
    name: '네온 사이버',
    skyColor: '#191338',
    fogNear: 24,
    fogFar: 44,
    grass: '#301b57',
    grassDark: '#231245',
    road: '#1a1829',
    roadLine: '#00d2d3',
    water: '#0abde3',
    sleeper: '#5f27cd',
    trunk: '#2c2c54',
    leaves: ['#ff9ff3', '#f368e0', '#54a0ff'],
    log: '#5f27cd',
    logTop: '#00d2d3'
  }
};

const THEME_KEYS = Object.keys(THEMES);

// 스테이지 진행: N 레인마다 결승선
const STAGE_LENGTH = 50;
const STAGE_BONUS = 10;

const COLORS = {
  road: '#57606f',
  roadLine: '#f1f2f6',
  railway: '#747d8c',
  railTrack: '#ced6e0',
  sleeper: '#8b4513',
  henBody: '#b5651d',
  henWing: '#8b4513',
  henTuft: '#e67e22',
  cars: ['#ff4757', '#e84118', '#ffa502', '#2ed573', '#1e90ff', '#9b59b6', '#34495e', '#ff6b81', '#70a1ff'],
  train: '#eb4d4b',
  trainStripe: '#f9ca24'
};
