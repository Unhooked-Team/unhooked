// async
// Debug probe: why is a post's own page empty? Looks for what hides the post, and at the messages badge.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(3000);
function mask(s) { return (s || '').replace(/[0-9]/g, 'N').slice(0, 40); }
var out = { path: location.pathname.replace(/\/p\/[^/]+/, '/p/CODE'), chain: [] };
var a = document.querySelector('article');
out.article = !!a;
var el = a;
while (el && el !== document.documentElement && out.chain.length < 14) {
  var cs = getComputedStyle(el), r = el.getBoundingClientRect();
  out.chain.push({ tag: el.tagName, display: cs.display, vis: cs.visibility, op: cs.opacity, w: Math.round(r.width), h: Math.round(r.height), hidden: el.getAttribute('data-unhooked-hidden'), kids: el.childElementCount });
  el = el.parentElement;
}
if (a) { out.inside = Array.prototype.slice.call(a.children, 0, 6).map(function (c) { var cs = getComputedStyle(c), r = c.getBoundingClientRect(); return { tag: c.tagName, display: cs.display, h: Math.round(r.height), kids: c.childElementCount }; }); out.html = a.outerHTML.length; out.imgs = a.querySelectorAll('img').length; out.videos = a.querySelectorAll('video').length; }
var style = document.getElementById('unhooked-style');
out.postRules = style ? (style.textContent.match(/article:has\([^)]*\)[^{]*\{[^}]*\}/g) || []).map(function (s) { return s.replace(/\/[A-Za-z0-9_-]{6,}\//g, '/CODE/').slice(0, 90); }).slice(0, 6) : null;
out.feed = window.__unhookedFeed ? JSON.stringify(window.__unhookedFeed).slice(0, 200) : null;
var dm = document.querySelector("a[href='/direct/inbox/']");
if (dm) { out.badge = { label: mask(dm.getAttribute('aria-label')), parts: Array.prototype.filter.call(dm.querySelectorAll('div,span'), function (e) { return !e.childElementCount; }).slice(0, 8).map(function (e) { var r = e.getBoundingClientRect(); return { w: Math.round(r.width), h: Math.round(r.height), bg: getComputedStyle(e).backgroundColor, text: mask(e.textContent) }; }) }; }
return JSON.stringify(out);
