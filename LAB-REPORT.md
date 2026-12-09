# Unhooked lab report

## 9 Dec | Performance and gestures

| Experiment | Files | Test and result | Keep |
|---|---|---|---|
| Live messages 594d4d5 | GuardScript, SwipeBack, RuleStore, MoreSettings, WebCoordinator, GestureTests, dm.html | Partly. Live dismissal and Lab switch passed on simulator. The editor and Send moved together, viewport stayed 812 pt and offset held at 350 pt on reopen. | Debug only. Enable Scroll while closing keyboard and Live messages. Verify timing on a phone. |
| Page work d36c83c | GuardScript, guard-test.js, GestureTests, scan-audit.html | Partly. In 3 seconds inbox searches on unrelated changes fell from 62 to 5. Quick navigation button and heading scans each fell from 35 to 4. Local page logged both hiding checks passing but Xcode lost the run. | Keep narrower observers and skip stale work. CPU savings unmeasured. |
| Call polling 4fbba0f | CallDesk | Yes locally. Mock audio and video passed. Script checks found zero Release stats timers and no overlapping device queries. | Keep backoff. Real audio routes unverified. |
| Back gesture 97a71d6 | ContentView, SwipeBack, GuardScript, guard-test.js | Yes on the local fixture. testFixtureSwipeBackApp passed once in 23.387 s (XhVIK3). Short drag cancelled. Full swipe drew the inbox 220 ms before the picture started fading. | Trial only. Eight history slots, fewer forward checks, skip busy rows. |
| Page watchdog f2ab09c | WebModel, WebCoordinator | Yes on the local fixture. testPageWatchdog passed once in 47.988 s (9EQVPL). Accepted the visible graphic, reported a 4 s timeout, then a late answer and an empty page. | One probe per load at a time, loading duration and cover state. No automatic reload. |

The earlier yYTCoC Xcode report recorded test termination and a killed runner. Its event log was empty. The runner prints “list moves” by counting lines containing “page: list”, including the initial draw. It is not a swipe assertion. No code change was needed.

## Live messages and performance audit

**Keeping the list full height works on a local page.** It is worth testing with the real keyboard. The app still uses the original snapshot path. No product code or settings changed.

| Experiment | Files changed | How tested | Worked? | Keep |
|---|---|---|---|---|
| Live rows (`b7681b7`) | `tests/ui/pages/live-list.html`, `tests/ui/Tests/GestureTests.swift` | Kept 40 rows in a full-height reverse list. Clipped it under a fixed header, shifted it up by 328 CSS pixels and slid it back with a simulated keyboard. | Partly. The oldest row initially stopped 328 pixels above the visible area. Adding 328 pixels of space at the old end restored it to 0. Mid-list, a row moved exactly 328 pixels and the distance from the end stayed 240. | Test this with a real focused editor in a local Debug fixture before trying Instagram. |
| Page scans (`6a7d1b4`) | `tests/ui/pages/scan-audit.html`, `tests/ui/Tests/GestureTests.swift` | Counted document queries on 250 synthetic articles with the native bar on. Three windows of about 3 seconds each. | Yes for counts. No CPU, memory, power or dropped-frame measurement. | Cancel outdated banner checks first. Repeat these counts and check for banner flashes before shipping. |

### Why the live approach needs more testing

[SwipeBack.swift](Unhooked/SwipeBack.swift) currently shortens the web view once and animates a snapshot while WebKit lays out the new height. Rows can remain in the document outside the shortened scroll area. Keeping a node alive does not guarantee its pixels are ready. The saved picture can also stop matching after scrolling or a composer height change.

