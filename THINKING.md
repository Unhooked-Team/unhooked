# Unhooked at backup1 | 8 Dec 2026

**Keep the working call path. Start with screen changes and keyboard motion.** Both affect ordinary use, both have local test pages, and neither needs another Instagram request. The best small call optimisation is to stop checking incoming sound in Release. The badge ignores the result.

This is a research note against `cb00f74`. Phone observations come from the owner and [lab report](LAB-REPORT.md). No new calls, account access, builds or settings changes. Times below are estimates for the first useful test. Confidence refers to the verdict, not a measured success rate.

| Rank | Problem | What seems achievable | First check | Confidence |
|---|---|---|---|---|
| 1 | Screen changes | Fewer flashes and jumps on back. Some site loads will remain. | 50 min | High for diagnosis, medium for improvement |
| 2 | Keyboard | Smooth scrolling through dismissal. Exact finger tracking is uncertain. | 35 min | High for scrolling, medium for feel |
| 3 | Grey page | Separate several causes on the next incident. | 40 min to instrument | High for diagnosis, low for cause |
| 4 | Remote mute | Accurate only if the page receives an explicit signal. | 25 min plus a phone trial | High on limits, low on finding it |
| 5 | CallKit | One plausible audio ordering test. No guarantee of full system behaviour. | 45 to 60 min for an isolated audio test | Medium on feasibility, low on reliability |
| 6 | Closed app | No reliable ring with present access. Foreground Join alone would rank third if the desktop inbox shows it. | 10 min for Join | High on wake limits, low on Join visibility |

