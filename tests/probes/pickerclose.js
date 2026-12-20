// async
// Press-and-hold menu: which way closes Instagram's reaction picker? Opened, then closed one way at a time.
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
const reacts = Array.from(document.querySelectorAll('svg[aria-label^="React"]'));
const button = reacts[reacts.length - 1].closest("[role='button'], button");
const open = async () => { button.click(); await wait(500); return document.querySelectorAll('[role="dialog"]').length; };
const count = () => document.querySelectorAll('[role="dialog"]').length;
const out = {};
const fire = (el, types, x, y) => types.forEach(t => { const K = t.startsWith('pointer') ? PointerEvent : (t.startsWith('touch') ? null : MouseEvent); if (K) el.dispatchEvent(new K(t, { bubbles: true, cancelable: true, clientX: x, clientY: y, pointerType: 'touch', isPrimary: true })); });
const ways = {
  escapeDoc: () => document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true })),
  escapeActive: () => (document.activeElement || document.body).dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true })),
  escapeDialog: () => document.querySelector('[role="dialog"]').dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', code: 'Escape', keyCode: 27, bubbles: true })),
  reactAgain: () => button.click(),
  pointerOutside: () => { const el = document.elementFromPoint(innerWidth / 2, 140) || document.body; fire(el, ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'], innerWidth / 2, 140); },
  bodyMouse: () => fire(document.body, ['mousedown', 'mouseup', 'click'], 2, 2),
};
for (const name of Object.keys(ways)) {
  if (count()) { out.leftover = (out.leftover || 0) + 1; }
  const opened = await open();
  ways[name]();
  await wait(600);
  out[name] = { opened, after: count() };
  if (count()) { button.click(); await wait(500); }
}
out.final = count();
return JSON.stringify(out);
