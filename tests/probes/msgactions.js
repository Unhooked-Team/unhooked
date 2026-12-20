// async
// Long-press menu research (19 Dec 2026): in the test chat with ga_0164, which buttons Instagram puts on
// each message (labels only, never message text), what "See more options" offers for your own and for
// the other person's message, and what the React picker holds. Menus are opened and closed again; nothing is pressed.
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
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const out = {};
const labelled = Array.from(document.querySelectorAll('svg[aria-label]')).filter(s => { const r = s.getBoundingClientRect(); return r.top > 100 && r.top < innerHeight - 60; });
const counts = {};
labelled.forEach(s => { const l = s.getAttribute('aria-label').replace(/from .*/, 'from <x>'); counts[l] = (counts[l] || 0) + 1; });
out.svgLabels = counts;
const btnLabels = {};
Array.from(document.querySelectorAll('[aria-label]')).filter(e => e.tagName !== 'svg').forEach(e => { const l = e.getAttribute('aria-label').replace(/from .*/, 'from <x>').slice(0, 50); btnLabels[l] = (btnLabels[l] || 0) + 1; });
out.otherLabels = btnLabels;
const mores = Array.from(document.querySelectorAll('svg[aria-label^="See more options"]'));
out.moreCount = mores.length;
out.moreSamples = mores.slice(-4).map(m => { const b = m.closest('[role="button"]') || m.parentElement; return { label: m.getAttribute('aria-label').replace(/from .*/, 'from <x>'), rect: R(b), opacity: getComputedStyle(b).opacity, parentOpacity: getComputedStyle(b.parentElement).opacity }; });
async function openMenu(svg) {
  const b = svg.closest('[role="button"]') || svg.parentElement;
  b.click(); await wait(1500);
  const dialogs = Array.from(document.querySelectorAll('[role="dialog"]'));
  const res = dialogs.map(d => ({ rect: R(d), items: Array.from(d.querySelectorAll('[role="button"], [role="menuitem"], button')).map(i => ({ text: (i.textContent || '').trim().slice(0, 30), rect: R(i), role: i.getAttribute('role') })).filter(i => i.text) }));
  document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  await wait(400);
  if (document.querySelector('[role="dialog"]')) { document.body.dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: 5, clientY: 300 })); await wait(400); }
  return res;
}
// The last message on each side.
const sideOf = m => { const r = m.getBoundingClientRect(); return r.left > innerWidth / 2 ? 'right' : 'left'; };
const lastRight = mores.filter(m => sideOf(m) === 'left').pop(); // own messages have their buttons on the left
const lastLeft = mores.filter(m => sideOf(m) === 'right').pop();
if (lastRight) out.ownMenu = await openMenu(lastRight);
if (lastLeft) out.theirMenu = await openMenu(lastLeft);
out.stillOpen = document.querySelectorAll('[role="dialog"]').length;
// The React picker
const reacts = Array.from(document.querySelectorAll('svg[aria-label^="React"]'));
out.reactLabels = reacts.slice(-3).map(s => s.getAttribute('aria-label').replace(/from .*/, 'from <x>'));
if (reacts.length) {
  const b = reacts[reacts.length - 1].closest('[role="button"]') || reacts[reacts.length - 1].parentElement;
  b.click(); await wait(1500);
  const d = document.querySelector('[role="dialog"]');
  if (d) {
    out.picker = { rect: R(d), buttons: Array.from(d.querySelectorAll('[role="button"], button')).slice(0, 14).map(i => ({ label: (i.getAttribute('aria-label') || '').slice(0, 30), text: (i.textContent || '').trim().slice(0, 6), rect: R(i) })) };
  }
  document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
  await wait(400);
}
out.end = document.querySelectorAll('[role="dialog"]').length;
return JSON.stringify(out);
