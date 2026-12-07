// async
// Debug probe: after the fixes. Checks suggested posts on the feed, or the DM Reel lock, depending on the page.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var out = { path: location.pathname.replace(/\/t\/[^/]+/, '/t/<id>') };
if (location.pathname === '/') {
  var shown = 0, hidden = 0, leaked = 0;
  for (var k = 0; k < 8; k++) {
    Array.prototype.forEach.call(document.querySelectorAll('article'), function (a) {
      var sug = Array.prototype.some.call(a.querySelectorAll('span'), function (s) { return s.textContent.trim() === 'Suggested for you'; });
      var vis = a.getBoundingClientRect().height > 0;
      if (sug && vis) { leaked++; }
    });
    window.scrollBy(0, innerHeight * 1.5); await wait(1200);
  }
  out.suggestedVisibleSightings = leaked;
  out.articlesNow = document.querySelectorAll('article').length;
  out.hiddenNow = Array.prototype.filter.call(document.querySelectorAll('article'), function (a) { return a.style.display === 'none'; }).length;
} else if (location.pathname === '/explore/') {
  var m = document.querySelector("main[role='main']");
  out.note = getComputedStyle(m, '::after').content; out.page = document.documentElement.getAttribute('data-unhooked-page');
  out.tiles = Array.prototype.filter.call(document.querySelectorAll("a[href*='/p/']"), function (a) { return a.getBoundingClientRect().width > 0; }).length;
} else {
  var cands = Array.prototype.filter.call(document.querySelectorAll('[role=button]'), function (e) { var r = e.getBoundingClientRect(); return r.width > 300 && r.height > 50 && r.height < 110; });
  if (cands[0]) { cands[0].click(); await wait(3500); }
  var clip = Array.prototype.filter.call(document.querySelectorAll('svg[aria-label="Clip"]'), function (s) { return s.getBoundingClientRect().width > 0; }).pop();
  out.clipFound = !!clip;
  if (clip) {
    (clip.closest('[role=button]') || clip.parentElement).click(); await wait(4000);
    var locked = document.querySelector('[data-unhooked-lock]');
    out.locked = !!locked; out.overflowY = locked ? getComputedStyle(locked).overflowY : null;
    out.videos0 = document.querySelectorAll('video').length;
    await wait(4000);
    out.videos1 = document.querySelectorAll('video').length; out.scrollTop = locked ? locked.scrollTop : null;
  }
}
return JSON.stringify(out);
