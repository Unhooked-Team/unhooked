// async
// Debug probe: which page did Instagram's server pick for this address? Reads the page's own source, starts nothing.
function wait(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
await wait(2500);
var t = document.documentElement.outerHTML;
function uniq(re, n) { var m = t.match(re) || []; var o = {}; m.forEach(function (x) { o[x] = 1; }); return Object.keys(o).slice(0, n || 14); }
var res = performance.getEntriesByType('resource').map(function (e) { return e.name; });
return JSON.stringify({ path: location.pathname, title: document.title.slice(0, 40), len: t.length,
  routes: uniq(/"(canonicalRouteName|routePath|rootView|entryPoint|route_name|tracePolicy)":"[^"]{0,90}"/g),
  call: uniq(/[A-Za-z]{0,24}(Rtc|RTC|Call)[A-Z][A-Za-z]{0,30}/g, 30),
  notFound: uniq(/[A-Za-z]{0,24}(NotFound|HttpError|ErrorPage|Unavailable)[A-Za-z]{0,20}/g),
  resources: res.length, wasm: res.filter(function (n) { return /wasm|rtc|call/i.test(n); }).slice(0, 6).map(function (n) { return n.slice(0, 110); }),
  rtcOk: typeof RTCPeerConnection, media: !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia) });
