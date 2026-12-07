// async
// Debug probe: when does Instagram ask for the next batch of feed posts, and how long does the answer take?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var events = [], t0 = Date.now();
function geo() { var a = document.querySelector('article'), list = a ? a.parentElement : null; return { y: Math.round(scrollY), toEnd: Math.round(document.documentElement.scrollHeight - scrollY - innerHeight), padBottom: list ? Math.round(parseFloat(list.style.paddingBottom) || 0) : -1, posts: document.getElementsByTagName('article').length }; }
var send = XMLHttpRequest.prototype.send;
XMLHttpRequest.prototype.send = function (body) {
  if (String(body).indexOf('PolarisFeedRootPagination') >= 0) {
    var g = geo(), started = Date.now(); g.t = started - t0; g.what = 'ask'; events.push(g);
    this.addEventListener('load', function () { var h = geo(); h.t = Date.now() - t0; h.what = 'answer'; h.took = Date.now() - started; h.kb = Math.round((this.responseText || '').length / 1024); events.push(h); });
  }
  return send.apply(this, arguments);
};
var bottomHits = 0;
for (var i = 0; i < 150; i++) { window.scrollBy(0, 120); await wait(200); if (document.documentElement.scrollHeight - scrollY - innerHeight < 3) { bottomHits++; } }
return JSON.stringify({ feed: window.__unhookedFeed || null, bottomHits: bottomHits, events: events });
