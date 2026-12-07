// Debug probe: structure of the stories row and of like counts on the home feed. Labels and shapes only.
(function () {
  function d(el) { var r = el.getBoundingClientRect(); var o = { tag: el.tagName.toLowerCase(), kids: el.children.length, rect: [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)] }; ['role', 'aria-label'].forEach(function (a) { var v = el.getAttribute(a); if (v) { o[a] = v.replace(/by .*/, 'by <user>').slice(0, 40); } }); if (el.getAttribute('href')) { o.href = el.getAttribute('href').replace(/\/(p|stories)\/[^/]+/, '/$1/<id>').replace(/^\/[^/]+\/$/, '/<user>/').slice(0, 40); } return o; }
  function chain(el, n) { var c = []; while (el && el.tagName !== 'BODY' && n-- > 0) { c.push(d(el)); el = el.parentElement; } return c; }
  var out = {};
  var main = document.querySelector("main[role='main']");
  out.mainFirst = main && main.children[0] ? (function t(el, depth) { var o = d(el); if (depth > 0 && el.children.length && el.children.length <= 8) { o.c = Array.prototype.map.call(el.children, function (c) { return t(c, depth - 1); }); } return o; })(main.children[0], 6) : null;
  var canv = Array.prototype.filter.call(document.querySelectorAll('canvas'), function (c) { var r = c.getBoundingClientRect(); return r.top < 220 && r.width > 40; });
  out.canvases = canv.length; out.canvasChain = canv[0] ? chain(canv[0], 12) : null;
  out.storyLabels = Array.prototype.map.call(document.querySelectorAll("[aria-label*='tory'], [aria-label*='tories']"), function (e) { return d(e); }).slice(0, 6);
  out.menus = Array.prototype.map.call(document.querySelectorAll("[role='menu'], [role='list'], ul"), d).slice(0, 5);
  var likes = []; var w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT); var n;
  while ((n = w.nextNode()) && likes.length < 4) { var t = n.nodeValue.trim(); if (/^[\d.,KM]+ likes?$|^Liked by$|^likes?$|^and$|^others$|^[\d.,KM]+$/.test(t) && n.parentElement.closest('article')) { likes.push({ text: t.replace(/[\d.,]+/, 'N'), chain: chain(n.parentElement, 7) }); } }
  out.likes = likes;
  return JSON.stringify(out);
})();
