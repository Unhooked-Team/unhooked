// async
// Debug probe: is the Explore grid hidden on the search page, and is a post's own page left alone?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(3000);
function seen(sel) { return Array.prototype.filter.call(document.querySelectorAll(sel), function (e) { var r = e.getBoundingClientRect(); return r.width > 2 && r.height > 2; }).length; }
return JSON.stringify({ path: location.pathname.replace(/\/p\/[^/]+/, '/p/CODE'), gridShown: seen("main[role='main'] > nav ~ div"), searchField: seen("main[role='main'] > nav input"), hearts: seen("svg[aria-label='Like'], svg[aria-label='Unlike']"), pictures: seen('article img'), page: document.documentElement.getAttribute('data-unhooked-page') });
