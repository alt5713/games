import { LAYOUTS, type Layout } from './grid';
import { WAVES, type WaveDef } from './waves';

export interface ChapterDef {
  id: 'dawn' | 'neon' | 'storm' | 'aurora';
  index: number;
  layout: Layout;
  waves: WaveDef[];
  startGold: number;
  startLives: number;
  /** Star shards for a full clear (meta currency). */
  clearShards: number;
}

export const CHAPTERS: ChapterDef[] = [
  { id: 'dawn', index: 0, layout: LAYOUTS.dawn, waves: WAVES.slice(0, 10), startGold: 60, startLives: 20, clearShards: 30 },
  { id: 'neon', index: 1, layout: LAYOUTS.neon, waves: WAVES.slice(10, 20), startGold: 60, startLives: 20, clearShards: 45 },
  { id: 'storm', index: 2, layout: LAYOUTS.storm, waves: WAVES.slice(20, 30), startGold: 60, startLives: 20, clearShards: 60 },
  { id: 'aurora', index: 3, layout: LAYOUTS.aurora, waves: WAVES.slice(30, 40), startGold: 70, startLives: 20, clearShards: 80 },
];
