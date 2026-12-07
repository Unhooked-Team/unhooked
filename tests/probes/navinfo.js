// async
// Debug probe: where are the <nav> elements, and does the one on Explore hold the search box?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function navs() {
  return Array.prototype.map.call(document.querySelectorAll('nav'), function (n) {
    var chain = [], el = n.parentElement, i = 0; while (el && el !== document.body && i++ < 4) { chain.push(el.tagName + (el.getAttribute('role') ? '[' + el.getAttribute('role') + ']' : '')); el = el.parentElement; }
    return { parent: chain.join('<'), inputs: n.querySelectorAll('input').length, position: getComputedStyle(n).position, h: Math.round(n.getBoundingClientRect().height), next: n.nextElementSibling ? n.nextElementSibling.tagName : null };
  });
}
var out = { path: location.pathname, atLoad: navs(), newRule: document.querySelectorAll("main[role='main'] > nav:has(input) ~ div").length, oldRule: document.querySelectorAll("main[role='main'] > nav ~ div").length };
window.scrollBy(0, 1500); await wait(600); window.scrollBy(0, -300); await wait(600);
out.afterScroll = navs();
return JSON.stringify(out);
