const fs = require('fs'), vm = require('vm');
const swift = fs.readFileSync(__dirname + '/../Unhooked/GuardScript.swift', 'utf8');
const js = swift.split('#"""')[1].split('"""#')[0];
const rules = fs.readFileSync(__dirname + '/../Unhooked/rules.json', 'utf8');
const file = JSON.parse(rules);
// Same resolution as RuleStore.resolve in the app. "overrides" plays the part of the user's settings.
function resolve(overrides) {
  overrides = overrides || {};
  const active = { home: file.home, hide: [], pages: [], hideFixedWithText: [], hideArticlesWithText: [], blockPaths: [], dropFeedItems: [], hideGroupsWithHeading: [], feedEndNote: null, dmReels: 'one', settingsButton: file.settingsButton, greyscale: !!overrides.greyscale, debug: !!overrides.debug, ownBar: !!overrides.ownBar, callButton: !!overrides.callButton };
  active.scrollWhileClosingKeyboard = overrides.scrollWhileClosingKeyboard !== false;
  active.waitForInbox = !!overrides.waitForInbox;
  file.blocks.forEach(b => {
    const on = b.locked ? true : (b.id in overrides ? overrides[b.id] : b.default);
    if (!on) return;
    ['hide', 'pages', 'hideFixedWithText', 'hideArticlesWithText', 'blockPaths', 'dropFeedItems', 'hideGroupsWithHeading'].forEach(k => { active[k] = active[k].concat(b[k] || []); });
    if (!active.feedEndNote && b.feedEndNote) active.feedEndNote = b.feedEndNote;
  });
  const dm = file.choices.find(c => c.id === 'dmReels');
  if (dm) active.dmReels = overrides.dmReels || dm.default;
  return active;
}
let src = js.replace('__UNHOOKED_RULES__', JSON.stringify(resolve()));

function run(startPath, overrides) {
  if (overrides) src = js.replace('__UNHOOKED_RULES__', JSON.stringify(resolve(overrides)));
  else src = js.replace('__UNHOOKED_RULES__', JSON.stringify(resolve()));
  const log = [];
  const intervals = [];
  const messages = [];
  const listeners = {};
  const styles = [];
  const attrs = {};
  const location = {
    hostname: 'www.instagram.com', pathname: startPath,
    get href() { return 'https://www.instagram.com' + this.pathname; },
    replace(p) { log.push('replace:' + p); this.pathname = p; },
  };
  const history = {
    pushState(s, t, u) { log.push('push:' + u); location.pathname = new URL(u, location.href).pathname; },
    replaceState(s, t, u) { log.push('rstate:' + u); },
  };
  const document = {
    head: { appendChild(el) { styles.push(el.textContent); } },
    documentElement: { setAttribute(k, v) { attrs[k] = v; }, removeAttribute(k) { delete attrs[k]; } },
    body: null,
    getElementById() { return null; },
    createElement() { return {}; },
    // Several listeners may share one event. They run in the order they were added.
    addEventListener(n, f) { const before = listeners['doc:' + n]; listeners['doc:' + n] = before ? function (e) { before(e); f(e); } : f; },
  };
  const window = { dispatchEvent(e) { log.push('event:' + e.type); if (listeners['win:' + e.type]) listeners['win:' + e.type](e); }, scrollTo() { log.push('scrollTop'); }, addEventListener(n, f) { listeners['win:' + n] = f; }, webkit: { messageHandlers: { unhooked: { postMessage(m) { messages.push(m); } } } } };
  const ctx = { window, document, location, history, URL, String, RegExp, PopStateEvent: function (type) { this.type = type; }, setInterval(f) { return intervals.push(f); }, clearInterval(id) { intervals[id - 1] = () => {}; }, setTimeout() {}, innerHeight: 800, innerWidth: 400, getComputedStyle: () => ({ position: 'static', overflowY: 'visible' }) };
  vm.createContext(ctx);
  vm.runInContext(src, ctx);
  return { log, listeners, styles, location, history, attrs, messages, ctx, intervals };
}

let fail = 0;
function check(name, cond) { console.log((cond ? 'PASS ' : 'FAIL ') + name); if (!cond) fail++; }

