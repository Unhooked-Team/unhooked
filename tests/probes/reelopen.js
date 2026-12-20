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
await wait(1500);
const arts = Array.from(document.querySelectorAll('[role="group"] [role="article"]')).filter(a => Array.from(a.querySelectorAll('img,video')).some(m => m.getBoundingClientRect().height >= 150));
out.cards = arts.slice(-5).map(a => ({ rect: R(a), hrefs: Array.from(a.querySelectorAll('a')).map(x => (x.getAttribute('href') || '').replace(/[A-Za-z0-9_-]{8,}/g, 'X')), svgs: Array.from(a.querySelectorAll('svg[aria-label]')).map(s => s.getAttribute('aria-label')), sc: a.hasAttribute('data-unhooked-sc-art') }));
const card = arts.reverse().find(a => Array.from(a.querySelectorAll('a')).some(x => /reel/.test(x.getAttribute('href') || '')) || a.hasAttribute('data-unhooked-sc-art')) || arts[0];
if (!card) return JSON.stringify(out);
card.scrollIntoView({ block: 'center' }); await wait(1200);
const target = card.querySelector('[data-unhooked-sc-frame]') || card.querySelector('[role="button"]') || card.querySelector('img');
const r0 = target.getBoundingClientRect(), cx = r0.left + r0.width / 2, cy = r0.top + r0.height / 2;
const hit = document.elementFromPoint(cx, cy);
for (const type of ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click']) {
  const Ev = type.startsWith('pointer') ? PointerEvent : MouseEvent;
  (hit || target).dispatchEvent(new Ev(type, { bubbles: true, cancelable: true, clientX: cx, clientY: cy, pointerType: 'touch', isPrimary: true, view: window }));
}
await wait(5000);
out.url = location.pathname.replace(/\d{6,}/g, 'N');
out.videos = Array.from(document.querySelectorAll('video')).map(R);
out.viewer = (() => { const v = document.querySelector('[data-unhooked-viewer]'); return v && R(v); })();
out.viewerOpen = document.documentElement.hasAttribute('data-unhooked-viewer-open');
const vw = document.querySelector('[data-unhooked-viewer]');
const comp = document.querySelector('[data-unhooked-composer]');
const measure = () => { const reply = Array.from(document.querySelectorAll('textarea')).find(t => /Reply/.test(t.placeholder || '')); let bar = null; if (reply) { for (let e = reply; e && e !== document.body; e = e.parentElement) { const s = getComputedStyle(e); if (s.backgroundColor !== 'rgba(0, 0, 0, 0)' && parseFloat(s.borderTopLeftRadius) >= 14) { bar = e; break; } } } return { inner: [innerWidth, innerHeight], scroller: vw && R(vw), reply: reply && R(reply), bar: bar && { rect: R(bar), bg: getComputedStyle(bar).backgroundColor, radius: getComputedStyle(bar).borderTopLeftRadius }, compPad: comp && getComputedStyle(comp).paddingBottom, compContainsViewer: !!(comp && vw && comp.contains(vw)), video: (() => { const v = vw && vw.querySelector('video'); return v && R(v); })() }; };
out.withToggle = measure();
document.documentElement.removeAttribute('data-unhooked-viewer-open'); await wait(500);
out.liftKept = measure();
document.documentElement.setAttribute('data-unhooked-viewer-open', ''); await wait(300);
const anc = []; for (let e = vw; e && e !== document.body; e = e.parentElement) { const s = getComputedStyle(e); if (s.transform !== 'none' || s.position !== 'static') anc.push({ tag: e.tagName.toLowerCase(), pos: s.position, tr: s.transform.slice(0, 40), rect: R(e), h: s.height, comp: e.hasAttribute('data-unhooked-composer') }); }
out.positioned = anc.slice(0, 4);
out.vfix = document.querySelectorAll('[data-unhooked-vfix]').length; out.downBar = (() => { const b = document.querySelector('[data-unhooked-viewer-bar]'); return b && { rect: R(b), bg: getComputedStyle(b).backgroundColor }; })();
const field = Array.from(document.querySelectorAll('textarea')).find(t => /Reply/.test(t.placeholder || ''));
if (field) { field.focus(); field.click(); }
await wait(2500);
out.up = { inner: innerHeight, kbAttr: document.documentElement.hasAttribute('data-unhooked-viewer-kb'), scroller: vw && R(vw), video: (() => { const v = vw && vw.querySelector('video'); return v && R(v); })(), bar: (() => { const b = document.querySelector('[data-unhooked-viewer-bar]'); return b && R(b); })(), vars: [getComputedStyle(document.documentElement).getPropertyValue('--unhooked-viewer-h'), getComputedStyle(document.documentElement).getPropertyValue('--unhooked-viewer-shrink')] };
return JSON.stringify(out);
