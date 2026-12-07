// async
// Debug probe: list the names of Instagram's call-related code modules known to this page. Reads text only.
var names = {};
function scan(t) { var m = t.match(/"[A-Za-z_]{0,40}(Zenon|RTWeb|StartCall|CallButton|CallStart|JoinCall|IncomingCall|CallInvite|EnterCall|RingCall|VideoCall|AudioCall)[A-Za-z_.]{0,40}"/g) || []; m.forEach(function (x) { names[x.slice(1, -1)] = 1; }); }
scan(document.documentElement.outerHTML);
var urls = performance.getEntriesByType('resource').map(function (e) { return e.name; }).filter(function (n) { return /\.js(\?|$)/.test(n); });
var ok = 0, bad = 0;
await Promise.all(urls.slice(0, 120).map(function (u) { return fetch(u).then(function (r) { return r.text(); }).then(function (t) { ok++; scan(t); }).catch(function () { bad++; }); }));
return JSON.stringify({ scripts: urls.length, ok: ok, bad: bad, names: Object.keys(names).sort() });
