(function () {
  var sdk = window.ytgame;
  var game = sdk && sdk.game;
  var sys = sdk && sdk.system;
  var st = { paused: false, audio: true, loaded: false, canSave: false, first: false, ready: false };
  var cb = { pause: [], resume: [], audio: [] };

  function safe(fn) { try { return fn(); } catch (e) { return undefined; } }
  function fire(list, arg) { list.forEach(function (f) { safe(function () { f(arg); }); }); }
  function afterPaint(fn) { requestAnimationFrame(function () { requestAnimationFrame(fn); }); }

  if (sys && sys.isAudioEnabled) st.audio = safe(function () { return sys.isAudioEnabled(); }) !== false;
  if (sys && sys.onAudioEnabledChange) safe(function () {
    sys.onAudioEnabledChange(function (on) { st.audio = on !== false; fire(cb.audio, st.audio); });
  });
  if (sys && sys.onPause) safe(function () {
    sys.onPause(function () { if (st.paused) return; st.paused = true; fire(cb.pause); });
  });
  if (sys && sys.onResume) safe(function () {
    sys.onResume(function () { if (!st.paused) return; st.paused = false; fire(cb.resume); });
  });

  var BLOCKED = ['keydown', 'keyup', 'pointerdown', 'pointerup', 'pointermove', 'mousedown', 'mouseup', 'click', 'touchstart', 'touchmove', 'touchend', 'wheel'];
  BLOCKED.forEach(function (type) {
    window.addEventListener(type, function (e) {
      if (!st.paused) return;
      e.stopImmediatePropagation();
      if (e.cancelable) e.preventDefault();
    }, { capture: true, passive: false });
  });

  window.YTB = {
    get paused() { return st.paused; },
    get audio() { return st.audio; },
    onPause: function (f) { cb.pause.push(f); },
    onResume: function (f) { cb.resume.push(f); },
    onAudio: function (f) { cb.audio.push(f); },
    afterPaint: afterPaint,
    firstFrameReady: function () {
      if (st.first) return;
      st.first = true;
      if (game && game.firstFrameReady) safe(function () { game.firstFrameReady(); });
    },
    gameReady: function () {
      if (st.ready) return;
      this.firstFrameReady();
      st.ready = true;
      if (game && game.gameReady) safe(function () { game.gameReady(); });
    },
    loadData: function () {
      var p = game && game.loadData ? Promise.resolve().then(function () { return game.loadData(); }) : Promise.reject(new Error('no sdk'));
      return p.then(function (s) { st.loaded = true; st.canSave = true; return typeof s === 'string' ? s : ''; },
        function () { st.loaded = true; return ''; });
    },
    saveData: function (str) {
      if (!st.canSave || !game || !game.saveData || typeof str !== 'string' || str.length > 3 * 1024 * 1024) return;
      safe(function () { var r = game.saveData(str); if (r && r.catch) r.catch(function () {}); });
    }
  };

  document.addEventListener('DOMContentLoaded', function () { afterPaint(function () { window.YTB.firstFrameReady(); }); });
})();
