// async
// Press-and-hold menu look (19 Dec 2026): in W's test chat, opens the app's menu on the last text message
// from the other person without a finger (Debug hook "holdTest"). HOVER in the probe name's env is not
// available here, so the variant is picked by window.__holdHover set below. Positions only, no text.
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
const replies = Array.from(document.querySelectorAll('svg[aria-label^="Reply to message"]'));
const out = { replies: replies.length, tried: [] };
// Walk back from the newest message until one answers with a bubble.
for (let i = replies.length - 1; i >= 0 && i >= replies.length - 6; i--) {
  let row = replies[i];
  for (let k = 0; k < 8 && row; k++) { row = row.parentElement; if (row && row.querySelectorAll('svg[aria-label^="Reply to message"]').length === 1 && row.getBoundingClientRect().width > innerWidth * 0.6) break; }
  if (!row) continue;
  const walker = document.createTreeWalker(row, 4);
  let node, box = null;
  while ((node = walker.nextNode())) {
    if (!node.nodeValue.trim()) continue;
    const range = document.createRange(); range.selectNodeContents(node);
    const r = range.getBoundingClientRect();
    if (r.width > 4 && r.height > 4) { box = r; break; }
  }
  if (!box) continue;
  const x = box.left + Math.min(box.width / 2, 20), y = box.top + box.height / 2;
  const info = window.__unhookedHold.begin(x, y);
  window.__unhookedHold.end();
  out.tried.push({ x: Math.round(x), y: Math.round(y), ok: !!info });
  if (info) {
    out.info = JSON.parse(info);
    window.webkit.messageHandlers.unhooked.postMessage({ type: 'holdTest', x, y, hover: window.__holdHover });
    await wait(1600);
    break;
  }
}
return JSON.stringify(out);
