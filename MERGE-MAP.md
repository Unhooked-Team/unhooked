# Trial merge | 9 Dec 2026

`trial-merge` at `38349ae` combines committed lab `06f78de` with local main `8e43405`. Two conflicts in one file. Uncommitted lab edits were excluded.

| File and conflict | Main changed | Lab changed | Resolution on trial-merge |
|---|---|---|---|
| `Unhooked/ContentView.swift` near the intro sheet | Added Help with routes to Settings and Intro. | Reserved space above the page for the return-to-call control. | Keep Help after Intro, followed by the lab's top inset so the call control stays clear of navigation. |
| `Unhooked/ContentView.swift` near `onAppear` | Starts usage tracking only when off the login page. | Animates call minimisation and popup visibility with Reduce Motion support. | Keep both animations, then use main's guarded tracker start to match foreground behaviour. |

The merged Debug build succeeded on iPhone 17 Simulator. Both local tests passed once in run `7ctTAI`. `testSettingsScreens` took 39.381 s and `testFixtureSwipeBackApp` took 22.422 s.

The short drag cancelled and the full swipe returned to the inbox. The fade started at 9.86 s and the list draw was logged at 9.92 s. That 60 ms lead warrants a phone check for a flash. The test does not establish whether one was visible. Neither test exercises login tracking or an active call.

## Before release

| Priority | Finding | Next step |
|---|---|---|
| High | `Keyboard.swift` finds an internal WebKit view by its `WKContent` prefix and swaps its class to hide the keyboard strip. The Release binary contains `UnhookedNoStrip` and `object_setClass`. The runtime functions are public, but changing a private view is unsupported and risks breakage or review trouble under [Apple guideline 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements). | Try the standard accessory first. Check AutoFill, composer height, focus and swipe dismissal on a phone before removing the workaround. Also recheck the keyboard observer removal and nested scroll view assumptions after OS updates. |
| Privacy | `CallDesk.swift` can put a chat path and button labels in the in-memory Last call event shown in Settings if the call button is missing. | Show a generic failure in Release and keep details in Debug before sharing support screenshots. |
| Product | `MoreSettings.swift` exposes Bare mode and Scroll readout in Release. The optional readout samples the page and displays diagnostics including the path. | Decide whether to ship these controls. If hidden, also disable the saved switches and page sampling in Release. |
| Packaging | The merged Release target still uses the lab bundle ID ending in `.lab`. | Verify the distribution ID and signing in the shipping project. |

Removed the obsolete AutoFill field-length probe. Call error collection, audio sampling, page dumps, camera logs and keyboard frame timings are now Debug only. The test keyboard's private API was already Debug only. No clearly unused app files or functions surfaced in the source review. No files removed.

One unsigned Release build succeeded on iPhone 17 Simulator. The executable lacked the checked probe markers, log filenames and `UIKeyboardImpl`. Both versions of the call scripts and the page script passed syntax checks. No UI changed or UI tests ran. This was a simulator check, not an archive review.

Two unreachable fallback warnings in `RuleStore.swift` lines 358 and 359 come from always using the saved profile in Release. Xcode also skipped App Intents metadata because the app has no App Intents dependency.
