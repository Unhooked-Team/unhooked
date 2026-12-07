// async
// Debug probe, run in Bare mode: how does Instagram's feed list cope when posts are collapsed?
// MODE is swapped in by the batch script: none | display | h1 | bar
var MODE = '__MODE__';
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var css = { none: '', display: 'display:none !important', h1: 'height:1px !important;min-height:0 !important;overflow:hidden !important;opacity:0 !important', bar: 'height:36px !important;min-height:0 !important;overflow:hidden !important' }[MODE];
var st = document.createElement('style'); st.textContent = css ? 'article[data-px]{' + css + '}' : ''; document.documentElement.appendChild(st);
function key(a) { var l = a.querySelector('a[href*="/p/"], a[href*="/reel/"]'); return l ? l.getAttribute('href').split('?')[0] : null; }
function pick(a) { var k = key(a); if (!k) { return; } var s = 0; for (var i = 0; i < k.length; i++) { s += k.charCodeAt(i); } if (s % 3 === 0) { a.setAttribute('data-px', ''); } }
Array.prototype.forEach.call(document.getElementsByTagName('article'), pick);
new MutationObserver(function (recs) { recs.forEach(function (r) { Array.prototype.forEach.call(r.addedNodes, function (n) { if (n.nodeType !== 1) { return; } if (n.tagName === 'ARTICLE') { pick(n); } else if (n.getElementsByTagName) { Array.prototype.forEach.call(n.getElementsByTagName('article'), pick); } }); }); }).observe(document.documentElement, { childList: true, subtree: true });
function listInfo() {
  var a = document.querySelector('article'); if (!a) { return null; }
  var list = a.parentElement, kids = list.children, tags = {};
  Array.prototype.forEach.call(kids, function (k) { tags[k.tagName] = (tags[k.tagName] || 0) + 1; });
  var first = kids[0], last = kids[kids.length - 1];
  return { style: list.getAttribute('style'), parentStyle: list.parentElement.getAttribute('style'), kids: kids.length, tags: tags,
    first: [first.tagName, Math.round(first.getBoundingClientRect().height), first.getAttribute('style')],
    last: [last.tagName, Math.round(last.getBoundingClientRect().height), last.getAttribute('style')],
    listTop: Math.round(list.getBoundingClientRect().top + scrollY), listH: Math.round(list.getBoundingClientRect().height), y: Math.round(scrollY) };
}
function snapshot() {
  var map = {};
  Array.prototype.forEach.call(document.getElementsByTagName('article'), function (a) {
    var k = key(a); if (!k || a.hasAttribute('data-px')) { return; }
    var r = a.getBoundingClientRect(); if (r.height === 0) { return; }
    map[k] = [Math.round(r.top + scrollY), Math.round(r.height)];
  });
  return map;
}
function blank() {
  var arts = document.getElementsByTagName('article');
  for (var i = 0; i < arts.length; i++) { var r = arts[i].getBoundingClientRect(); if (r.height > 40 && r.bottom > 60 && r.top < innerHeight - 60) { return false; } }
  return true;
}
var out = { mode: MODE, shifts: 0, bigShifts: 0, jumps: 0, bigJumps: 0, blankSteps: 0, steps: 0, examples: [], info: [listInfo()] };
var prev = snapshot();
async function step(dy) {
  var want = scrollY + dy; window.scrollBy(0, dy);
  for (var i = 0; i < 3; i++) {
    await wait(40);
    var now = snapshot();
    Object.keys(now).forEach(function (k) {
      if (!prev[k]) { return; }
      var d = now[k][0] - prev[k][0];
      if (Math.abs(d) > 2) { out.shifts++; if (Math.abs(d) > 100) { out.bigShifts++; if (out.examples.length < 5) { out.examples.push({ moved: d, y: Math.round(scrollY) }); } } }
    });
    prev = now;
  }
  out.steps++; if (scrollY > 400 && blank()) { out.blankSteps++; }
  var off = scrollY - want;
  if (Math.abs(off) > 3 && scrollY > 0 && scrollY < document.documentElement.scrollHeight - innerHeight - 5) { out.jumps++; if (Math.abs(off) > 100) { out.bigJumps++; } }
}
for (var d = 0; d < 60; d++) { await step(180); }
out.info.push(listInfo());
for (var u = 0; u < 60; u++) { await step(-180); }
for (var d2 = 0; d2 < 20; d2++) { await step(400); }
for (var u2 = 0; u2 < 20; u2++) { await step(-400); }
out.info.push(listInfo());
out.hiddenNow = document.querySelectorAll('article[data-px]').length;
return JSON.stringify(out);
