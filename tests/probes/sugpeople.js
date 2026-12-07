// async
// Debug probe: is there a "Suggested for you" block of people on this page, and what holds it? Structure only.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
window.scrollBy(0, 600); await wait(1200);
var root = document.scrollingElement || document.documentElement;
var out = { path: location.pathname.replace(/^\/[^\/]+\/$/, '/<profile>/'), docH: root.scrollHeight, viewH: innerHeight, people: document.querySelectorAll("a[href*='/explore/people']").length, labels: [] };
Array.prototype.forEach.call(document.querySelectorAll('span, div, h2, h3, h4'), function (el) {
  if (el.childElementCount || out.labels.length >= 3) { return; }
  var t = (el.textContent || '').trim();
  if (t !== 'Suggested for you' && t !== 'Discover people' && t !== 'Suggested') { return; }
  var chain = [], p = el, i = 0;
  while (p && p !== document.body && i++ < 9) { var r = p.getBoundingClientRect(); chain.push(p.tagName + (p.getAttribute('role') ? '[' + p.getAttribute('role') + ']' : '') + ' ' + Math.round(r.width) + 'x' + Math.round(r.height) + (p.querySelector("a[href*='/explore/people']") ? ' +seeall' : '') + ' follow:' + Array.prototype.filter.call(p.querySelectorAll('button'), function (b) { return (b.textContent || '').trim() === 'Follow'; }).length + (p.closest('article') ? ' inArticle' : '')); p = p.parentElement; }
  out.labels.push({ text: t, tag: el.tagName, hidden: !!el.closest('[data-unhooked-hidden]'), chain: chain.slice(0, 4) });
});
return JSON.stringify(out);
