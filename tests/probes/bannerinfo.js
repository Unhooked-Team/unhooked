// async
// Debug probe, Bare mode: what is the "Use the app" banner made of? Structure only.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var seen = [], t0 = Date.now();
function look() {
  Array.prototype.forEach.call(document.querySelectorAll('button, [role="button"], a'), function (b) {
    var t = (b.textContent || '').trim();
    if (!/^(Use the app|Open app|Get app|Get the app|Open Instagram|Use app)$/i.test(t) || b.__seen) { return; }
    b.__seen = true;
    var chain = [], el = b, fixed = null, i = 0;
    while (el && el !== document.body && i++ < 14) {
      var cs = getComputedStyle(el), r = el.getBoundingClientRect();
      chain.push(el.tagName + (el.getAttribute('role') ? '[' + el.getAttribute('role') + ']' : '') + ' ' + cs.position + ' ' + Math.round(r.width) + 'x' + Math.round(r.height) + '@' + Math.round(r.top) + ' attrs:' + Array.prototype.map.call(el.attributes, function (a) { return a.name === 'class' ? 'class' : a.name + (a.name.indexOf('data-') === 0 || a.name === 'aria-label' || a.name === 'id' ? '=' + a.value.slice(0, 24) : ''); }).join(','));
      if (!fixed && cs.position === 'fixed') { fixed = el; }
      el = el.parentElement;
    }
    var box = fixed || b.parentElement;
    seen.push({ at: Date.now() - t0, text: t, tag: b.tagName, chain: chain, inside: { links: Array.prototype.map.call(box.querySelectorAll('a[href]'), function (a) { return a.getAttribute('href').slice(0, 40); }).slice(0, 5), buttons: Array.prototype.map.call(box.querySelectorAll('button,[role="button"]'), function (x) { return (x.textContent || '').trim().slice(0, 16) + '|' + (x.getAttribute('aria-label') || ''); }).slice(0, 6), svgs: Array.prototype.map.call(box.querySelectorAll('svg'), function (s) { return s.getAttribute('aria-label'); }).slice(0, 6), imgs: box.querySelectorAll('img').length }, parentKids: fixed && fixed.parentElement ? fixed.parentElement.childElementCount : null, parentTag: fixed && fixed.parentElement ? fixed.parentElement.tagName : null });
  });
}
for (var i = 0; i < 40; i++) { look(); await wait(150); }
return JSON.stringify({ path: location.pathname, seen: seen });
