// async
// Chat page parts for the look-alike work: Instagram's colour variables, the photo inputs, the header,
// the pinned bar, the margins around messages. Layout and labels only, never message text.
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
const R = el => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.width, r.height].map(Math.round); };
const out = {};
// Colour variables on the root that hold the bubble grey, the page white, or the blue.
const want = ['rgb(243, 245, 247)', 'rgb(255, 255, 255)', 'rgb(74, 93, 249)', 'rgb(219, 223, 228)'];
const probe = document.createElement('div'); document.body.appendChild(probe);
const vars = new Set();
for (const sheet of Array.from(document.styleSheets)) {
  let rules; try { rules = sheet.cssRules; } catch (e) { continue; }
  for (const rule of Array.from(rules || [])) {
    const t = rule.cssText || '';
    if (!/^(:root|html|body|\.)/.test(rule.selectorText || '') ) continue;
    (t.match(/--[\w-]+(?=\s*:)/g) || []).forEach(v => vars.add(v));
  }
}
out.varCount = vars.size;
out.colourVars = {};
for (const v of vars) {
  probe.style.backgroundColor = 'var(' + v + ')';
  const c = getComputedStyle(probe).backgroundColor;
  if (want.includes(c)) (out.colourVars[c] = out.colourVars[c] || []).push(v);
}
probe.remove();
for (const k in out.colourVars) out.colourVars[k] = out.colourVars[k].slice(0, 12);
out.darkClass = document.documentElement.className.slice(0, 80);
out.colorScheme = getComputedStyle(document.documentElement).colorScheme;
// Photo inputs
out.inputs = Array.from(document.querySelectorAll('input[type="file"]')).map(i => ({ accept: i.accept, capture: i.getAttribute('capture'), multiple: i.multiple, rect: R(i), hidden: getComputedStyle(i).display }));
// Header: the back and info buttons, and the header row
const back = document.querySelector('svg[aria-label="Back"]');
const info = document.querySelector('svg[aria-label="Conversation information"]');
const btn = s => s && (s.closest('[role="button"], a, button') || s.parentElement);
out.back = back && { svg: R(back), button: R(btn(back)), tag: btn(back).tagName, label: btn(back).getAttribute('aria-label') };
out.info = info && { svg: R(info), button: R(btn(info)), tag: btn(info).tagName };
if (back) {
  let h = btn(back); while (h && h.getBoundingClientRect().width < innerWidth - 1) h = h.parentElement;
  out.headerRow = h && { rect: R(h), bg: getComputedStyle(h).backgroundColor, borderBottom: getComputedStyle(h).borderBottomWidth };
  // name lines: rects and sizes only
  out.headerTexts = Array.from(h.querySelectorAll('span, div')).filter(e => e.children.length === 0 && (e.textContent || '').trim()).map(e => ({ rect: R(e), size: getComputedStyle(e).fontSize, weight: getComputedStyle(e).fontWeight, len: e.textContent.trim().length, link: !!e.closest('a'), href: (e.closest('a') || {}).getAttribute ? (e.closest('a').getAttribute('href') || '').replace(/[^/]+\/?$/, '<x>') : '' }));
}
// Pinned bar
const pins = Array.from(document.querySelectorAll('svg[aria-label]')).filter(s => /pin/i.test(s.getAttribute('aria-label')));
out.pins = pins.map(s => ({ label: s.getAttribute('aria-label'), rect: R(s), parent: R(s.parentElement), parentBg: getComputedStyle(s.parentElement).backgroundColor }));
// All icon labels in the top 260 points
out.topLabels = Array.from(document.querySelectorAll('svg[aria-label]')).filter(s => s.getBoundingClientRect().top < 260).map(s => s.getAttribute('aria-label') + '@' + R(s).join(','));
// Margins around a right-hand message
const right = Array.from(document.querySelectorAll('[role="button"] > [role="none"] > div > [role="presentation"]')).find(b => b.getBoundingClientRect().right > innerWidth - 30);
if (right) {
  const c = [];
  for (let el = right, i = 0; el && el !== document.body && i < 14; el = el.parentElement, i++) {
    const cs = getComputedStyle(el), r = el.getBoundingClientRect();
    if (cs.marginLeft !== '0px' || cs.marginRight !== '0px' || cs.paddingLeft !== '0px' || cs.paddingRight !== '0px')
      c.push({ i, role: el.getAttribute('role') || '', l: Math.round(r.left), w: Math.round(r.width), m: cs.marginLeft + ' ' + cs.marginRight, p: cs.paddingLeft + ' ' + cs.paddingRight });
  }
  out.rightSpacing = c;
}
return JSON.stringify(out);
