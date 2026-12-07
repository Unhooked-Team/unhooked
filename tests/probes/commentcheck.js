// async
// Debug probe: with "Comments" switched on in Settings, is the speech bubble under each post gone while the heart stays?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(1500);
function seen(sel) { return Array.prototype.filter.call(document.querySelectorAll(sel), function (e) { var r = e.getBoundingClientRect(); return r.width > 2 && r.height > 2; }).length; }
return JSON.stringify({ path: location.pathname.replace(/\/p\/[^/]+/, '/p/CODE'), hearts: seen("article svg[aria-label='Like'], article svg[aria-label='Unlike']"), bubbles: seen("article svg[aria-label='Comment']"), shares: seen("article svg[aria-label='Share']"), commentLinks: seen("a[href*='/comments/']"), counts: seen("article section span[role='button']") });
