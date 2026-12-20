// async
// The test chat with ga_0164 after the shared-card styling: sizes of the tagged card, the share button.
// With -shareTap YES in EXTRA... not used: FORWARD=1 in the file name decides (see shareforward.js).
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
    const r = el.getBoundingClientRect();
    return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
  });
  const test = rows.find(r => Array.from(r.querySelectorAll('span')).some(s => !s.children.length && s.textContent.trim() === 'GA'));
  if (!test) return JSON.stringify({ error: 'test chat not found' });
  test.click();
  await wait(7000);
}
window.__unhookedForwardTest = true;
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const arts = Array.from(document.querySelectorAll('[data-unhooked-sc-art]'));
if (!arts.length) return JSON.stringify({ error: 'no tagged card', clips: document.querySelectorAll('svg[aria-label="Clip"]').length });
arts[arts.length - 1].scrollIntoView({ block: 'center' }); await wait(1500);
const out = { cards: arts.map(a => ({ art: R(a), frame: a.querySelector('[data-unhooked-sc-frame]') && R(a.querySelector('[data-unhooked-sc-frame]')), av: a.querySelector('[data-unhooked-sc-av]') && R(a.querySelector('[data-unhooked-sc-av]')), share: a.querySelector('[data-unhooked-sc-share]') && R(a.querySelector('[data-unhooked-sc-share]')), side: a.querySelector('[data-unhooked-sc-share]') && a.querySelector('[data-unhooked-sc-share]').getAttribute('data-unhooked-sc-share') })) };
if (window.__unhookedForwardTest) {
  const b = arts[arts.length - 1].querySelector('[data-unhooked-sc-share]');
  b.click(); await wait(2500);
  out.dialogs = Array.from(document.querySelectorAll('[role="dialog"]')).map(d => ({ rect: R(d), vis: getComputedStyle(d).visibility, heads: Array.from(d.querySelectorAll('h1,h2,[role="heading"]')).map(h => h.textContent.trim().slice(0, 30)) }));
}
return JSON.stringify(out);
