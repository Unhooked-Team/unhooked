// async
// 21 Dec 2026: the gap between two shared Reels sent one after another (Instagram app: 3 pt).
// Opens only the test chat (GA / Panagis Xydis), at its newest messages. Positions only.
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
  await wait(9000);
}
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(v => Math.round(v * 10) / 10); };
const cards = Array.from(document.querySelectorAll('[data-unhooked-sc-art]')).sort((a, b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top);
const out = { width: innerWidth, height: innerHeight };
out.cards = cards.map(a => {
  const chain = [];
  let p = a;
  for (let k = 0; k < 12 && p; k++, p = p.parentElement) {
    const s = getComputedStyle(p);
    chain.push({ role: p.getAttribute('role'), rect: R(p), margin: s.margin, pad: s.padding, gap: s.gap, disp: s.display, dir: s.flexDirection, kids: p.children.length });
    if (p.getAttribute('role') === 'group') break;
  }
  return chain;
});
out.gaps = cards.slice(1).map((c, i) => Math.round((c.getBoundingClientRect().top - cards[i].getBoundingClientRect().bottom) * 10) / 10);
return JSON.stringify(out);
