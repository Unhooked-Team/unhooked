// async
// In-chat reaction badges vs Instagram's app (20 Dec 2026): how the website builds the little reaction
// under a message, and where message times are. Structure, sizes and colours only; emoji and times only.
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
    const r = el.getBoundingClientRect();
    return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
  });
  const test = rows.find(r => Array.from(r.querySelectorAll('span')).some(s => !s.children.length && ['GA', 'Panagis Xydis'].includes(s.textContent.trim())));
  if (!test) return JSON.stringify({ error: 'test chat not found' });
  test.click();
  await wait(7000);
}
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(v => Math.round(v * 10) / 10); };
const S = el => { const s = getComputedStyle(el); return { bg: s.backgroundColor, radius: s.borderTopLeftRadius, pad: s.padding, margin: s.margin, border: s.border, shadow: s.boxShadow, pos: s.position, bottom: s.bottom, left: s.left, top: s.top, transform: s.transform, font: s.fontSize, lh: s.lineHeight, display: s.display, z: s.zIndex }; };
const out = { badges: [] };
// Emoji-only text nodes inside the messages area that are not in a dialog.
const walker = document.createTreeWalker(document.body, 4);
let node;
while ((node = walker.nextNode())) {
  const t = node.nodeValue.trim();
  if (!t || t.length > 8 || /[A-Za-z0-9:]/.test(t)) continue;
  const el = node.parentElement;
  const r = el.getBoundingClientRect();
  if (r.top < 100 || r.top > innerHeight - 80 || el.closest('[role="dialog"]')) continue;
  const chain = [];
  let e = el;
  for (let k = 0; k < 7 && e; k++, e = e.parentElement) {
    chain.push({ tag: e.tagName, role: e.getAttribute('role'), label: (e.getAttribute('aria-label') || '').replace(/from .*/, 'from <x>').slice(0, 60), rect: R(e), style: S(e) });
  }
  out.badges.push({ text: t, chain });
  if (out.badges.length >= 3) break;
}
// Message bubbles next to the badges: the bubble's rect and style.
const replies = Array.from(document.querySelectorAll('svg[aria-label^="Reply to message"]'));
out.rows = replies.slice(-3).map(s => {
  let row = s; for (let k = 0; k < 8 && row; k++) { row = row.parentElement; if (row.querySelectorAll('svg[aria-label^="Reply to message"]').length === 1 && row.getBoundingClientRect().width > innerWidth * 0.6) break; }
  return { row: R(row), rowStyle: S(row), parentRow: R(row.parentElement), parentStyle: S(row.parentElement) };
});
// Times: short texts with hh:mm.
const times = [];
const w2 = document.createTreeWalker(document.body, 4);
while ((node = w2.nextNode())) {
  const t = node.nodeValue.trim();
  if (/\b\d{1,2}:\d{2}\b/.test(t) && t.length < 30) times.push({ text: t, rect: R(node.parentElement), tag: node.parentElement.tagName, dt: (node.parentElement.closest('time') || {}).getAttribute ? node.parentElement.closest('time').getAttribute('datetime') : null });
}
out.times = times.slice(0, 8);
out.timeEls = Array.from(document.querySelectorAll('time')).slice(0, 5).map(t => ({ dt: t.getAttribute('datetime'), text: t.textContent.trim().slice(0, 30), rect: R(t) }));
out.chatBg = getComputedStyle(document.body).backgroundColor;
return JSON.stringify(out);
