// async
// Debug probe: how the comments page is laid out around the "Add a comment" box. Structure only.
function box(el) { var r = el.getBoundingClientRect(), c = getComputedStyle(el);
  return { tag: el.tagName, cls: (el.className || '').toString().split(' ').length, pos: c.position, top: Math.round(r.top), bottom: Math.round(r.bottom), h: Math.round(r.height),
    cssBottom: c.bottom, padB: c.paddingBottom, marB: c.marginBottom, role: el.getAttribute('role'), label: el.getAttribute('aria-label') }; }
var field = document.querySelector("textarea, [contenteditable='true'], input[placeholder*='comment' i]");
var out = { path: location.pathname, innerHeight: innerHeight, field: null, chain: [], fixed: [], bar: null, mainPad: null };
if (field) {
  out.field = { tag: field.tagName, ph: field.getAttribute('placeholder'), label: field.getAttribute('aria-label') };
  var el = field;
  for (var i = 0; el && el !== document.body && i < 14; i++) { out.chain.push(box(el)); el = el.parentElement; }
}
var all = document.querySelectorAll('body *');
for (var j = 0; j < all.length; j++) {
  var c = getComputedStyle(all[j]);
  if (c.position === 'fixed' || c.position === 'sticky') { var b = box(all[j]); b.display = c.display; b.hasBarMark = all[j].hasAttribute('data-unhooked-bar'); out.fixed.push(b); }
}
var m = document.querySelector("main[role='main']");
if (m) { out.mainPad = getComputedStyle(m).paddingBottom; out.main = box(m); }
var sec = document.querySelector('section');
out.sections = Array.prototype.slice.call(document.querySelectorAll('section, main, nav')).slice(0, 8).map(box);
return JSON.stringify(out);