// 1. CSS is added
let r = run('/');
check('style added with reels selector', r.styles.length === 1 && r.styles[0].includes("a[href='/reels/'] { display: none !important; }"));

// 2. pushState to /reels/ is refused and sends home (from a non-home page)
r = run('/direct/inbox/');
r.history.pushState({}, '', '/reels/');
check('pushState /reels/ refused', !r.log.includes('push:/reels/') && r.log.includes('replace:/'));

// 3. pushState to /reels/<id>/ refused
r = run('/someuser/');
r.history.pushState({}, '', '/reels/Cabc123/');
check('pushState /reels/<id>/ refused', !r.log.some(l => l.startsWith('push:')) && r.log.includes('replace:/'));

// 4. absolute URL form refused
r = run('/someuser/');
r.history.pushState({}, '', 'https://www.instagram.com/reels/?x=1');
check('absolute /reels/ URL refused', !r.log.some(l => l.startsWith('push:')));

// 5. allowed paths pass through
for (const p of ['/direct/inbox/', '/p/Cxyz/', '/reel/Cxyz/', '/stories/someone/1/', '/explore/', '/reelsfan/', '/someuser/']) {
  r = run('/');
  r.history.pushState({}, '', p);
  check('pushState ' + p + ' allowed', r.log.includes('push:' + p) && !r.log.some(l => l.startsWith('replace:')));
}

// 6. starting on /reels/ sends home
r = run('/reels/');
check('initial /reels/ sends home', r.log.includes('replace:/'));

// 7. popstate onto /reels/ sends home
r = run('/someuser/');
r.location.pathname = '/reels/';
r.listeners['win:popstate']();
check('popstate onto /reels/ sends home', r.log.includes('replace:/'));

// 8. click on a link to /reels/ is cancelled, other links are not
r = run('/');
function click(href) {
  let prevented = false, stopped = false;
  const link = { getAttribute: () => href };
  r.listeners['doc:click']({ target: { closest: () => link }, preventDefault() { prevented = true; }, stopPropagation() { stopped = true; } });
  return prevented && stopped;
}
check('click on /reels/ link cancelled', click('/reels/') === true);
check('click on /direct/inbox/ link not cancelled', click('/direct/inbox/') === false);

// 10. profile Reels tab is refused, single Reels on a profile are allowed
r = run('/someuser/');
r.history.pushState({}, '', '/someuser/reels/');
check('pushState /<user>/reels/ refused', !r.log.some(l => l.startsWith('push:')) && r.log.includes('replace:/'));
r = run('/someuser/');
r.history.pushState({}, '', '/someuser/reel/Cabc/');
check('pushState /<user>/reel/<id>/ allowed', r.log.includes('push:/someuser/reel/Cabc/'));

// 11. Explore page is marked. The grid rule itself applies everywhere, so the grid does not flash when
// leaving, and it names the search bar (a top bar with a text field), so the top bar of a post's own page,
// which has a back arrow and no text field, is left alone.
r = run('/explore/');
check('explore page marked', r.attrs['data-unhooked-page'] === 'explore');
check('explore grid rule applies everywhere (no flash when leaving)', r.styles[0].includes("\nmain[role='main'] > nav:has(input) ~ div { display: none !important; }"));
check('explore note is scoped to the explore page', r.styles[0].includes("html[data-unhooked-page~='explore'] main[role='main']::after { content: \"No Reels here!"));
r = run('/');
check('home page not marked', r.attrs['data-unhooked-page'] === '');
r.history.pushState({}, '', '/explore/');
check('marked after moving to explore', r.attrs['data-unhooked-page'] === 'explore');
r.history.pushState({}, '', '/explore/search/');
check('unmarked on search results', r.attrs['data-unhooked-page'] === '');