**Risk key.** Low means little added account exposure over the existing wrapper. Medium means extra automated observation or a second session. High means private protocols, automated requests or handing a session to a server. These are relative judgements. No safe request rate or ban probability is known. Instagram restricts unauthorised automated access and collection. A spare account, read-only access and running locally do not grant permission. The [live terms](https://help.instagram.com/581066165581870) were inaccessible during research. See [Meta's enforcement explanation](https://about.fb.com/news/2022/07/actions-against-scraping-for-hire/) and check the current terms before expanding automation.

All Instagram phone checks below are for the owner, using the spare account and consenting testers only. Use local fixtures first. Keep only timings, counts and flags. No chat contents, names, audio, packet bodies, account identifiers or session data.

## 1. Can we tell when the other person presses Mute?

**Keep the badge off when unknown.** The phone showed local mute and remote camera state. Neither proves the remote microphone state reaches this client.

The newest lab copy, `tests/probes/out/lab3-call-page.jsonl`, has 18 records. Its two sound summaries show 1 then 2 live audio tracks, at least one muted both times, no level, and stalled changing from false to true. I found no raw inbound sample in any of the 3 lab dumps. A newer phone dump may have it. [CallDesk](Unhooked/CallDesk.swift) saves the first inbound row of **any** kind, possibly video. One row cannot measure a change.

The counter starts at zero, missing fields count as zero, exceptions disappear and tracks are counted separately from stats. After 2 seconds even **no matching stats** can look like stalled audio. A spare track also spoils the combined muted flag. This explains how the reading could be wrong. It does not establish which failure occurred.

| Source | What to look for | Decision |
|---|---|---|
| Page elements | Open the people panel manually. Check the remote row, live announcements, tooltip, SVG title, icon or class changes and open shadow roots. Existing scans miss some transient changes. | Best lead. Require a remote-specific change that reverses. Ignore hidden templates, local controls and shared wrappers. Low added risk for manual inspection. |
| Page state | A participant flag may drive the panel or arrive through ordinary site signalling, including a WebSocket. The server might never send it. | Prefer the rendered result. Private state and minified internals change often. Reverse engineering raises terms risk. |
| WebRTC data channel | Check whether any channel exists and whether events coincide with toggles. Calls can signal entirely outside WebRTC. | Timing cannot identify mute. Avoid decoding private traffic or modifying messages. Medium to high risk for deeper inspection. |
| RTP and tracks | Negotiated extensions may expose recent source levels or voice activity. Receiver mute means media unavailable. The sender can send silence while disabled. | No standard remote button bit. Silence suppression, packet loss, quiet rooms and a mixer can all fool this test. Low risk for local counters. |
| Audio levels | Receiver stats, source levels or a local meter can show speech. | Speech can rule out silence at that instant. Zero cannot prove intent. Skip extra audio processing and battery use. |

**Phone proof.** During one agreed test, keep the panel open. Alternate speech, 10 seconds quiet while unmuted, 10 seconds muted, then speech. Repeat 3 times and mute locally once. Require 3 matching on/off pairs and zero false positives. Repeat with the panel closed before relying on it. If the panel alone exposes the flag, leave it there.

For diagnostics only, match the playing audio track to its receiver. Sample each receiver separately once a second during speech. Record report errors, row count, kind, field presence and changes in packets, bytes, samples and energy. Keep missing distinct from zero. Check for a different frame or connection if nothing matches. Stop if no explicit state appears. The current 500 ms timer still runs in Release, up to 120 checks per minute per call window. Gate the sound probe itself behind Debug and measure CPU before claiming savings. Keep the connection tracking needed for camera switching.

[WebRTC stats](https://www.w3.org/TR/webrtc-stats/) · [Receivers and channels](https://www.w3.org/TR/webrtc/) · [RTP audio levels](https://www.rfc-editor.org/rfc/rfc6464.html) · [Disabled tracks](https://developer.mozilla.org/en-US/docs/Web/API/MediaStreamTrack/enabled)

## 2. Can CallKit share the sound?

**Worth one isolated timing test.** Last time the page already showed End when CallKit took over. Both directions died. The app never configured the audio session. That leaves a plausible ordering problem, but no evidence yet that changing the order fixes WebKit.

| Symptom | Separate explanation or test |
|---|---|
| Missing Phone history | `includesCallsInRecents = false` excluded it. True permits history after ending and exposes call details in Recents. Test with a generic disposable handle. Guard against accidental redial. |
| Media widget after locking | Check the same call ID remains active in CXCallObserver, connected and unended through lock and unlock. Check system mute and End. iOS chooses the presentation. Recents and video support do not force a full-screen view. |
| Both directions silent | CallKit activates the session. WebKit controls web capture and playback. There is no documented WKWebView equivalent of handing CallKit activation directly to a native WebRTC audio engine. |
| Background voice works today | Keep the proven audio mode. The old build also needed voip for CallKit acceptance. Neither mode supplies incoming invitations. |

**Cheapest phone proof.** Use a separate Debug harness with a local WebRTC loopback, headphones, microphone and a quiet test tone. Verify capture and audible playback without CallKit first. Compare late activation with this sequence on the same phone.

1. Prepare the page without starting media. On the user's call request submit CXStartCallAction first. In the provider action configure playAndRecord and voiceChat. Leave activation to CallKit. Start signalling and fulfil the accepted start promptly. Avoid waiting for audio to fulfil it.
2. On provider didActivate allow web capture and playback. Record permission or playback rejection separately. A delayed web action may lose its user gesture. Report connecting when dialling and connected at actual pickup. An End button can appear while ringing.
3. Timestamp activation, deactivation, interruption, route, category, mode, WebKit microphone state and player progress. Check both directions before lock, after 30 seconds locked and after unlock. End cleanly and verify the mic indicator clears.

If activation never arrives, diagnose the provider first. If it arrives and media dies, stop before trying repeated forced activation or mute toggles. If it works, the next hurdle is whether Instagram can delay media until activation without breaking its popup. Verify with a partner, then speaker, Bluetooth, interruption and remote end. Loopback cannot prove those. Keep CallKit optional until repeated passes. Native media would give more control but needs supported Instagram signalling and media access. I found no public integration for that. **Low Instagram risk** for the local test. No account is needed.

[Apple call sequence](https://developer.apple.com/documentation/callkit/making-and-receiving-voip-calls) · [Activation](https://developer.apple.com/documentation/callkit/cxproviderdelegate/provider%28_%3Adidactivate%3A%29) · [Voice chat](https://developer.apple.com/documentation/avfaudio/avaudiosession/mode-swift.struct/voicechat) · [Recents](https://developer.apple.com/documentation/callkit/cxproviderconfiguration/includescallsinrecents) · [WebKit capture controls](https://developer.apple.com/documentation/webkit/wkwebview/microphonecapturestate)

## 3. Ringing while closed and joining later

**A ring needs a fresh invitation, a way to wake this app and a working answer path.** CallKit only solves part of that. A locked phone with an ongoing call differs from an idle suspended app. A terminated app has no page running. After deliberate force-quit, never promise automatic relaunch.

| Possible source or delivery path | Practical limit | Battery on phone | Account risk |
|---|---|---|---|
| Mobile inbox, header, call link or banner | No observed live indicator. A missed-call row can be stale. | Tiny | Low |
| Existing desktop page | Foreground ring already detected. Observe Join appearing and disappearing on the loaded page. | Medium while loaded | Low added, medium overall |
| Desktop page opened on demand | Check one user-selected target. Slower, less idle work. Opening a thread may mark it read. | Low per check | Medium |
| Repeated page loads or polling every thread | Stale between checks, stops on suspension. Avoid. | High | High |
| Site's existing live connection, page events or service worker | Can update an active page. A socket or worker cannot keep the wrapper awake indefinitely. | Low to medium | Low for visible UI, higher for private traffic |
| Instagram Web Push | Requires site support for call events and a subscribed Home Screen web app. Its notifications belong to that app. | Low | Low |
| Official Instagram notifications, badges, call history | Useful directly to the user. No general iOS feed for another app to read them. | Low | Low |
| Public Meta API or webhook | No documented personal incoming-call or live roster event found. Message events alone are insufficient. | Low | Low within approved scope |
| Private endpoints, copied login or independent socket | Unstable, possible challenges or restrictions. Still needs a wake path. | Medium to high | High |
| Always-on server or another device watching the account | Could relay an event but adds credential exposure, delays and ongoing cost. Avoid. | Low on phone, high elsewhere | High |
| Authorised invitation server plus PushKit and CallKit | Proper incoming VoIP path. Requires a real provider event, timely reporting and a usable answer flow. No such source here. | Low idle | Low if authorised |
| Ordinary APNs alert, silent push or background refresh | Needs a sender or scheduled work. Alerts can invite a tap. Silent delivery and refresh are opportunistic. | Low to medium | Depends on source |
| Local notification, Live Activity, widget, shortcut or shared link | Can display known state or open the app on demand. Cannot discover a new call alone. | Low | Low |
| Silent audio or fake background call | Unreliable keepalive and app review risk. Reject. | High | No added Instagram access by itself |

**Phone proof.** Have two testers keep an agreed group call running. Compare the already loaded desktop inbox before, during and after, without opening chats. Check again on foreground return. If a row has a fresh, unambiguous Join action, recheck it on tap and expire it on disappearance, disconnect or backgrounding. Otherwise omit the badge. [The existing dial path](Unhooked/CallDesk.swift) prefers Join but falls back to starting a call. A dedicated Join must **never dial**. A mock push can prove wake and UI only. Skip that work until a legitimate event source exists.

[Apple background lifecycle](https://developer.apple.com/documentation/uikit/about-the-background-execution-sequence) · [PushKit](https://developer.apple.com/documentation/pushkit/responding-to-voip-notifications-from-pushkit) · [Silent pushes](https://developer.apple.com/documentation/usernotifications/pushing-background-updates-to-your-app) · [Web Push](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/) · [Meta webhooks](https://developers.facebook.com/docs/graph-api/webhooks/getting-started/webhooks-for-instagram)

## 4. What turned grey?

**Catch the next failure before reloading.** Twice the native bar survived and reload helped. No web process termination was logged. That lowers the odds of process death but says little about a hung script or missing paint. [The watchdog](Unhooked/WebModel.swift) checks every 15 seconds while active, waits 4 seconds for a reply and skips loading pages. A stuck load can therefore escape every check.

| Suspect, in investigation order | Evidence that would separate it |
|---|---|
| Site route failed, data never arrived or a rule hid the root | Log route category and age, navigation start, commit, finish or failure, loading duration, error code, root size, visible children, hidden ancestors and rule counts. A responsive empty root points here. |
| Old snapshot, keyboard cover or wrong dimensions | Record web and container bounds, offsets, insets, keyboard height, top native layer, opacity, cover age and swipe phase. Compare with visual viewport and 5 page hit tests. |
| Busy page or app | Compare native timer drift with script round-trip time and last animation frame while visible. A late native timer weakens the case against JavaScript. Count script errors and rejected promises. |
| Rendering or resume failure | If geometry, hit tests and frames look healthy, compare a one-off web snapshot with what the owner sees. Reduce it to colour variation in memory. A disagreement suggests a display issue. A flat image alone proves little. |

**Phone proof.** Keep a 30-second rolling Debug history, including scene changes, memory warnings and process termination. Add a manual report from the native bar that works during loading, records native state first and allows only one pending page query. Try the local blank, stalled and graphic-only cases in `testPageWatchdog`. Add a deliberately covered healthy page as a control. At the real incident, mark it, wait 5 seconds if safe, then reload manually. Avoid automatic reloads that lose drafts, interrupt calls or loop. Low account risk. Continuous screenshots and repeated full-page scans would cost memory and privacy.

[Navigation callbacks](https://developer.apple.com/documentation/webkit/wknavigationdelegate) · [Web snapshots](https://developer.apple.com/documentation/webkit/wksnapshotconfiguration)

## 5. Scroll or close the keyboard?

**Keep Scroll while closing on for now.** The page must reserve control early if it wants to block scrolling. It can decide to dismiss later while allowing scrolling throughout. Today both modes require more than 28 CSS pixels down and vertical movement over 1.5 times sideways movement. From above, the finger must reach within 14 pixels of the input strip.

| Approach | Gain | Cost |
|---|---|---|
| On, passive moves | List moves immediately. Preserve the current distance from the end through resize. | A close can also move the conversation. |
| Off, 64-pixel band | A downward first move near the strip holds the list when cancellable. Closing restores the starting distance. | Short scrolls replay on release. Starting higher can scroll then snap back. |
| Native simultaneous pan | Observe direction and speed without cancelling touches. Can request one dismissal when crossing the strip. | Cannot undo a div scroll cleanly. Risks duplicate blur, edge back, text selection and swipe reply conflicts. Try only if page events go missing. |
| Finger-following dismissal | UIKit can reverse the drag before release when the right scroll view owns it. | The outer view and discovered inner scroll views already get interactive mode. The div has no stable public UIKit handle. Early blur ends the chance to reverse. |

Keep the existing single resize and snapshot glide. Earlier frame-by-frame web layout stuttered. A later local trial could suppress scripted blur for one gesture and see whether UIKit actually tracks and reverses the keyboard. Give up if the list alone moves. Avoid depending further on WebKit's private view hierarchy. **Low account risk** for all local gesture work. Phone test below.

[Page gesture](Unhooked/GuardScript.swift) · [Current UIKit setup](Unhooked/Keyboard.swift) · [Interactive dismissal](https://developer.apple.com/documentation/uikit/uiscrollview/keyboarddismissmode-swift.enum/interactive) · [Browser gesture ownership](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/touch-action)

## 6. Why do parts of a screen jump?

**Measure the first wrong frame.** A new document, a late layout change and uncovering too early need different fixes. The app already keeps one live view for back, tries the site's own tab links and uses history when a link is missing.

| What the recording shows | Best first response | Cost or limit |
|---|---|---|
| Fresh document on a tab tap | Count link, synthetic history and full-load paths. Match document starts to taps. Prefer one site action and stop duplicate fallbacks. | Synthetic history can change the address without restoring site state. Keep a real load for failed routes. |
| Old page briefly visible on back | Check destination and stable visible content before lifting the existing picture. Reject late replies from older transitions. | Waiting too long makes the picture feel frozen. Keep a hard timeout. |
| Header, content or bar jumps | Compare bar and safe-area changes with the first layout and rule pass. Reserve known space once and apply fixed hiding styles before first paint. | Broad early hiding can itself create a blank page. Avoid freezing the whole site. |
| Media or rows shift later | Reserve known media dimensions where safe. Batch rule updates, read geometry before writing styles and avoid rescanning unchanged branches. | Virtual lists reuse nodes. Verify rules still apply after recycling. |
| Slow network or return from background | Keep native controls responsive. Use a neutral placeholder only for a real wait. Drop stale pictures on account change or memory pressure. | Extra live tabs and speculative loads cost memory, battery and account requests. Skip them. |

[GuardScript](Unhooked/GuardScript.swift) samples 3 points. Once half the sampled elements disappear, or after 600 ms, it waits 34 ms and sends settled. An empty sample passes immediately. [SwipeBack](Unhooked/SwipeBack.swift) has a 900 ms safety limit and a 120 ms fade. A timer can fire while a skeleton is still visible. Two [animation frames](https://developer.mozilla.org/en-US/docs/Web/API/Window/requestAnimationFrame) are a useful check, never proof that pixels reached the display. Local timing and layout changes carry low added account risk.

## First two sessions

| Session | Scope and phone check | Keep only if |
|---|---|---|
| 1. Back transition, 50 min | 10 min baseline, 25 min Debug trial, 15 min replay. Use local dm.html with delayed content. Compare today's reveal with matching the current transition and destination, then requiring a visible destination anchor with stable bounds for 2 frames. Keep the 900 ms escape. Record 10 completed backs per version and 5 cancellations on the same phone. | Fewer wrong or blank frames, no wrong destinations, all 5 cancellations intact and median time to usable content increases by at most 50 ms. If baseline is clean, keep only the timing evidence and repeat on non-chat screens. |
| 2. Keyboard, 35 min | 5 min setup, 20 min recording, 10 min review. Use the same local reverse-order list and existing Lab modes. In each mode repeat 5 times each a short near scroll, fast strip close, slow high close, downward drag that reverses before the threshold, and sideways reply. Reopen after each close. | Of 25 gestures per mode, require 10 intended closes, zero unintended closes, no visible reversal after release and no lost replies. Compare the same row after reopening at equal viewport height. Prefer On if tied. If both fail, isolate the first bad gesture before adding a recogniser. |

Use the [fixture tests](tests/ui/Tests/GestureTests.swift) for repeatability and the phone for feel. Count frames in recordings and use device timestamps for latency. The thresholds above are proposed acceptance criteria. No test results are implied.
