// Generates the add-on's original pixel-art PNGs from the ASCII maps below.
// No external image tools: a tiny RGBA PNG encoder built on node:zlib.
// Run: npm run textures   (output is committed under packs/*/)
import { deflateSync } from "node:zlib";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

const CRC_TABLE = Array.from({ length: 256 }, (_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32(buf) {
  let c = 0xffffffff;
  for (const b of buf) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
export function encodePng(width, height, rgba) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (width * 4 + 1)] = 0; // filter: none
    rgba.copy(raw, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", ihdr),
    chunk("IDAT", deflateSync(raw)),
    chunk("IEND", Buffer.alloc(0)),
  ]);
}

const hex = (h) => [
  parseInt(h.slice(1, 3), 16),
  parseInt(h.slice(3, 5), 16),
  parseInt(h.slice(5, 7), 16),
  255,
];

function fromMap(name, rows, palette) {
  const h = rows.length;
  const w = rows[0].length;
  const buf = Buffer.alloc(w * h * 4);
  rows.forEach((row, y) => {
    if (row.length !== w) throw new Error(`${name}: row ${y} has ${row.length} px, want ${w}`);
    [...row].forEach((ch, x) => {
      if (ch === ".") return;
      const color = palette[ch];
      if (!color) throw new Error(`${name}: no palette entry for '${ch}'`);
      hex(color).forEach((v, i) => (buf[(y * w + x) * 4 + i] = v));
    });
  });
  return { w, h, buf };
}

// Shared 5-point star silhouette for the eight shards: a = outline, b = body, w = shine.
const STAR = [
  "................",
  ".......aa.......",
  ".......ab.......",
  "......abba......",
  "......abwa......",
  ".aaaaabwbbaaaaa.",
  "..abbbwwbbbbba..",
  "...abbbwbbbba...",
  "....abbbbbba....",
  "....abbbbbba....",
  "...abbbaabbba...",
  "...abba..abba...",
  "..abba....abba..",
  "..aba......aba..",
  "..a..........a..",
  "................",
];

const SHARDS = {
  shard_twinkle: { a: "#8a6d00", b: "#ffd84a", w: "#fffbe0" },
  shard_sunset: { a: "#8c2f39", b: "#ff8a5c", w: "#ffd6c2" },
  shard_ripple: { a: "#0f4c75", b: "#3fc1e8", w: "#d8f6ff" },
  shard_sprout: { a: "#2d6a1f", b: "#7ed957", w: "#e6ffd6" },
  shard_frost: { a: "#2b5f8a", b: "#bfe9ff", w: "#ffffff" },
  shard_ember: { a: "#6b1d0f", b: "#ff6a2b", w: "#ffd27a" },
  shard_hush: { a: "#2a2340", b: "#8f8aa8", w: "#e8e4ff" },
  shard_aurora: { a: "#3b1f6e", b: "#a77bff", w: "#9fffe0" },
};

const VACUUM = [
  "................",
  "...........kk...",
  "..........kcck..",
  ".........kcwck..",
  "........kcccck..",
  ".......kppppk...",
  "......kppyppk...",
  ".....kpppyppk...",
  "....kpppppk.....",
  "...kgppppk......",
  "..kggkppk.......",
  ".kggk.kk........",
  "kggk............",
  "kgk.............",
  ".k..............",
  "................",
];
const VACUUM_PAL = {
  k: "#1d1838",
  c: "#6fe3ff",
  w: "#ffffff",
  p: "#7b4fd6",
  y: "#ffd84a",
  g: "#8a8fa3",
};

const BACKPACK = [
  "................",
  "......kkkk......",
  ".....k....k.....",
  "...kkkkkkkkkk...",
  "..kppppppppppk..",
  "..kpddddddddpk..",
  "..kpdppyyppdpk..",
  "..kpdpyyyypdpk..",
  "..kpdppyyppdpk..",
  "..kpddddddddpk..",
  "..kppppppppppk..",
  "..kpkppppppkpk..",
  "..kpkppppppkpk..",
  "..kppppppppppk..",
  "...kkkkkkkkkk...",
  "................",
];
const BACKPACK_PAL = { k: "#1d1838", p: "#3a4fa8", d: "#26357a", y: "#ffd84a" };

