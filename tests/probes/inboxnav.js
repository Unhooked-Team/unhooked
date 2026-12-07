// async
// Debug probe on the messages list: is Instagram's bottom bar there, and can the page be sent elsewhere
// without a full reload? Reads no names or messages, only layout facts, and leaves the page straight away.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var root = document.scrollingElement || document.documentElement;
var out = { path: location.pathname, barLinks: document.querySelectorAll("a[href='/explore/'], a[href='/reels/']").length, homeLinks: document.querySelectorAll("a[href='/']").length,
  hasMain: !!document.querySelector('main'), slides: root.scrollHeight > innerHeight + 1, docH: root.scrollHeight, viewH: innerHeight,
  bodyOverflow: getComputedStyle(document.body).overflowY, htmlOverflow: getComputedStyle(document.documentElement).overflowY };
var fixed = []; Array.prototype.forEach.call(document.querySelectorAll('div,nav,header,section'), function (el) { if (fixed.length < 6 && getComputedStyle(el).position === 'fixed') { var r = el.getBoundingClientRect(); if (r.width > 100) { fixed.push([el.tagName, Math.round(r.top), Math.round(r.height), Math.round(r.width)]); } } });
out.fixed = fixed;
window.__stillHere = true;
history.pushState(null, '', '/');
window.dispatchEvent(new PopStateEvent('popstate', { state: null }));
await wait(2500);
out.after = { path: location.pathname, sameDocument: window.__stillHere === true, articles: document.getElementsByTagName('article').length, barNow: !!document.querySelector("a[href='/explore/']") };
return JSON.stringify(out);
