// async
// Debug probe: what does Instagram's call page show for this browser? Uses a chat number that does not exist, so nobody is rung.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(3000);
var text = (document.body.innerText || '').replace(/\s+/g, ' ').trim();
return JSON.stringify({ href: location.pathname + location.search, title: document.title.slice(0, 60), unavailable: /isn't available/.test(text), text: text.slice(0, 160), buttons: document.querySelectorAll('button,[role="button"]').length, videos: document.querySelectorAll('video').length, labels: Array.prototype.map.call(document.querySelectorAll('svg[aria-label]'), function (s) { return s.getAttribute('aria-label'); }).slice(0, 12) });
