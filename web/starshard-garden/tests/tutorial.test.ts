import { describe, expect, it } from 'vitest';
import { TUTORIAL_STEPS, acceptsDrop, anchorFor, setupStep, stepDone, targetCells } from '../src/core/tutorial';
import { newGame, playMove } from '../src/core/game';
import { STRINGS } from '../src/core/i18n';
import { defaultSave, migrate } from '../src/core/save';

describe('first-play tutorial', () => {
  it('has three short steps, each with a reachable target', () => {
    expect(TUTORIAL_STEPS.map((s) => s.id)).toEqual(['drag', 'bloom', 'star']);
    for (const step of TUTORIAL_STEPS) {
      const g = newGame('garden', 1);
      const anchor = setupStep(g, step);
      expect(anchor, step.id).toBeGreaterThanOrEqual(0);
      expect(g.hand.filter(Boolean)).toHaveLength(1);
      expect(g.hand[step.slot]).toEqual(step.piece);
      expect(anchorFor(g.board, step.piece, targetCells(step))).toBe(anchor);
    }
  });

  it('kid-sized sentences: every step text is short in Korean', () => {
    for (const step of TUTORIAL_STEPS) {
      expect(STRINGS.ko[step.textKey].length).toBeLessThanOrEqual(30);
      expect(STRINGS.en[step.textKey].length).toBeGreaterThan(0);
    }
    expect(STRINGS.ko.tutSkip).toBe('건너뛰기');
  });

  it('playing the guided move teaches the step (drag → bloom → constellation)', () => {
    for (const step of TUTORIAL_STEPS) {
      const g = newGame('garden', 1);
      const anchor = setupStep(g, step);
      const res = playMove(g, step.slot, anchor)!;
      expect(res, step.id).not.toBeNull();
      expect(stepDone(step, res), step.id).toBe(true);
      expect(res.gameOver).toBe(false);
    }
  });

  it('strict steps only accept the glowing spot; the first step accepts anywhere', () => {
    const [drag, bloom] = TUTORIAL_STEPS;
    expect(acceptsDrop(drag, 5, 9)).toBe(true);
    expect(acceptsDrop(bloom, 5, 9)).toBe(false);
    expect(acceptsDrop(bloom, 5, 5)).toBe(true);
  });

  it('a wrong-but-legal move in the bloom step would not bloom (so the lesson waits)', () => {
    const step = TUTORIAL_STEPS[1];
    const g = newGame('garden', 1);
    setupStep(g, step);
    const res = playMove(g, step.slot, 30)!;
    expect(stepDone(step, res)).toBe(false);
  });

  it('progress is saved; players from older saves who saw the how-to skip it', () => {
    expect(defaultSave().settings.tutorialDone).toBe(false);
    expect(migrate({ v: 2, settings: { seenHowTo: true } }).settings.tutorialDone).toBe(true);
    expect(migrate({ v: 2, settings: {} }).settings.tutorialDone).toBe(false);
    expect(migrate({ v: 2, settings: { tutorialDone: true } }).settings.tutorialDone).toBe(true);
  });
});
