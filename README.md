# Unhooked

Instagram without Reels, for iPhone.

Made by Panagis Xydis, an engineering student.

Unhooked shows instagram.com inside its own app and hides the parts that are built to keep you scrolling. Your feed, stories, messages, profiles and search stay. It is free, has no ads and collects nothing.

Status: in development. It is not on the App Store yet. You can build it yourself with Xcode.

## What it does

| Area | What you get |
|---|---|
| Reels | No Reels button, no Reels feed, no Reels tab on profiles. Always on. |
| Your feed | Switches for suggested posts, ads, videos, posts labelled as AI, the stories row, like and comment counts, comments, or the whole feed |
| Around Instagram | Switches for the Explore grid (search still works), suggested people, the Threads button and the "Use the app" banner |
| Reels sent in messages | Play and swipe freely, play only the one sent, or don't open them |
| Focus | Messages only, a daily limit, a break reminder, and the time spent today |
| Messages | Swipe a message sideways to reply, as in Instagram's own app |
| Look and feel | Unhooked's own bottom bar, pull down to reload, smooth swipe back, haptics, greyscale |
| Lab | Experiments and betas. Calls are a beta here. |

## Screenshots

| Settings | Feed switches | Daily limit | Lab | About |
|---|---|---|---|---|
| <img src="screenshots/settings.png" width="170"> | <img src="screenshots/settings-2.png" width="170"> | <img src="screenshots/daily-limit.png" width="170"> | <img src="screenshots/lab.png" width="170"> | <img src="screenshots/about.png" width="170"> |

These show Unhooked's own screens. Pictures of Instagram itself are left out on purpose.

## How it works

- The app is a web view that loads instagram.com. There is no server and no account with Unhooked.
- Every switch is one block in `Unhooked/rules.json`. To add a switch, add a block there. No Swift changes needed.
- A script (`Unhooked/GuardScript.swift`) is handed to every page before it draws. It hides what is switched off, refuses the addresses that are closed (the Reels feed), and takes unwanted posts out of the feed's data before Instagram draws them, so nothing jumps.
- The app itself checks every full page load against the same rules (`Unhooked/WebCoordinator.swift`).

## Build and run

1. You need a Mac with Xcode 26 or later.
2. Open `Unhooked.xcodeproj`.
3. Pick a simulator in the bar at the top and press Run.
4. For your own iPhone: click the Unhooked project, then the Unhooked target, then Signing & Capabilities. Choose your own team and your own bundle identifier. Then pick the iPhone and press Run.

## Tests

| Command | What it checks |
|---|---|
| `node tests/guard-test.js` | The page script against the rules, 91 cases, no simulator needed |
| `sh tests/ui/run.sh` | Real taps, pulls and swipes in the simulator "iPhone 17". Most tests use small stand-in pages (`tests/ui/pages`). A few open the real site and need a simulator that is logged in. |
| `tests/probes/` | Debug scripts that read the shape of Instagram's pages in the simulator. Used when Instagram changes something. |

Test output goes to `tests/ui/out` and `tests/probes/out`. Both are kept out of git, because pictures from the real site show the account that was logged in.

## Privacy and support

See [docs/privacy-and-support.md](docs/privacy-and-support.md). Suggestions and bug reports: unhookedteam@gmail.com

## Licence

The code is free to use under the MIT licence, see [LICENSE](LICENSE).

The name "Unhooked" and the app icon are not part of that licence, see [TRADEMARK.md](TRADEMARK.md). If you publish your own version, give it a different name and icon.

## Not affiliated

Unhooked is not affiliated with, endorsed by or sponsored by Instagram or Meta. Instagram is a trademark of Meta.
