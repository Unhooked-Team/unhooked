// async
// Debug probe: would the pull-to-reload rule allow a pull on this page, and does the end-of-feed line draw?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function covered(x, y) {
  var el = document.elementFromPoint(x, y), levels = 0, chain = [];
  while (el && el !== document.body && el !== document.documentElement && levels++ < 40) {
    var pos = getComputedStyle(el).position;
    if (pos === 'fixed') { var r = el.getBoundingClientRect(); chain.push([el.tagName, Math.round(r.width), Math.round(r.height)]); if (r.width >= innerWidth * 0.9 && r.height >= innerHeight * 0.8) { return { covered: true, chain: chain }; } }
    el = el.parentElement;
  }
  return { covered: false, chain: chain };
}
var root = document.scrollingElement || document.documentElement;
var out = { path: location.pathname, slides: root.scrollHeight > innerHeight + 1, docH: root.scrollHeight, viewH: innerHeight,
  top: covered(innerWidth / 2, 30), middle: covered(innerWidth / 2, innerHeight / 2), low: covered(innerWidth / 2, innerHeight - 120),
  dialogs: document.querySelectorAll("[role='dialog']").length };
var main = document.querySelector("main[role='main']");
if (main) {
  document.documentElement.setAttribute('data-unhooked-feed-end', '1');
  await wait(100);
  var after = getComputedStyle(main, '::after');
  out.endNote = { content: after.content, display: after.display, mainDisplay: getComputedStyle(main).display, mainDirection: getComputedStyle(main).flexDirection };
}
return JSON.stringify(out);
