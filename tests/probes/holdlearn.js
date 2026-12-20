// async
// Press-and-hold menu: does reading the quick reactions work? Same steps as holdLearn, reported back.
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
const out = {};
const reacts = Array.from(document.querySelectorAll('svg[aria-label^="React"]'));
out.reacts = reacts.length;
const svg = reacts[reacts.length - 1];
const button = svg.closest("[role='button'], button") || svg.parentElement;
out.buttonTag = button.tagName + '/' + button.getAttribute('role');
document.documentElement.setAttribute('data-unhooked-quiet', '');
button.click();
await wait(500);
const dialogs = Array.from(document.querySelectorAll('[role="dialog"]'));
out.dialogs = dialogs.map(d => ({ vis: getComputedStyle(d).visibility, buttons: Array.from(d.querySelectorAll('[role="button"], button')).map(b => (b.textContent || '').trim()).slice(0, 10) }));
document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
await wait(300);
document.documentElement.removeAttribute('data-unhooked-quiet');
out.after = document.querySelectorAll('[role="dialog"]').length;
// Also: what the page's begin() sees for the same row
return JSON.stringify(out);
