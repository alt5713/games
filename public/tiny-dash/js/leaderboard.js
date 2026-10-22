/**
 * 닉네임 리더보드 (Firestore, 가입 없음)
 */
const LB_NICK_RE = /^[가-힣a-zA-Z0-9]{2,12}$/;
const LB_BANNED = ['시발', '씨발', 'ㅅㅂ', '병신', '븅신', '개새', '좆', '존나', '지랄', '미친놈', '미친년', '애미', '애비', '느금', '섹스',
  'fuck', 'shit', 'bitch', 'cunt', 'dick', 'pussy', 'nigger', 'nigga', 'fag', 'slut', 'whore', 'sex', 'porn', 'admin', 'tinydash'];
const LB_SHARE_URL = 'https://game.alt5713.com/tiny-dash';

function lbRandomId() {
  const c = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  const a = new Uint32Array(20); crypto.getRandomValues(a);
  return Array.from(a, n => c[n % c.length]).join('');
}
function lbKstKeys(date = new Date()) {
  const k = new Date(date.getTime() + 9 * 3600 * 1000);
  const fmt = d => String(d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate());
  const dow = k.getUTCDay() === 0 ? 7 : k.getUTCDay();
  const mon = new Date(k.getTime() - (dow - 1) * 86400 * 1000);
  return { dayKey: fmt(k), weekKey: fmt(mon) };
}
function lbValidateNick(nick) {
  if (!LB_NICK_RE.test(nick)) return '닉네임은 한글/영문/숫자 2~12자로 입력해 주세요.';
  const low = nick.toLowerCase();
  if (LB_BANNED.some(w => low.includes(w))) return '사용할 수 없는 단어가 포함되어 있어요.';
  return null;
}
function lbEsc(s) { return String(s).replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch])); }

class Leaderboard {
  constructor() {
    this.db = null;
    try {
      if (window.firebase && typeof TINYDASH_FIREBASE_CONFIG !== 'undefined') {
        const app = firebase.apps.length ? firebase.app() : firebase.initializeApp(TINYDASH_FIREBASE_CONFIG);
        this.db = app.firestore();
      }
    } catch (e) { console.warn('Leaderboard disabled:', e); }
    this.sessionId = null;
    this.sessionReady = null;
    this.lastScore = 0;
    this.submitted = false;
    this.mine = JSON.parse(localStorage.getItem('tinydash_my_entries') || '[]');
    this.tab = 'day';
    this.bindUI();
  }

  bindUI() {
    this.$ = id => document.getElementById(id);
    this.nickInput = this.$('lb-nick');
    this.nickInput.value = localStorage.getItem('tinydash_nickname') || '';
    this.$('lb-submit').addEventListener('click', () => this.submit());
    this.nickInput.addEventListener('keydown', e => { e.stopPropagation(); if (e.key === 'Enter') this.submit(); });
    this.$('lb-open').addEventListener('click', e => { e.stopPropagation(); this.open(); });
    this.$('lb-open-top').addEventListener('click', e => { e.stopPropagation(); e.currentTarget.blur(); this.open(); });
    this.$('lb-close').addEventListener('click', () => this.close());
    this.$('lb-modal').addEventListener('click', e => { if (e.target.id === 'lb-modal') this.close(); });
    document.querySelectorAll('.lb-tab').forEach(b => b.addEventListener('click', () => this.load(b.dataset.tab)));
    this.$('lb-share').addEventListener('click', () => this.share());
  }

  isOpen() { return this.$('lb-modal').classList.contains('show'); }

  // 게임 시작 시 서버 타임스탬프 세션 생성
  startSession() {
    this.sessionId = lbRandomId();
    this.submitted = false;
    if (!this.db) return;
    const sid = this.sessionId;
    this.sessionReady = this.db.collection('tinydash_sessions').doc(sid)
      .set({ startedAt: firebase.firestore.FieldValue.serverTimestamp() })
      .catch(e => { console.warn('session failed', e); });
  }

