// async
// Debug probe: scrolls the feed down and back up in steps and measures how much the page moves by itself.
// Also notes what, besides the visible label, marks a suggested post or an ad. Structure only.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var out = { drift: [], jumps: 0, marks: {} };
function note(a) {
  var labels = Array.prototype.map.call(a.querySelectorAll('span'), function (s) { return s.children.length ? '' : s.textContent.trim(); });
  var kind = labels.indexOf('Suggested for you') !== -1 ? 'suggested' : (labels.indexOf('Ad') !== -1 ? 'ad' : 'normal');
  var sig = {};
  Array.prototype.forEach.call(a.querySelectorAll('a[href]'), function (l) { var h = l.getAttribute('href'); var q = h.indexOf('?') === -1 ? '' : '?' + h.split('?')[1].split('&').map(function (p) { return p.split('=')[0]; }).sort().join('&'); var p = h.split('?')[0].replace(/^https?:\/\/[^/]+/, 'EXT').replace(/\/(p|reel)\/[^/]+/, '/$1/ID').replace(/^\/[^/]+\//, '/U/'); sig['a:' + p + q] = 1; });
  Array.prototype.forEach.call(a.querySelectorAll('*'), function (e) { for (var i = 0; i < e.attributes.length; i++) { var n = e.attributes[i].name; if (/^data-|^aria-(label|describedby)$/.test(n) && !/unhooked/.test(n)) { var v = n === 'aria-label' ? e.attributes[i].value.replace(/\d+/g, 'N').slice(0, 24) : ''; if (!/by |profile picture|Photo|photo|Image|Video by/.test(v)) { sig[n + (v ? '=' + v : '')] = 1; } } } });
  out.marks[kind] = out.marks[kind] || { n: 0, sig: {} }; out.marks[kind].n++;
  Object.keys(sig).forEach(function (k) { out.marks[kind].sig[k] = (out.marks[kind].sig[k] || 0) + 1; });
}
var seen = new WeakSet();
function scan() { Array.prototype.forEach.call(document.querySelectorAll('article'), function (a) { if (!seen.has(a)) { seen.add(a); note(a); } }); }
async function step(dy) {
  var before = scrollY; window.scrollBy(0, dy); await wait(350); scan();
  var base = scrollY, worst = 0;
  for (var i = 0; i < 8; i++) { await wait(50); worst = Math.max(worst, Math.abs(scrollY - base)); }
  out.drift.push([Math.round(scrollY - before - dy), Math.round(worst)]);
  if (worst > 40 || Math.abs(scrollY - before - dy) > 40) { out.jumps++; }
}
for (var d = 0; d < 9; d++) { await step(innerHeight * 1.3); }
for (var u = 0; u < 9; u++) { await step(-innerHeight * 1.3); }
out.hidden = Array.prototype.filter.call(document.querySelectorAll('article'), function (a) { return a.style.display === 'none'; }).length;
return JSON.stringify(out);
