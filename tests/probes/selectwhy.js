// async
const wait = ms => new Promise(r => setTimeout(r, ms));
await wait(3000);
const css = Array.from(document.querySelectorAll('style')).map(s => s.textContent).join('\n');
return JSON.stringify({
  hasRule: css.indexOf('user-select: none !important') >= 0,
  complexNot: CSS.supports('selector(:not([contenteditable] *))'),
  simpleNot: CSS.supports('selector(body :not(input))'),
  page: document.documentElement.getAttribute('data-unhooked-page')
});
