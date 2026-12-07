// async
// Debug probe: open a chat, open a shared Reel, go "back", and check we are still in the chat with the viewer closed.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function shape() { return location.pathname.replace(/\/t\/[^/]+/, '/t/<id>'); }
function open() { return Array.prototype.some.call(document.querySelectorAll('video'), function (v) { return v.getBoundingClientRect().height > 400; }); }
var out = {};
var rows = Array.prototype.filter.call(document.querySelectorAll('[role=button]'), function (e) { var r = e.getBoundingClientRect(); return r.width > 300 && r.height > 50 && r.height < 110; });
// Use the same chat as the earlier tests (picked by its name in the list), so no other chat gets opened.
var row = rows.filter(function (r) { return r.textContent.indexOf('NAME_OF_A_CHAT') !== -1; })[0];
out.rows = rows.length; out.sameChat = !!row;
if (row) { row.click(); await wait(4500); }
out.inChat = shape(); out.len0 = history.length;
var clip = Array.prototype.filter.call(document.querySelectorAll('svg[aria-label="Clip"]'), function (s) { return s.getBoundingClientRect().width > 0; }).pop();
out.clipFound = !!clip;
if (clip) {
  (clip.closest('[role=button]') || clip.parentElement).click(); await wait(4000);
  out.viewerOpen = open(); out.len1 = history.length; out.pathOpen = shape();
  history.back(); await wait(2500);
  out.afterBack = { path: shape(), viewerOpen: open(), len: history.length };
  // second round: open again and close with the viewer's own X
  clip = Array.prototype.filter.call(document.querySelectorAll('svg[aria-label="Clip"]'), function (s) { return s.getBoundingClientRect().width > 0; }).pop();
  if (clip) {
    (clip.closest('[role=button]') || clip.parentElement).click(); await wait(4000);
    var x = Array.prototype.filter.call(document.querySelectorAll("svg[aria-label='Close']"), function (s) { return s.getBoundingClientRect().width > 0; }).pop();
    out.round2Open = open();
    if (x) { (x.closest("[role='button'], button") || x.parentElement).click(); await wait(2500); }
    out.afterX = { path: shape(), viewerOpen: open() };
    history.back(); await wait(2500);
    out.thenBack = shape();
  }
}
return JSON.stringify(out);
