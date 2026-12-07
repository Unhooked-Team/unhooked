// async
// Debug probe: focuses the search box and checks the bottom bar hides, then comes back on blur.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function barVisible() { var a = document.querySelector("a[href='/direct/inbox/']"); return !!a && a.getBoundingClientRect().height > 0; }
var out = { before: barVisible() };
var input = document.querySelector('main nav input');
out.hasInput = !!input;
if (input) { input.focus(); await wait(800); out.whileTyping = barVisible(); out.path = location.pathname; input.blur(); await wait(900); out.afterBlur = barVisible(); }
out.callout = getComputedStyle(document.body).webkitTouchCallout;
return JSON.stringify(out);