// Star Keeper Trophy: a cup holding a star (cosmetic codex reward).
const TROPHY = [
  "................",
  ".......ss.......",
  "......swws......",
  ".....ssssss.....",
  "...kkkssssskk...",
  "..kyykkssskyyk..",
  "..ky.kyyyyk.yk..",
  "..ky.kyhyyk.yk..",
  "...kykyyyykyk...",
  "....kkyyyykk....",
  "......kyyk......",
  "......kyyk......",
  ".....kyyyyk.....",
  "....kppppppk....",
  "....kkkkkkkk....",
  "................",
];
const TROPHY_PAL = {
  k: "#5a3d00",
  y: "#ffc83d",
  h: "#fff2b0",
  s: "#ffd84a",
  w: "#fffbe0",
  p: "#7b4fd6",
};

const SPARKLE = [
  "................",
  ".......w........",
  ".......w........",
  "......www.......",
  ".......w........",
  "...w...w...w....",
  "....w.www.w.....",
  ".wwwwwwwwwwwww..",
  "....w.www.w.....",
  "...w...w...w....",
  ".......w........",
  "......www.......",
  ".......w........",
  ".......w........",
  "................",
  "................",
];

function scaleOnto(dst, dw, src, scale, ox, oy) {
  for (let y = 0; y < src.h; y++)
    for (let x = 0; x < src.w; x++) {
      const si = (y * src.w + x) * 4;
      if (src.buf[si + 3] === 0) continue;
      for (let dy = 0; dy < scale; dy++)
        for (let dx = 0; dx < scale; dx++) {
          const di = ((oy + y * scale + dy) * dw + ox + x * scale + dx) * 4;
          src.buf.copy(dst, di, si, si + 4);
        }
    }
}

function packIcon() {
  const size = 128;
  const buf = Buffer.alloc(size * size * 4);
  // Night-sky gradient background.
  for (let y = 0; y < size; y++)
    for (let x = 0; x < size; x++) {
      const t = y / size;
      const i = (y * size + x) * 4;
      buf[i] = Math.round(20 + 30 * t);
      buf[i + 1] = Math.round(16 + 20 * t);
      buf[i + 2] = Math.round(60 + 60 * t);
      buf[i + 3] = 255;
    }
  // Deterministic scattered background stars.
  let seed = 7;
  const rnd = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
  for (let n = 0; n < 40; n++) {
    const x = Math.floor(rnd() * size);
    const y = Math.floor(rnd() * size);
    const i = (y * size + x) * 4;
    buf[i] = buf[i + 1] = 255;
    buf[i + 2] = 200 + Math.floor(rnd() * 55);
  }
  scaleOnto(buf, size, fromMap("vacuum", VACUUM, VACUUM_PAL), 6, 16, 16);
  scaleOnto(buf, size, fromMap("star", STAR, SHARDS.shard_twinkle), 3, 76, 4);
  return { w: size, h: size, buf };
}

function write(rel, img) {
  const file = join(root, rel);
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, encodePng(img.w, img.h, img.buf));
  console.log("wrote", rel);
}

for (const [name, pal] of Object.entries(SHARDS))
  write(`packs/RP/textures/items/${name}.png`, fromMap(name, STAR, pal));
write("packs/RP/textures/items/star_vacuum.png", fromMap("vacuum", VACUUM, VACUUM_PAL));
write("packs/RP/textures/items/star_trophy.png", fromMap("trophy", TROPHY, TROPHY_PAL));
write("packs/RP/textures/items/star_backpack.png", fromMap("backpack", BACKPACK, BACKPACK_PAL));
write("packs/RP/textures/particle/star_sparkle.png", fromMap("sparkle", SPARKLE, { w: "#ffffff" }));
const icon = packIcon();
write("packs/BP/pack_icon.png", icon);
write("packs/RP/pack_icon.png", icon);
