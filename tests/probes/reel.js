// async
// Debug probe: on a single Reel page, reports the scrolling structure and what happens on a swipe up.
function d(el) { var r = el.getBoundingClientRect(); var cs = getComputedStyle(el); var o = { tag: el.tagName.toLowerCase(), kids: el.children.length, rect: [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)], sh: el.scrollHeight, ch: el.clientHeight };
  if (el.getAttribute('role')) { o.role = el.getAttribute('role'); } if (cs.position !== 'static') { o.pos = cs.position; } if (cs.overflowY !== 'visible') { o.ovY = cs.overflowY; } if (cs.scrollSnapType !== 'none') { o.snap = cs.scrollSnapType; } if (cs.scrollSnapAlign !== 'none') { o.align = cs.scrollSnapAlign; } return o; }
var out = { path0: location.pathname, videos0: document.querySelectorAll('video').length, docSH: document.documentElement.scrollHeight, vh: innerHeight };
var v = document.querySelector('video');
out.chain = []; var el = v; while (el && el.tagName !== 'HTML') { out.chain.push(d(el)); el = el.parentElement; }
var scrollers = Array.prototype.filter.call(document.querySelectorAll('body *'), function (e) { var cs = getComputedStyle(e); return (cs.overflowY === 'scroll' || cs.overflowY === 'auto') && e.scrollHeight > e.clientHeight + 20; });
out.scrollers = scrollers.slice(0, 5).map(d);
out.svgLabels = Array.prototype.map.call(document.querySelectorAll('svg[aria-label]'), function (s) { return s.getAttribute('aria-label'); }).filter(function (x, i, a) { return a.indexOf(x) === i; });
out.main = document.querySelector('main') ? d(document.querySelector('main')) : null;
var target = scrollers[0] || document.scrollingElement;
out.scrolled = scrollers[0] ? 'inner' : 'document';
target.scrollBy(0, innerHeight);
window.scrollBy(0, innerHeight);
await new Promise(function (r) { setTimeout(r, 3500); });
out.path1 = location.pathname; out.videos1 = document.querySelectorAll('video').length; out.scrollY = window.scrollY; out.innerTop = scrollers[0] ? scrollers[0].scrollTop : null;
out.reelLinks = Array.prototype.map.call(document.querySelectorAll('a[href*="/reel/"]'), function (a) { return a.getAttribute('href'); }).slice(0, 5);
return JSON.stringify(out);
