// async
// Debug probe: scrolls the page a bit so the screenshot shows content passing under the top and bottom edges.
window.scrollBy(0, 420);
await new Promise(function (r) { setTimeout(r, 1500); });
var bar = document.querySelector("a[href='/direct/inbox/']"); var el = bar; while (el && getComputedStyle(el).position !== 'fixed') { el = el.parentElement; }
var hdr = document.querySelector('header');
return JSON.stringify({ inner: [innerWidth, innerHeight], bar: el ? [Math.round(el.getBoundingClientRect().top), Math.round(el.getBoundingClientRect().height), getComputedStyle(el).paddingBottom] : null, header: hdr ? [Math.round(hdr.getBoundingClientRect().top), Math.round(hdr.getBoundingClientRect().height), getComputedStyle(hdr).paddingTop] : null, scrollY: Math.round(scrollY) });
