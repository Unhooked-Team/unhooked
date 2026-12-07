// async
// Debug probe: opens DM threads, finds a shared Reel, opens it and reports the viewer's STRUCTURE.
// It never reads message text.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function d(el) { var r = el.getBoundingClientRect(); var cs = getComputedStyle(el); var o = { tag: el.tagName.toLowerCase(), kids: el.children.length, rect: [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)], sh: el.scrollHeight };
  ['role', 'aria-label', 'href'].forEach(function (a) { var v = el.getAttribute(a); if (v) { o[a] = v.replace(/\/(t|reel|reels|p)\/[^/]+/, '/$1/<id>').slice(0, 50); } });
  if (cs.position !== 'static') { o.pos = cs.position; } if (cs.overflowY !== 'visible') { o.ovY = cs.overflowY; } if (cs.scrollSnapType !== 'none') { o.snap = cs.scrollSnapType; } return o; }
function chain(el, n) { var c = []; while (el && el.tagName !== 'HTML' && n-- > 0) { c.push(d(el)); el = el.parentElement; } return c; }
function shapes() { var s = {}; Array.prototype.forEach.call(document.querySelectorAll('a[href]'), function (a) { var h = a.getAttribute('href').split('?')[0].replace(/\/(t|reel|reels|p|stories)\/[^/]+/, '/$1/<id>'); if (!/^\/(direct|reel|reels|p|explore|stories)\b/.test(h) && h !== '/') { h = '/<other>'; } s[h] = (s[h] || 0) + 1; }); return s; }
function labels() { var l = {}; Array.prototype.forEach.call(document.querySelectorAll('svg[aria-label]'), function (s) { var k = s.getAttribute('aria-label'); l[k] = (l[k] || 0) + 1; }); return l; }
function state() { return { path: location.pathname.replace(/\/(t|reel|reels|p)\/[^/]+/, '/$1/<id>'), videos: document.querySelectorAll('video').length, shapes: shapes(), labels: labels(), dialogs: document.querySelectorAll('[role=dialog]').length }; }
var out = { inbox: state() };
var threads = Array.prototype.slice.call(document.querySelectorAll('a[href^="/direct/t/"]'));
out.threadLinks = threads.length;
if (!threads.length) {
  var cands = Array.prototype.filter.call(document.querySelectorAll('[role=button], [role=listitem], [role=link]'), function (e) { var r = e.getBoundingClientRect(); return r.width > 300 && r.height > 50 && r.height < 110; });
  out.candidates = cands.slice(0, 3).map(function (e) { return chain(e, 3); });
  threads = cands;
}
out.threads = [];
for (var i = 0; i < Math.min(threads.length, 6); i++) {
  var list = document.querySelectorAll('a[href^="/direct/t/"]'); var t = list.length ? list[i] : threads[i];
  if (!t) { break; }
  t.click(); await wait(3500);
  var st = state();
  var reelEls = Array.prototype.slice.call(document.querySelectorAll('a[href*="/reel/"], a[href*="/reels/"]'));
  var clipSvgs = Array.prototype.slice.call(document.querySelectorAll('svg[aria-label="Clip"], svg[aria-label="Reel"], svg[aria-label="Reels"], svg[aria-label="Play"], svg[aria-label="Video"]')).filter(function (s) { return s.getBoundingClientRect().width > 0 && s.getBoundingClientRect().top > 60 && s.getBoundingClientRect().top < innerHeight - 110; });
  var rec = { state: st, reelLinks: reelEls.length, clipSvgs: clipSvgs.length };
  if (reelEls.length || clipSvgs.length) {
    var target = reelEls.length ? reelEls[reelEls.length - 1] : clipSvgs[clipSvgs.length - 1];
    rec.targetChain = chain(target, 7);
    var clickable = reelEls.length ? target : (target.closest('[role=button], a, [tabindex]') || target.parentElement);
    rec.clicked = d(clickable);
    clickable.click(); await wait(4000);
    rec.afterOpen = state();
    var v = document.querySelector('video');
    rec.videoChain = v ? chain(v, 30).filter(function (c) { return c.pos || c.ovY || c.snap || c.role || c.tag !== 'div'; }) : null;
    rec.scrollers = Array.prototype.filter.call(document.querySelectorAll('body *'), function (e) { var cs = getComputedStyle(e); return (cs.overflowY === 'scroll' || cs.overflowY === 'auto') && e.scrollHeight > e.clientHeight + 20; }).slice(0, 6).map(d);
    rec.dialog = document.querySelector('[role=dialog]') ? chain(document.querySelector('[role=dialog]'), 2) : null;
    var sc = Array.prototype.filter.call(document.querySelectorAll('body *'), function (e) { var cs = getComputedStyle(e); return cs.scrollSnapType !== 'none' || ((cs.overflowY === 'scroll' || cs.overflowY === 'auto') && e.scrollHeight > e.clientHeight + 200); });
    sc.forEach(function (e) { e.scrollBy(0, innerHeight); }); window.scrollBy(0, innerHeight);
    await wait(3500);
    rec.afterSwipe = state();
    out.threads.push(rec);
    break;
  }
  out.threads.push(rec);
  history.back(); await wait(2500);
}
return JSON.stringify(out);
