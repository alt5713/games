/**
 * Phones held sideways shrink the 9:16 board to an unplayable size, so the game
 * pauses and asks to rotate. Desktop windows and tablets just letterbox.
 */
export const ROTATE_MAX_HEIGHT = 500;

export function needsRotateHint(width: number, height: number, coarsePointer: boolean): boolean {
  return coarsePointer && width > height && height < ROTATE_MAX_HEIGHT;
}