  onGameOver(score) {
    this.lastScore = score;
    const st = this.$('lb-status');
    st.textContent = ''; st.className = 'lb-status';
    this.$('lb-form').style.display = (this.db && score > 0) ? 'flex' : 'none';
    this.$('lb-submit').disabled = false;
  }

  async submit() {
    if (this.submitted || !this.db) return;
    const nick = this.nickInput.value.trim();
    const err = lbValidateNick(nick);
    const st = this.$('lb-status');
    if (err) { st.textContent = err; st.className = 'lb-status err'; return; }
    localStorage.setItem('tinydash_nickname', nick);
    this.$('lb-submit').disabled = true;
    st.textContent = '등록 중...'; st.className = 'lb-status';
    try {
      await this.sessionReady;
      const keys = lbKstKeys();
      const data = { nickname: nick, score: this.lastScore, createdAt: firebase.firestore.FieldValue.serverTimestamp() };
      const batch = this.db.batch();
      batch.set(this.db.collection('tinydash_scores').doc(this.sessionId), data);
      batch.set(this.db.collection('tinydash_daily').doc(keys.dayKey).collection('scores').doc(this.sessionId), data);
      batch.set(this.db.collection('tinydash_weekly').doc(keys.weekKey).collection('scores').doc(this.sessionId), data);
      await batch.commit();
      this.submitted = true;
      this.mine.push(this.sessionId); this.mine = this.mine.slice(-200);
      localStorage.setItem('tinydash_my_entries', JSON.stringify(this.mine));
      st.textContent = '점수가 등록되었어요! 🏆'; st.className = 'lb-status ok';
      this.$('lb-form').style.display = 'none';
      this.open();
    } catch (e) {
      console.warn('submit failed', e);
      this.$('lb-submit').disabled = false;
      st.textContent = '등록에 실패했어요. 잠시 후 다시 시도해 주세요.'; st.className = 'lb-status err';
    }
  }

  open() { this.$('lb-modal').classList.add('show'); this.load(this.tab); }
  close() { this.$('lb-modal').classList.remove('show'); }

  async load(tab) {
    this.tab = tab;
    document.querySelectorAll('.lb-tab').forEach(b => b.classList.toggle('active', b.dataset.tab === tab));
    const list = this.$('lb-list');
    if (!this.db) { list.innerHTML = '<li class="lb-empty">랭킹을 불러올 수 없어요.</li>'; return; }
    list.innerHTML = '<li class="lb-empty">불러오는 중...</li>';
    try {
      const keys = lbKstKeys();
      let q = this.db.collection('tinydash_scores');
      if (tab === 'day') q = this.db.collection('tinydash_daily').doc(keys.dayKey).collection('scores');
      if (tab === 'week') q = this.db.collection('tinydash_weekly').doc(keys.weekKey).collection('scores');
      const snap = await q.orderBy('score', 'desc').limit(20).get();
      if (snap.empty) { list.innerHTML = '<li class="lb-empty">아직 기록이 없어요. 첫 번째 주인공이 되어 보세요!</li>'; return; }
      const myNick = localStorage.getItem('tinydash_nickname');
      let html = '', rank = 0;
      snap.forEach(doc => {
        rank++;
        const d = doc.data();
        const me = this.mine.includes(doc.id);
        const medal = ['🥇', '🥈', '🥉'][rank - 1] || rank;
        html += `<li class="${me ? 'me' : ''}"><span class="r">${medal}</span><span class="n">${lbEsc(d.nickname)}${me ? ' <em>(나)</em>' : ''}</span><span class="s">${d.score}</span></li>`;
      });
      list.innerHTML = html;
    } catch (e) {
      console.warn('load failed', e);
      list.innerHTML = '<li class="lb-empty">랭킹을 불러오지 못했어요.</li>';
    }
  }

  share() {
    const text = `Tiny Dash에서 ${this.lastScore}점을 기록했어요! 🐸🌪️ 내 기록을 깨 보세요!`;
    const url = 'https://twitter.com/intent/tweet?text=' + encodeURIComponent(text) + '&url=' + encodeURIComponent(LB_SHARE_URL);
    window.open(url, '_blank', 'noopener');
  }
}
