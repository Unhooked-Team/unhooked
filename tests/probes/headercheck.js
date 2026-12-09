// async
// Did the header get its round buttons? Layout and labels only.
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
    const r = el.getBoundingClientRect();
    return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
  });
  rows[0].click();
  await wait(6000);
}
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const icons = l => Array.from(document.querySelectorAll('svg[aria-label="' + l + '"]')).map(s => ({ rect: R(s), btn: !!s.closest('[role="button"], a'), marked: (s.closest('[data-unhooked-round]') || {}).getAttribute ? s.closest('[data-unhooked-round]').getAttribute('data-unhooked-round') : null }));
return JSON.stringify({ cls: document.documentElement.className.slice(0, 90), back: icons('Back'), info: icons('Conversation information'), pin: icons('Pinned message icon'),
  rounds: document.querySelectorAll('[data-unhooked-round]').length, names: document.querySelectorAll('[data-unhooked-name]').length, pins: document.querySelectorAll('[data-unhooked-pin]').length });
