import type { ItemDef } from '../core/types';

const I = (
  id: string, ko: string, en: string, cat: ItemDef['cat'], tag: ItemDef['tag'], shape: ItemDef['shape'],
  color: string, color2: string, cost: ItemDef['cost'], layer: ItemDef['layer'] = 'soil',
): ItemDef => ({ id, name: { ko, en }, cat, tag, shape, color, color2, cost, layer });

/** 가구·길·조명·장식 40종 */
export const ITEMS: ItemDef[] = [
  // 가구 12
  I('pebble_stool', '조약돌 의자', 'Pebble Stool', 'furniture', 'stone', 'stool', '#c9c3ba', '#a39d95', { pebble: 2 }),
  I('leaf_chair', '잎사귀 의자', 'Leaf Chair', 'furniture', 'seat', 'chair', '#9fd59a', '#6fae6b', { leaf: 3 }),
  I('twig_bench', '나뭇가지 벤치', 'Twig Bench', 'furniture', 'wood', 'bench', '#c39a6b', '#9a7448', { twig: 3 }),
  I('moss_sofa', '이끼 소파', 'Moss Sofa', 'furniture', 'soft', 'sofa', '#8cc07f', '#6a9d62', { moss: 3, fluff: 1 }, 'moss'),
  I('fluff_bed', '솜털 침대', 'Fluff Bed', 'furniture', 'soft', 'bed', '#f6f3ee', '#d9c9e8', { fluff: 3, leaf: 1 }),
  I('cone_table', '솔방울 탁자', 'Cone Table', 'furniture', 'wood', 'table', '#b98a5e', '#8e6540', { twig: 2, pebble: 1 }),
  I('stone_table', '납작돌 탁자', 'Flat Stone Table', 'furniture', 'stone', 'table', '#bdb8b0', '#97928b', { pebble: 3 }, 'moss'),
  I('petal_cushion', '꽃잎 방석', 'Petal Cushion', 'furniture', 'soft', 'cushion', '#f6b8c8', '#e79ab4', { petal: 3 }),
  I('cap_stool', '버섯 걸상', 'Cap Stool', 'furniture', 'seat', 'stool', '#c9b8e8', '#f2ece0', { moss: 1, dew: 1, leaf: 1 }, 'moss'),
  I('seed_rocker', '씨앗 흔들의자', 'Seed Rocker', 'furniture', 'seat', 'chair', '#d8b07a', '#a8824e', { twig: 2, leaf: 2 }),
  I('mini_shelf', '작은 책꽂이', 'Tiny Shelf', 'furniture', 'wood', 'shelf', '#c8a27a', '#f2d0a0', { twig: 3, leaf: 1 }, 'moss'),
  I('vine_swing', '덩굴 그네', 'Vine Swing', 'furniture', 'seat', 'swing', '#9fd59a', '#c39a6b', { leaf: 2, twig: 2, petal: 1 }, 'sky'),
  // 길 8
  I('pebble_path', '조약돌 길', 'Pebble Path', 'path', 'path', 'path', '#d2ccc3', '#aea89f', { pebble: 2 }),
  I('moss_path', '이끼 길', 'Moss Path', 'path', 'path', 'path', '#a6cf96', '#7fb070', { moss: 2 }, 'moss'),
  I('plank_path', '나무판 길', 'Plank Path', 'path', 'path', 'path', '#d8b48a', '#b08a60', { twig: 2 }),
  I('petal_path', '꽃잎 길', 'Petal Path', 'path', 'path', 'path', '#f8cad6', '#e9a7bb', { petal: 2 }),
  I('step_stone', '디딤돌', 'Stepping Stone', 'path', 'stone', 'step', '#c4bfb7', '#9fbf8f', { pebble: 2, moss: 1 }),
  I('tiny_bridge', '작은 다리', 'Tiny Bridge', 'path', 'wood', 'bridge', '#c8a07a', '#9a7448', { twig: 3, pebble: 1 }, 'moss'),
  I('moss_stairs', '이끼 계단', 'Moss Stairs', 'path', 'path', 'stairs', '#b5ad9f', '#86b97a', { moss: 2, pebble: 2 }, 'moss'),
  I('leaf_arch', '덩굴 아치', 'Vine Arch', 'path', 'path', 'arch', '#8fc98a', '#f6b8c8', { leaf: 2, twig: 2 }, 'sky'),
  // 조명 8
  I('dew_lamp', '이슬 램프', 'Dew Lamp', 'light', 'light', 'lamp', '#bfe6fa', '#fff3b0', { dew: 2, pebble: 1 }),
  I('glow_jar', '반딧불 병', 'Glow Jar', 'light', 'light', 'jar', '#e6f7ff', '#fff19a', { dew: 1, leaf: 1, fluff: 1 }),
  I('paper_lantern', '종이 초롱', 'Paper Lantern', 'light', 'light', 'lantern', '#ffd9b0', '#ffb87a', { petal: 2, twig: 1 }),
  I('flower_candle', '꽃 촛불', 'Flower Candle', 'light', 'light', 'candle', '#fff1d6', '#ffb2a0', { petal: 1, berry: 1 }),
  I('star_string', '별빛 전구줄', 'Star String', 'light', 'light', 'string', '#fff6b8', '#c39a6b', { dew: 2, twig: 1, petal: 1 }, 'sky'),
  I('cap_lamp', '버섯 등', 'Cap Lamp', 'light', 'light', 'lamp', '#e8c9f0', '#fff3b0', { moss: 1, dew: 1, berry: 1 }, 'moss'),
  I('moon_lamp', '달 조명', 'Moon Lamp', 'light', 'light', 'lamp', '#fffbe6', '#dfe8ff', { fluff: 2, dew: 2 }, 'sky'),
  I('crystal_light', '유리 결정 등', 'Crystal Light', 'light', 'sparkle', 'crystal', '#d6f0ff', '#e7d6ff', { dew: 3, pebble: 1 }, 'sky'),
  // 장식 12
  I('tiny_pond', '작은 연못', 'Tiny Pond', 'decor', 'water', 'pond', '#a9d8f0', '#7fb6d9', { dew: 3, pebble: 1 }),
  I('drop_fountain', '물방울 분수', 'Droplet Fountain', 'decor', 'water', 'fountain', '#bfe6fa', '#c9c3ba', { dew: 2, pebble: 2 }, 'moss'),
  I('rain_pot', '빗물 화분', 'Rain Pot', 'decor', 'water', 'pot', '#e0b49a', '#a9d8f0', { dew: 1, pebble: 1, leaf: 1 }),
  I('clay_pot', '흙 화분', 'Clay Pot', 'decor', 'stone', 'pot', '#e4a98a', '#9fd59a', { pebble: 1, leaf: 1 }),
  I('little_sign', '작은 팻말', 'Little Sign', 'decor', 'wood', 'sign', '#d8b48a', '#f6f0e4', { twig: 2 }),
  I('glass_chime', '유리 풍경', 'Glass Chime', 'decor', 'sparkle', 'chime', '#d6f0ff', '#c39a6b', { dew: 1, pebble: 1, twig: 1 }, 'sky'),
  I('shiny_pile', '반짝 조약돌 무더기', 'Shiny Pebble Pile', 'decor', 'sparkle', 'pile', '#e6e2ff', '#c9c3ba', { pebble: 2, dew: 1 }, 'moss'),
  I('petal_rug', '꽃잎 깔개', 'Petal Rug', 'decor', 'soft', 'rug', '#f8c6d6', '#fff0f4', { petal: 2, fluff: 1 }),
  I('twig_fence', '나뭇가지 울타리', 'Twig Fence', 'decor', 'wood', 'fence', '#c39a6b', '#9a7448', { twig: 2, leaf: 1 }),
  I('cloud_cushion', '구름 쿠션', 'Cloud Cushion', 'decor', 'soft', 'cloud', '#ffffff', '#e3ecf7', { fluff: 2 }, 'sky'),
  I('rainbow_prism', '무지개 프리즘', 'Rainbow Prism', 'decor', 'sparkle', 'prism', '#e7d6ff', '#bfe6fa', { dew: 2, petal: 2, pebble: 1 }, 'sky'),
  I('berry_basket', '열매 바구니', 'Berry Basket', 'decor', 'wood', 'basket', '#c8a27a', '#e98a8a', { twig: 1, berry: 2 }),
];

export const ITEM_BY_ID: Record<string, ItemDef> = Object.fromEntries(ITEMS.map((i) => [i.id, i]));
