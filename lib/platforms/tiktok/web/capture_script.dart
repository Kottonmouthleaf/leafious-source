/// Injected into the hidden TikTok LIVE page before TikTok's own code runs.
///
/// TikTok's page signs and opens its own Webcast connection (that's the hard
/// part every tool needs a sign server for). We simply listen in: every binary
/// message the page receives is forwarded to Leafious, where WebcastDecoder
/// turns it into chat/gift/like events. Nothing is sent to TikTok on the
/// user's behalf, and no third-party server is involved.
const String tiktokCaptureScript = r'''
(function () {
  if (window.__leafiousHooked) return;
  window.__leafiousHooked = true;

  // 0) This page runs hidden inside Leafious. Make it behave like a page that
  //    is open and on screen, so TikTok never slows down or pauses live data.
  try {
    Object.defineProperty(document, 'hidden', { configurable: true, get: function () { return false; } });
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: function () { return 'visible'; } });
    Object.defineProperty(document, 'webkitHidden', { configurable: true, get: function () { return false; } });
    document.hasFocus = function () { return true; };
    var stopEvt = function (e) { e.stopImmediatePropagation(); };
    document.addEventListener('visibilitychange', stopEvt, true);
    window.addEventListener('blur', stopEvt, true);
    window.addEventListener('pagehide', stopEvt, true);
  } catch (e) {}

  var queue = [];
  var ready = false;
  function bridge() { return window.flutter_inappwebview && window.flutter_inappwebview.callHandler; }
  function flush() {
    if (!bridge()) return;
    ready = true;
    while (queue.length) { var m = queue.shift(); window.flutter_inappwebview.callHandler(m[0], m[1]); }
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', flush);
  function post(name, payload) {
    if (ready || bridge()) { ready = true; try { window.flutter_inappwebview.callHandler(name, payload); } catch (e) {} }
    else if (queue.length < 800) queue.push([name, payload]);
  }
  setInterval(flush, 500);

  function toB64(buf) {
    var bytes = new Uint8Array(buf), out = '';
    for (var i = 0; i < bytes.length; i += 0x8000) {
      out += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    }
    return btoa(out);
  }
  function isWebcast(url) { url = String(url || ''); return url.indexOf('webcast') !== -1 && url.indexOf('/im/') !== -1; }

  // 1) WebSocket push connection
  var NativeWS = window.WebSocket;
  function HookedWS(url, protocols) {
    var ws = protocols === undefined ? new NativeWS(url) : new NativeWS(url, protocols);
    if (isWebcast(url)) {
      post('ldSocket', { state: 'connecting' });
      ws.addEventListener('open', function () { post('ldSocket', { state: 'open' }); });
      ws.addEventListener('close', function (e) { post('ldSocket', { state: 'close', code: e.code }); });
      ws.addEventListener('message', function (ev) {
        var d = ev.data;
        if (d instanceof ArrayBuffer) { post('ldFrame', toB64(d)); }
        else if (d && typeof d.arrayBuffer === 'function') { d.arrayBuffer().then(function (b) { post('ldFrame', toB64(b)); }); }
      });
    }
    return ws;
  }
  HookedWS.prototype = NativeWS.prototype;
  HookedWS.CONNECTING = 0; HookedWS.OPEN = 1; HookedWS.CLOSING = 2; HookedWS.CLOSED = 3;
  window.WebSocket = HookedWS;

  // 2) HTTP polling fallback the page uses when sockets are unavailable
  var nativeFetch = window.fetch;
  window.fetch = function (input) {
    var p = nativeFetch.apply(this, arguments);
    try {
      var url = typeof input === 'string' ? input : (input && input.url) || '';
      if (isWebcast(url) && url.indexOf('/fetch') !== -1) {
        p.then(function (r) { return r.clone().arrayBuffer(); })
         .then(function (b) { post('ldFrame', toB64(b)); })
         .catch(function () {});
      }
    } catch (e) {}
    return p;
  };

  // 2b) Same for the older XMLHttpRequest polling.
  var NativeXHR = window.XMLHttpRequest;
  if (NativeXHR) {
    var open = NativeXHR.prototype.open;
    NativeXHR.prototype.open = function (method, url) {
      try {
        if (isWebcast(url) && String(url).indexOf('/fetch') !== -1) {
          this.addEventListener('load', function () {
            try { if (this.response instanceof ArrayBuffer) post('ldFrame', toB64(this.response)); } catch (e) {}
          });
        }
      } catch (e) {}
      return open.apply(this, arguments);
    };
  }

  // 3) Keep the hidden page silent. (Muted, not paused: a paused player can
  //    make TikTok's page think nobody is watching and slow the chat down.)
  setInterval(function () {
    var media = document.querySelectorAll('video, audio');
    for (var i = 0; i < media.length; i++) { try { media[i].muted = true; media[i].volume = 0; } catch (e) {} }
  }, 2000);

  // 4) Let Leafious know when TikTok's own connection drops / comes back.
  setInterval(function () { post('ldSocket', { state: 'alive' }); }, 15000);
})();
''';
