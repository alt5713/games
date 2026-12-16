(function () {
  var yt = window.ytgame;
  var live = !!(yt && yt.IN_PLAYABLES_ENV);
  var api = { live: live, ready: Promise.resolve(), gameReady: function () {} };
  window.__yt = api;
  if (!live) return;

  var paused = false;
  var audioOn = true;
  var held = [];
  var contexts = [];
  var store = {};
  var loaded = false;
  var timer = 0;
  var overlay = null;
  var readyCalled = false;

  function blocked() { return paused || !audioOn; }

  function applyAudio() {
    contexts.forEach(function (c) {
      var fn = blocked() ? c.__suspend : c.__resume;
      try { fn.call(c).catch(function () {}); } catch (e) {}
    });
  }

  function flush() {
    clearTimeout(timer);
    timer = 0;
    if (!loaded) return;
    try { yt.game.saveData(JSON.stringify(store)); } catch (e) {}
  }

  function schedule() {
    if (!loaded || timer) return;
    timer = setTimeout(flush, 1000);
  }

  var mem = {
    getItem: function (k) { return Object.prototype.hasOwnProperty.call(store, k) ? store[k] : null; },
    setItem: function (k, v) { store[k] = String(v); schedule(); },
    removeItem: function (k) { delete store[k]; schedule(); },
    clear: function () { store = {}; schedule(); },
    key: function (i) { return Object.keys(store)[i] || null; },
    get length() { return Object.keys(store).length; }
  };
  Object.defineProperty(window, 'localStorage', { configurable: true, get: function () { return mem; } });

  api.ready = Promise.resolve(yt.game.loadData()).then(function (s) {
    try { store = s ? JSON.parse(s) : {}; } catch (e) { store = {}; }
    if (!store || typeof store !== 'object') store = {};
  }).catch(function () { store = {}; }).then(function () { loaded = true; });

  var raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = function (cb) {
    if (paused) { held.push(cb); return 0; }
    return raf(cb);
  };

  ['pointerdown', 'pointermove', 'pointerup', 'mousedown', 'mouseup', 'click', 'touchstart', 'touchmove', 'touchend', 'keydown', 'keyup', 'wheel'].forEach(function (t) {
    window.addEventListener(t, function (e) { if (paused) e.stopImmediatePropagation(); }, true);
  });

  var Base = window.AudioContext || window.webkitAudioContext;
  if (Base) {
    var Wrapped = function (opts) {
      var c = new Base(opts);
      c.__suspend = Base.prototype.suspend;
      c.__resume = Base.prototype.resume;
      c.resume = function () { return blocked() ? Promise.resolve() : Base.prototype.resume.call(c); };
      contexts.push(c);
      if (blocked()) c.__suspend.call(c).catch(function () {});
      return c;
    };
    Wrapped.prototype = Base.prototype;
    window.AudioContext = Wrapped;
    window.webkitAudioContext = Wrapped;
  }

  Promise.resolve(yt.system.isAudioEnabled()).then(function (v) { audioOn = !!v; applyAudio(); });
  yt.system.onAudioEnabledChange(function (v) { audioOn = !!v; applyAudio(); });

  yt.system.onPause(function () {
    paused = true;
    flush();
    applyAudio();
  });
  yt.system.onResume(function () {
    paused = false;
    applyAudio();
    var cbs = held;
    held = [];
    window.dispatchEvent(new Event('yt-resume'));
    cbs.forEach(function (cb) { raf(cb); });
  });

  function showLoading() {
    if (!document.getElementById('load')) {
      overlay = document.createElement('div');
      overlay.style.cssText = 'position:fixed;inset:0;z-index:99999;display:flex;align-items:center;justify-content:center;background:#000;color:#fff;font:600 20px sans-serif';
      overlay.textContent = /^ko/i.test(navigator.language) ? '불러오는 중…' : 'Loading…';
      document.body.appendChild(overlay);
    }
    yt.game.firstFrameReady();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', showLoading);
  else showLoading();

  api.gameReady = function () {
    if (readyCalled) return;
    readyCalled = true;
    if (overlay) overlay.remove();
    yt.game.gameReady();
  };
})();