// 12. settings: defaults, toggles, gear
r = run('/');
check('ads are left alone by default', !JSON.stringify(resolve()).includes('"Ad"') && !resolve().dropFeedItems.includes('ad'));
check('no feed post is ever hidden with CSS (it made the feed jump)', !/(^|\n)article[^\n]*display: none/.test(run('/', { ads: true, feedVideos: true, stories: true, counts: true }).styles[0].replace(/article section span\[role='button'\][^\n]*/g, '')));
check('ads hidden when switched on', resolve({ ads: true }).hideArticlesWithText.includes('Ad'));
check('reels cannot be switched off', resolve({ reels: false }).blockPaths.length === 2);
check('explore grid shows again when switched off', !run('/', { explore: false }).styles[0].includes('nav ~ div'));
check('greyscale adds the filter', run('/', { greyscale: true }).styles[0].includes('grayscale(1)'));
r = run('/');
check('no heavy :has() selector on plain divs (it froze scrolling)', !/(^|\n)div:has\(a\[/.test(r.styles[0]));
check('gear is drawn in the old Reels slot', r.styles[0].includes("a[data-unhooked-gear][data-unhooked-gear] { display: flex !important;") && r.styles[0].includes('data:image/svg+xml'));
{
  let prevented = false;
  const link = { getAttribute: () => '/reels/', hasAttribute: name => name === 'data-unhooked-gear' };
  r.listeners['doc:click']({ target: { closest: () => link }, preventDefault() { prevented = true; }, stopPropagation() {} });
  check('tapping the gear opens Settings and goes nowhere', prevented && r.messages.some(m => m.type === 'openSettings') && r.log.length === 0);
}

// 9. does nothing on other sites
{
  const ctx = { window: {}, location: { hostname: 'www.facebook.com' }, document: {}, history: {}, URL, String, RegExp };
  vm.createContext(ctx); vm.runInContext(js.replace('__UNHOOKED_RULES__', JSON.stringify(resolve())), ctx);
  check('inactive on facebook.com', ctx.window.__unhooked === undefined);
}

// 10. feed data: unwanted items are taken out before Instagram sees them
{
  const KEY = 'xdt_api__v1__feed__timeline__connection';
  const pad = 'x'.repeat(600);
  const page = (nodes, more) => JSON.stringify({ data: { [KEY]: { edges: nodes.map(n => ({ node: n, cursor: 'c' })), page_info: { has_next_page: more !== false } } }, pad });
  const post = { media: { product_type: 'feed', media_type: 1 }, ad: null, explore_story: null };
  const reel = { media: { product_type: 'clips', media_type: 2 }, ad: null, explore_story: null };
  const suggested = { media: null, ad: null, explore_story: { media: {}, ad: null } };
  const ad = { media: null, ad: { ad_id: '1' }, explore_story: null };
  const parse = (r, text) => vm.runInContext('JSON.parse(' + JSON.stringify(text) + ')', r.ctx);
  const kinds = v => v.data[KEY].edges.map(e => e.node.media ? 'post' : e.node.ad ? 'ad' : 'suggested').join(',');

  r = run('/');
  let v = parse(r, page([post, suggested, ad, suggested, reel]));
  check('suggested posts are removed from the feed data, the rest stays in order', kinds(v) === 'post,ad,post');
  check('other data passes through untouched', JSON.stringify(parse(r, '{"a":[1,2,{"b":null}]}')) === '{"a":[1,2,{"b":null}]}');
  v = parse(r, page([suggested, suggested]));
  check('one page with nothing left does not end the feed', v.data[KEY].edges.length === 0 && v.data[KEY].page_info.has_next_page === true);
  {
    const r2 = run('/', { ads: true });
    const first = parse(r2, page([{ media: null, ad: { ad_id: '9' }, explore_story: null }, { media: null, ad: null, explore_story: { media: { code: 'Cabc_1-x' }, ad: null } }]));
    check('an emptied first batch keeps one post in the data (the suggested one, not the ad), hidden on the page', first.data[KEY].edges.length === 1 && !!first.data[KEY].edges[0].node.explore_story && r2.styles.some(s => s.includes('article:has(a[href*="/Cabc_1-x/"]) { display: none !important; }')));
    const second = parse(r2, page([suggested, suggested]));
    check('only the first batch gets that treatment', second.data[KEY].edges.length === 0);
  }
  v = parse(r, page([suggested]));
  check('nor do two', v.data[KEY].page_info.has_next_page === true);
  v = parse(r, page([suggested, suggested]));
  check('three such pages in a row end the feed', v.data[KEY].page_info.has_next_page === false);
  r = run('/');
  parse(r, page([suggested])); parse(r, page([suggested])); parse(r, page([post, suggested])); v = parse(r, page([suggested]));
  check('a page with a real post in between starts the count again', v.data[KEY].page_info.has_next_page === true);

  r = run('/', { ads: true });
  check('ads are removed when switched on', kinds(parse(r, page([post, ad, suggested, post]))) === 'post,post');
  r = run('/', { suggested: false, ads: true });
  const mixed = { media: null, ad: null, explore_story: { media: {}, ad: { ad_id: '2' } } };
  check('an ad dressed as a suggested post goes with the ads', kinds(parse(r, page([post, suggested, mixed, ad]))) === 'post,suggested');
  r = run('/', { feedVideos: true });
  check('video posts are removed when switched on', kinds(parse(r, page([post, reel, post]))) === 'post,post');
  const album = kids => ({ media: { product_type: 'carousel_container', media_type: 8, carousel_media: kids.map(t => ({ media_type: t })) }, ad: null, explore_story: null });
  check('a set of photos stays, a set with a video in it goes', parse(r, page([album([1, 1, 1]), album([1, 2, 1]), post])).data[KEY].edges.length === 2);
  r = run('/', { suggested: false });
  check('with nothing to remove, JSON.parse is left alone', r.ctx.window.__unhookedFeed === undefined && kinds(parse(r, page([post, suggested, ad]))) === 'post,suggested,ad');

  // the first page comes nested deep inside the web page
  r = run('/');
  const nested = JSON.stringify({ require: [['x', 'y', null, [{ __bbox: { result: { data: { [KEY]: { edges: [{ node: post }, { node: suggested }], page_info: {} } } } } }]]], pad });
  v = parse(r, nested);
  check('the first page, nested inside the web page, is trimmed too', v.require[0][3][0].__bbox.result.data[KEY].edges.length === 1);
}

// 11. pull down to reload: where it is allowed, and the finger-measured pull
{
  const target = { closest: () => null };
  const touch = y => ({ touches: [{ clientX: 100, clientY: y }], target });
  const last = (r, type) => r.messages.filter(m => m.type === type).pop();

  r = run('/direct/t/123/');
  r.listeners['doc:touchstart'](touch(100));
  check('no pull to reload inside a chat', last(r, 'pullState').allowed === false);
  r = run('/stories/someone/1/');
  r.listeners['doc:touchstart'](touch(100));
  check('no pull to reload inside a story', last(r, 'pullState').allowed === false);
  r = run('/');
  r.listeners['doc:touchstart']({ touches: [{ clientX: 100, clientY: 100 }], target: { closest: s => (s === "[role='dialog']" ? {} : null) } });
  check('no pull to reload on a sheet laid over the page', last(r, 'pullState').allowed === false);

  r = run('/direct/inbox/');
  r.listeners['doc:touchstart'](touch(100));
  r.listeners['doc:touchmove'](touch(180));
  r.listeners['doc:touchmove'](touch(300));
  r.listeners['doc:touchend']({});
  check('messages list: a long pull is reported with its length', last(r, 'pullState').allowed === true && last(r, 'pullEnd').distance === 200);
  r = run('/direct/inbox/');
  r.listeners['doc:touchstart'](touch(300));
  r.listeners['doc:touchmove'](touch(200));
  r.listeners['doc:touchend']({});
  check('messages list: scrolling the other way is not a pull', !last(r, 'pullEnd'));
  r = run('/direct/inbox/');
  r.listeners['doc:touchstart'](touch(100));
  r.listeners['doc:touchmove'](touch(250));
  r.listeners['doc:touchcancel']({});
  check('messages list: an interrupted pull does not reload', last(r, 'pullEnd').distance === 0);
}

// 12. Unhooked's own bottom bar
{
  r = run('/direct/inbox/', { ownBar: true });
  check('own bar: Instagram\'s bar is hidden and no gear is drawn into it', r.styles[0].includes('[data-unhooked-bar] { display: none !important; }') && !r.styles[0].includes('data-unhooked-gear'));
  const before = r.messages.filter(m => m.type === 'route').length;
  r.ctx.window.__unhookedGo('home');
  const routes = r.messages.filter(m => m.type === 'route').slice(before);
  check('own bar: from the messages list, Home changes the address and tells Instagram, as one step forward',
    r.log.includes('push:/') && r.log.includes('event:popstate') && routes.length === 1 && routes[0].kind === 'push' && routes[0].depth === 1);
  r = run('/', { ownBar: true });
  r.ctx.window.__unhookedGo('home');
  check('own bar: tapping the button of the page you are on scrolls to its top', r.log.includes('scrollTop') && !r.log.some(l => l.startsWith('push:')));
  r = run('/', {});
  check('own bar off: nothing is added to the page', r.ctx.window.__unhookedGo === undefined && !r.styles[0].includes('data-unhooked-bar'));
}

// 14. haptics: the page tells the app when a like, an unlike, a save or a sent message was tapped
{
  const haptics = r => r.messages.filter(m => m.type === 'haptic').map(m => m.kind);
  // A small button with an icon, as Instagram draws its heart, bookmark and Send.
  const button = (label, size, text) => ({
    getBoundingClientRect: () => ({ width: size, height: size }),
    getAttribute: () => null,
    querySelector: s => (s === 'svg[aria-label]' && label ? { getAttribute: () => label } : null),
    textContent: text || '',
  });
  const tap = (r, b) => r.listeners['doc:click']({ target: { closest: s => (/button/.test(s) ? b : null) }, preventDefault() {}, stopPropagation() {} });

  r = run('/');
  tap(r, button('Like', 40));
  tap(r, button('Unlike', 40));
  tap(r, button('Save', 40));
  tap(r, button('Comment', 40));
  check('haptics: like, unlike and save are told to the app, other buttons are not', haptics(r).join(',') === 'like,unlike,save');
  r = run('/');
  tap(r, button('Like', 300));
  check('haptics: a big area that merely contains a heart does not count', haptics(r).length === 0);
  r = run('/direct/t/123/');
  tap(r, button(null, 60, 'Send'));
  check('haptics: Send in a chat', haptics(r).join(',') === 'send');
  r = run('/');
  tap(r, button(null, 60, 'Send'));
  check('haptics: a "Send" outside the messages does not count', haptics(r).length === 0);
}

// 15. the tap in the hand comes when the finger lifts, once, not again at the click that follows
{
  const haptics = r => r.messages.filter(m => m.type === 'haptic').map(m => m.kind);
  const heart = { getBoundingClientRect: () => ({ width: 40, height: 40 }), getAttribute: () => null,
    querySelector: s => (s === 'svg[aria-label]' ? { getAttribute: () => 'Like' } : null), textContent: '' };
  const target = { closest: s => (/button/.test(s) ? heart : null) };
  r = run('/');
  r.listeners['doc:touchstart']({ target, touches: [{ clientX: 10, clientY: 10 }] });
  r.listeners['doc:touchend']({ changedTouches: [{ clientX: 11, clientY: 10 }] });
  check('haptics: a like is told to the app when the finger lifts', haptics(r).join(',') === 'like');
  r.listeners['doc:click']({ target, preventDefault() {}, stopPropagation() {} });
  check('haptics: the click that follows does not count a second time', haptics(r).join(',') === 'like');
  r = run('/');
  r.listeners['doc:touchstart']({ target, touches: [{ clientX: 10, clientY: 10 }] });
  r.listeners['doc:touchend']({ changedTouches: [{ clientX: 10, clientY: 60 }] });
  check('haptics: a finger that slid off the heart is not a like', haptics(r).length === 0);
}

// 16. swipe to reply
{
  const haptics = r => r.messages.filter(m => m.type === 'haptic').map(m => m.kind);
  const replies = r => r.messages.filter(m => m.type === 'reply').length;
  // One message: a row that holds the bubble and Instagram's own (see-through) Reply button.
  function chat(path, sent, around) {
    const r = run(path);
    let clicks = 0;
    const button = { click() { clicks++; }, contains: () => false };
    button.closest = () => button;
    // "around": a box around the row that holds this message only (with its reactions), and how tall it is.
    const outer = around ? { style: {}, parentElement: null, querySelectorAll: () => [button], getBoundingClientRect: () => ({ height: around }) } : null;
    const row = { style: {}, parentElement: outer, querySelectorAll: () => [button], getBoundingClientRect: () => ({ height: 44 }) };
    const box = sent ? { left: 250, right: 390, top: 100, height: 40 } : { left: 50, right: 190, top: 100, height: 40 };
    const bubble = { style: {}, parentElement: row, querySelectorAll: () => [], closest: () => null, getBoundingClientRect: () => box };
    r.ctx.window.innerWidth = 400;
    r.ctx.document.body = { appendChild() {}, style: {} };
    r.ctx.document.createElement = () => ({ style: {}, parentNode: null });
    r.ctx.document.querySelector = () => null;
    const at = (x, y) => ({ target: bubble, touches: [{ clientX: x, clientY: y }], cancelable: true, preventDefault() { this.prevented = true; } });
    return { r, bubble, row, outer, at, clicks: () => clicks,
      start: (x, y) => r.listeners['doc:touchstart'](at(x, y)),
      move: (x, y) => { const e = at(x, y); r.listeners['doc:touchmove'](e); return e; },
      end: () => r.listeners['doc:touchend']({}) };
  }
  let c = chat('/direct/t/123/', false);
  c.start(100, 120);
  const moved = c.move(190, 122);
  check('swipe to reply: far enough locks, with a tap in the hand, and holds the list still',
    haptics(c.r).join(',') === 'lock' && moved.prevented === true && /^translateX\(7\d/.test(c.row.style.transform));
  c.end();
  check('swipe to reply: letting go while locked presses Instagram\'s Reply button once', c.clicks() === 1 && replies(c.r) === 1 && c.row.style.transform === '');
  c = chat('/direct/t/123/', false, 70);
  c.start(100, 120); c.move(190, 122);
  check('swipe to reply: the box around the message slides, so its reactions come along', /^translateX\(7\d/.test(c.outer.style.transform) && !c.row.style.transform);
  c = chat('/direct/t/123/', false, 600);
  c.start(100, 120); c.move(190, 122);
  check('swipe to reply: a box much taller than the message (the list) does not slide', /^translateX\(7\d/.test(c.row.style.transform) && !c.outer.style.transform);

  c = chat('/direct/t/123/', false);
  c.start(100, 120); c.move(190, 122); c.move(130, 122); c.end();
  check('swipe to reply: sliding back unlocks with its own tap, and letting go then does nothing',
    haptics(c.r).join(',') === 'lock,unlock' && c.clicks() === 0);

  c = chat('/direct/t/123/', false);
  c.start(100, 120); c.move(140, 121); c.end();
  check('swipe to reply: a short slide does nothing', haptics(c.r).length === 0 && c.clicks() === 0);

  c = chat('/direct/t/123/', false);
  c.start(100, 120);
  const scrolled = c.move(104, 170);
  c.move(220, 172); c.end();
  check('swipe to reply: up or down first is scrolling and is left alone', !scrolled.prevented && c.clicks() === 0 && !c.bubble.style.transform);

  c = chat('/direct/t/123/', true);
  c.start(320, 120); c.move(230, 121); c.end();
  check('swipe to reply: your own message slides left', c.clicks() === 1);
  c = chat('/direct/t/123/', true);
  c.start(320, 120); c.move(390, 121); c.end();
  check('swipe to reply: your own message does not slide right', c.clicks() === 0);

  c = chat('/', false);
  c.start(100, 120); c.move(190, 122); c.end();
  check('swipe to reply: only inside a chat', c.clicks() === 0 && haptics(c.r).length === 0);

  c = chat('/direct/t/123/', false);
  c.start(10, 120); c.move(120, 121); c.end();
  check('swipe to reply: the left edge is left to the swipe back', c.clicks() === 0);
}

// 17. the bar and a chat change in the same instant
{
  const last = r => { const b = r.messages.filter(m => m.type === 'bar'); return b.length ? b[b.length - 1].show : undefined; };
  const look = r => r.intervals[r.intervals.length - 1]();
  let chatDrawn = false;
  r = run('/direct/inbox/', { ownBar: true });
  r.ctx.document.querySelector = sel => (chatDrawn && /Conversation information/.test(sel)) ? {} : null;
  r.history.pushState({}, '', '/direct/t/123/');
  check('bar: stays up after a tap on a chat, while the list is still on screen', last(r) !== false);
  const sent = r.messages.filter(m => m.type === 'bar');
  check('bar: meanwhile it lies over the page, which already has the chat\'s height', sent.length > 0 && sent[sent.length - 1].over === true);
  chatDrawn = true;
  look(r);
  check('bar: goes the moment the chat is drawn', last(r) === false);

  r = run('/direct/t/123/', { ownBar: true });
  r.ctx.document.querySelector = sel => (chatDrawn && /Conversation information/.test(sel)) ? {} : null;
  r.location.pathname = '/direct/inbox/';
  r.listeners['win:popstate']();
  check('bar: stays away on the way out of a chat, while the chat is still on screen', last(r) !== true);
  chatDrawn = false;
  look(r);
  check('bar: comes the moment the list is drawn', last(r) === true);
}

// Back can remove the chat before the first inbox row exists.
{
  const inbox = run('/direct/inbox/', { waitForInbox: true });
  const frames = [];
  let row = null, top = 40;
  inbox.ctx.window.requestAnimationFrame = f => frames.push(f);
  inbox.ctx.document.elementFromPoint = () => row;
  inbox.ctx.getComputedStyle = () => ({ opacity: '1' });
  const settled = () => inbox.messages.filter(m => m.type === 'settled').length;
  inbox.listeners['win:popstate']();
  frames.shift()();
  frames.shift()();
  check('back: no reveal while the inbox is empty', settled() === 0);
  let busy = true;
  row = { closest: () => busy ? row : null, getBoundingClientRect: () => ({ top, left: 0, width: 400, height: 60 }) };
  frames.shift()();
  frames.shift()();
  check('back: a stable loading indicator is not an inbox row', settled() === 0);
  busy = false;
  frames.shift()();
  top += 20;
  frames.shift()();
  check('back: moving rows keep the picture', settled() === 0);
  frames.shift()();
  check('back: two matching frames lift the picture once', settled() === 1 && !frames.length);
  inbox.listeners['win:popstate']();
  inbox.history.pushState(null, '', '/direct/t/123/');
  frames.shift()();
  check('back: a later navigation cancels the queued check', settled() === 1 && !frames.length);
}

{
  const forward = run('/direct/inbox/');
  let hits = 0;
  forward.ctx.document.elementFromPoint = () => { hits++; return null; };
  forward.history.pushState(null, '', '/direct/t/123/');
  check('forward: skip the back gesture hit tests', hits === 0);
}

// 18. keyboard: a flick down on the message box ends the typing
{
  function typing(active, scrollWhileClosingKeyboard = true) {
    const r = run('/direct/t/123/', { scrollWhileClosingKeyboard });
    let blurred = 0;
    let prevented = 0;
    const strip = { parentElement: null, getBoundingClientRect: () => ({ width: 400, top: 690, bottom: 746 }), contains: t => t === box };
    const message = { tagName: 'DIV' };
    const box = { tagName: 'DIV', isContentEditable: true, style: {}, parentElement: strip, blur() { blurred++; },
      closest: () => null, querySelectorAll: () => [], getBoundingClientRect: () => ({ width: 300, left: 20, right: 320, top: 700, height: 36 }) };
    r.ctx.window.innerWidth = 400;
    r.ctx.document.activeElement = active ? box : null;
    r.ctx.document.querySelector = () => null;
    const at = (x, y) => ({ target: box, touches: [{ clientX: x, clientY: y }], cancelable: true, preventDefault() {} });
    const above = (x, y) => ({ target: message, touches: [{ clientX: x, clientY: y }], cancelable: true, preventDefault() { prevented++; } });
    return { blurred: () => blurred, prevented: () => prevented,
      start: (x, y) => r.listeners['doc:touchstart'](at(x, y)), move: (x, y) => r.listeners['doc:touchmove'](at(x, y)),
      startAbove: (x, y) => r.listeners['doc:touchstart'](above(x, y)), moveAbove: (x, y) => r.listeners['doc:touchmove'](above(x, y)) };
  }
  for (const scrolls of [true, false]) {
    for (const distance of [8, 18, 27, 35, 44]) {
      const drag = typing(true, scrolls);
      drag.startAbove(150, 630);
      drag.moveAbove(150, 630 + distance);
      drag.moveAbove(150, 610);
      check('keyboard: reverse before strip, scroll=' + scrolls + ', distance=' + distance,
        drag.blurred() === 0 && drag.prevented() === (scrolls ? 0 : 2));
    }
  }
  let k = typing(true);
  k.start(150, 710); k.move(152, 730); k.move(153, 745);
  check('keyboard: a flick down on the message box ends the typing, once', k.blurred() === 1);
  k = typing(true);
  k.start(150, 710); k.move(215, 716);
  check('keyboard: a sideways move on the message box does not', k.blurred() === 0);
  k = typing(false);
  k.start(150, 710); k.move(152, 760);
  check('keyboard: nothing happens when you are not typing', k.blurred() === 0);
  k = typing(true);
  k.startAbove(150, 560); k.moveAbove(152, 620); k.moveAbove(153, 660);
  check('keyboard: a swipe down over the messages that stops short of the box does not', k.blurred() === 0);
  k.moveAbove(154, 680); k.moveAbove(154, 700);
  check('keyboard: a swipe down from the messages that reaches the box ends the typing, once', k.blurred() === 1);
  k = typing(true);
  k.startAbove(150, 600); k.moveAbove(150, 623); k.moveAbove(150, 650);
  check('keyboard: a short down drag 90 points above the box scrolls as the finger moves', k.prevented() === 0 && k.blurred() === 0);
  k = typing(true);
  k.startAbove(150, 645); k.moveAbove(150, 670); k.moveAbove(150, 680);
  check('keyboard: a down drag close to the box scrolls naturally and closes at the strip', k.prevented() === 0 && k.blurred() === 1);
  k = typing(true, false);
  k.startAbove(150, 645); k.moveAbove(150, 670); k.moveAbove(150, 680);
  check('keyboard: the earlier Lab mode holds a near drag and closes at the strip', k.prevented() === 2 && k.blurred() === 1);
  k = typing(true, false);
  k.start(150, 710); k.move(152, 745);
  check('keyboard: a drag on the composer also closes in the earlier Lab mode', k.blurred() === 1);
  k = typing(true);
  k.startAbove(150, 660); k.moveAbove(152, 640); k.moveAbove(150, 600);
  check('keyboard: a swipe up over the messages does not', k.blurred() === 0);
  k = typing(true);
  k.startAbove(100, 670); k.moveAbove(260, 700);
  check('keyboard: a sideways swipe that ends on the box does not', k.blurred() === 0);
  k = typing(false);
  k.startAbove(150, 560); k.moveAbove(152, 720);
  check('keyboard: a swipe down to the box does nothing when you are not typing', k.blurred() === 0);
}

// 19. the comments page fills the room Instagram keeps free for its own bar
{
  r = run('/p/abc/comments/', { ownBar: true });
  check('comments: with Unhooked\'s bar the column runs to the bottom of the page',
    r.attrs['data-unhooked-comments'] === '1' && r.styles[0].includes("html[data-unhooked-comments] main[role='main'] > div:only-child"));
  r = run('/p/abc/comments/', {});
  check('comments: with Instagram\'s own bar the page is left as it is', !r.styles[0].includes('data-unhooked-comments]'));
  r = run('/p/abc/', { ownBar: true });
  check('comments: other pages are not marked', r.attrs['data-unhooked-comments'] === undefined);
}
console.log(fail === 0 ? 'ALL PASS' : fail + ' FAILED');
