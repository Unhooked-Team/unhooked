// async
// Press-and-hold menu: the page's own lift(true) path, with the messages to the app caught.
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
const out = { sent: [] };
const handler = window.webkit.messageHandlers.unhooked;
const orig = handler.postMessage.bind(handler);
try { handler.postMessage = m => { out.sent.push(m && m.type); return orig(m); }; out.patched = handler.postMessage !== orig; } catch (e) { out.patchError = String(e); }
const replies = Array.from(document.querySelectorAll('svg[aria-label^="Reply to message"]'));
let row = replies[replies.length - 1];
for (let k = 0; k < 8 && row; k++) { row = row.parentElement; if (row && row.querySelectorAll('svg[aria-label^="Reply to message"]').length === 1 && row.getBoundingClientRect().width > innerWidth * 0.6) break; }
const walker = document.createTreeWalker(row, 4); let node, box = null;
while ((node = walker.nextNode())) { if (!node.nodeValue.trim()) continue; const range = document.createRange(); range.selectNodeContents(node); const r = range.getBoundingClientRect(); if (r.width > 4 && r.height > 4) { box = r; break; } }
const x = box.left + Math.min(box.width / 2, 20), y = box.top + box.height / 2;
out.begin = !!window.__unhookedHold.begin(x, y);
try { window.__unhookedHold.lift(true); out.lifted = true; } catch (e) { out.liftError = String(e); }
await wait(200);
out.dialogsMid = Array.from(document.querySelectorAll('[role="dialog"]')).map(d => getComputedStyle(d).visibility);
out.quietMid = document.documentElement.hasAttribute('data-unhooked-quiet');
await wait(1200);
out.dialogsEnd = document.querySelectorAll('[role="dialog"]').length;
out.quietEnd = document.documentElement.hasAttribute('data-unhooked-quiet');
window.__unhookedHold.end();
return JSON.stringify(out);
