// async
// Opens the first chat on the messages list (spare account) and reports how the chat page is BUILT:
// the message box and its rows, one message bubble per side, the list. Never message text (lengths only).
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
  const r = el.getBoundingClientRect();
  return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
});
if (!/\/direct\/t\//.test(location.pathname)) {
  if (!rows.length) return JSON.stringify({ error: 'no chat row', path: location.pathname });
  rows[0].click();
  await wait(5000);
}
function box(el) {
  const r = el.getBoundingClientRect(), cs = getComputedStyle(el);
  const o = { tag: el.tagName.toLowerCase(), rect: [r.left, r.top, r.width, r.height].map(Math.round) };
  ['role', 'aria-label', 'contenteditable', 'dir', 'class'].forEach(a => { const v = el.getAttribute(a); if (v) o[a] = a === 'class' ? v.split(' ').length + ' classes' : v.slice(0, 40); });
  const keep = { display: 'block', flexDirection: 'row', padding: '0px', margin: '0px', borderWidth: '0px', borderRadius: '0px',
    backgroundColor: 'rgba(0, 0, 0, 0)', fontSize: '', lineHeight: '', minHeight: '0px', gap: 'normal', position: 'static', overflowY: 'visible', boxSizing: '' };
  for (const k in keep) { const v = cs[k]; if (v && v !== keep[k]) o[k] = v; }
  if (cs.borderStyle !== 'none' && cs.borderWidth !== '0px') o.borderColor = cs.borderColor;
  return o;
}
const chain = (el, n) => { const c = []; while (el && el !== document.body && n-- > 0) { c.push(box(el)); el = el.parentElement; } return c; };
const editor = document.querySelector('[contenteditable="true"][role="textbox"], textarea');
const out = { path: location.pathname.replace(/\/t\/[^/]+/, '/t/<id>'), inner: [innerWidth, innerHeight],
  viewport: (document.querySelector('meta[name=viewport]') || {}).content, rootFont: getComputedStyle(document.documentElement).fontSize };
if (editor) {
  out.editor = chain(editor, 10);
  out.editorSiblings = Array.from(editor.closest('div[class]').parentElement.parentElement.children).map(box);
  // Buttons beside the box
  let row = editor;
  for (let i = 0; i < 8 && row.parentElement; i++) { row = row.parentElement; if (row.getBoundingClientRect().width >= innerWidth * 0.8) break; }
  out.rowButtons = Array.from(row.querySelectorAll('svg[aria-label], [role=button]')).map(b => ({ label: (b.getAttribute('aria-label') || '').slice(0, 30), rect: box(b).rect }));
}
// Message bubbles: a box with a background and round corners that holds a short run of text.
const bubbles = Array.from(document.querySelectorAll('div, span')).filter(el => {
  const cs = getComputedStyle(el), r = el.getBoundingClientRect();
  return cs.backgroundColor !== 'rgba(0, 0, 0, 0)' && parseFloat(cs.borderTopLeftRadius) >= 10 && r.height >= 24 && r.height < 160 &&
    r.width < innerWidth * 0.85 && r.width > 30 && el.innerText && el.innerText.trim().length > 0 && el.innerText.length < 200;
});
const pick = side => bubbles.find(b => { const r = b.getBoundingClientRect(); return side === 'right' ? r.right > innerWidth - 30 : r.left < innerWidth / 2 && r.left > 30; });
for (const side of ['left', 'right']) {
  const b = pick(side);
  if (!b) continue;
  // the element that holds the text itself
  let t = b; while (t.children.length === 1) t = t.children[0];
  out[side] = { bubble: box(b), text: box(t), textLength: b.innerText.length, radius: getComputedStyle(b).borderRadius, up: chain(b.parentElement, 4), font: getComputedStyle(t).fontFamily.slice(0, 60), weight: getComputedStyle(t).fontWeight };
}
out.bubbleCount = bubbles.length;
// The scrolling list
const lists = Array.from(document.querySelectorAll('div')).filter(el => /(auto|scroll)/.test(getComputedStyle(el).overflowY) && el.clientHeight > 200);
out.lists = lists.map(box);
// The header
const back = document.querySelector('svg[aria-label="Back"], svg[aria-label="Conversation information"]');
if (back) out.header = chain(back, 6);
return JSON.stringify(out);
