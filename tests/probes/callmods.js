// async
// Debug probe: read the source of Instagram's own "open a call window" code. Loads code only, starts no call.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var names = ['IGCallUriBuilder', 'IGWebCallWindowInitializer', 'RTWebCallWindowOpener', 'ZenonCallWindowOpener_Popup', 'ZenonCallWindowController'];
var out = { hasRequire: typeof window.require, got: {} };
if (typeof window.require !== 'function') return JSON.stringify(out);
var loader; try { loader = window.require('Bootloader'); } catch (e) { out.loaderError = String(e).slice(0, 120); }
function dump(m, depth) {
  if (typeof m === 'function') {
    var o2 = { self: m.toString().slice(0, 500), statics: Object.getOwnPropertyNames(m).slice(0, 20) };
    if (m.prototype && depth < 2) Object.getOwnPropertyNames(m.prototype).slice(0, 24).forEach(function (k) { try { var v = m.prototype[k]; o2['#' + k] = typeof v === 'function' ? v.toString().slice(0, 1500) : typeof v; } catch (e) { o2['#' + k] = 'getter'; } });
    return o2;
  }
  if (m && typeof m === 'object') { var o = {}; Object.keys(m).slice(0, 14).forEach(function (k) { o[k] = depth > 1 ? typeof m[k] : dump(m[k], depth + 1); }); return o; }
  return String(m).slice(0, 200);
}
await Promise.all(names.map(function (n) {
  return new Promise(function (res) {
    var done = false;
    function finish(v) { if (!done) { done = true; out.got[n] = v; res(); } }
    try { loader.loadModules([n], function (m) { try { finish(dump(m, 0)); } catch (e) { finish('dump error ' + e); } }, 'unhookedProbe'); } catch (e) { finish('load error ' + String(e).slice(0, 160)); }
    setTimeout(function () { finish('timeout'); }, 9000);
  });
}));
return JSON.stringify(out);
