import Phaser from 'phaser';
import { app, persist } from '../app';
import { sfx } from '../audio/sfx';
import { t } from '../core/i18n';
import { applyOwned, displayPrice, PRODUCTS, type ProductId } from '../platform/purchases';
import { services } from '../platform/services';
import { Button } from '../ui/button';
import { BTN, COLORS, MIN_TOUCH, textStyle, W } from '../ui/theme';

const INFO: Record<ProductId, { name: 'shop.removeAds' | 'shop.starter'; desc: 'shop.removeAdsDesc' | 'shop.starterDesc'; owned: () => boolean }> = {
  remove_ads: { name: 'shop.removeAds', desc: 'shop.removeAdsDesc', owned: () => app.save.purchases.removeAds },
  starter_pack: { name: 'shop.starter', desc: 'shop.starterDesc', owned: () => app.save.purchases.starterPack },
};

/** One-time purchases only (example prices, mock store). */
export class ShopScene extends Phaser.Scene {
  private status!: Phaser.GameObjects.Text;
  private busy = false;

  constructor() {
    super('Shop');
  }

  create(): void {
    this.busy = false;
    this.cameras.main.setBackgroundColor(COLORS.bgDeep);
    new Button(this, 70, 50, 120, MIN_TOUCH, t('common.back'), () => this.scene.start('Menu'), { fontSize: 18, name: 'back' });
    this.add.text(W / 2, 50, t('shop.title'), textStyle(30, COLORS.text, true)).setOrigin(0.5);
    PRODUCTS.forEach((p, i) => this.productCard(p.id, 250 + i * 230));
    new Button(this, W / 2, 740, 260, MIN_TOUCH, t('shop.restore'), () => void this.restore(), { fontSize: 18, name: 'restore' });
    this.status = this.add.text(W / 2, 810, '', textStyle(20, '#7dff9b', true)).setOrigin(0.5);
    this.add.text(W / 2, 880, t('shop.note'), { ...textStyle(14, COLORS.textDim), wordWrap: { width: W - 60 }, align: 'center' }).setOrigin(0.5);
  }

  private productCard(id: ProductId, y: number): void {
    const product = PRODUCTS.find((p) => p.id === id)!;
    const info = INFO[id];
    const g = this.add.graphics();
    g.fillStyle(COLORS.panel, 1).fillRoundedRect(30, y - 90, W - 60, 190, 18);
    g.lineStyle(2, id === 'starter_pack' ? 0x00fff0 : COLORS.accent, 0.7).strokeRoundedRect(30, y - 90, W - 60, 190, 18);
    if (id === 'starter_pack') {
      ['beat', 'chord', 'tempo', 'spark', 'echo'].forEach((u, k) => this.add.image(80 + k * 52, y + 50, `unit_${u}_neon`).setScale(0.7));
    } else {
      this.add.text(100, y + 58, 'AD', textStyle(20, '#ffd166', true)).setOrigin(0.5);
      g.lineStyle(4, COLORS.bad, 1).strokeCircle(100, y + 58, 24).lineBetween(83, y + 41, 117, y + 75);
    }
    this.add.text(56, y - 62, t(info.name), textStyle(26, COLORS.text, true));
    this.add.text(56, y - 22, t(info.desc), { ...textStyle(17, COLORS.textDim), wordWrap: { width: W - 120 } });
    const owned = info.owned();
    const btn = new Button(this, 410, y + 46, 170, MIN_TOUCH, owned ? t('shop.owned') : t('shop.buy', { price: displayPrice(product, app.lang) }), async () => {
      if (this.busy || info.owned()) return;
      this.busy = true;
      const r = await services.iap.purchase(id);
      this.busy = false;
      if (r.status === 'purchased' || r.status === 'already_owned') {
        applyOwned(app.save.purchases, [id]);
        persist();
        sfx.win();
        this.status.setText(t('shop.thanks'));
        this.scene.restart();
      } else {
        this.status.setText(t('shop.cancelled'));
      }
    }, { color: owned ? 0x3a3660 : BTN.pink, fontSize: 18, name: `buy-${id}` });
    btn.setEnabled(!owned);
    if (!owned) this.add.text(410, y + 90, t('shop.priceExample'), textStyle(12, '#ffd166')).setOrigin(0.5);
  }

  private async restore(): Promise<void> {
    const ids = await services.iap.restore();
    applyOwned(app.save.purchases, ids);
    persist();
    this.scene.restart();
  }
}
