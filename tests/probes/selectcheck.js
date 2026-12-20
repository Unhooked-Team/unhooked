// async
// Press and hold (Lab on): can the words of a message still be selected? And the badge sizes.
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
const out = { chatpage: document.documentElement.hasAttribute('data-unhooked-chatpage') };
const reply = Array.from(document.querySelectorAll('svg[aria-label^="Reply to message"]')).pop();
let row = reply; for (let k = 0; k < 8 && row; k++) { row = row.parentElement; if (row.querySelectorAll('svg[aria-label^="Reply to message"]').length === 1 && row.getBoundingClientRect().width > innerWidth * 0.6) break; }
const walker = document.createTreeWalker(row, 4); let node, el = null;
while ((node = walker.nextNode())) { if (node.nodeValue.trim().length > 1) { el = node.parentElement; break; } }
out.messageSelect = el && getComputedStyle(el).webkitUserSelect;
const box = document.querySelector("[role='textbox'][contenteditable='true'], textarea");
out.boxSelect = box && getComputedStyle(box).webkitUserSelect;
out.badges = Array.from(document.querySelectorAll('[data-unhooked-react]')).map(b => { const r = b.getBoundingClientRect(); return [Math.round(r.width * 10) / 10, Math.round(r.height * 10) / 10]; });
return JSON.stringify(out);
