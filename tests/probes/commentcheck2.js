// async
// Debug probe: a post's own page with "Comments" switched on. Is the post still there?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(3000);
function seen(sel) { return Array.prototype.filter.call(document.querySelectorAll(sel), function (e) { var r = e.getBoundingClientRect(); return r.width > 2 && r.height > 2; }).length; }
return JSON.stringify({ path: location.pathname.replace(/\/p\/[^/]+/, '/p/CODE'), articles: document.querySelectorAll('article').length, hearts: seen("svg[aria-label='Like'], svg[aria-label='Unlike']"), bubbles: seen("svg[aria-label='Comment']"), allBubbles: document.querySelectorAll("svg[aria-label='Comment']").length, shares: seen("svg[aria-label='Share']"), imgs: seen('img'), main: document.querySelector('main') ? Math.round(document.querySelector('main').getBoundingClientRect().height) : -1, text: (document.body.innerText || '').length });
