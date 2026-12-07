// async
// Debug probe: how does Instagram's own code offer "Reply" on a message? Fetches the messages page as text
// (nothing is shown, no chat is opened), reads only the addresses of its code files, then reads those files.
var out = { names: [], strings: {}, src: {} };
var html = await (await fetch('/direct/inbox/', { credentials: 'include' })).text();
var set = {};
(html.match(/https:\\\/\\\/static\.cdninstagram\.com\\\/[^"]*?\.js[^"]*/g) || []).forEach(function (u) { set[u.replace(/\\\//g, '/').replace(/\\u0025/g, '%')] = 1; });
html = '';
var urls = Object.keys(set);
var names = {}, mods = {};
async function one(u) {
  try { var t = await (await fetch(u)).text();
    var re = /__d\("([A-Za-z0-9_.$-]+)",\[/g, m, starts = [];
    while ((m = re.exec(t))) { starts.push([m.index, m[1]]); if (/Repl(y|ies)/.test(m[1])) names[m[1]] = 1; }
    function owner(pos) { var lo = 0, hi = starts.length - 1, best = null; while (lo <= hi) { var mid = (lo + hi) >> 1; if (starts[mid][0] <= pos) { best = starts[mid]; lo = mid + 1; } else hi = mid - 1; } return best; }
    var sr = /\/\*BTDS\*\/"(Reply[^"]{0,40}|Replying to[^"]{0,40}|Swipe[^"]{0,40})"/g;
    while ((m = sr.exec(t))) { var o = owner(m.index); if (o) { (out.strings[m[1]] = out.strings[m[1]] || []); if (out.strings[m[1]].indexOf(o[1]) < 0 && out.strings[m[1]].length < 8) out.strings[m[1]].push(o[1]); } }
    var dre = /__d\("([A-Za-z0-9_.$-]+)",\[([^\]]{0,6000})\]/g;
    while ((m = dre.exec(t))) { if (/"IGDMessageReplyButtonOffMsys\.react"|"IGDMessageActionsOffMsys|"IGDMessageButton\.react"/.test(m[2]) || /^(IGDMessageButton\.react|IGDMessageActions[A-Za-z]*\.react|IGDMessageRowActions[A-Za-z]*\.react|IGDMessageListRow[A-Za-z]*\.react)$/.test(m[1])) { var st = m.index; var nx = t.indexOf('__d("', st + 10); mods[m[1]] = t.slice(st, Math.min(nx < 0 ? st + 5000 : nx, st + 5200)); } }
  } catch (e) {}
}
for (var i = 0; i < urls.length && i < 460; i += 12) { await Promise.all(urls.slice(i, i + 12).map(one)); }
out.urls = urls.length;
out.names = Object.keys(names).sort().slice(0, 120);
out.src = mods;
return JSON.stringify(out);
