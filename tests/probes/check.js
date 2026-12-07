// async
// Debug probe: scrolls the feed and counts what is still visible, for checking each toggle.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function vis(el) { var r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0; }
var out = { path: location.pathname };
var g = document.querySelector("a[href='/reels/']");
out.gear = g ? { w: Math.round(g.getBoundingClientRect().width), x: Math.round(g.getBoundingClientRect().left), img: getComputedStyle(g).backgroundImage.slice(0, 24), kidsHidden: g.children[0] ? getComputedStyle(g.children[0]).visibility : null } : null;
out.bar = Array.prototype.filter.call(document.querySelectorAll('a[href]'), function (a) { var r = a.getBoundingClientRect(); return r.width > 0 && r.top > innerHeight - 60 && r.height === 48; }).map(function (a) { return Math.round(a.getBoundingClientRect().left); });
out.storyButtons = Array.prototype.filter.call(document.querySelectorAll("[aria-label^='Story by']"), vis).length;
out.filter = getComputedStyle(document.documentElement).filter;
var seen = { ad: 0, suggested: 0, video: 0, counts: 0, likeIcons: 0, articles: 0 };
for (var k = 0; k < 6; k++) {
  Array.prototype.forEach.call(document.querySelectorAll('article'), function (a) {
    if (!vis(a) || a.__uh) { return; } a.__uh = 1; seen.articles++;
    var labels = Array.prototype.map.call(a.querySelectorAll('span'), function (s) { return s.children.length ? '' : s.textContent.trim(); });
    if (labels.indexOf('Ad') !== -1) { seen.ad++; }
    if (labels.indexOf('Suggested for you') !== -1) { seen.suggested++; }
    if (a.querySelector('video')) { seen.video++; }
    seen.counts += Array.prototype.filter.call(a.querySelectorAll("section span[role='button']"), vis).length;
    seen.likeIcons += Array.prototype.filter.call(a.querySelectorAll("svg[aria-label='Like']"), vis).length;
  });
  window.scrollBy(0, innerHeight * 1.5); await wait(1200);
}
out.visible = seen;
return JSON.stringify(out);
