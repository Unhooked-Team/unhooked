// async
// Debug probe: the comments column, level by level from <main> down to the comment box. Structure only.
var main = document.querySelector("main[role='main']"), f = document.querySelector('textarea');
var path = [], el = f;
while (el && el !== main) { path.unshift(el); el = el.parentElement; }
var out = { main: [Math.round(main.getBoundingClientRect().top), Math.round(main.getBoundingClientRect().bottom)], levels: path.slice(0, 6).map(function (e) {
  var r = e.getBoundingClientRect(), c = getComputedStyle(e);
  return { tag: e.tagName, top: Math.round(r.top), bottom: Math.round(r.bottom), siblings: e.parentElement.children.length, index: Array.prototype.indexOf.call(e.parentElement.children, e),
    display: c.display, flexDir: c.flexDirection, overflowY: c.overflowY, kids: e.children.length };
}) };
return JSON.stringify(out);
