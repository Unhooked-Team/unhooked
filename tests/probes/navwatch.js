// async
// Debug probe: while scrolling the home feed down and back up, does a <nav> ever appear directly inside <main>?
// If it does, the Explore rule "main > nav ~ div" would hide the whole feed for as long as it is there.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var seen = [], samples = 0, withNav = 0, feedHidden = 0;
var stop = false;
(function poll() {
  var m = document.querySelector("main[role='main']");
  if (m) {
    samples++;
    var nav = m.querySelector(':scope > nav');
    if (nav) {
      withNav++;
      var desc = { y: Math.round(scrollY), kids: Array.prototype.map.call(m.children, function (c) { return c.tagName.toLowerCase() + ':' + Math.round(c.getBoundingClientRect().height) + (getComputedStyle(c).display === 'none' ? ':HIDDEN' : ''); }), navHasInput: !!nav.querySelector('input'), navLinks: Array.prototype.map.call(nav.querySelectorAll('a[href]'), function (a) { return a.getAttribute('href').split('?')[0]; }).slice(0, 6), navRoles: Array.prototype.map.call(nav.querySelectorAll('[role]'), function (e) { return e.getAttribute('role'); }).slice(0, 6), navH: Math.round(nav.getBoundingClientRect().height) };
      if (seen.length < 3) { seen.push(desc); }
      if (desc.kids.some(function (k) { return /HIDDEN/.test(k); })) { feedHidden++; }
    }
  }
  if (!stop) { setTimeout(poll, 40); }
})();
for (var i = 0; i < 10; i++) { window.scrollBy(0, innerHeight * 1.2); await wait(450); }
for (var j = 0; j < 14; j++) { window.scrollBy(0, -innerHeight * 0.5); await wait(350); }
for (var k = 0; k < 6; k++) { window.scrollBy(0, innerHeight * 0.4); await wait(300); }
stop = true;
return JSON.stringify({ samples: samples, withNav: withNav, feedHidden: feedHidden, seen: seen, endKids: Array.prototype.map.call(document.querySelector("main[role='main']").children, function (c) { return c.tagName.toLowerCase(); }) });
