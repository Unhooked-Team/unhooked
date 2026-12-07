// async
// Debug probe: where are the comment parts of a feed post, and does the feed data mark reposts? Structure only.
var out = { rows: [], dataKeys: {} };
Array.prototype.slice.call(document.getElementsByTagName('article'), 0, 2).forEach(function (a) {
  var row = { svgs: [], commentLinks: [], viewAll: [] };
  Array.prototype.forEach.call(a.querySelectorAll('svg[aria-label]'), function (s) {
    var label = s.getAttribute('aria-label'); if (!/^(Like|Unlike|Comment|Repost|Share|Save|Remove)$/.test(label)) { return; }
    var chain = [], el = s.parentElement, i = 0; while (el && el !== a && i++ < 5) { chain.push(el.tagName + (el.getAttribute('role') ? '[' + el.getAttribute('role') + ']' : '') + (el.getAttribute('href') ? ' href' : '') + ' k' + el.childElementCount); el = el.parentElement; }
    row.svgs.push(label + ': ' + chain.join(' < '));
  });
  Array.prototype.forEach.call(a.querySelectorAll('a[href*="/comments"], a[href*="/c/"]'), function (l) { row.commentLinks.push(l.getAttribute('href').replace(/[A-Za-z0-9_-]{8,}/g, 'X') + ' text:' + ((l.textContent || '').replace(/[0-9,.]+/g, 'N').slice(0, 30))); });
  Array.prototype.forEach.call(a.querySelectorAll('span, a, div'), function (el) { if (!el.childElementCount || el.children.length === 1) { var t = (el.textContent || '').trim(); if (/^View (all )?[0-9,]* ?comments?$/i.test(t) && row.viewAll.length < 2) { row.viewAll.push(el.tagName + (el.getAttribute('role') ? '[' + el.getAttribute('role') + ']' : '') + ' in ' + el.parentElement.tagName + (el.closest('a') ? ' (link ' + el.closest('a').getAttribute('href').replace(/[A-Za-z0-9_-]{8,}/g, 'X') + ')' : '')); } } });
  out.rows.push(row);
});
var KEY = 'xdt_api__v1__feed__timeline__connection';
function find(o, d) { if (!o || typeof o !== 'object' || d > 16) { return; } if (Array.isArray(o)) { o.forEach(function (x) { find(x, d + 1); }); return; } for (var k in o) { if (k === KEY && o[k] && o[k].edges) { o[k].edges.forEach(function (e) { var m = e.node && e.node.media; if (!m) { return; } Object.keys(m).forEach(function (kk) { if (/repost|reshare|ai_label|crosspost|original/i.test(kk)) { var v = m[kk]; var d2 = v === null ? 'null' : typeof v === 'object' ? (Array.isArray(v) ? 'arr' + v.length : 'obj:' + Object.keys(v).slice(0, 5).join('/')) : typeof v + ':' + String(v).slice(0, 12); out.dataKeys[kk + '=' + d2] = (out.dataKeys[kk + '=' + d2] || 0) + 1; } }); }); } else if (o[k] && typeof o[k] === 'object') { find(o[k], d + 1); } } }
Array.prototype.forEach.call(document.querySelectorAll('script[type="application/json"]'), function (s) { if (s.textContent.indexOf(KEY) >= 0) { try { find(JSON.parse(s.textContent), 0); } catch (e) {} } });
return JSON.stringify(out);
