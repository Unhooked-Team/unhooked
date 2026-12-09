// async
// Preview only (nothing saved): bigger chat text and roomier bubbles, a filled message box, the box
// lifted. Reports the sizes after. Never message text.
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(2500);
if (!/\/direct\/t\//.test(location.pathname)) {
  const rows = Array.from(document.querySelectorAll('[role="button"], [role="listitem"], a')).filter(el => {
    const r = el.getBoundingClientRect();
    return r.width > innerWidth * 0.8 && r.height >= 56 && r.height <= 100 && r.top > 120 && el.querySelector('img');
  });
  if (!rows.length) return JSON.stringify({ error: 'no chat row' });
  rows[0].click();
  await wait(5000);
}
const probe = document.createElement('div');
probe.style.cssText = 'position:fixed;bottom:0;left:0;width:1px;padding-bottom:env(safe-area-inset-bottom)';
document.body.appendChild(probe);
const env = probe.getBoundingClientRect().height;
probe.remove();
const editor = document.querySelector('[contenteditable="true"][role="textbox"]');
let fill = null, border = null, row = null;
for (let el = editor.parentElement; el && el !== document.body; el = el.parentElement) {
  const cs = getComputedStyle(el), r = el.getBoundingClientRect();
  if (!fill && cs.backgroundColor !== 'rgba(0, 0, 0, 0)' && parseFloat(cs.borderTopLeftRadius) >= 18) { fill = el; continue; }
  if (fill && !border && parseFloat(cs.borderTopWidth) >= 1 && parseFloat(cs.borderTopLeftRadius) >= 18) { border = el; continue; }
  if (border && r.width >= innerWidth - 1) { row = el; break; }
}
const before = { boxBottomGap: Math.round(innerHeight - border.getBoundingClientRect().bottom) };
const dark = (() => { const m = getComputedStyle(row.parentElement).backgroundColor.match(/\d+/g).map(Number); return m[0] + m[1] + m[2] < 384; })();
const style = document.createElement('style');
style.textContent = `
  [role="button"] > [role="none"] > div > [role="presentation"] { padding: 10px 14px !important; }
  [role="button"] > [role="none"] > div > [role="presentation"] [dir="auto"] { font-size: 16px !important; line-height: 21px !important; }`;
document.head.appendChild(style);
fill.style.setProperty('background-color', dark ? 'rgb(38, 38, 38)' : 'rgb(239, 239, 239)', 'important');
border.style.setProperty('border-color', 'transparent', 'important');
row.style.setProperty('padding-bottom', '42px', 'important');
await wait(800);
const bubbles = Array.from(document.querySelectorAll('[role="button"] > [role="none"] > div > [role="presentation"]'));
const after = { boxBottomGap: Math.round(innerHeight - border.getBoundingClientRect().bottom), bubbles: bubbles.length,
  heights: bubbles.slice(0, 12).map(b => Math.round(b.getBoundingClientRect().height)),
  textSize: bubbles[0] && getComputedStyle(bubbles[0].querySelector('[dir="auto"]') || bubbles[0]).fontSize };
return JSON.stringify({ env, dark, before, after, rowPadding: getComputedStyle(row).paddingBottom });
