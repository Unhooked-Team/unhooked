// async
// Debug probe: the row of buttons under a post, and how a post's own page shows comments. Shapes and labels only.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(2500);
function mask(s) { return (s || '').replace(/[0-9]/g, 'N').replace(/[A-Za-z]{14,}/g, 'WORD').slice(0, 40); }
function outline(el, depth) {
  if (!el || depth > 7) return '';
  var svg = el.tagName.toLowerCase() === 'svg';
  var me = el.tagName.toLowerCase() + (el.getAttribute('role') ? '[role=' + el.getAttribute('role') + ']' : '') + (el.getAttribute('aria-label') ? '{' + mask(el.getAttribute('aria-label')) + '}' : '') + (el.tagName === 'A' ? '(a)' : '');
  if (svg) return me;
  var kids = [];
  for (var i = 0; i < el.children.length && i < 8; i++) kids.push(outline(el.children[i], depth + 1));
  var own = el.childElementCount === 0 ? ':"' + mask(el.textContent) + '"' : '';
  return me + own + (kids.length ? '<' + kids.join(',') + '>' : '');
}
var out = { path: location.pathname.replace(/\/p\/[^/]+/, '/p/CODE') };
var like = document.querySelector("svg[aria-label='Like'], svg[aria-label='Unlike']");
var sec = like ? like.closest('section') : null;
out.section = sec ? outline(sec, 0).slice(0, 1800) : null;
out.replyButtons = Array.prototype.filter.call(document.querySelectorAll('[role="button"], button, span'), function (e) { return e.childElementCount === 0 && /^(Reply|View all|See translation|View replies)/.test((e.textContent || '').trim()); }).length;
out.commentLinks = document.querySelectorAll("a[href*='/comments']").length;
out.lists = Array.prototype.map.call(document.querySelectorAll('ul'), function (u) { return { items: u.children.length, userLinks: u.querySelectorAll("a[href^='/']").length, h: Math.round(u.getBoundingClientRect().height) }; }).slice(0, 8);
out.commentIcons = document.querySelectorAll("svg[aria-label='Comment']").length;
out.likeIcons = document.querySelectorAll("svg[aria-label='Like']").length;
out.textareas = Array.prototype.map.call(document.querySelectorAll('textarea, [contenteditable="true"], input[type="text"]'), function (t) { return mask(t.getAttribute('aria-label') || t.getAttribute('placeholder')); });
out.main = document.querySelector('main') ? Math.round(document.querySelector('main').getBoundingClientRect().height) : 0;
out.articles = document.querySelectorAll('article').length;
return JSON.stringify(out);
