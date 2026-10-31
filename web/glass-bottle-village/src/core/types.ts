export type Lang = 'ko' | 'en';
export interface L10n { ko: string; en: string }

export type LayerId = 'soil' | 'moss' | 'sky';
export type SeasonId = 'spring' | 'summer' | 'autumn' | 'winter';
export type WeatherId = 'clear' | 'cloudy' | 'rain' | 'fog' | 'snow' | 'rainbow';
export type MaterialId = 'petal' | 'berry' | 'leaf' | 'moss' | 'dew' | 'pebble' | 'fluff' | 'twig';

export type PlantTag = 'flower' | 'herb' | 'fruit' | 'mushroom' | 'moss' | 'vine' | 'tree';
export type PlantKind = 'sprig' | 'flower' | 'bush' | 'mushroom' | 'tuft' | 'vine' | 'bulb' | 'tree';
export type Mats = Partial<Record<MaterialId, number>>;

export interface PlantDef {
  id: string;
  name: L10n;
  desc: L10n;
  growHours: 3 | 8 | 24;
  tag: PlantTag;
  kind: PlantKind;
  color: string;
  color2: string;
  /** 이 계절에 씨앗 선물·보너스 씨앗으로 나옴. 비어 있으면 사계절 */
  seasons: SeasonId[];
  yields: Mats;
}

export type ItemCat = 'furniture' | 'path' | 'light' | 'decor';
export type DecorTag = 'stone' | 'light' | 'seat' | 'water' | 'soft' | 'path' | 'sparkle' | 'wood';
export type ItemShape =
  | 'stool' | 'chair' | 'bench' | 'sofa' | 'bed' | 'table' | 'cushion' | 'shelf' | 'swing'
  | 'path' | 'step' | 'bridge' | 'stairs' | 'arch'
  | 'lamp' | 'jar' | 'lantern' | 'candle' | 'string' | 'crystal'
  | 'pond' | 'fountain' | 'pot' | 'sign' | 'chime' | 'pile' | 'rug' | 'fence' | 'cloud' | 'prism' | 'basket';

export interface ItemDef {
  id: string;
  name: L10n;
  cat: ItemCat;
  tag: DecorTag;
  shape: ItemShape;
  color: string;
  color2: string;
  cost: Mats;
  /** 이 층이 열려야 만들 수 있음 */
  layer: LayerId;
}

export interface Taste { layer: LayerId; plantTag: PlantTag; decorTag: DecorTag }
export type HintKey = 'layer' | 'plant' | 'decor';

export interface NeighborDef {
  id: string;
  name: L10n;
  desc: L10n;
  wantPlant: string;
  taste: Taste;
  /** 이 날씨에 먼저 찾아옴(우선순위만, 필수 아님) */
  weather: WeatherId[];
  lines: L10n[];
  /** 병 입구에 처음 왔을 때 짧은 대사 */
  hello: L10n;
  color: string;
}

export interface LayerDef {
  id: LayerId;
  name: L10n;
  /** 열림 조건 */
  needResidents: number;
  needHarvests: number;
}

export interface PlantedPlant { id: string; plantedAt: number; watered: boolean }
export interface PlacedItem { id: string; rot: 0 | 1 | 2 | 3 }
export interface Cell { plant?: PlantedPlant; item?: PlacedItem }

export interface NeighborState {
  status: 'unknown' | 'met' | 'resident';
  hints: HintKey[];
  intimacy: number;
  lastChatDay?: string;
  movedInAt?: number;
}

export interface Guest { id: string; arrivedAt: number; gifted: boolean }

export interface SaveState {
  v: number;
  createdAt: number;
  lastSeen: number;
  /** 지금까지 본 가장 늦은 시각(시계 되돌리기 방어) */
  maxSeen: number;
  lastDay: string;
  lang: Lang;
  sound: boolean;
  layers: Record<LayerId, { open: boolean; cells: Cell[] }>;
  seeds: Record<string, number>;
  produce: Record<string, number>;
  materials: Record<MaterialId, number>;
  items: Record<string, number>;
  neighbors: Record<string, NeighborState>;
  guest: Guest | null;
  nextGuestAt: number;
  plantDex: Record<string, { planted: number; harvested: number }>;
  stats: { harvests: number; crafts: number; photos: number; moveIns: number };
  waterCharges: number;
  tutorial: number;
  rng: number;
  claimedSeedCodes: string[];
  shop: { owned: string[]; bottle: string; windowBg: string; lastSeedBagDay: string };
  /** 접근성: 글자 크게 */
  bigText: boolean;
  /** 접근성: 움직임 줄이기 */
  calm: boolean;
  /** 홈 화면 추가 안내를 보여 줬는지 */
  homeHintShown: boolean;
}
