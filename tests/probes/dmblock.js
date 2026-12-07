// async
// Debug probe: opens the first chat, taps a shared Reel and reports whether a viewer opened.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var out = {};
var rows = Array.prototype.filter.call(document.querySelectorAll('[role=button]'), function (e) { var r = e.getBoundingClientRect(); return r.width > 300 && r.height > 50 && r.height < 110; });
if (rows[0]) { rows[0].click(); await wait(3500); }
var clip = Array.prototype.filter.call(document.querySelectorAll('svg[aria-label="Clip"]'), function (s) { return s.getBoundingClientRect().width > 0; }).pop();
out.clipFound = !!clip;
if (clip) {
  (clip.closest('[role=button]') || clip.parentElement).click(); await wait(4500);
  out.videos = document.querySelectorAll('video').length;
  out.viewerOpen = Array.prototype.some.call(document.querySelectorAll('video'), function (v) { var r = v.getBoundingClientRect(); return r.height > 400; });
  out.locked = !!document.querySelector('[data-unhooked-lock]');
}
return JSON.stringify(out);
