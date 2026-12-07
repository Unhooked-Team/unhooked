// async
// Debug probe: scrolls the feed like a finger would (small steps, down then up) and records every time
// a post moves on the page by itself, the page changes length, or the scroll position jumps unasked.
// Also counts how often Instagram touches the page history while scrolling.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var pushes = 0, replaces = 0;
['pushState', 'replaceState'].forEach(function (name) { var o = history[name]; history[name] = function () { if (name === 'pushState') { pushes++; } else { replaces++; } return o.apply(this, arguments); }; });
function snapshot() {
  var map = {};
  Array.prototype.forEach.call(document.getElementsByTagName('article'), function (a) {
    var l = a.querySelector('a[href*="/p/"], a[href*="/reel/"]'); if (!l) { return; }
    Array.prototype.forEach.call(a.getElementsByTagName('span'), function (sp) { if (!sp.childElementCount && (sp.textContent === 'Suggested for you' || sp.textContent === 'Ad')) { labels[sp.textContent + ' ' + l.getAttribute('href').split('?')[0].length + ':' + l.getAttribute('href').charCodeAt(5)] = 1; } });
    var r = a.getBoundingClientRect(); if (r.height === 0) { return; }
    map[l.getAttribute('href').split('?')[0]] = [Math.round(r.top + scrollY), Math.round(r.height)];
  });
  return map;
}
var labels = {};
var seen = {};
var feedAtStart = window.__unhookedFeed ? JSON.parse(JSON.stringify(window.__unhookedFeed)) : null;
var out = { feedAtStart: feedAtStart, articlesAtStart: document.getElementsByTagName('article').length, maxY: 0, bottomHits: 0, shifts: 0, bigShifts: 0, resizes: 0, jumps: 0, bigJumps: 0, docChanges: 0, examples: [] };
var prev = snapshot(), prevDoc = document.documentElement.scrollHeight;
async function step(dy) {
  var want = scrollY + dy; window.scrollBy(0, dy);
  for (var i = 0; i < 3; i++) {
    await wait(40);
    var now = snapshot(), doc = document.documentElement.scrollHeight;
    if (doc !== prevDoc) { out.docChanges++; }
    Object.keys(now).forEach(function (k) {
      if (!prev[k]) { return; }
      var d = now[k][0] - prev[k][0], h = now[k][1] - prev[k][1];
      if (Math.abs(d) > 2) { out.shifts++; if (Math.abs(d) > 100) { out.bigShifts++; if (out.examples.length < 6) { out.examples.push({ moved: d, heightChange: h, y: Math.round(scrollY) }); } } }
      if (Math.abs(h) > 2) { out.resizes++; }
    });
    prev = now; prevDoc = doc;
  }
  if (scrollY > out.maxY) { out.maxY = Math.round(scrollY); }
  if (dy > 0 && scrollY >= document.documentElement.scrollHeight - innerHeight - 2) { out.bottomHits++; }
  Object.keys(prev).forEach(function (k) { seen[k] = 1; });
  var off = scrollY - want;
  if (Math.abs(off) > 3 && scrollY > 0 && scrollY < document.documentElement.scrollHeight - innerHeight - 5) { out.jumps++; if (Math.abs(off) > 100) { out.bigJumps++; } }
}
for (var d = 0; d < 60; d++) { await step(180); }
for (var u = 0; u < 60; u++) { await step(-180); }
for (var d2 = 0; d2 < 20; d2++) { await step(400); }
for (var u2 = 0; u2 < 20; u2++) { await step(-400); }
out.feed = window.__unhookedFeed || null; out.labelled = Object.keys(labels).map(function (k) { return k.split(' ')[0]; }).reduce(function (m, k) { m[k] = (m[k] || 0) + 1; return m; }, {}); out.finalY = Math.round(scrollY);
out.postsSeen = Object.keys(seen).length;
out.pushes = pushes; out.replaces = replaces; out.articlesHidden = document.querySelectorAll('article[data-unhooked-hidden]').length;
out.mainKids = document.querySelector("main[role='main']").children.length;
return JSON.stringify(out);
