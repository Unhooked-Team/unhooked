// Debug, runs before the page's code: keep a note of every "is this element on screen?" watcher the page makes.
(function () {
  var Real = window.IntersectionObserver; if (!Real) { return; }
  var list = window.__io = [];
  function Wrapped(cb, opts) {
    var rec = { opts: opts ? { root: opts.root ? (opts.root.tagName || 'doc') : null, rootMargin: opts.rootMargin, threshold: opts.threshold } : null, targets: [], fires: [], cb: cb };
    list.push(rec);
    var real = new Real(function (entries, o) { rec.fires.push({ t: Date.now(), n: entries.length, hit: entries.filter(function (e) { return e.isIntersecting; }).length }); if (rec.fires.length > 30) { rec.fires.shift(); } return cb(entries, o); }, opts);
    rec.real = real;
    var observe = real.observe.bind(real), unobserve = real.unobserve.bind(real);
    real.observe = function (t) { rec.targets.push(t); return observe(t); };
    real.unobserve = function (t) { var i = rec.targets.indexOf(t); if (i >= 0) { rec.targets.splice(i, 1); } return unobserve(t); };
    return real;
  }
  Wrapped.prototype = Real.prototype;
  window.IntersectionObserver = Wrapped;
})();
