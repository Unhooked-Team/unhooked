// async
// Debug probe: how does Instagram mark comments under a post, and unread messages? Shapes and labels only, no texts.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(1500);
function mask(s) { return (s || '').replace(/[0-9]/g, 'N').slice(0, 60); }
function hrefShape(h) { return (h || '').replace(/^\/p\/[^/]+/, '/p/CODE').replace(/^\/reel\/[^/]+/, '/reel/CODE').replace(/^\/[A-Za-z0-9._]+\/?$/, '/USER/').replace(/\?.*$/, '?…').slice(0, 50); }
var out = { articles: [], badge: null, keys: {} };
var arts = document.querySelectorAll('article');
for (var i = 0; i < arts.length && out.articles.length < 3; i++) {
  var a = arts[i];
  if (a.getBoundingClientRect().height < 50) continue;
  var info = { links: {}, icons: [], commentLinks: [], bottom: [] };
  a.querySelectorAll('a[href]').forEach(function (l) { var s = hrefShape(l.getAttribute('href')); info.links[s] = (info.links[s] || 0) + 1; if (/comments/.test(s)) info.commentLinks.push({ shape: s, text: mask((l.textContent || '').replace(/[A-Za-z]{12,}/g, 'WORD')), tag: l.parentElement.tagName }); });
  a.querySelectorAll('svg[aria-label]').forEach(function (s) { var l = s.getAttribute('aria-label'); if (info.icons.indexOf(l) < 0) info.icons.push(l); });
  // The part under the picture: its children, as shapes.
  var like = a.querySelector("svg[aria-label='Like'], svg[aria-label='Unlike']");
  var sec = like ? like.closest('section') : null;
  var holder = sec ? sec.parentElement : null;
  if (holder) { for (var c = 0; c < holder.children.length && c < 12; c++) { var ch = holder.children[c]; info.bottom.push({ tag: ch.tagName, kids: ch.childElementCount, len: (ch.textContent || '').length, userLinks: ch.querySelectorAll('a[href]').length, hasComments: !!ch.querySelector("a[href*='comments']"), time: !!ch.querySelector('time'), h: Math.round(ch.getBoundingClientRect().height) }); } }
  out.articles.push(info);
}
var dm = document.querySelector("a[href='/direct/inbox/']");
if (dm) { out.badge = { label: mask(dm.getAttribute('aria-label')), text: mask(dm.textContent), kids: dm.querySelectorAll('*').length, small: Array.prototype.filter.call(dm.querySelectorAll('div,span'), function (e) { var r = e.getBoundingClientRect(); return r.width > 0 && r.width <= 24 && r.height <= 24; }).slice(0, 6).map(function (e) { var r = e.getBoundingClientRect(); return { w: Math.round(r.width), h: Math.round(r.height), bg: getComputedStyle(e).backgroundColor, text: mask(e.textContent) }; }), svg: Array.prototype.map.call(dm.querySelectorAll('svg[aria-label]'), function (s) { return mask(s.getAttribute('aria-label')); }) }; }
document.querySelectorAll('script[type="application/json"]').forEach(function (s) { var t = s.textContent || ''; var re = /"([a-z_]*(?:badge|unseen|unread)[a-z_]*)":\s*(\d+|true|false|null)/gi, m; while ((m = re.exec(t))) { out.keys[m[1]] = (out.keys[m[1]] || []); if (out.keys[m[1]].length < 4) out.keys[m[1]].push(m[2]); } });
out.title = mask(document.title);
return JSON.stringify(out);
