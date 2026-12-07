// async
// Debug probe: scroll to the end of the feed until Instagram stops asking for more, then try ways to make it ask again.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var asks = [], answers = [], t0 = Date.now();
var send = XMLHttpRequest.prototype.send;
XMLHttpRequest.prototype.send = function (body) {
  if (String(body).indexOf('PolarisFeedRootPagination') >= 0) { asks.push(Date.now() - t0); this.addEventListener('load', function () { answers.push(Date.now() - t0); }); }
  return send.apply(this, arguments);
};
function toEnd() { return Math.round(document.documentElement.scrollHeight - scrollY - innerHeight); }
var out = { steps: [] };
// 1. Scroll down until stuck: at the end, last answer over 3 s ago, nothing asked since.
var stuckSince = null;
for (var i = 0; i < 200; i++) {
  window.scrollBy(0, 300); await wait(200);
  var pending = asks.length > answers.length;
  if (toEnd() < 5 && !pending) { stuckSince = stuckSince || Date.now(); if (Date.now() - stuckSince > 3500) { break; } } else { stuckSince = null; }
}
var a = document.querySelector('article'), listEl = a ? a.parentElement : null;
out.stuck = { afterSteps: i, asks: asks.length, answers: answers.length, feed: window.__unhookedFeed || null, toEnd: toEnd(), posts: document.getElementsByTagName('article').length, padBottom: listEl ? listEl.style.paddingBottom : null };
// 2. The watchers the page made.
var io = window.__io || [];
out.watchers = io.map(function (rec, n) {
  return { n: n, opts: rec.opts, targets: rec.targets.length, fires: rec.fires.length, lastFireAgo: rec.fires.length ? Date.now() - rec.fires[rec.fires.length - 1].t : null,
    sample: rec.targets.slice(-2).map(function (t) { var r = t.getBoundingClientRect(); return { tag: t.tagName, inArticle: !!t.closest('article'), isArticle: t.tagName === 'ARTICLE', top: Math.round(r.top), h: Math.round(r.height), afterList: listEl ? !!(listEl.compareDocumentPosition(t) & Node.DOCUMENT_POSITION_FOLLOWING) && !listEl.contains(t) : null, connected: t.isConnected }; }) };
});
async function tryIt(name, fn) { var before = asks.length; try { fn(); } catch (e) { out.steps.push({ name: name, error: String(e) }); return false; } await wait(1800); var ok = asks.length > before; out.steps.push({ name: name, asked: ok }); return ok; }
// 3. Attempts, gentlest first.
var done = await tryIt('scroll event', function () { window.dispatchEvent(new Event('scroll')); document.dispatchEvent(new Event('scroll')); });
if (!done) { done = await tryIt('scroll up 1 and back', function () { window.scrollBy(0, -2); setTimeout(function () { window.scrollBy(0, 2); }, 100); }); }
if (!done) { done = await tryIt('scroll up 400 and back', function () { window.scrollBy(0, -400); setTimeout(function () { window.scrollBy(0, 400); }, 300); }); }
if (!done) {
  for (var n = 0; n < io.length && !done; n++) {
    var rec = io[n]; var targets = rec.targets.filter(function (t) { return t.isConnected && !t.closest('article'); });
    if (!targets.length) { continue; }
    done = await tryIt('call watcher ' + n, function () { rec.cb(targets.map(function (t) { var r = t.getBoundingClientRect(); return { isIntersecting: true, intersectionRatio: 1, target: t, time: performance.now(), boundingClientRect: r, intersectionRect: r, rootBounds: null }; }), rec.real); });
  }
}
await wait(3000);
out.end = { asks: asks.length, answers: answers.length, feed: window.__unhookedFeed || null, posts: document.getElementsByTagName('article').length };
return JSON.stringify(out);
