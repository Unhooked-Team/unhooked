// async
// What limits a message bubble's width: max-width and width up the chain from one bubble. No text.
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
    const r = el.getBoundingClientRect();
    return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
  });
  rows[0].click();
  await wait(5000);
}
const bubbles = Array.from(document.querySelectorAll('[role="button"] > [role="none"] > div > [role="presentation"]'));
const tall = bubbles.filter(b => b.getBoundingClientRect().height > 45);
const out = { bubbles: bubbles.length, wrapped: tall.length, chains: [] };
for (const b of [tall[0], bubbles.find(x => x.getBoundingClientRect().right > innerWidth - 30)]) {
  if (!b) continue;
  const c = [];
  for (let el = b, i = 0; el && el !== document.body && i < 14; el = el.parentElement, i++) {
    const cs = getComputedStyle(el), r = el.getBoundingClientRect();
    const o = { i, role: el.getAttribute('role') || '', w: Math.round(r.width), l: Math.round(r.left) };
    if (cs.maxWidth !== 'none') o.maxWidth = cs.maxWidth;
    if (cs.width.endsWith('%') || el.style.width) o.width = cs.width;
    if (cs.display !== 'block') o.display = cs.display;
    if (cs.flexBasis !== 'auto') o.basis = cs.flexBasis;
    if (cs.paddingLeft !== '0px' || cs.paddingRight !== '0px') o.pad = cs.paddingLeft + ' ' + cs.paddingRight;
    if (cs.marginLeft !== '0px' || cs.marginRight !== '0px') o.margin = cs.marginLeft + ' ' + cs.marginRight;
    c.push(o);
  }
  out.chains.push(c);
  // the row that holds the bubble's column, and every child in it
  let a = b; for (let k = 0; k < 6; k++) a = a.parentElement;
  out.rowKids = out.rowKids || [];
  out.rowKids.push(Array.from(a.children).map(k => { const cs = getComputedStyle(k), r = k.getBoundingClientRect();
    return { w: Math.round(r.width), l: Math.round(r.left), role: k.getAttribute('role') || '', grow: cs.flexGrow, shrink: cs.flexShrink, basis: cs.flexBasis,
      minW: cs.minWidth, maxW: cs.maxWidth, width: k.style.width || '', pad: cs.paddingLeft + ' ' + cs.paddingRight, kids: k.children.length }; }));
}
return JSON.stringify(out);
