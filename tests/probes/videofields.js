// async
// Debug probe, Bare mode: which fields in the feed data say "this post has a video"? Field names and flags only.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var KEY = 'xdt_api__v1__feed__timeline__connection';
var rows = [], domVideo = {};
function note(conn) {
  (conn.edges || []).forEach(function (e) {
    var m = e && e.node && e.node.media; if (!m) { return; }
    var kids = m.carousel_media || [];
    rows.push({ code: m.code, media_type: m.media_type, product_type: m.product_type, video_versions: m.video_versions ? 'yes' : (m.video_versions === null ? 'null' : 'absent'),
      video_dash: 'video_dash_manifest' in m ? (m.video_dash_manifest ? 'yes' : 'null') : 'absent', is_video: 'is_video' in m ? m.is_video : 'absent',
      kids: kids.length, kidTypes: kids.map(function (k) { return k.media_type; }).join(''), kidVideos: kids.filter(function (k) { return k.video_versions; }).length });
  });
}
function find(o, d) { if (!o || typeof o !== 'object' || d > 16) { return; } if (Array.isArray(o)) { o.forEach(function (x) { find(x, d + 1); }); return; } for (var k in o) { if (k === KEY && o[k]) { note(o[k]); } else if (o[k] && typeof o[k] === 'object') { find(o[k], d + 1); } } }
Array.prototype.forEach.call(document.querySelectorAll('script[type="application/json"]'), function (s) { if (s.textContent.indexOf(KEY) >= 0) { try { find(JSON.parse(s.textContent), 0); } catch (e) {} } });
var real = JSON.parse;
JSON.parse = function (t) { var v = real.apply(this, arguments); try { if (typeof t === 'string' && t.length > 500 && t.indexOf(KEY) >= 0) { find(v, 0); } } catch (e) {} return v; };
function scan() { Array.prototype.forEach.call(document.getElementsByTagName('article'), function (a) { var l = a.querySelector('a[href*="/p/"], a[href*="/reel/"]'); if (!l) { return; } var code = l.getAttribute('href').split('?')[0].split('/').filter(Boolean).pop(); domVideo[code] = domVideo[code] || !!a.querySelector('video'); }); }
for (var i = 0; i < 70; i++) { window.scrollBy(0, 350); scan(); await wait(160); }
await wait(1000); scan(); JSON.parse = real;
var table = {};
rows.forEach(function (r) { var dom = r.code in domVideo ? (domVideo[r.code] ? 'DOMVIDEO' : 'novideo') : 'notdrawn'; delete r.code; var k = JSON.stringify(r) + ' ' + dom; table[k] = (table[k] || 0) + 1; });
return JSON.stringify(table, null, 1);
