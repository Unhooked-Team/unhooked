// async
// Scrolls the page (or its biggest inner list) to the very end and reports what lies under the bottom
// 90 points, for the Liquid Glass bar. Layout only.
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(3000);
const lists = Array.from(document.querySelectorAll('div')).filter(el => /(auto|scroll)/.test(getComputedStyle(el).overflowY) && el.scrollHeight > el.clientHeight + 50 && el.clientHeight > 300);
let target = lists.sort((a, b) => b.clientHeight - a.clientHeight)[0];
if (target && document.scrollingElement.scrollHeight <= innerHeight + 50) { target.scrollTop = target.scrollHeight; }
else { target = null; window.scrollTo(0, document.scrollingElement.scrollHeight); }
await wait(2500);
if (target) target.scrollTop = target.scrollHeight; else window.scrollTo(0, document.scrollingElement.scrollHeight);
await wait(1500);
return JSON.stringify({ path: location.pathname.replace(/\/t\/[^/]+/, '/t/<id>'), inner: !!target, room: getComputedStyle(document.documentElement).getPropertyValue('--unhooked-bar-room'),
  bodyAfter: getComputedStyle(document.body, '::after').height, docHeight: document.scrollingElement.scrollHeight, innerHeight });
