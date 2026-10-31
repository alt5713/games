import { describe, expect, it } from 'vitest';
import { AMBIENT, ambientChord, ambientPhrase } from '../src/audio/ambient';
import { MAX_VOICES, Sfx, VoiceBudget } from '../src/audio/sfx';
import { defaultSave, migrate } from '../src/core/save';

/** Minimal stand-in for AudioContext: records what the synth creates. */
function fakeContext() {
  const param = () => ({ value: 0, setValueAtTime() {}, exponentialRampToValueAtTime() {}, linearRampToValueAtTime() {} });
  const node = () => ({ connect() {}, disconnect() {}, gain: param(), frequency: param(), Q: param(), delayTime: param(), threshold: param(), ratio: param(), type: '' });
  const ctx = {
    currentTime: 0,
    state: 'running',
    destination: node(),
    oscillators: 0,
    createGain: node,
    createBiquadFilter: node,
    createDynamicsCompressor: node,
    createDelay: node,
    createOscillator() {
      ctx.oscillators++;
      return { ...node(), detune: param(), start() {}, stop() {} };
    },
    resume: async () => {},
    suspend: async () => {},
  };
  return ctx;
}

describe('ambient phrases', () => {
  it('are deterministic per seed and stay on the pentatonic scale with small steps', () => {
    const a = ambientPhrase(7);
    expect(ambientPhrase(7)).toEqual(a);
    expect(ambientPhrase(8)).not.toEqual(a);
    for (let seed = 0; seed < 50; seed++) {
      const p = ambientPhrase(seed, 16);
      for (let i = 0; i < p.length; i++) {
        expect(AMBIENT.scale).toContain(p[i].semi);
        expect(p[i].gapMs).toBeGreaterThanOrEqual(AMBIENT.minGapMs);
        expect(p[i].gapMs).toBeLessThanOrEqual(AMBIENT.maxGapMs);
        if (i > 0) {
          const d = Math.abs(AMBIENT.scale.indexOf(p[i].semi as never) - AMBIENT.scale.indexOf(p[i - 1].semi as never));
          expect(d).toBeLessThanOrEqual(AMBIENT.maxStep);
        }
      }
    }
  });

  it('chords are root/fifth/octave in the low register and the mix stays quiet', () => {
    expect(ambientChord(16)).toEqual([-8, -1, 4]);
    expect(AMBIENT.padVolume).toBeLessThan(0.1);
    expect(AMBIENT.bellVolume).toBeLessThan(0.1);
  });
});

describe('synth voices', () => {
  it('the voice budget never exceeds its cap and frees finished voices', () => {
    const b = new VoiceBudget(3);
    expect([b.take(0, 1), b.take(0, 1), b.take(0, 1), b.take(0, 1)]).toEqual([true, true, true, false]);
    expect(b.take(1.5, 2)).toBe(true);
    expect(b.live).toBe(1);
  });

  it('a burst of blooms is capped at MAX_VOICES oscillators', () => {
    const ctx = fakeContext();
    const s = new Sfx(() => ctx as unknown as AudioContext);
    s.musicOn = false;
    s.unlock();
    for (let i = 0; i < 20; i++) s.combo();
    expect(ctx.oscillators).toBeLessThanOrEqual(MAX_VOICES);
    expect(ctx.oscillators).toBeGreaterThan(0);
  });

  it('muted or effects-off plays nothing', () => {
    const ctx = fakeContext();
    const s = new Sfx(() => ctx as unknown as AudioContext);
    s.musicOn = false;
    s.unlock();
    s.muted = true;
    s.bloom(2);
    s.place(3);
    expect(ctx.oscillators).toBe(0);
    s.muted = false;
    s.enabled = false;
    s.nightEnd();
    expect(ctx.oscillators).toBe(0);
    s.enabled = true;
    s.pick();
    expect(ctx.oscillators).toBe(1);
  });

  it('no AudioContext available (old browser) is harmless', () => {
    const s = new Sfx(() => null);
    s.unlock();
    s.bloom(1);
    s.setHidden(true);
    expect(s.oscCount).toBe(0);
  });
});

describe('sound settings are saved', () => {
  it('mute, music and sound survive a save round-trip; older saves get defaults', () => {
    const s = defaultSave();
    expect(s.settings).toMatchObject({ sound: true, music: true, muted: false });
    s.settings.muted = true;
    s.settings.music = false;
    expect(migrate(JSON.parse(JSON.stringify(s))).settings).toMatchObject({ muted: true, music: false, sound: true });
    const old = migrate({ v: 2, settings: { sound: false } });
    expect(old.settings).toMatchObject({ sound: false, music: true, muted: false });
  });
});
