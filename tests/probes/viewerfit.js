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
  const test = rows.find(r => Array.from(r.querySelectorAll('span')).some(s => !s.children.length && ['GA', 'Panagis Xydis'].includes(s.textContent.trim())));
  if (!test) return JSON.stringify({ error: 'test chat not found' });
  test.click();
  await wait(6000);
}
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const out = {};
let card = null;
for (let i = 0; i < 20 && !card; i++) {
  const media = Array.from(document.querySelectorAll('[role="group"] video, [role="group"] img')).filter(m => { const r = m.getBoundingClientRect(); return r.width >= 120 && r.height >= 120; });
  const clips = Array.from(document.querySelectorAll('[role="group"] [role="article"] svg[aria-label="Clip"]'));
  if (clips.length) card = clips[clips.length - 1].closest('[role="article"]');
  else await wait(500);
}
if (!card) return JSON.stringify({ error: 'no card', url: location.pathname.replace(/\d+/g, 'N') });
card.scrollIntoView({ block: 'center' }); await wait(1200);
// The card's own clickable part, and what it would open.
const btn = card.querySelector('[role="button"]');
out.cardButton = { rect: R(btn), anchors: Array.from(card.querySelectorAll('a')).map(a => (a.getAttribute('href') || '').slice(0, 40)) };
const img = card.querySelector('img[src]') || btn;
const r0 = img.getBoundingClientRect(), cx = r0.left + r0.width / 2, cy = r0.top + r0.height / 2;
const before = (() => { const c = document.querySelector('[data-unhooked-composer]'); return c ? { rect: R(c), pad: getComputedStyle(c).paddingBottom } : null; })();
for (const type of ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click']) {
  const Ev = type.startsWith('pointer') ? PointerEvent : MouseEvent;
  img.dispatchEvent(new Ev(type, { bubbles: true, cancelable: true, clientX: cx, clientY: cy, pointerType: 'touch', isPrimary: true, view: window }));
}
await wait(5000);
const vw = document.querySelector('[data-unhooked-viewer]');
const comp = document.querySelector('[data-unhooked-composer]');
out.inner = [innerWidth, innerHeight];
out.before = before;
out.viewerOpenAttr = document.documentElement.hasAttribute('data-unhooked-viewer-open');
out.composer = comp ? { rect: R(comp), pad: getComputedStyle(comp).paddingBottom, containsViewer: comp.contains(vw), display: getComputedStyle(comp).display, dir: getComputedStyle(comp).flexDirection } : null;
// From the viewer up to the composer row (or body): each box's size, position, display and how it sizes.
out.chain = [];
for (let e = vw; e && e !== document.body && out.chain.length < 14; e = e.parentElement) {
  const s = getComputedStyle(e);
  out.chain.push({ tag: e.tagName.toLowerCase(), rect: R(e), pos: s.position, disp: s.display, dir: s.flexDirection, h: e.style.height || '', ch: s.height, flex: s.flex, mb: s.marginBottom, pb: s.paddingBottom, composer: e.hasAttribute('data-unhooked-composer') });
  if (e === comp) break;
}
const measure = () => { const reply = Array.from(document.querySelectorAll('textarea')).find(t => /Reply/.test(t.placeholder || '')); return { scroller: vw && R(vw), reply: reply && R(reply), composerPad: comp && getComputedStyle(comp).paddingBottom, video: (() => { const v = vw && vw.querySelector('video'); return v && R(v); })() }; };
out.withToggle = measure();
document.documentElement.removeAttribute('data-unhooked-viewer-open'); await wait(400);
out.liftKept = measure();
out.rowTransform = comp && getComputedStyle(comp).transform;
let anc = []; for (let e = vw; e && e !== document.body; e = e.parentElement) { const s = getComputedStyle(e); if (s.transform !== 'none' || s.position === 'fixed' || s.position === 'absolute' || s.contain !== 'none') anc.push({ tag: e.tagName.toLowerCase(), pos: s.position, tr: s.transform.slice(0, 30), rect: R(e), comp: e.hasAttribute('data-unhooked-composer') }); }
out.positioned = anc;
return JSON.stringify(out);