The fixture keeps the viewport and list height constant. It changes the visible opening and moves the actual rows. It uses no copied text or snapshots. The header stays fixed. The [reverse list](https://developer.mozilla.org/en-US/docs/Web/API/Element/scrollTop) needs extra scroll room at the top. Near the oldest row the offset must clamp when that room disappears.

Next, keep the full web view behind the real keyboard on the fixture only. Measure the overlap, animate the list and input together, and check first and last rows, a growing draft, incoming rows, selection, rotation and interrupted dismissal. Record frames on a phone. Instagram can replace rows or containers while scrolling. Fall back if the live list cannot be identified safely.

### What repeated in WebKit

| Work counted | Idle | One unrelated change every 50 ms | 4 quick route changes |
|---|---:|---:|---:|
| Inbox link searches | 5 | 62 | 6 |
| All-button queries | 5 | 5 | 35 |
| Heading searches using XPath | 5 | 5 | 35 |

The fixture has no site bar. Each change can trigger another search for it. The route trial changes history without loading pages. The 35 button scans visited up to 8,750 button entries. These counts show repeated work. They do not prove the cause of a visible hitch.

| Priority | Code finding | Smallest useful change to test |
|---|---|---|
| 1 | [GuardScript](Unhooked/GuardScript.swift) schedules 8 banner checks over 2.6 seconds on each move alongside the 600 ms tick. Older checks survive later moves. | Cancel the old batch on navigation. Keep the early check and verify late banners still disappear. |
| 2 | When the site bar is absent, the observer searches the document on unrelated updates. The route also starts up to 22 bar checks 45 ms apart. | Look in added branches for a bar link, keep the periodic fallback and verify rapid back, unread updates and the first visible frame. |
| 3 | While typing, a second observer watches the entire body. It can schedule signature reads every 50 ms. Offset correction checks run for up to 240 ms on resize. | Observe the list and composer directly, with a replacement check. Count actual corrections before shortening that window. |
| 4 | [CallDesk](Unhooked/CallDesk.swift) still schedules the unused sound probe twice per second in Release. Output discovery can repeat while either route is missing. | Limit diagnostic stats and device dumps to Debug. Allow one discovery at a time and retry on route change. Preserve camera tracking. No call was placed. |
| 5 | Back history retains up to 8 pictures. A keyboard picture can be reused for up to 600 seconds. Ordinary scrolling does not request a picture on every touch. | Measure retained memory after navigation and on backgrounding before changing cache size. The reuse age check alone does not release memory. |

Both iPhone 17 Simulator tests passed. I inspected all 4 [local captures](tests/ui/out/run.oWL1n7/results/). All 109 script checks passed. Repeat with `sh tests/ui/run.sh testLiveListGeometry testPageScanAudit` and `node tests/guard-test.js`. No live account or real keyboard was used in these trials.

## Inbox and keyboard trials after backup1

**Keep the inbox change in Debug for a phone trial. Leave Scroll while closing keyboard on.** All checks used local pages. No Instagram access, calls or saved settings changes.

| Experiment | Files changed | How tested | Worked? | Keep |
|---|---|---|---|---|
| Inbox reveal (`d8ce82e`) | `GuardScript.swift`, `RuleStore.swift`, `SwipeBack.swift`, `guard-test.js`, `GestureTests.swift`, `dm.html` | On iPhone 17 Simulator, remove the chat and wait 340 ms before drawing the inbox. Compare 10 returns and 5 short cancellations per build. Also try both engines on the usual page. | Yes on the fixture. Early fades fell from 10/10 to 0/10. The app gesture cancelled 5/5 in both builds. | On an inbox return in Debug, wait for a visible element whose bounds match across 2 frames. Stop waiting at 600 ms, with the native 900 ms fallback. |
| Keyboard comparison (`d87a871`) | `tests/guard-test.js`, `tests/ui/Tests/GestureTests.swift`, `tests/ui/pages/dm.html` | Per mode, 5 short scrolls, 5 sideways replies, 5 fast closes and 5 slow closes on the simulator. Five reversals before the strip per mode in the script harness. | Partly. Both had 10/10 intended closes, zero unintended closes and 5/5 replies. Only On kept the position reached during the long drag. | Keep On as default and retain both choices. No keyboard behaviour changed. |

### Reading the timing

The median fade began 290 ms before the list draw event in the baseline and 30 ms after it in the trial. Median time from back to list draw was 355 ms and 340 ms respectively. The 120 ms fade itself did not change. The picture lets taps through, but another back gesture waits for the fade to start. A stable placeholder could still fool the check. The system swipe completed its short drag at 18% on this run.

The [baseline](tests/ui/out/run.XxUrSJ/results/) and [trial](tests/ui/out/run.8rtFOb/results/) logs are local and ignored by Git. The screenshot bursts showed the inbox in both builds. They missed the early interval. Event order measures when the page inserted rows and when the fade started. It cannot count blank display frames or prove time to the first successful tap. Check those on the phone before enabling this in Release.

### Keyboard results

In the separate position check, On moved from 118 to 309 points from the end and stayed at 309 after closing and reopening. Off moved from 128 to 319 before blur, then returned to 131 and reopened at 131. The held screenshots show the short drag moving the list immediately only with On. Check a reversal with a real finger on the phone. The script harness checks blur and cancellation only.

All 109 script checks and 7 simulator tests passed. I inspected 38 screenshots including the baseline. To repeat, run `node tests/guard-test.js` and `sh tests/ui/run.sh testDelayedInboxBack testFixtureSwipeBackApp testFixtureSwipeBackSystem testKeyboardGesturesScrolling testKeyboardGesturesHolding testChatScrollThroughKeyboardDismissal testChatKeyboardDismissalWithoutScrolling`.

## Camera switch and the other side's mute (from Claude, after W's phone call on 8 Dec)

W's phone call showed both did not work: no muted badge, and "Camera switch unavailable". His call dump explains why: Instagram's call page has no switch-camera button and its settings panel has no camera choice, and it shows no muted label for the other person (only for your own tile).

| Change | How it works now | Phone check |
| --- | --- | --- |
| Camera switch | A script that runs before Instagram's code keeps a list of the page's connections and camera streams (`earlyScript`). Switching opens the other camera and hands it to the connection with `replaceTrack`, then puts it in the preview. The page's old track passes "enabled" and "stop" on to the new one, so Instagram's own camera off and hang up keep working. | Turn on video, tap Switch camera, ask the partner what they see. Then turn the camera off and on, and hang up: the green camera dot must go out. |
| Other side muted | The sound that arrives is watched: a receiving track the browser marks muted, or no sound packets for 1.5 seconds. Shows the same badge. | Partner mutes for 10 s, unmutes. Also stay silent unmuted for 10 s: no badge should show then. |
| Dump (debug) | `call-page.jsonl` now also lists every visible label on the page, and a "heard" line whenever the incoming sound changes (tracks, muted, stalled, level). | Nothing to do: Claude reads it from the phone afterwards. |

Simulator: testCallOut, testVideoCallInApp, testVideoWithoutSwitch, testCallFallback pass; page script tests pass; Debug device build succeeds. The simulator has no camera and no real connection, so neither change could be tried there.

Second phone call (8 Dec, 12:17): the switch worked (5 switches in the log). Two problems, fixed in the next commit:
- Camera on from an audio call no longer worked, and off then on broke. Likely cause: the first version wrapped `getUserMedia` and the connection constructor in a plain function. Now the connection is a real subclass, `getUserMedia` is not touched, the old track is no longer reported as ended (its `readyState` follows the new one), and whatever the page hands to a connection later is swapped for the newest camera track (`replaceTrack` and `addTrack` patched). Page errors now go into the dump.
- The badge showed all call long: Instagram keeps a spare incoming audio track that is muted the whole time. That rule is gone; only "no sound packets for 2 s, with 2 people in the call" is left. His dump also showed the other person's tile label, "GA's video, camera off", so the label for a muted microphone probably follows the same pattern; the dump now also lists hidden labels to find it.


## Phone follow-up

**Try the camera button first, then double-tap the self view.** The previous build needed a dedicated switch on the site. The phone trial showed that button was missing.

| Change | Files | Local check | Result | Phone check |
| --- | --- | --- | --- | --- |
| Final duration (a8085e8) | `WebModel.swift`, `CallDesk.swift`, `GestureTests.swift` | End after pickup. Have the fixture end while minimised. | Partly | Compare the last timer with the 4-second “Call ended” message. Ringing time should be excluded. No duration without a known start. |
| Remote mute (6bee9a7) | `CallDesk.swift`, `ContentView.swift`, `desk.html`, `GestureTests.swift` | Toggle the participant label, then mute locally. | Partly | Have the partner mute and unmute on audio and video. Look for their name and red mic above the controls. Your own mute must only change your button. |
| Camera (6108818) | `CallDesk.swift`, `ContentView.swift`, `desk.html`, `GestureTests.swift` | Direct switch, hidden selector, double-tap and drag. | Partly | Tap Switch camera. Have the partner confirm they see the rear view. Double-tap the tile to return to the front. Check the tile stays put and the microphone keeps working. |

- Keep the remote badge clear of the self view. It depends on a participant mute label or an icon in the remote tile. Silence alone says nothing about mute.
- Prefer the site's own switch. Otherwise try a front/back camera choice behind the scenes, then a facing request on the current track if no choice is found. No new camera stream or visible settings panel. A site with different controls may show “Camera switch unavailable”.
- The local camera fixture changes the reported side of a synthetic track. The actual outgoing camera and Instagram's live mute labels still need a phone check.

[Simulator screenshots](screenshots/calls-followup.jpg) · [Full captures](tests/ui/out/run.JY82cj/results/)

On iPhone 17 Simulator, testCallOut and testVideoCallInApp passed. testVideoWithoutSwitch passed after moving the mock camera into the popup so the call script could read its direction. The test confirmed rear, then front, with no tile movement. Local hang-up showed 0:10. Remote hang-up while minimised showed 0:15. Both simulator builds and 95 script checks passed. No live calls.

## Earlier call build

**Try a one-to-one audio call, then turn on video.** Only local stand-ins were used to make calls. No live call, camera, microphone or hardware route was tested.

### Phone check for W

Use the spare account and a willing test partner. Enable Calls in the Lab. Keep the partner's sound low at first.

| Step | What to try | What should happen |
| --- | --- | --- |
| 1 | Start audio. Leave it ringing for 10 seconds, then have the other side answer. | Check the name, picture and ringing text. The timer starts at pickup. No desktop flash. |
| 2 | Mute, speak, unmute and speak again. Switch speaker off and on with Bluetooth disconnected. | Ask what the other side heard. Check sound actually moves between ear and loudspeaker. A changed icon alone proves nothing. |
| 3 | Turn on video. Have the other side do the same. Tap Fit, then Fill. | The other person fills the screen. Fit shows the full frame. Your small picture stays separate. The timer continues. |
| 4 | Drag yourself to all 4 corners. Tap the tile. Try Switch camera if present. | The tile follows, snaps clear of the buttons and cycles on tap. Check a printed word looks reversed only on the front preview. No settings panel. |
| 5 | Turn your camera off and on. Have the other side turn theirs off for 10 seconds, then back on. | Your tile disappears and returns. Their portrait or initial replaces missing video. Audio and time continue. |
| 6 | Mute, minimise, scroll the feed for 15 seconds and tap the green bar. | Check the name, clock and mute icon. Verify sound continues, video moves on return and mute and tile corner survive. |
| 7 | End locally. Start a fresh video call and have the partner hang up while minimised. | The screen or bar disappears both times. Check camera and mic indicators go out. |
| 8x | With incoming calls enabled, decline once, then join an incoming video call. Try cancelling an outgoing call before pickup. | Each action happens once. No surprise redial or leftover bar. |

If the site appears, note the step, delay, call type and which controls were visible. Close the window if needed. Keep names, chats and account details out of the notes.

### Decisions and evidence

I used the [illustrated call controls](https://www.lapaweb.com/instagram/come-fare-videochiamate-su-instagram.htm) and [multitasking example](https://9to5google.com/2018/06/26/instagram-video-chat-new-explore-page-camera-effects/) as references. They show different versions. I followed the requested 4 buttons and chose a bar to keep the page usable. I did not compare against a current signed-in app.

| Experiment | Files changed | Test | Worked? | Keep |
| --- | --- | --- | --- | --- |
| Local runs (d493dc3, 8d09954) | `tests/ui/run.sh` | Selected iPhone 17 tests together | Yes | Keep separate output folders, local builds and the test exit code. |
| Call phases (11c9e09) | `tests/ui/pages/desk.html` | Ring for 3 seconds, connect for 3, then tick | Yes | Use simulated outputs and local moving feeds. |
| Native start and incoming (9ae6cf5) | `CallPresentation.swift`, `CallDesk.swift`, `ContentView.swift` | Incoming, outgoing and pickup | Partly | Use a portrait or initial. Follow the site clock, otherwise start on remote media with no waiting text. With no signal, keep the status instead of guessing. |
| Local home (9f33865) | `WebCoordinator.swift` | Decline, inspect the page and log | Yes | Skip the logged-out redirect for Debug fixtures. The first run reached a cookie prompt. No interaction with it. |
| Full screen (c93b129) | `CallDesk.swift`, `ContentView.swift` | Video, drag, Fit, camera, mute, feed loss and return | Partly | Keep the original players in WebKit. SwiftUI controls the rest. Fill by default. Keep Fit and a direct switch if present. No settings panel. Dim unavailable actions. |
| Minimise (c4e8c04) | `ContentView.swift`, `WebCoordinator.swift` | Hide and restore audio and video | Partly | Keep one mounted window and show name, time and mute. Respect Reduce Motion. Another call tap restores the current one. |
| Pickup and fallback (7b51f9c) | `ContentView.swift` | Ring, connect, then force an extra feed | Yes locally | Centre the name until pickup. Reveal the site after 2 seconds of ambiguous feeds or 8 seconds without a recognised End button. Keep Close accessible. |
| Call checks (db6fa21) | `tests/ui/Tests/GestureTests.swift`, `tests/ui/pages/desk.html` | Moving faces, mock speaker, audio to video, scrolling and missing switch | Yes locally | Keep the asymmetric highlight for mirror checks. No camera picker even if a gear is present. |
| Hidden controls (095ae03) | `ContentView.swift`, `GestureTests.swift` | Reran outgoing audio and fallback | Yes locally | Disable interaction and accessibility on WebKit until fallback. Match the native label. A plain text match caught Ringing in the Connecting picture. |
| Screenshots (3493264) | `screenshots/calls-audio.jpg`, `screenshots/calls-video.jpg` | Inspected 22 full captures and 2 sheets | Yes | Keep the 16 key frames in Git. Full PNGs stay in the ignored test folder. |

### Simulator results

All 5 tests passed in 194.495 seconds on iPhone 17, iOS 27.2. After the last accessibility change, outgoing audio and fallback passed again. Debug and Release simulator builds passed. All 95 page-script checks passed. The minimised list moved from 2748 to 2385 pt. On return it stayed at 2385 pt, with the preview still top left and the mic still muted.

[Audio and setup](screenshots/calls-audio.jpg) · [Video and return](screenshots/calls-video.jpg) · [Full captures on this Mac](tests/ui/out/calls-reviewed/)

Run `sh tests/ui/run.sh testCallIn testCallOut testVideoCallInApp testVideoWithoutSwitch testCallFallback`. These 5 use local pages. Avoid the unfiltered suite for call work.

The mock reports the requested speaker choice. It cannot confirm where sound comes out. The current bridge assumes speaker initially and a failed route change can still leave the icon wrong. Check actual sound on the phone. Also check transition smoothness, camera orientation, remote hang-up and background behaviour on hardware.

## Earlier experiments

**Try the latest scrolling change first.** The follow-up below covers keeping the chat in place when a swipe dismisses the keyboard.

| Experiment | Files changed | How I tested it | Did it work? | What I would keep |
| --- | --- | --- | --- | --- |
| Grey page (`a84df31`) | `Unhooked/InstagramWebView.swift`, `Unhooked/WebModel.swift`, `tests/ui/Tests/GestureTests.swift`, `tests/ui/pages/page-watchdog.html` | `testPageWatchdog` on iPhone 17. A visible graphic with zero text passed. A blank page with a stalled script logged a timeout at 4 seconds, then a late answer and an empty page. I checked both screenshots. | Partly. The signals were distinct in the fixture. The cause of the two grey pages on the phone is still unknown. | Keep the Debug logs for blank pages, late answers, script errors, and short viewports. They record counts and dimensions. Leave recovery manual until there is evidence from the real failure. |
| Keyboard swipe down (`2a13ae3`) | `Unhooked/GuardScript.swift`, `tests/guard-test.js`, `tests/ui/Tests/GestureTests.swift` | `testKeyboardSwipeDown` on the same local chat before and after the change. I checked screenshots and recording frames. A short drag moved the list after release in the baseline and while held with the change. The fast near swipe and the slow high swipe both closed the keyboard. `node tests/guard-test.js` passed 93 of 93 cases. | Yes on the simulator. The feel on a phone still needs a check. | Keep the smaller area that holds the list still, 64 pt above the message box instead of 140 pt. |
| Video call layout (`9107804`) | `Unhooked/UnhookedApp.swift`, `Unhooked/VideoCallPrototype.swift`, `tests/ui/Tests/GestureTests.swift` | `testVideoCallLayout` checked camera, mute, speaker, hide, return, and end with local button state. I checked the portrait screenshots. Launch a Debug build with `-videoCallLayout YES` to see the mock. | Yes for the layout and controls. The video tiles are placeholders. | Keep the large remote tile, small self preview, and separate header and controls. For live video, first try arranging the existing video elements in their original web page while using the native controls. |
| Swipe-back comparison (`edb9083`) | `Unhooked/RuleStore.swift`, `tests/ui/Tests/GestureTests.swift` | `testFixtureSwipeBackApp` and `testFixtureSwipeBackSystem` on the local inbox and chat. Both modes returned to the inbox on a flick to 90%. The app mode cancelled a held drag to 20%. With that same input, UIKit reported 2% progress when it cancelled and 18% when it completed. | Partly. Both modes handled the full flick. The simulator's system swipe was inconsistent on the short drag. | Keep both swipe modes and use the new tests for comparison. The simulator's short-swipe result gives no reason to switch the default. |
| In-call video layout (`2c84d38`) | `Unhooked/CallDesk.swift`, `Unhooked/ContentView.swift`, `tests/ui/Tests/GestureTests.swift`, `tests/ui/pages/desk.html`, `tests/ui/run.sh` | `testVideoCallInApp` started a call with two animated local video feeds. I checked the large remote view and camera inset, toggled camera and mute, hid and reopened the call, and ended it. I also ran `testCallOut` for audio. | Partly. The in-app layout and controls worked with the local feeds. Instagram's actual call page and camera streams still need a phone check. | Keep the existing video elements in their original page. Use the new layout when the script identifies one remote feed and use the existing call page when the feeds are ambiguous. |
| Video polish after the phone trial (`df2f378`) | `Unhooked/CallDesk.swift`, `Unhooked/ContentView.swift`, `tests/ui/Tests/GestureTests.swift`, `tests/ui/pages/desk.html` | `testVideoCallInApp` checked Fill and Fit with a square source, moved the preview from bottom-right to top-left, and exercised the camera switch and remote video loss and recovery. `testVideoCameraSettings` opened the local device settings panel and returned to the call. `testCallOut` covered audio. All three passed on iPhone 17 Simulator. | Partly. The phone trial confirmed the earlier layout could show real feeds. The revised layout and real front and rear camera behavior still need a phone check. | Keep the video elements in place, mirror the front self-preview, and keep the native screen up during temporary video loss. Offer the site's camera switch or device settings when available. |
| Chat scrolling and keyboard close comparison (`269df7d`) | `Unhooked/GuardScript.swift`, `Unhooked/MoreSettings.swift`, `Unhooked/RuleStore.swift`, `tests/guard-test.js`, `tests/ui/Tests/GestureTests.swift`, `tests/ui/pages/dm.html` | The 16.7-second phone recording showed a brief reversal around 12 seconds. In the baseline reverse-order fixture the list went from 294 pt back to 103 pt as the swipe closed the keyboard, then reached 0 pt on resize. On the final simulator run the new mode went from 115 to 312 pt and stayed at 312 pt after reopening. The earlier mode started, closed, and reopened at 117 pt. I also checked the Lab switch and the basic swipe-down test. | Partly. Both modes and both resize directions passed on iPhone 17 Simulator. Phone confirmation is pending. | Keep the current position through the resize in both modes. Keep **Settings > Lab > Keyboard > Scroll while closing keyboard** on by default for continuous scrolling. Off keeps the earlier 64 pt hold area and the starting position for a swipe that closes the keyboard. |

## Verification

- All five initial UI checks passed on iPhone 17, iOS 27.2, using local pages and mock call controls. Debug and Release simulator builds succeeded. The Release executable excluded the Debug video preview and watchdog messages. The video follow-ups also passed their targeted Debug simulator checks.
- The test runner put results under `tests/ui/out/`. Early, ignored captures could show a cached simulator profile icon. The local fixture setup now skips the saved profile in both SwiftUI and the page script.
- The `.lab` bundle identifier is in its own commit (`fad5ba6`). The scrolling follow-up passed 95 page-script cases.

Third phone call (8 Dec, 12:27): camera on, off, switch and hang up all worked. Two fixes:
- Sometimes still "Calling" after the other side picked up. The clock waited for an empty status and sound or video. Instagram shows "+ 1 other" and "2 people" the moment the other side is in, so that now counts as picked up (`CallPage.together`).
- The sound watch said "no packets" all call long, so it can not tell muting apart. The badge trusts labels only again; one raw sample of the incoming statistics goes into the dump to see why.
