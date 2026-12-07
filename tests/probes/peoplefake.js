// async
// Debug probe: a made-up "Suggested for you" row is added to a profile page. Does the rule hide it, and only it?
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
var main = document.querySelector("main[role='main']") || document.body;
var row = document.createElement('div'); row.id = 'fake-row';
row.innerHTML = '<div><span>Suggested for you</span><a href="/explore/people/">See all</a></div><div><div><button>Follow</button></div><div><button>Follow</button></div><div><button>Follow</button></div></div>';
var wrap = document.createElement('section'); wrap.id = 'fake-wrap'; wrap.appendChild(row); main.appendChild(wrap);
var lone = document.createElement('div'); lone.id = 'fake-lone'; lone.innerHTML = '<span>Suggested for you</span>'; main.appendChild(lone);
await wait(1500);
var hidden = Array.prototype.map.call(document.querySelectorAll('[data-unhooked-hidden]'), function (e) { return e.id || e.tagName; });
return JSON.stringify({ hidden: hidden, rowGone: getComputedStyle(row).display === 'none' || getComputedStyle(row.parentElement).display === 'none', loneStill: getComputedStyle(lone).display !== 'none', mainStill: getComputedStyle(main).display !== 'none' });
