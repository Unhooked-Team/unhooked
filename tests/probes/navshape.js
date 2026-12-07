// async
// Debug probe: what tells the search page's top bar apart from the top bar of a post's own page?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(2500);
var navs = document.querySelectorAll("main[role='main'] > nav");
return JSON.stringify({ path: location.pathname.replace(/\/p\/[^/]+/, '/p/CODE'), navs: navs.length, withInput: document.querySelectorAll("main[role='main'] > nav:has(input)").length,
  shape: Array.prototype.map.call(navs, function (n) { return { inputs: Array.prototype.map.call(n.querySelectorAll('input'), function (i) { return (i.getAttribute('placeholder') || '') + '|' + (i.getAttribute('aria-label') || '') + '|' + (i.getAttribute('type') || ''); }), icons: Array.prototype.map.call(n.querySelectorAll('svg[aria-label]'), function (s) { return s.getAttribute('aria-label'); }), headings: n.querySelectorAll('h1,h2').length, after: (function () { var c = 0, e = n.nextElementSibling; while (e) { c++; e = e.nextElementSibling; } return c; })() }; }) });
