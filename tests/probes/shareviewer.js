// async
// The test chat with ga_0164: what the "See more options" menu of a shared Reel offers, then the Reel
// viewer the card opens (its controls, the Follow button, the reply bar, what shows under it).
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
  await wait(6000);
}
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const out = {};
let card = null;
for (let i = 0; i < 20 && !card; i++) {
  const media = Array.from(document.querySelectorAll('[role="group"] video, [role="group"] img')).filter(m => { const r = m.getBoundingClientRect(); return r.width >= 120 && r.height >= 120; });
  if (media.length) card = media[media.length - 1].closest('[role="article"]');
  else await wait(500);
}
if (!card) return JSON.stringify({ error: 'no card', url: location.pathname.replace(/\d+/g, 'N') });
card.scrollIntoView({ block: 'center' }); await wait(1200);
// The card's own clickable part, and what it would open.
const btn = card.querySelector('[role="button"]');
out.cardButton = { rect: R(btn), anchors: Array.from(card.querySelectorAll('a')).map(a => (a.getAttribute('href') || '').slice(0, 40)) };
const img = card.querySelector('img[src]') || btn;
const r0 = img.getBoundingClientRect(), cx = r0.left + r0.width / 2, cy = r0.top + r0.height / 2;
for (const type of ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click']) {
  const Ev = type.startsWith('pointer') ? PointerEvent : MouseEvent;
  img.dispatchEvent(new Ev(type, { bubbles: true, cancelable: true, clientX: cx, clientY: cy, pointerType: 'touch', isPrimary: true, view: window }));
}
await wait(5000);
const vw = document.querySelector('[data-unhooked-viewer]');
let layer = null; for (let e = vw; e && e !== document.body; e = e.parentElement) { const p = getComputedStyle(e).position; if (p === 'fixed' || p === 'absolute') layer = e; }
out.editors = Array.from(document.querySelectorAll('[contenteditable="true"][role="textbox"], textarea')).map(e => {
  let fixed = 0, inViewerLayer = false, marked = null;
  for (let a = e; a && a !== document.body; a = a.parentElement) {
    const p = getComputedStyle(a).position; if (p === 'fixed') fixed++;
    if (a.hasAttribute('data-unhooked-composer')) marked = 'composer';
    if (a.hasAttribute('data-unhooked-pill')) marked = (marked || '') + '+pill';
  }
  let depth = 0, a = e; while (a && !a.contains(vw)) { a = a.parentElement; depth++; }
  return { tag: e.tagName, label: e.getAttribute('aria-label'), ph: e.getAttribute('aria-placeholder') || e.getAttribute('placeholder'), rect: R(e), fixed, marked, levelsToViewer: depth, commonHasArticles: a ? a.querySelectorAll('[role="article"]').length : -1 };
});
out.viewer = vw ? { scroller: R(vw), layer: layer && R(layer), layerBg: layer && getComputedStyle(layer).backgroundColor } : null;
out.afterUrl = location.pathname.replace(/\d{6,}/g, 'N');
const dlg = layer || Array.from(document.querySelectorAll('[role="dialog"]')).pop();
out.dialog = dlg ? R(dlg) : null;
const root = dlg || document.body;
out.labelled = Array.from(root.querySelectorAll('svg[aria-label], [role="button"][aria-label], a[aria-label], [role="textbox"], textarea, video')).map(e => ({ tag: e.tagName.toLowerCase(), label: e.getAttribute('aria-label') || e.getAttribute('placeholder'), rect: R(e) })).slice(0, 40);
out.shortTexts = !dlg ? [] : Array.from(root.querySelectorAll('span, div[role="button"]')).filter(s => !s.children.length && s.textContent.trim() && s.textContent.trim().length < 25).map(s => ({ text: s.textContent.trim(), rect: R(s), fs: getComputedStyle(s).fontSize })).slice(0, 40);
// What is painted at the very bottom of the screen, left, middle and right.
out.bottom = [[4, innerHeight - 4], [innerWidth / 2, innerHeight - 4], [innerWidth - 4, innerHeight - 4], [4, innerHeight - 40]].map(([x, y]) => {
  const el = document.elementFromPoint(x, y); if (!el) return null;
  const chain = []; for (let e = el; e && chain.length < 6; e = e.parentElement) chain.push({ tag: e.tagName.toLowerCase(), role: e.getAttribute('role'), bg: getComputedStyle(e).backgroundColor, rect: R(e) });
  return { at: [Math.round(x), Math.round(y)], chain };
});
return JSON.stringify(out);
