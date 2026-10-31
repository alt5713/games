/** 김 서린 유리: 캔버스를 문지르면 지워지고, 충분히 닦이면 onClear 호출 */
export function showFog(stage: HTMLElement, label: string, btnLabel: string, onClear: () => void, onRub?: () => void): () => void {
  const canvas = document.createElement('canvas');
  canvas.className = 'fog';
  canvas.setAttribute('aria-hidden', 'true');
  const lab = document.createElement('div');
  lab.className = 'fog-label';
  lab.innerHTML = `<span></span><br><button class="pill" style="pointer-events:auto;margin-top:10px">${btnLabel}</button>`;
  lab.querySelector('span')!.textContent = label;
  stage.append(canvas, lab);
  const rect = stage.getBoundingClientRect();
  const dpr = Math.min(2, window.devicePixelRatio || 1);
  canvas.width = Math.max(1, Math.round(rect.width * dpr));
  canvas.height = Math.max(1, Math.round(rect.height * dpr));
  const ctx = canvas.getContext('2d');
  const W = canvas.width, H = canvas.height;
  if (ctx) {
    const g = ctx.createLinearGradient(0, 0, 0, H);
    g.addColorStop(0, 'rgba(240,244,250,0.93)');
    g.addColorStop(1, 'rgba(232,238,246,0.95)');
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, W, H);
    for (let i = 0; i < 140; i++) {
      const x = Math.random() * W, y = Math.random() * H, r = (1 + Math.random() * 3.5) * dpr;
      ctx.fillStyle = 'rgba(255,255,255,0.75)';
      ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
    }
  }
  // 닦인 정도: 12x16 격자 칸 중 지운 칸 비율
  const GX = 12, GY = 16;
  const wiped = new Set<number>();
  let done = false;
  let last: { x: number; y: number } | null = null;
  let rubTick = 0;
  const finish = () => {
    if (done) return;
    done = true;
    canvas.classList.add('gone');
    lab.style.opacity = '0';
    setTimeout(() => { canvas.remove(); lab.remove(); }, 800);
    onClear();
  };
  const rub = (cx: number, cy: number) => {
    const b = canvas.getBoundingClientRect();
    const x = (cx - b.left) * dpr, y = (cy - b.top) * dpr;
    const R = 42 * dpr;
    if (ctx) {
      ctx.globalCompositeOperation = 'destination-out';
      ctx.lineCap = 'round';
      ctx.lineWidth = R * 2;
      ctx.beginPath();
      ctx.moveTo(last ? last.x : x, last ? last.y : y);
      ctx.lineTo(x, y);
      ctx.stroke();
      ctx.globalCompositeOperation = 'source-over';
    }
    const steps = last ? Math.ceil(Math.hypot(x - last.x, y - last.y) / (R / 2)) + 1 : 1;
    for (let s = 0; s < steps; s++) {
      const px = last ? last.x + ((x - last.x) * s) / steps : x;
      const py = last ? last.y + ((y - last.y) * s) / steps : y;
      for (let gx = 0; gx < GX; gx++) for (let gy = 0; gy < GY; gy++) {
        const ccx = ((gx + 0.5) / GX) * W, ccy = ((gy + 0.5) / GY) * H;
        if (Math.hypot(ccx - px, ccy - py) < R * 1.1) wiped.add(gy * GX + gx);
      }
    }
    last = { x, y };
    if (++rubTick % 6 === 0) onRub?.();
    if (wiped.size / (GX * GY) > 0.5) finish();
  };
  canvas.addEventListener('pointerdown', (e) => { last = null; rub(e.clientX, e.clientY); canvas.setPointerCapture?.(e.pointerId); });
  canvas.addEventListener('pointermove', (e) => { if (e.buttons || e.pointerType === 'touch') rub(e.clientX, e.clientY); });
  canvas.addEventListener('pointerup', () => { last = null; });
  lab.querySelector('button')!.addEventListener('click', finish);
  return finish;
}
