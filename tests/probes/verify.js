// Debug probe: checks that the rules took effect on the current page.
(function () {
  function vis(el) { var r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 && getComputedStyle(el).visibility !== 'hidden'; }
  var out = { path: location.pathname, page: document.documentElement.getAttribute('data-unhooked-page'), style: !!document.getElementById('unhooked-style') };
  var vh = innerHeight;
  out.bottomBar = Array.prototype.filter.call(document.querySelectorAll('a[href]'), function (a) { var r = a.getBoundingClientRect(); return r.width > 0 && r.top > vh - 60; })
    .map(function (a) { return a.getAttribute('href').replace(/^\/[^/]+\/$/, function (m) { return /^\/(explore|reels)\/$/.test(m) ? m : '/<user>/'; }) + '@' + Math.round(a.getBoundingClientRect().left); });
  out.reelsLinksVisible = Array.prototype.filter.call(document.querySelectorAll("a[href$='/reels/']"), vis).length;
  out.reelsLinksTotal = document.querySelectorAll("a[href$='/reels/']").length;
  out.useAppVisible = Array.prototype.filter.call(document.querySelectorAll('button'), function (b) { return b.textContent.trim() === 'Use the app' && vis(b); }).length;
  var main = document.querySelector("main[role='main']");
  out.mainKids = main ? Array.prototype.map.call(main.children, function (c) { var r = c.getBoundingClientRect(); return c.tagName.toLowerCase() + ':' + Math.round(r.width) + 'x' + Math.round(r.height); }) : null;
  var tabs = document.querySelector("[role='tablist']");
  out.tabs = tabs ? Array.prototype.map.call(tabs.children, function (c) { var r = c.getBoundingClientRect(); var a = c.querySelector('a'); return (a ? a.getAttribute('href').replace(/^\/[^/]+/, '/<user>') : '?') + ':' + Math.round(r.left) + '+' + Math.round(r.width); }) : null;
  out.postTilesVisible = Array.prototype.filter.call(document.querySelectorAll("a[href*='/p/']"), vis).length;
  return JSON.stringify(out);
})();
