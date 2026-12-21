// async
// 21 Dec 2026: where the other person's bubbles start (Instagram app: 56 pt from the left) and the gap
// between two shared Reel cards in a row (app: 3 pt). Opens only the test chat (GA / Panagis Xydis).
// Sizes and positions only, no message text beyond a few test words.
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
  await wait(8000);
}
// Scroll up until the test words are on screen (the list only draws what is near the view).
const hasWords = () => { const w = document.createTreeWalker(document.body, 4); let n; while ((n = w.nextNode())) if (['Test', 'Test test test', 'lol'].includes(n.nodeValue.trim())) return true; return false; };
const scroller = Array.from(document.querySelectorAll('div')).filter(d => d.scrollHeight > d.clientHeight + 200 && /auto|scroll/.test(getComputedStyle(d).overflowY)).sort((a, b) => b.clientHeight - a.clientHeight)[0];
for (let k = 0; k < 40 && scroller && !hasWords(); k++) { scroller.scrollTop -= 500; await wait(700); }
if (hasWords()) { const w = document.createTreeWalker(document.body, 4); let n; while ((n = w.nextNode())) if (n.nodeValue.trim() === 'lol') { n.parentElement.scrollIntoView({ block: 'center' }); break; } await wait(1500); }
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(v => Math.round(v * 10) / 10); };
const out = { width: innerWidth };
// Text bubbles: the nearest box with a background and a round corner around short test words.
const bubbles = [];
const walker = document.createTreeWalker(document.body, 4);
let node;
while ((node = walker.nextNode())) {
  const t = node.nodeValue.trim();
  if (!['Test', 'Test test test', 'lol'].includes(t)) continue;
  let e = node.parentElement, bubble = null;
  for (let k = 0; k < 8 && e; k++, e = e.parentElement) {
    const s = getComputedStyle(e);
    if (s.backgroundColor !== 'rgba(0, 0, 0, 0)' && parseFloat(s.borderTopLeftRadius) >= 10) { bubble = e; break; }
  }
  if (!bubble) continue;
  const chain = [];
  let p = bubble;
  for (let k = 0; k < 16 && p; k++, p = p.parentElement) {
    const s = getComputedStyle(p);
    chain.push({ tag: p.tagName, role: p.getAttribute('role'), kids: Array.from(p.children).map(c => R(c)), rect: R(p), pad: s.padding, margin: s.margin, gap: s.gap, disp: s.display, cls: (p.className || '').toString().slice(0, 60), attrs: Array.from(p.attributes).filter(a => a.name.startsWith('data-unhooked')).map(a => a.name) });
  }
  bubbles.push({ text: t, rect: R(bubble), chain });
}
out.bubbles = bubbles;
// Avatars next to their messages (small round images on the left).
out.avatars = Array.from(document.querySelectorAll('img')).filter(i => { const r = i.getBoundingClientRect(); return r.width >= 20 && r.width <= 36 && r.left < 60 && r.top > 100; }).map(R);
// Shared Reel cards: the marked articles, and the row around each, top to bottom.
const cards = Array.from(document.querySelectorAll('[data-unhooked-sc-art]')).map(a => {
  const frame = a.querySelector('[data-unhooked-sc-frame]') || a;
  let row = a; for (let k = 0; k < 10 && row.parentElement; k++) { row = row.parentElement; if (row.getBoundingClientRect().width > innerWidth * 0.8) break; }
  return { art: R(a), frame: R(frame), row: R(row), rowMargin: getComputedStyle(row).margin, rowPad: getComputedStyle(row).padding };
}).sort((x, y) => x.frame[1] - y.frame[1]);
out.cards = cards;
out.cardGaps = cards.slice(1).map((c, i) => Math.round((c.frame[1] - (cards[i].frame[1] + cards[i].frame[3])) * 10) / 10);
return JSON.stringify(out);
