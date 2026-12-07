// async
// Debug probe: the address of a post, from links on the page.
var links = Array.prototype.map.call(document.querySelectorAll("a[href*='/p/'], a[href*='/reel/'], a[href*='/comments/']"), function (a) { return a.getAttribute('href'); });
var m = null;
for (var i = 0; i < links.length && !m; i++) { m = /\/(?:p|reel)\/([^\/]+)\//.exec(links[i]); }
return JSON.stringify({ href: m ? '/p/' + m[1] + '/' : null, count: links.length, path: location.pathname });
