// async
// Shared posts and Reels in a chat (11 Dec 2026, to make them look like Instagram's app): the card's
// boxes from the media up to the message row, sizes, corners, the header over the card, and every
// labelled control in the row (the website's hover buttons). Labels and sizes only, never message text.
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
    const r = el.getBoundingClientRect();
    return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
  });
  if (!rows.length) return JSON.stringify({ error: 'no chat row' });
  // Only the test chat with ga_0164 (display name GA). Never another chat.
  const test = rows.find(r => Array.from(r.querySelectorAll('span')).some(s => !s.children.length && s.textContent.trim() === 'GA'));
  if (!test) return JSON.stringify({ error: 'test chat not found' });
  test.click();
  await wait(6000);
}
const all = Array.from(document.querySelectorAll('[role="group"] video, [role="group"] img')).filter(m => { const r = m.getBoundingClientRect(); return r.width >= 120 && r.height >= 120; });
if (all.length) { all[all.length - 1].scrollIntoView({ block: 'center' }); await wait(1500); }
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const S = el => { const c = getComputedStyle(el); return { radius: c.borderTopLeftRadius, bg: c.backgroundColor, ov: c.overflow, pos: c.position, disp: c.display, op: c.opacity, vis: c.visibility, pad: c.padding, margin: c.margin, maxW: c.maxWidth, w: c.width }; };
const D = el => ({ tag: el.tagName.toLowerCase(), role: el.getAttribute('role'), label: el.getAttribute('aria-label'), href: (el.getAttribute('href') || '').replace(/[?#].*/, '').slice(0, 40), cls: (el.className && el.className.baseVal === undefined ? String(el.className).split(' ').length : 0), rect: R(el), s: S(el) });
const out = { url: location.pathname.replace(/\d+/g, 'N'), vw: innerWidth, vh: innerHeight };
const media = Array.from(document.querySelectorAll('[role="group"] video, [role="group"] img')).filter(m => {
  const r = m.getBoundingClientRect(); return r.width >= 120 && r.height >= 120;
});
out.mediaCount = media.length;
out.cards = media.slice(-3).map(m => {
  const chain = [];
  for (let el = m; el && el !== document.body && chain.length < 22; el = el.parentElement) {
    chain.push(D(el));
    if (el.getAttribute('role') === 'group') break;
  }
  const art = m.closest('[role="article"]');
  const row = art ? art.parentElement : null;
  const controls = row ? Array.from(row.querySelectorAll('svg[aria-label], [aria-label][role="button"], a[aria-label]')).map(e => ({ label: e.getAttribute('aria-label'), rect: R(e), inCard: art.contains(e), vis: getComputedStyle(e).visibility, op: getComputedStyle(e).opacity })) : [];
  const svgsInCard = art ? Array.from(art.querySelectorAll('svg')).map(s => ({ label: s.getAttribute('aria-label'), rect: R(s) })) : [];
  const imgsInCard = art ? Array.from(art.querySelectorAll('img')).map(i => ({ alt: (i.alt || '').slice(0, 30), rect: R(i) })) : [];
  const spans = art ? Array.from(art.querySelectorAll('span')).filter(s => !s.children.length && s.textContent.trim() && s.textContent.length < 30).map(s => ({ text: s.textContent.trim().slice(0, 20), rect: R(s), fs: getComputedStyle(s).fontSize, fw: getComputedStyle(s).fontWeight })) : [];
  const rowKids = row ? Array.from(row.children).map(D) : [];
  return { media: m.tagName, chain, rowKids, controls, svgsInCard, imgsInCard, spans };
});
return JSON.stringify(out);
