// async
// Debug probe: is the "Use the app" banner ever visible, even for a moment? And is the suggested row on a profile gone?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var samples = 0, visible = 0, present = 0, kept = 0;
for (var i = 0; i < 160; i++) {
  samples++;
  var hit = false, here = false;
  Array.prototype.forEach.call(document.querySelectorAll('button'), function (b) {
    if ((b.textContent || '').trim() !== 'Use the app') { return; }
    here = true;
    var r = b.getBoundingClientRect();
    if (r.width > 0 && r.height > 0) { hit = true; }
  });
  if (here) { present++; } if (hit) { visible++; }
  if (i === 60) { history.pushState(null, '', '/explore/'); window.dispatchEvent(new PopStateEvent('popstate', { state: null })); }
  await wait(30);
}
kept = document.querySelectorAll('[data-unhooked-keep]').length;
var label = document.evaluate("//*[not(*) and normalize-space(text())='Suggested for you']", document.body, null, 7, null);
var rows = []; for (var k = 0; k < label.snapshotLength; k++) { var el = label.snapshotItem(k); rows.push({ hidden: !!el.closest('[data-unhooked-hidden]'), h: Math.round(el.getBoundingClientRect().height) }); }
return JSON.stringify({ path: location.pathname.replace(/^\/[^\/]+\/$/, '/<profile>/'), samples: samples, bannerPresent: present, bannerVisible: visible, keptShown: kept, suggestedRows: rows });
