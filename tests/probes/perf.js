// async
// Debug probe: how smoothly does the page run while the feed is scrolled? Counts slow frames over 8 seconds.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var gaps = [], last = performance.now(), running = true;
(function frame() { var now = performance.now(); gaps.push(now - last); last = now; if (running) { requestAnimationFrame(frame); } })();
for (var i = 0; i < 16; i++) { window.scrollBy(0, innerHeight * 0.9); await wait(500); }
running = false;
gaps.sort(function (a, b) { return a - b; });
var total = gaps.reduce(function (a, b) { return a + b; }, 0);
return JSON.stringify({ frames: gaps.length, over50ms: gaps.filter(function (g) { return g > 50; }).length, over100ms: gaps.filter(function (g) { return g > 100; }).length, worstMs: Math.round(gaps[gaps.length - 1]), p95: Math.round(gaps[Math.floor(gaps.length * 0.95)]), blockedMs: Math.round(gaps.filter(function (g) { return g > 34; }).reduce(function (a, g) { return a + g - 17; }, 0)), seconds: Math.round(total / 100) / 10, articles: document.getElementsByTagName('article').length, hidden: document.querySelectorAll('article[data-unhooked-hidden]').length });
