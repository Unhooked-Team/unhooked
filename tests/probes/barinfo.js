// async
// Debug probe: what is in Instagram's own bottom bar? Structure only.
var a = document.querySelector("a[href='/direct/inbox/']"), bar = a;
while (bar && bar !== document.body && getComputedStyle(bar).position !== 'fixed') { bar = bar.parentElement; }
var out = { found: !!a, bar: null };
if (bar && bar !== document.body) {
  var r = bar.getBoundingClientRect();
  out.bar = { tag: bar.tagName, h: Math.round(r.height), bottom: Math.round(innerHeight - r.bottom), links: Array.prototype.map.call(bar.querySelectorAll('a'), function (l) {
    var svg = l.querySelector('svg'), img = l.querySelector('img');
    return { href: l.getAttribute('href').replace(/^\/[^\/]+\/$/, function (m) { return ['/', '/explore/', '/reels/', '/direct/inbox/'].indexOf(m) >= 0 ? m : '/<user>/'; }), label: svg ? svg.getAttribute('aria-label') : null, aria: l.getAttribute('aria-label') ? 'yes' : null, text: (l.textContent || '').replace(/[^0-9]/g, '').length ? 'digits' : (l.textContent || '').trim().length ? 'text' : '', img: img ? (img.getAttribute('src') || '').split('/')[2] : null, kids: l.querySelectorAll('*').length };
  }) };
  out.mainPadBottom = (function () { var m = document.querySelector("main[role='main']"); return m ? getComputedStyle(m).paddingBottom : null; })();
}
return JSON.stringify(out);
