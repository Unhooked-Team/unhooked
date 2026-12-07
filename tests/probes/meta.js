// Debug probe: viewport settings, safe-area use, and the Threads link on a profile page.
(function () {
  function d(el) { var r = el.getBoundingClientRect(); var o = { tag: el.tagName.toLowerCase(), kids: el.children.length, rect: [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)] }; ['role', 'aria-label'].forEach(function (a) { var v = el.getAttribute(a); if (v) { o[a] = v.slice(0, 30); } }); if (el.getAttribute('href')) { o.href = el.getAttribute('href').replace(/@[^/?]+/, '@<user>').replace(/[?].*/, '?…').slice(0, 60); } var cs = getComputedStyle(el); if (cs.position !== 'static') { o.pos = cs.position; } return o; }
  function chain(el, n) { var c = []; while (el && el.tagName !== 'BODY' && n-- > 0) { c.push(d(el)); el = el.parentElement; } return c; }
  var out = {};
  var m = document.querySelector('meta[name=viewport]'); out.viewport = m ? m.content : null;
  var probe = document.createElement('div'); probe.style.cssText = 'position:fixed;top:0;left:0;height:env(safe-area-inset-top);width:env(safe-area-inset-bottom);visibility:hidden'; document.body.appendChild(probe);
  out.safeTop = probe.getBoundingClientRect().height; out.safeBottom = probe.getBoundingClientRect().width; probe.remove();
  out.inner = [innerWidth, innerHeight];
  out.htmlBg = getComputedStyle(document.documentElement).backgroundColor; out.bodyBg = getComputedStyle(document.body).backgroundColor;
  var bar = document.querySelector("a[href='/direct/inbox/']"); var el = bar; while (el && getComputedStyle(el).position !== 'fixed') { el = el.parentElement; }
  out.bar = el ? { rect: d(el).rect, bg: getComputedStyle(el).backgroundColor, pb: getComputedStyle(el).paddingBottom, innerBg: el.children[0] ? getComputedStyle(el.children[0]).backgroundColor : null, innerPb: el.children[0] ? getComputedStyle(el.children[0]).paddingBottom : null } : null;
  var hdr = document.querySelector('header'); out.header = hdr ? { rect: d(hdr).rect, pos: getComputedStyle(hdr).position, bg: getComputedStyle(hdr).backgroundColor, pt: getComputedStyle(hdr).paddingTop } : null;
  out.threads = Array.prototype.map.call(document.querySelectorAll("a[href*='threads.']"), function (a) { return chain(a, 5); }).slice(0, 3);
  out.threadsSvg = Array.prototype.map.call(document.querySelectorAll("svg[aria-label*='hreads']"), function (s) { return chain(s, 5); }).slice(0, 2);
  out.topRight = Array.prototype.filter.call(document.querySelectorAll('a[href], [role=button]'), function (a) { var r = a.getBoundingClientRect(); return r.width > 0 && r.top < 60 && r.left > innerWidth / 2; }).map(function (a) { var s = a.querySelector('svg[aria-label]'); var o = d(a); o.svg = s ? s.getAttribute('aria-label') : null; return o; });
  return JSON.stringify(out);
})();
