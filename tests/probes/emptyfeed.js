// async
// Debug probe, with every post cut: what does Instagram draw for an empty feed? Structure only.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(9000);
var main = document.querySelector("main[role='main']");
function follows(el) { return Array.prototype.filter.call(el.querySelectorAll('button'), function (b) { return (b.textContent || '').trim() === 'Follow'; }).length; }
var out = { alive: !!document.querySelector("a[href='/direct/inbox/']"), errorText: /went wrong|Sorry|error/i.test((main ? main.textContent : '').slice(0, 400)), endNote: main ? getComputedStyle(main, '::after').content.slice(0, 30) : null, endAttr: document.documentElement.hasAttribute('data-unhooked-feed-end'), feed: window.__unhookedFeed || null, articles: document.getElementsByTagName('article').length, follows: follows(document.body), tablists: document.querySelectorAll("[role='tablist']").length, tabs: Array.prototype.map.call(document.querySelectorAll("[role='tab']"), function (t) { return (t.textContent || '').trim().slice(0, 20); }), stories: document.querySelectorAll("[aria-label^='Story by']").length };
if (main) {
  out.mainKids = Array.prototype.map.call(main.children, function (c) { var r = c.getBoundingClientRect(); return c.tagName + ' ' + Math.round(r.height) + ' follow:' + follows(c) + ' tablist:' + c.querySelectorAll("[role='tablist']").length + ' stories:' + c.querySelectorAll("[aria-label^='Story by']").length; });
  // from the first Follow button up to main
  var b = Array.prototype.filter.call(main.querySelectorAll('button'), function (x) { return (x.textContent || '').trim() === 'Follow'; })[0];
  var chain = [], el = b;
  while (el && el !== main) { var r = el.getBoundingClientRect(); chain.push(el.tagName + ' ' + Math.round(r.height) + ' f' + follows(el) + (el.querySelector("[role='tablist']") ? ' +tabs' : '') + (el.querySelector("[aria-label^='Story by']") ? ' +stories' : '') + ' kids' + el.childElementCount); el = el.parentElement; }
  out.chain = chain;
  var links = main.querySelectorAll("a[href*='/explore/people']"); out.peopleLinks = links.length;
}
return JSON.stringify(out);
