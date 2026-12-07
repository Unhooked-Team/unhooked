// async
// Debug probe: scrolls the home feed and reports which posts are suggested or sponsored, by structure and label only.
function d(el) { var r = el.getBoundingClientRect(); var o = { tag: el.tagName.toLowerCase(), kids: el.children.length, h: Math.round(r.height) }; ['role', 'aria-label'].forEach(function (a) { var v = el.getAttribute(a); if (v) { o[a] = v.slice(0, 40); } }); return o; }
var seen = {}; var arts = []; var hits = {};
function scan() {
  Array.prototype.forEach.call(document.querySelectorAll('article'), function (a) {
    var link = a.querySelector('a[href*="/p/"], a[href*="/reel/"]'); var key = link ? link.getAttribute('href').split('?')[0] : 'none' + a.getBoundingClientRect().top;
    if (seen[key]) { return; } seen[key] = 1;
    var labels = [];
    var w = document.createTreeWalker(a, NodeFilter.SHOW_TEXT); var n;
    while ((n = w.nextNode())) { var t = n.nodeValue.trim(); if (/^(follow|following|sponsored|suggested for you|suggested|ad|join|learn more|shop now|install now|sign up)$/i.test(t)) { labels.push(t + '<' + n.parentElement.tagName.toLowerCase() + (n.parentElement.getAttribute('role') ? '[' + n.parentElement.getAttribute('role') + ']' : '') + '>'); } }
    var chain = []; var el = a; for (var i = 0; i < 4 && el; i++) { chain.push(d(el)); el = el.parentElement; }
    arts.push({ kind: /\/reel\//.test(key) ? 'reel' : (/\/p\//.test(key) ? 'post' : 'other'), video: !!a.querySelector('video'), labels: labels, adLink: !!a.querySelector('a[href*="ig_redirect"], a[href*="enable_persistent_cta"]'), chain: chain });
  });
  var w2 = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT); var m;
  while ((m = w2.nextNode())) { var s = m.nodeValue.trim(); if (/suggested|caught up|older posts|view older/i.test(s) && s.length < 60 && !hits[s]) { var c = []; var e = m.parentElement; for (var j = 0; j < 7 && e && e.tagName !== 'BODY'; j++) { c.push(d(e)); e = e.parentElement; } hits[s] = { inArticle: !!m.parentElement.closest('article'), chain: c }; } }
}
for (var k = 0; k < 9; k++) { scan(); window.scrollBy(0, innerHeight * 1.5); await new Promise(function (r) { setTimeout(r, 1300); }); }
scan();
return JSON.stringify({ path: location.pathname, articles: arts, textHits: hits });
