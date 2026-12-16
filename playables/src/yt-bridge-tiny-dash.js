(function () {
  var Y = window.YTB;
  var CHARS = ['random', 'frog', 'duckling', 'hen', 'pig', 'penguin'];
  var data = Object.create(null);
  var timer = 0;

  function snapshot() {
    var items = {};
    Object.keys(data).forEach(function (k) { if (k !== 'tinydash_muted') items[k] = data[k]; });
    return JSON.stringify({ v: 1, items: items });
  }
  function flush() { timer = 0; Y.saveData(snapshot()); }
  function schedule() { if (!timer) timer = setTimeout(flush, 0); }
  function restore(text) {
    try {
      var o = JSON.parse(text);
      if (!o || o.v !== 1 || !o.items || typeof o.items !== 'object') return;
      Object.keys(o.items).forEach(function (k) {
        var v = o.items[k];
        if (k.indexOf('tinydash_') !== 0 || k === 'tinydash_muted' || typeof v !== 'string') return;
        if (k === 'tinydash_character' && CHARS.indexOf(v) < 0) return;
        data[k] = v;
      });
    } catch (e) { return; }
  }

  window.ytStore = {
    getItem: function (k) { return k in data ? data[k] : null; },
    setItem: function (k, v) { data[k] = String(v); schedule(); },
    removeItem: function (k) { delete data[k]; schedule(); }
  };

  var proto = TinyDashGame.prototype;
  var animate = proto.animate;
  var move = proto.move;
  proto.animate = function (now) {
    if (Y.paused) { this.ytRunning = false; return; }
    this.ytRunning = true;
    animate.call(this, now);
  };
  proto.move = function (dx, dz) { if (!Y.paused) return move.call(this, dx, dz); };

  Object.defineProperty(sound, 'isMuted', { get: function () { return !Y.audio; }, set: function () {}, configurable: true });
  var initSound = sound.init;
  sound.init = function () { if (Y.audio) initSound.call(this); };

  window.addEventListener('keydown', function (e) {
    if (e.key === 'm' || e.key === 'M') e.stopImmediatePropagation();
  }, true);

  Y.onAudio(function (on) {
    if (!sound.ctx) return;
    if (on) sound.ctx.resume(); else sound.ctx.suspend();
  });
  Y.onPause(function () {
    if (timer) { clearTimeout(timer); flush(); }
    if (sound.ctx) sound.ctx.suspend();
  });
  Y.onResume(function () {
    var g = window.gameInstance;
    if (sound.ctx && Y.audio) sound.ctx.resume();
    if (!g) return;
    g.lastTime = performance.now();
    g.accumulator = 0;
    if (!g.ytRunning) { g.ytRunning = true; requestAnimationFrame(g.animate); }
  });

  document.addEventListener('DOMContentLoaded', function () {
    Y.loadData().then(function (text) {
      restore(text);
      window.gameInstance = new TinyDashGame();
      Y.afterPaint(function () {
        var overlay = document.getElementById('yt-load');
        if (overlay) overlay.remove();
        Y.afterPaint(function () { Y.gameReady(); });
      });
    });
  });
})();
