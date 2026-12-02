<p align="center">
  <img src="Packaging/AppIcon-master.png" width="160" alt="Drag Timer application icon">
</p>

# Drag Timer

Drag Timer is a native macOS menu-bar timer built around a single gesture: pull time out of the menu-bar icon, release it, and the timer starts. Distance steps through a fixed ladder of useful durations, snap points align with trackpad feedback, and the optional Throwable feel adds release momentum.

**Website:** [saibarathr.github.io/drag-timer](https://saibarathr.github.io/drag-timer/), with a [download page](https://saibarathr.github.io/drag-timer/download/), [docs](https://saibarathr.github.io/drag-timer/docs/) and the [changelog](https://saibarathr.github.io/drag-timer/changelog/).

It is a universal Swift/AppKit app for macOS 14 or later. Apple Silicon runtime is verified. The bundle also contains a native `x86_64` slice, but physical Intel runtime testing remains unavailable, so Intel support is provisional rather than verified. It has no Dock icon. Active timers, unresolved expiries, and bounded history are stored locally in `~/Library/Application Support/DragTimer/`.

https://github.com/user-attachments/assets/5725c26b-774c-49da-b4cc-1056851e38cf

<sub>Music: "Blipotron" by Kevin MacLeod (incompetech.com), licensed under
[Creative Commons: By Attribution 4.0](http://creativecommons.org/licenses/by/4.0/).</sub>

## What it does

- Create a timer by dragging from the menu-bar clock icon. A click still opens the popover; this distinction holds on current macOS, including macOS 27.
- Open with a guide the first time: six pages on the drag, Quick start, running and finished timers, the menu bar and Preferences, each with a picture of that part of the app, and a seventh listing the keys.
- Choose whether the menu bar shows the nearest deadline, active count, a pinned timer, or a progress ring.
- Start a timer by typing its length, down to seconds, or the time of day it should ring.
- Create labeled, colored, reorderable Quick start presets with their own sound and notification behavior.
- Save named routines such as Pomodoro or Morning routine and launch all of their timers together.
- Pause, resume, reset, edit, add or subtract time, set a new time left, cancel, or mark timers done early from the menu-bar popover.
- Snooze, restart, silence, or mark a finished timer done without losing other simultaneous expiries.
- See a finished timer in the menu bar, counting up from the moment it ended, until you answer it.
- Stop every active timer at once, and undo that, a cancel or a Mark done for ten seconds afterwards.
- Choose any of 14 macOS system sounds, the system beep, or a sound of your own from an audio file, with per-timer volume, notification, snooze, and loop settings, and optionally have the timer's name said aloud when it finishes. New installs loop the sound until it is answered.
- Receive a macOS notification with sound when a timer finishes.
- Keep the Mac from idle sleep while a timer runs, so it is awake to ring. The screen can still turn off, and closing the lid still sleeps the Mac.
- During a meeting, have a finished timer play its sound once with no banner, or turn on **Alert during meetings** for the full alert and a floating alert that shows even while the screen is shared.
- Get a warning before quitting while timers are running.
- Set defaults for every new timer in Preferences.
- Raise the maximum drag-created timer from 4 hours up to 24 hours in Preferences.
- Scrub a fixed duration ruler with aligned visual and haptic detents, plus stronger feedback at useful snap points.
- Use deterministic Precise or Snappy release behavior, or opt into momentum with the Throwable feel.
- Drag naturally across built-in and external displays, including mixed Retina and non-Retina setups.
- Keep timers correct across sleep, wake, and relaunch by storing absolute fire dates.
- Review 90-day local history and lightweight completion insights, then start any historical timer again.
- Check GitHub Releases quietly and open a newer release for manual installation; Drag Timer never self-updates.
- Give timers a color-and-symbol identity and adjust countdown size, contrast, and urgent treatment.
- Optionally launch at login and choose whether missed timers fire after wake.

## Install a release

Releases include `Drag-Timer-<version>-macos-universal.zip` and `SHA256SUMS.txt`. Each app contains native `arm64` and `x86_64` executable slices. Apple Silicon is the verified release audience; the Intel slice is included for provisional use because no physical Intel test Mac was available.

1. Download the ZIP and `SHA256SUMS.txt` from the [Releases](https://github.com/SaiBarathR/drag-timer/releases) page.
2. Verify the checksum, then unzip the archive and move `Drag Timer.app` to Applications.
3. Because releases are ad-hoc signed rather than notarized with a Developer ID, macOS will show a Gatekeeper warning on first launch. Control-click the app, choose **Open**, then confirm; alternatively use **Open Anyway** in System Settings → Privacy & Security.
4. The first launch opens a guide to the app. Shut it, then drag from the menu-bar timer icon to create your first timer.

Verify the published SHA-256 checksum before opening a downloaded build:

```sh
cd ~/Downloads
shasum -a 256 -c SHA256SUMS.txt
```

## Use

### The guide

The first time Drag Timer is opened it puts up a guide in a window of its own: what the app is for, where each thing is, and every key and click it answers. An update from a version without the guide shows it once as well. It opens by itself only that once, and afterwards is **Welcome Guide** on the menu-bar icon's right-click menu and under **More** at the bottom of the popover.

Return and → turn its pages, ← turns back, and Escape shuts it. The app goes on working behind it, so a timer can be dragged out with the page that describes the drag still on screen. On a first launch, shutting the guide opens the popover, which shows where in the menu bar the icon is.

### Create and manage timers

- Click the menu-bar icon to open the timer list. Clicking anywhere outside the popover closes it.
- Press and drag away from the icon. The floating label moves through a fixed ladder—every minute to 15 minutes, every 5 minutes to 1 hour, every 15 minutes to 4 hours, then every 30 minutes—and shows the exact trigger time in real time.
- Precise and Snappy start exactly the duration shown at release. Throwable adds momentum while the pointer is moving, then smoothly settles back to the stable preview when you pause.
- Release to start the timer. A prompt then offers to name it; this prompt can be disabled in Preferences. The name field wraps and takes several lines: Return saves the name, Shift-Return adds a line, Escape keeps the timer under its default name, and **Discard Timer** removes it. Releasing near common values—such as 1, 5, 15, or 30 minutes—snaps to that duration.
- To back out of a drag, bring the pointer back onto the icon, where the label reads **Cancel**, and let go, or press Escape while still holding. Neither starts a timer.
- Open the `…` menu beside a timer to pin it to the menu bar or edit its label, identity, sound, loop behavior, notification, and snooze time.
- Click a Quick start play button to begin a preset timer without dragging.
- Click **Other length or time…** under Quick start to type a length such as `7`, `25m`, `90s`, `1m 30s`, `1h 30m` or `1:30` (hours and minutes), or a time of day such as `@3:30pm`, `at 15:30` or `until 4`, and start it with Return. The button names what it read. A time from 1 to 12 with no am or pm means the next time the clock reads it.
- Right-click the menu-bar icon for Timer History, Settings, the Welcome Guide and Quit.
- Click a routine in the compact Routines strip to start every timer snapshot in that routine at once. The launched timers remain independently controllable.
- Use the pause/play button beside a timer to pause or resume it. Reset and cancel are in the `…` menu.
- To change how long a running timer has left, use **Add 1 min**, **Add N min** (its snooze length) or **Subtract 1 min** in the `…` menu; these leave its planned length alone, so Reset still returns to what was set. To set an exact time, choose **Edit timer** and type it into **Time left**: the timer has that long from now, and that becomes its planned length. A paused timer stays paused.
- Click the checkmark beside a running timer, or choose **Mark done** in the `…` menu, to finish it early. It is recorded in history as completed and never rings.
- At expiry, use **Snooze**, **Restart**, or **Mark done**. The speaker button silences audio without resolving the expiry card.
- Until a finished timer is answered, the menu-bar icon is solid red and counts up from the moment it ended (`+2:15`), ahead of any running countdown. Ring shows a full red ring instead. Count shows the red icon beside its number, or alone when no timer is running and the zero is hidden. The card says how long ago the timer finished.
- Click **Stop all** at the bottom of the popover to cancel every active timer and stop ringing audio. Existing expiry cards still require an explicit action.
- For ten seconds after **Stop all**, **Cancel timer** or **Mark done** on a running timer, the popover offers **Undo**. Command-Z does the same, except while a length is being typed or Timer details is open. It puts the timers back with the end times they had, paused ones still paused, and takes them out of history. A timer whose end has passed in the meantime finishes and rings at once.
- Use the history button in the footer to review completed and cancelled timers, filter the list, clear it, or start a timer again.

### Preferences

Use the sliders button at the bottom-right of the timer popover to open **Drag Timer Preferences**. Preferences is split into General, Sounds, Presets, Routines, Menu bar, Appearance, Feel, and Updates.

General controls defaults for timers created after the change:

- Timer name, alert sound, and volume
- Whether releasing a drag asks for a timer label (on by default)
- Loop-until-stopped behavior (on by default)
- Whether the timer's name is said aloud after the sound
- Notification delivery and snooze length

It also holds **Alert during meetings** (off by default) and **Keep Mac awake while a timer runs** (on by default). Drag Timer counts you as in a meeting while another app uses the microphone or camera, or a display is mirrored. With Alert during meetings off, a timer that ends then plays its sound once, with no loop, no spoken name and no banner; its notification goes to Notification Center and the menu bar still shows it finished. With it on, the timer rings as usual and a floating alert with Snooze, Restart and Mark done shows at the top of the screen.

General also shows the current macOS notification permission. If permission has not been requested, use **Allow Notifications**. If notifications are off or need adjustment, use **Open Settings** to jump directly to the macOS Notifications pane.

Sounds lists the sounds you have added. **Add** takes an MP3, M4A, WAV, AIFF or other audio file macOS can read; Drag Timer keeps its own copy of up to the first 30 seconds, so moving or deleting the original changes nothing. Added sounds appear under **Your sounds** in every sound menu, which also has an **Add…** button in Preferences. Each can be played, renamed or deleted; anything set to play a deleted sound plays Glass instead.

Presets can be added, edited, duplicated, deleted, and reordered. Each preset keeps its own label, duration, color, symbol and alert. A preset set to **Use default alert**, as new ones are, follows the alert in General, including later changes to it; turn that off to give the preset its own sound, volume, looping, notification and snooze choices. Editing a preset never changes an already-running timer. A preset or routine timer can be as short as one second (`45s`, `1m 30s`); the drag ruler still moves in whole minutes.

Routines can also be added, edited, duplicated, deleted, and reordered. Add a custom five-minute timer or copy any Quick start preset into a routine, then edit and reorder its independent timer snapshots. Changing a preset later does not change the copied routine timer, and changing a routine does not affect timers that are already running.

Menu bar selects the deadline, count, pinned, or ring presentation. Appearance controls countdown scale, contrast, and the urgent threshold. Feel controls the maximum drag duration (4–24 hours), release behavior, spring, snapping, and haptics; the ruler geometry stays fixed so familiar durations remain at the same physical distance. Updates can run a manual check or disable the once-daily automatic check. System beep follows your Mac’s alert volume; every other sound, and the spoken name, uses Drag Timer’s volume setting. A sound plays once when you pick it in an editor.

## Build from source

**Full Xcode is required.** Command Line Tools alone cannot build Drag Timer: `swift build` fails with a compiler or SDK error that never mentions Xcode. Install Xcode, open it once, then select it:

```sh
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
```

To leave `xcode-select` unchanged, prefix each command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` instead.

```sh
swift build
swift run
```

Build an app bundle:

```sh
./Scripts/build-app.sh
open "dist/Drag Timer.app"
```

When Command Line Tools are selected, the script builds with an Xcode from `/Applications` and stops with instructions if it finds none. It applies an **ad-hoc** code signature to the bundle — required for the app to launch at all on Apple Silicon — but it is not signed with a Developer ID or notarized for frictionless distribution.

See [CONTRIBUTING.md](CONTRIBUTING.md) for the project layout and contribution workflow.

## Verify

The XCTest suite covers whole-minute duration mapping, migration from v1.2.0 settings/timers, expiry resolution and crash recovery, bounded history, rich preset and routine snapshots, parallel routine launches, all menu-bar policies, update parsing/throttling, popover geometry, Stop all behavior, audio priority, and the Welcome Guide's pages, keys and window.

```sh
swift build
swift test
```

`swift test` requires the XCTest support included with full Xcode. If `xcode-select` points at Command Line Tools while Xcode is installed in Applications, run it as `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`.

Inspect the packaged app when validating a release build:

```sh
lipo -archs "dist/Drag Timer.app/Contents/MacOS/DragTimer"
codesign --verify --deep --strict --verbose=2 "dist/Drag Timer.app"
plutil -p "dist/Drag Timer.app/Contents/Info.plist"
```

## Release automation

GitHub Actions builds on macOS 15, the oldest runner GitHub still offers; CI also runs on the latest macOS runner. The app still targets macOS 14, which `Scripts/build-app.sh` checks, but the suite no longer runs on macOS 14 in CI:

- [CI](.github/workflows/ci.yml) runs on pushes to `main` and pull requests. It builds and tests the source, exercises validator failures, packages both CPU architectures, and verifies the icon and ad-hoc signature.
- [Release](.github/workflows/release.yml) independently repeats every source and packaging gate for the exact tag. It extracts and verifies the final ZIP before publishing, uses the matching tracked notes as the release body, and refuses to overwrite an existing release.

To publish version `vX.Y.Z`, first update `CFBundleShortVersionString` and the positive `CFBundleVersion` in `Packaging/Info.plist`, then add `docs/releases/vX.Y.Z.md`. Validate locally before creating the annotated tag:

```sh
./Scripts/validate-release.sh vX.Y.Z
./Scripts/test-validate-release.sh
swift build
swift test
./Scripts/build-app.sh
git tag -a vX.Y.Z -m "Drag Timer X.Y.Z"
git push origin vX.Y.Z
```

The workflow also supports a manual dry run before tagging: provide the intended `vX.Y.Z` tag and the exact branch or commit SHA to package. Do not create the tag until the matching [release checklist](docs/release-checklists/) has passed against that release-candidate artifact.

## Architecture

- AppKit owns status-item input, overlay windows, and app lifecycle.
- SwiftUI provides the timer list, expiry card, History, editors, tabbed Preferences interface, and the Welcome Guide, whose pictures are drawn in SwiftUI rather than shipped as images.
- Core Animation renders the drag line and duration overlay at display cadence.
- `TimerEngine` schedules only the nearest deadline, batch-creates routine timers with one shared start time, and persists active timers, pending expiries, and idempotent terminal history as Codable JSON.
- `AVAudioPlayer` plays the system sounds from `/System/Library/Sounds`. A looping sound shorter than 1.25 seconds, like the system beep, is repeated on a timer so it does not run together. `AVSpeechSynthesizer` says the timer's name after the sound has played once; a looping alert starts repeating only when the name has been said.

## Privacy

Drag Timer does not require an account, telemetry SDK, or cloud history. Timer metadata remains on the local Mac and history is capped at 500 entries or 90 days. When update checks are enabled, the app requests only public release metadata from GitHub; it never uploads timer data or downloads an installer. Notifications are requested from macOS only when the packaged app runs.

## License

Drag Timer is open-source software available under the [MIT License](LICENSE).
