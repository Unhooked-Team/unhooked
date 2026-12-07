// async
// Debug probe: is web calling switched on for this account and browser? Reads Instagram's own switches, starts nothing.
var out = { ua: navigator.userAgent.slice(0, 70), gate: {}, ctx: [] };
var loader = window.require('Bootloader');
function load(n) { return new Promise(function (res) { var d = false; try { loader.loadModules([n], function (m) { if (!d) { d = true; res(m); } }, 'unhookedProbe'); } catch (e) { res(null); } setTimeout(function () { if (!d) { d = true; res(null); } }, 8000); }); }
var g = await load('PolarisCallGatingHelpers'), ua = await load('PolarisUA'), ring = await load('RTWebIncomingRingConfiguration');
function call(o, k) { try { return o && typeof o[k] === 'function' ? o[k]() : 'none'; } catch (e) { return 'error ' + String(e).slice(0, 60); } }
out.gate = { webCalling: call(g, 'isWebCallingEnabled'), verifiedOnly: call(g, 'isVerifiedUserAndCallingEnabled'), incoming: call(g, 'isIncomingCallEnabled'), newPath: call(g, 'isCallsPathMigrationEnabled'), isDesktop: call(ua, 'isDesktop'), ringClient: call(ring, 'isSupportedClient') };
if (ring) out.ringSrc = Object.keys(ring).map(function (k) { return k + ': ' + String(ring[k]).slice(0, 500); });
if (!/Macintosh/.test(navigator.userAgent)) {
  var html = await (await fetch('/direct/inbox/', { credentials: 'include' })).text();
  var set = {};
  (html.match(/https:\\\/\\\/static\.cdninstagram\.com\\\/[^"]*?\.js[^"]*/g) || []).forEach(function (u) { set[u.replace(/\\\//g, '/').replace(/\\u0025/g, '%')] = 1; });
  html = '';
  var urls = Object.keys(set), seen = {};
  async function one(u) { try { var t = await (await fetch(u)).text(); var re = /XPolarisDirectThreadControllerRouteBuilder"\)\.buildUR[LI]\(\{[^}]{0,160}\}|"\/direct\/t\/"\s*\+\s*[^;,)]{0,80}|\/direct\/t\/\$\{[^}]{0,60}\}/g, m; while ((m = re.exec(t)) && out.ctx.length < 40) { if (!seen[m[0]]) { seen[m[0]] = 1; out.ctx.push(m[0]); } } } catch (e) {} }
  for (var i = 0; i < urls.length && i < 440; i += 12) { await Promise.all(urls.slice(i, i + 12).map(one)); }
}
return JSON.stringify(out);
