/** 아주 작은 DOM 헬퍼 (프레임워크 없이). */
type Attrs = Record<string, string | number | boolean | ((ev: Event) => void) | undefined>;
type Child = Node | string | number | null | undefined | false;

export function h<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Attrs = {}, ...children: Child[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === undefined || v === false) continue;
    if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2).toLowerCase(), v as EventListener);
    else if (k === 'class') el.className = String(v);
    else if (k === 'html') el.innerHTML = String(v);
    else el.setAttribute(k, v === true ? '' : String(v));
  }
  for (const c of children) if (c !== null && c !== undefined && c !== false) el.append(c instanceof Node ? c : String(c));
  return el;
}

/** 텍스트가 바뀔 때만 DOM 을 건드린다 (HUD 매 프레임 갱신 비용 절감) */
export function setText(el: HTMLElement, s: string): void {
  if (el.textContent !== s) el.textContent = s;
}

export function setWidth(el: HTMLElement, pct: number): void {
  const v = `${Math.max(0, Math.min(100, pct)).toFixed(1)}%`;
  if (el.style.width !== v) el.style.width = v;
}

export function clear(el: Element): void {
  while (el.firstChild) el.removeChild(el.firstChild);
}
