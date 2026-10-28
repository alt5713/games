import type { LevelData, RobotSpec } from '../../src/core/level';

/** 테스트용 레벨 생성 헬퍼 */
export function lvl(grid: string[], lanes: RobotSpec[][], extra: Partial<LevelData> = {}): LevelData {
  return {
    schemaVersion: 1, id: 'T1', index: 0, name: { ko: 't', en: 't' }, art: 't',
    width: grid[0].length, height: grid.length, grid, lanes,
    slots: 5, beltCapacity: 3, stepMs: 50, difficulty: 1, ...extra,
  };
}
