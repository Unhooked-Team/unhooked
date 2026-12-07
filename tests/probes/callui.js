// async
// Debug probe: look for the code of Instagram's call window (its buttons and their labels). Loads and reads code only.
var out = { hit: {}, miss: 0 };
var loader = window.require('Bootloader');
var guess = ['ZenonRenderedView', 'ZenonApp', 'ZenonAppProvider', 'IGWebPreCallContext', 'ZenonEndCallReason',
  'RTWebCallRoot.react', 'RTWebCall.react', 'RTWebCallView.react', 'RTWebCallWindow.react', 'RTWebCallContainer.react', 'RTWebLobby.react', 'RTWebCallLobby.react', 'RTWebPreCallLobby.react', 'RTWebCallControls.react', 'RTWebCallControlBar.react', 'RTWebMuteButton.react', 'RTWebEndCallButton.react', 'RTWebApp.react', 'RTWebRoot.react', 'RTWebCallApp.react', 'RTWebCallPage.react', 'RTWebCallScreen.react', 'RTWebLobbyView.react', 'RTWebCallLayout.react',
  'IGWebCallRoot.react', 'IGWebCallApp.react', 'IGWebCall.react', 'IGWebCallWindow.react', 'IGWebCallWindowRoot.react', 'IGWebCallLobby.react', 'IGWebCallPage.react', 'IGWebCallContainer.react', 'IGWebCallView.react', 'IGWebCallRoute.react', 'IGWebCallProvider.react', 'IGWebRTCCall.react',
  'PolarisCallRoot.react', 'PolarisCallPage.react', 'PolarisCallRoute.react', 'PolarisCall.react', 'PolarisCallContainer.react', 'PolarisCallRoot.entrypoint', 'PolarisCallRoute.entrypoint', 'PolarisCallPage.entrypoint', 'PolarisCallPageRoot.react', 'PolarisCallApp.react', 'PolarisCallWindow.react', 'PolarisCallWindowRoot.react', 'PolarisRTCCall.react', 'PolarisVideoCall.react', 'PolarisCallRootQuery.graphql',
  'ZenonCallRoot.react', 'ZenonCallView.react', 'ZenonCallControls.react', 'ZenonLobby.react', 'ZenonCallApp.react', 'ZenonCallUI.react'];
function src(v, n) { return typeof v === 'function' ? v.toString().slice(0, n || 1500) : (v && typeof v === 'object' ? JSON.stringify(v, function (k, x) { return typeof x === 'function' ? 'fn ' + x.toString().slice(0, 700) : x; }).slice(0, 2500) : String(v).slice(0, 300)); }
function dump(m) {
  if (typeof m === 'function') { var o = { self: src(m, 2500) }; if (m.prototype) Object.getOwnPropertyNames(m.prototype).slice(0, 14).forEach(function (k) { if (k !== 'constructor') { try { o['#' + k] = src(m.prototype[k], 900); } catch (e) {} } }); return o; }
  if (m && typeof m === 'object') { var o2 = {}; Object.keys(m).slice(0, 30).forEach(function (k) { try { o2[k] = src(m[k], 1200); } catch (e) { o2[k] = 'err'; } }); return o2; }
  return String(m);
}
await Promise.all(guess.map(function (n) { return new Promise(function (res) { var done = false; function fin(v) { if (!done) { done = true; if (v === null) out.miss++; else out.hit[n] = v; res(); } } try { loader.loadModules([n], function (m) { try { fin(dump(m)); } catch (e) { fin('dump error ' + e); } }, 'unhookedProbe'); } catch (e) { fin(null); } setTimeout(function () { fin(null); }, 10000); }); }));
return JSON.stringify(out);
