// async
// Debug probe: read Instagram's incoming-call and browser-support code. Loads and reads code only, starts no call.
var out = { got: {}, users: {} };
var loader = window.require('Bootloader');
var names = ['ZenonRTWebBrowserFeatureSupport', 'ZenonBrowsers', 'PolarisIncomingCallActions', 'useZenonCallInvite', 'XPolarisCallControllerRouteBuilder', 'XFBInstagramEnterCallMutation', 'RTWebIncomingRingConfiguration', 'ZenonMWJoinUtils', 'ZenonJoiningContext'];
function src(v) { return typeof v === 'function' ? v.toString().slice(0, 1400) : (v && typeof v === 'object' ? JSON.stringify(v, function (k, x) { return typeof x === 'function' ? 'fn ' + x.toString().slice(0, 900) : x; }).slice(0, 2600) : String(v).slice(0, 300)); }
function dump(m) {
  if (typeof m === 'function') { var o = { self: m.toString().slice(0, 1400) }; if (m.prototype) Object.getOwnPropertyNames(m.prototype).slice(0, 16).forEach(function (k) { if (k !== 'constructor') { try { o['#' + k] = src(m.prototype[k]); } catch (e) {} } }); Object.getOwnPropertyNames(m).forEach(function (k) { if (['length', 'name', 'prototype', 'displayName', 'arguments', 'caller'].indexOf(k) < 0) { try { o['.' + k] = src(m[k]); } catch (e) {} } }); return o; }
  if (m && typeof m === 'object') { var o2 = {}; Object.keys(m).slice(0, 24).forEach(function (k) { try { o2[k] = src(m[k]); } catch (e) { o2[k] = 'err'; } }); return o2; }
  return String(m);
}
await Promise.all(names.map(function (n) { return new Promise(function (res) { var done = false; function fin(v) { if (!done) { done = true; out.got[n] = v; res(); } } try { loader.loadModules([n], function (m) { try { fin(dump(m)); } catch (e) { fin('dump error ' + e); } }, 'unhookedProbe'); } catch (e) { fin('load error ' + String(e).slice(0, 100)); } setTimeout(function () { fin('timeout'); }, 9000); }); }));
var urls = performance.getEntriesByType('resource').map(function (e) { return e.name; }).filter(function (n) { return /\.js(\?|$)/.test(n); });
await Promise.all(urls.slice(0, 140).map(function (u) { return fetch(u).then(function (r) { return r.text(); }).then(function (t) {
  var re = /__d\("([A-Za-z0-9_.$-]+)",\[([^\]]{0,3000})\]/g, m;
  while ((m = re.exec(t))) { ['ZenonCallWindowController', 'RTWebCallWindowOpener', 'IGCallUriBuilder', 'PolarisIncomingCallActions', 'ZenonRTWebBrowserFeatureSupport'].forEach(function (d) { if (m[2].indexOf('"' + d + '"') >= 0) { (out.users[d] = out.users[d] || []).push(m[1]); } }); }
}).catch(function () {}); }));
return JSON.stringify(out);
