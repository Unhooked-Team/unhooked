// async
// Debug probe: types a harmless query into Explore's search box and reports WHERE results appear.
function d(el) { var r = el.getBoundingClientRect(); var cs = getComputedStyle(el); return { tag: el.tagName.toLowerCase(), kids: el.children.length, role: el.getAttribute('role'), rect: [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)], pos: cs.position, disp: cs.display }; }
var input = document.querySelector('main nav input') || document.querySelector('input[type=search], input[placeholder]');
var out = { hasInput: !!input, pathBefore: location.pathname };
if (!input) { return JSON.stringify(out); }
out.input = { type: input.type, placeholder: input.placeholder, aria: input.getAttribute('aria-label') };
input.focus(); input.click();
var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
setter.call(input, 'nasa');
input.dispatchEvent(new Event('input', { bubbles: true }));
await new Promise(function (r) { setTimeout(r, 4000); });
var links = Array.prototype.slice.call(document.querySelectorAll('a[href]')).filter(function (a) { var h = a.getAttribute('href'); return h !== '/' && !/^\/(p|reel|reels|direct)\b/.test(h) && !/^\/explore\/?$/.test(h) && a.getBoundingClientRect().top > 60 && a.getBoundingClientRect().top < 690; });
out.resultLinks = links.length;
out.sample = links.slice(0, 2).map(function (a) { var c = [], el = a; while (el && el.tagName !== 'HTML') { c.push(d(el)); el = el.parentElement; } return { shape: a.getAttribute('href').replace(/^\/[^/]+\/$/, '/<user>/').slice(0, 40), chain: c }; });
var main = document.querySelector('main');
out.mainKids = main ? Array.prototype.map.call(main.children, d) : null;
out.pathAfter = location.pathname;
return JSON.stringify(out);
