// async
// Debug probe: taps the gear in the bottom bar. The screenshot taken afterwards should show Settings.
var g = document.querySelector("a[href='/reels/']");
if (g) { g.click(); }
await new Promise(function (r) { setTimeout(r, 500); });
return JSON.stringify({ gear: !!g, pathAfter: location.pathname });
