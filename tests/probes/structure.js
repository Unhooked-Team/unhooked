// Debug probe: reports the STRUCTURE of the current Instagram page (links, roles, labels, sizes).
// It does not read message text, captions or anything typed.
(function () {
  var vw = innerWidth, vh = innerHeight;
  function d(el) {
    if (!el || !el.getBoundingClientRect) { return null; }
    var r = el.getBoundingClientRect();
    var cs = getComputedStyle(el);
    var o = { tag: el.tagName.toLowerCase(), kids: el.children.length,
              rect: [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)] };
    ['role', 'aria-label', 'href', 'id', 'tabindex', 'aria-selected', 'aria-hidden'].forEach(function (a) {
      var v = el.getAttribute && el.getAttribute(a); if (v != null && v !== '') { o[a] = String(v).slice(0, 80); }
    });
    if (cs.position !== 'static') { o.pos = cs.position; }
    if (cs.overflowY !== 'visible') { o.ovY = cs.overflowY; }
    if (cs.scrollSnapType && cs.scrollSnapType !== 'none') { o.snap = cs.scrollSnapType; }
    return o;
  }
  function chain(el, n) { var out = []; while (el && el !== document.documentElement && n-- > 0) { out.push(d(el)); el = el.parentElement; } return out; }
  function label(a) { var s = a.querySelector('svg[aria-label]'); return a.getAttribute('aria-label') || (s && s.getAttribute('aria-label')) || null; }

  var anchors = Array.prototype.slice.call(document.querySelectorAll('a[href]'));
  var out = { path: location.pathname, vw: vw, vh: vh, title: document.title.slice(0, 40), lang: document.documentElement.lang };

  out.barLinks = anchors.filter(function (a) { var r = a.getBoundingClientRect(); return r.width > 0 && (r.top > vh - 100 || r.bottom < 70); })
    .map(function (a) { return { href: a.getAttribute('href'), label: label(a), chain: chain(a, 6) }; });

  out.reelsExploreLinks = anchors.filter(function (a) { return /^\/(reels|explore|reel)\b|\/reels\/$/.test(a.getAttribute('href')); }).slice(0, 12)
    .map(function (a) { return { href: a.getAttribute('href').replace(/(\/reel\/|\/p\/)[^/]+/, '$1<id>'), label: label(a), chain: chain(a, 4) }; });

  var shapes = {};
  anchors.forEach(function (a) {
    var h = a.getAttribute('href').split('?')[0].replace(/^https?:\/\/[^/]+/, '')
      .replace(/^\/(p|reel|reels|stories|direct\/t|explore\/tags|explore\/locations)\/[^/]+/, '/$1/<id>');
    if (!/^\/(p|reel|reels|stories|direct|explore|accounts)\b/.test(h)) { h = h.replace(/^\/[^/]+/, '/<user>'); }
    shapes[h] = (shapes[h] || 0) + 1;
  });
  out.hrefShapes = shapes;

  var labels = {};
  Array.prototype.forEach.call(document.querySelectorAll('svg[aria-label]'), function (s) { var l = s.getAttribute('aria-label'); labels[l] = (labels[l] || 0) + 1; });
  out.svgLabels = labels;

  out.fixed = Array.prototype.filter.call(document.querySelectorAll('body *'), function (el) {
    var p = getComputedStyle(el).position; return (p === 'fixed' || p === 'sticky') && el.getBoundingClientRect().width > 0; }).slice(0, 15).map(d);

  out.roles = {};
  Array.prototype.forEach.call(document.querySelectorAll('[role]'), function (el) { var r = el.getAttribute('role'); out.roles[r] = (out.roles[r] || 0) + 1; });

  var main = document.querySelector('main') || document.querySelector('[role=main]');
  function tree(el, depth) { var o = d(el); if (o && depth > 0 && el.children.length && el.children.length <= 12) { o.c = Array.prototype.map.call(el.children, function (c) { return tree(c, depth - 1); }); } return o; }
  out.mainTree = main ? tree(main, 5) : null;

  var arts = document.querySelectorAll('article');
  out.articles = { count: arts.length, sample: Array.prototype.slice.call(arts, 0, 4).map(function (a) {
    return { video: !!a.querySelector('video'), reelLinks: a.querySelectorAll('a[href*="/reel/"]').length, postLinks: a.querySelectorAll('a[href*="/p/"]').length, kids: a.children.length }; }) };
  out.videos = Array.prototype.slice.call(document.querySelectorAll('video'), 0, 5).map(function (v) { return chain(v, 8); });

  var banners = [];
  var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  var n; while ((n = walker.nextNode())) {
    var t = n.nodeValue.trim();
    if (/^(open app|use the app|open instagram|get the app|use app|switch to the app|suggested for you|suggested posts|suggested reels|reels)$/i.test(t)) { banners.push({ text: t, chain: chain(n.parentElement, 5) }); }
  }
  out.textHits = banners.slice(0, 10);
  return JSON.stringify(out);
})();
