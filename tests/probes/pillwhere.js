// async
// Round 3 (20 Dec 2026): where the reaction pills are relative to the bubbles (positions only, no text).
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => { const r = el.getBoundingClientRect(); return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img'); });
  const test = rows.find(r => Array.from(r.querySelectorAll('span')).some(s => !s.children.length && ['GA', 'Panagis Xydis'].includes(s.textContent.trim())));
  if (!test) return JSON.stringify({ error: 'test chat not found' });
  test.click(); await wait(7000);
}
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const marked = Array.from(document.querySelectorAll('[data-unhooked-react]')).map(R);
const cands = Array.from(document.querySelectorAll('div[role="button"] > div[role="none"]')).filter(p => { const t = (p.textContent||'').trim(); return t && t.length < 13 && !/[A-Za-z]/.test(t); }).map(p => { const b = p.parentElement, sh = b && b.parentElement; return { rect: R(p), marked: p.hasAttribute('data-unhooked-react'), shiftT: sh ? getComputedStyle(sh).transform : null, hasSpan: !!p.querySelector('span') }; });
return JSON.stringify({ marked, cands, actionsHidden: Array.from(document.querySelectorAll('[aria-label="Message actions"]')).map(e => getComputedStyle(e).visibility) });
