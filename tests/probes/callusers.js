// async
// Debug probe: which of Instagram's message-page code starts an outgoing call? Fetches the page as text (nothing is shown,
// no chat is opened) and reads only the addresses of its code files, then reads those code files.
var out = { users: {}, src: {} };
var html = await (await fetch('/direct/inbox/', { credentials: 'include' })).text();
var set = {};
(html.match(/https:\\?\/\\?\/static\.cdninstagram\.com[^"'\\ ]*?\.js[^"'\\ ]*/g) || []).forEach(function (u) { set[u.replace(/\\\//g, '/')] = 1; });
(html.match(/https:\\\/\\\/static\.cdninstagram\.com\\\/[^"]*?\.js[^"]*/g) || []).forEach(function (u) { set[u.replace(/\\\//g, '/').replace(/\\u0025/g, '%')] = 1; });
html = '';
var urls = Object.keys(set);
out.urls = urls.length;
var targets = ['ZenonCallWindowController', 'RTWebCallWindowOpener', 'IGCallUriBuilder', 'XFBInstagramEnterCallMutation'];
var mods = {}, ok = 0, bad = 0;
async function one(u) {
  try { var t = await (await fetch(u)).text(); ok++;
    var re = /__d\("([A-Za-z0-9_.$-]+)",\[([^\]]{0,4000})\]/g, m;
    while ((m = re.exec(t))) {
      var hit = targets.filter(function (d) { return m[2].indexOf('"' + d + '"') >= 0; });
      if (hit.length || /StartCall|CallButton|OutgoingCall|CallStarter|useIGD[A-Za-z]*Call|IGD[A-Za-z]*Call|Polaris[A-Za-z]*Call|PreCallHooks|IncomingCall|IncomingRing/.test(m[1])) { mods[m[1]] = { hit: hit, deps: m[2].length, src: t.slice(m.index, m.index + 9000) }; }
    }
  } catch (e) { bad++; }
}
for (var i = 0; i < urls.length && i < 400; i += 12) { await Promise.all(urls.slice(i, i + 12).map(one)); }
out.ok = ok; out.bad = bad; out.names = Object.keys(mods).sort();
out.names.forEach(function (n) { if (mods[n].hit.length) { out.users[n] = mods[n].hit; out.src[n] = mods[n].src; } });
var want = ['PolarisIncomingCall.react', 'PolarisIncomingCallBlinkingTitle.react', 'IGDInboxHeaderVideoCallButton.react', 'IGWebPreCallHooks', 'PolarisIncomingCallDialog.react', 'IGDCallButtonAndJoinButtonWithBlockCheck.react'];
out.other = {}; want.forEach(function (n) { if (mods[n]) out.other[n] = mods[n].src; });
return JSON.stringify(out);
