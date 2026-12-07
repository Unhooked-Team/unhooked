// async
// Debug probe, run in Bare mode: what does the feed DATA look like, so suggested posts can be told apart
// before Instagram draws them? Reports field names and flags only, never names, captions or pictures.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var HINT = /suggest|explore|inventory|social_context|reason|sponsor|recommend|organic|inject|netego|product_type|is_paid|is_ad|ad_id|label|facepile|follow_hashtag/i;
function flags(o) {
  var f = {}; if (!o || typeof o !== 'object') { return f; }
  Object.keys(o).forEach(function (k) {
    if (!HINT.test(k)) { return; } var v = o[k];
    f[k] = v === null ? null : (typeof v === 'boolean' || typeof v === 'number') ? v : typeof v === 'string' ? (v.length < 40 ? v : 'str' + v.length) : Array.isArray(v) ? 'arr' + v.length : 'obj:' + Object.keys(v).slice(0, 8).join(',');
  });
  return f;
}
var domSuggested = {};
function scanDom() {
  Array.prototype.forEach.call(document.getElementsByTagName('article'), function (a) {
    var l = a.querySelector('a[href*="/p/"], a[href*="/reel/"]'); if (!l) { return; }
    var code = l.getAttribute('href').split('?')[0].split('/').filter(Boolean).pop();
    var sug = false; Array.prototype.forEach.call(a.getElementsByTagName('span'), function (s) { if (s.textContent === 'Suggested for you') { sug = true; } });
    domSuggested[code] = domSuggested[code] || sug;
  });
}
function edgeSummary(e) {
  var n = e && e.node ? e.node : e; if (!n) { return null; }
  var live = Object.keys(n).filter(function (k) { return n[k] !== null && n[k] !== undefined; });
  var m = n.media || (n.explore_story && n.explore_story.media) || null;
  var s = { node: live, typename: n.__typename };
  if (n.explore_story) { s.explore_story = Object.keys(n.explore_story); }
  if (n.ad) { s.adKeys = Object.keys(n.ad).slice(0, 12); }
  if (m) {
    s.media = flags(m); s.following = m.user && m.user.friendship_status ? m.user.friendship_status.following : 'n/a';
    s.code = m.code ? 'yes' : 'no'; s.dom = m.code in domSuggested ? (domSuggested[m.code] ? 'SUGGESTED' : 'normal') : 'not drawn';
  }
  return s;
}
function findConn(o, path, hits, depth) {
  if (!o || typeof o !== 'object' || depth > 12) { return; }
  Object.keys(o).forEach(function (k) {
    var v = o[k];
    if (k.indexOf('feed__timeline') >= 0 && v && typeof v === 'object') { hits.push({ path: path.concat(k).slice(-6), keys: Object.keys(v), edges: v.edges || null, page_info: v.page_info || null }); }
    else if (v && typeof v === 'object') { findConn(v, path.concat(Array.isArray(o) ? '[]' : k), hits, depth + 1); }
  });
}
var out = { initial: [], parses: [], xhr: [], fetches: [] };
var rawHits = [];
// 1. Data that came inside the page itself.
Array.prototype.forEach.call(document.querySelectorAll('script[type="application/json"]'), function (s) {
  var t = s.textContent; if (t.indexOf('feed__timeline') < 0) { return; }
  var hits = []; try { findConn(JSON.parse(t), [], hits, 0); } catch (e) { out.initial.push({ error: String(e) }); return; }
  hits.forEach(function (h) { rawHits.push({ where: 'initial', len: t.length, h: h }); });
});
// 2. Data fetched later: watch JSON.parse and the network calls.
var realParse = JSON.parse;
JSON.parse = function (text) {
  var v = realParse.apply(this, arguments);
  try { if (typeof text === 'string' && text.length > 200 && text.indexOf('feed__timeline') >= 0) {
    var hits = []; findConn(v, [], hits, 0);
    if (hits.length) { hits.forEach(function (h) { rawHits.push({ where: 'parse', len: text.length, h: h }); }); }
    else { out.parses.push({ len: text.length, top: Object.keys(v || {}), label: v && v.label, path: v && v.path, dataKeys: v && v.data ? Object.keys(v.data) : null, sample: v && v.data ? edgeSummaryLater(v.data) : null }); }
  } } catch (e) { out.parses.push({ error: String(e) }); }
  return v;
};
var later = [];
function edgeSummaryLater(d) { later.push(d); return later.length - 1; }
var realOpen = XMLHttpRequest.prototype.open, realSend = XMLHttpRequest.prototype.send;
XMLHttpRequest.prototype.open = function (m, u) { this.__u = String(u); return realOpen.apply(this, arguments); };
XMLHttpRequest.prototype.send = function (body) {
  if (this.__u.indexOf('graphql') >= 0 || this.__u.indexOf('/api/') >= 0) {
    var name = null; try { name = /fb_api_req_friendly_name=([^&]+)/.exec(String(body)); name = name && name[1]; } catch (e) {}
    var rec = { url: this.__u.split('?')[0], name: name, type: this.responseType }; out.xhr.push(rec);
    this.addEventListener('load', function () { try { rec.len = (this.responseText || '').length; rec.timeline = this.responseText.indexOf('feed__timeline') >= 0; rec.lines = this.responseText.split('\n').length; } catch (e) { rec.err = String(e); } });
  }
  return realSend.apply(this, arguments);
};
var realFetch = window.fetch;
window.fetch = function (u) { try { var s = String(u && u.url ? u.url : u); if (s.indexOf('graphql') >= 0 || s.indexOf('/api/') >= 0) { out.fetches.push(s.split('?')[0]); } } catch (e) {} return realFetch.apply(this, arguments); };
// 3. Scroll to make Instagram ask for more.
for (var i = 0; i < 45; i++) { window.scrollBy(0, 500); scanDom(); await wait(150); }
await wait(1500); scanDom();
out.hits = rawHits.map(function (r) { return { where: r.where, len: r.len, path: r.h.path, keys: r.h.keys, page_info: r.h.page_info ? Object.keys(r.h.page_info).reduce(function (a, k) { var v = r.h.page_info[k]; a[k] = typeof v === 'string' ? 'str' + v.length : v; return a; }, {}) : null, edges: r.h.edges ? r.h.edges.map(edgeSummary) : null }; });
out.parses.forEach(function (p) { if (typeof p.sample === 'number') { p.sample = edgeSummary(later[p.sample]); } });
out.domCount = Object.keys(domSuggested).length; out.domSug = Object.keys(domSuggested).filter(function (k) { return domSuggested[k]; }).length;
JSON.parse = realParse;
return JSON.stringify(out);
