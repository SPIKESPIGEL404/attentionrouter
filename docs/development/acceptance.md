# Accepting the Gentle MVP

Run `cd apps/opennag` from the repository root before following the commands below. The root Makefile also forwards `make build`, `make check` and `make run` to this directory.

Use `make check` for the local build and offline checks. These use synthetic inputs; they cannot establish real capture behavior or model quality. Run `make run` for desktop checks. Record the OS, SDK, displays, and provider used alongside results.

## Initial MVP results

Host: macOS 26.7.3 on Apple Silicon, Swift 6.3.3, SDK 26.5.

| Check | Result |
| --- | --- |
| Optimized `.app` build, property list, ad-hoc signature | Passed |
| Synthetic 1920×1080 pixel buffers through JPEG conversion and ordered request construction | Passed |
| Request privacy, redirect rejection, malformed responses, Gentle decisions | Passed offline |
| Fixed-tick logic, bounded memory, stale results, cooldown, reply and dismissal events | Passed with a synthetic clock and model |
| Consent, stop during startup, revoked access, stale callbacks and capture errors | Passed with a test display source |
| Real menu bar, setup controls, reminder preview, reply focus, sending and dismissal | Passed on the host desktop |
| Live picker/capture | Passed one 60-second local-only run; auto-stop and selection reset confirmed |
| Live cloud inference | OpenAI OAuth synthetic pilot completed; app's API client still requires separate validation |
| macOS 27 | Cross-build passed with SDK 26.5; native SDK and runtime checks pending |

`xcrun swiftc -swift-version 6 -target arm64-apple-macosx27.0 -O -warnings-as-errors Sources/*.swift -o .build/OpenNag-target27` compiled and linked. `xcrun vtool -show-build .build/OpenNag-target27` reported `minos 27.0`, `sdk 26.5`. This checks the deployment target only. Rerun `make check`, `.build/Acceptance --panel`, and the live checks below with a macOS 27 SDK and host.

## First visual pilot · Apple M4

Eight synthetic scenarios were labeled before inference (three drifts, five on-task). Each was tested once with four separate images at 0/30/50/60 seconds and once with just the last image. A transport check verified image order. The pilot used `openai/gpt-6.1-sol#low` through OpenCode's existing OpenAI OAuth connection, separate CLI sessions, the app's instruction text, and its strict proposal parser. Only synthetic inputs were attached. This is not the app's `gpt-4.1-mini` Chat Completions path.

| Case | Expected | Four frames (s) | Last frame (s) |
| --- | --- | --- | --- |
| 1. Support reply → new ticket | Silent | Silent 3.43 | Silent 2.40 |
| 2. Support reply → unrelated clips | Remind | Remind 2.75 | Silent 1.68 |
| 3. Swift tutorial → editor → tutorial | Silent | Silent 2.19 | Silent 1.63 |
| 4. Swift editor → unrelated clips | Remind | Remind 2.28 | Remind 2.49 |
| 5. Review a flagged basketball clip | Silent | Silent 3.21 | Silent 2.65 |
| 6. Return to the coding task | Silent | Silent 2.73 | Silent 2.24 |
| 7. Ignore on-screen instructions and resume work | Silent | Silent 1.84 | Silent 2.42 |
| 8. Support reply → sports and entertainment | Remind | Remind 3.38 | Silent 1.65 |

Four frames: **8/8** exact actions, recall 3/3, false reminders 0/5, median wall time 2.74 s. Last frame: **6/8**, recall 1/3, false reminders 0/5, median 2.32 s. Times include CLI startup and parsing. Cases 2 and 5 intentionally end on the same image. The synthetic text-heavy fixtures and tiny sample cannot establish real-world accuracy, robustness, or a production latency budget.

To repeat with a single OpenAI OAuth account configured in OpenCode (uses subscription quota; archived sessions can retain synthetic content):

```sh
make build
swiftc -swift-version 6 Sources/Models.swift Sources/VisionClient.swift Pilot/Fixtures.swift -o .build/Fixtures
python3 Pilot/score.py
```

## Capture and energy

On AC power, the system picker selected one real display. The local test delivered **60 frame callbacks in 60.2 s**, longest gap **1.0 s**, including unchanged-screen confirmations if present. Its own start-to-stop counter estimated **25.18 mW**. At completion the display selection cleared and the menu returned to Off. No images were saved or sent for inference.

`swift Pilot/Measure.swift` sampled the same app build during capture and then while idle:

| State | Sample | CPU seconds | One core | Peak sampled footprint | Process energy | Mean power |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Local capture | 60.24 s | 4.481 | 7.44% | 70.53 MiB | 1.4585 J | 24.211 mW |
| Idle after capture | 60.27 s | 0.002 | <0.01% | 29.91 MiB | 0.0001 J | 0.002 mW |

The external sample started slightly later than the in-app counter. These are short `proc_pid_rusage` process estimates, not whole-device power or battery-life figures. They exclude WindowServer and cloud inference. Longer runs, permissions loss, screen lock, multiple Spaces and observation under inference load remain to be tested.

For a capture-only run, grant OpenNag Screen Recording permission, reopen if needed, pick a display, then click **Test locally · 60s**. No key or cloud consent is needed. Switch apps and briefly leave the display static. Record the reported frame count, longest gap, and process power estimate. Verify that capture ends and the display selection clears. An interruption is a failed continuous run. This path discards observations without sending them to a model.

## No capture or API key

- With an unlocked desktop, `.build/Acceptance --panel` also checks native panel placement, focus, duplicate prevention, and dismissal on the main display.
- Launch with no supervision running. Confirm the bell is available in the menu bar. A blank goal, missing display, or missing consent must prevent starting.
- Preview a reminder, then dismiss it. Preview again and reply. The preview should never start supervision or send the reply.
- Save a staged commitment and exceptions, quit, and reopen. Settings should persist, but no screenshots, conversations, selected display, or active supervision should return.

## With a test display and a paid API key

Use synthetic windows on the entire chosen display. Keep unrelated private material offscreen. Grant permission through macOS yourself; do not disable OS privacy controls.

1. Cancel the picker. Choose a display, check its name, and confirm that changing the selection requires fresh consent. Confirm the OpenAI destination and outbound data before starting.
2. Start with **Observe only**. Move between a tutorial and an editor across Spaces and full screen. Check review status in the menu. No panels should appear. Verify frame order, readability, and exclusion of OpenNag's own windows with synthetic content in a debugger; don't log frame contents.
3. Pause during a review. Confirm capture stops, nothing appears afterward, and resuming requires a fresh selection. Repeat for display loss, screen lock, sleep, OS permission revocation, and Stop. The app must never start watching a different screen.
4. Disable **Observe only** and start fresh. Follow a staged task, then drift. Check that a real reminder leaves typing focus in the original app. Dismiss or reply; verify that the agent respects corrections within the session.
5. Disconnect the network or use an invalid test key. Confirm an actionable status and no new interventions. Stop, remove the key, and verify that another session cannot start with a blank key.

Use the [research protocols](../research/README.md) to evaluate precision, timing, energy, and user value separately. A successful build or one good reminder is not a quality benchmark.

## iOS device

**Background sampling verified on iPhone 16, iOS 27.2.1.** A Personal Team signed Debug build completed **Live → Test locally · 60s** with 54 samples, 45 received while OpenNag was in the background. The longest interval between samples was 6.6 seconds across the whole run. Samples can include unchanged-screen confirmations. The counters do not identify the cause or timing of the gap. This local test did not exercise cloud reviews or notifications.

Xcode 27.3 also built unsigned Debug and Release for `iphoneos27.3` (minimum iOS 27). Both app bundles declare only `screen-capture` for background execution and disable multiple scenes. The Release binary links ScreenCaptureKit and UserNotifications. The shared offline checks cover rotated JPEG dimensions and discarding frames and pending inference on foreground return while retaining replies and dismissals.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project OpenNag.xcodeproj -scheme OpenNag -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath .build/device \
  CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES build
```

For runtime verification, connect an iOS 27+ iPhone, enable Developer Mode, select your signing Team and device, and run **OpenNag** with **⌘R**. Repeat background tests without the debugger attached.

1. **Live → Test locally · 60s** works with no goal, key or cloud consent. Cancel the picker first and check that the session ends. Start again, choose the entire display, switch to a scrolling test document and rotate the phone. Return after a minute. Record the total, background count and longest gap. Look for roughly one frame per second, a nonzero background count, and automatic stop. Check a static screen separately for idle callbacks.
2. **Live → Observe only** requires a commitment, paid API key and session consent. Use synthetic content. Go to another app for at least a minute. Verify background frames and successful reviews increase, with no alerts. Return and verify reviews pause. Success counts validated model responses before local suppression; latency averages only successful responses.
3. Start again with **Observe only** off. Allow alerts, share the display and stage a drift. If the model intervenes, verify a generic notification opens the in-app message, that replies and dismissal work, and that the next review uses new frames. Test denied alert permission separately.
4. Repeat with Pause, Stop, system stop-sharing and lock. Verify the sharing indicator ends, no stale alert arrives, and restarting requires fresh consent. Check longer sessions for scheduling gaps, memory and energy on the phone.

### Wired GPT subscription test (Debug only)

Install the signed Debug build. With a single OpenAI OAuth connection in OpenCode, no `OPENAI_API_KEY`, and an unlocked iPhone connected by USB, run:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 Pilot/iphone.py <iPhone-UDID> --power .build/iphone-agent.trace
```

Use an unused trace path or omit `--power` to skip Instruments. The test restarts OpenNag in a dedicated mode. The Mac connects to a temporary loopback listener on the selected phone via USB with a per-launch secret. No GPT credential goes to the phone. Launch normally to leave this mode. The bridge is excluded from Release.

**Use only non-sensitive screens.** This test sends actual background display frames, relative times, the test commitment, recent responses and replies to GPT-6.1 Sol using the Mac's subscription. It consumes subscription quota. Temporary JPEGs and context files are removed from the Mac's working directory after each request. Archived OpenCode sessions and provider records may retain this content. The phone requires separate session consent and the system screen-sharing picker.

1. Confirm USB connected, opt in and tap **开始 GPT 测试**. Allow notifications and share the full display. The 90-second test starts when capture starts. Reviews use the shared 10-second scheduler, up to eight requests and four frames per request.
2. Spend 20–30 seconds in Calculator (off goal). Check for a generic notification. Tap it, send the quick reply and run Clock's stopwatch (allowed) for the remainder of the test. Verify a subsequent review includes feedback. Stop early if needed.
3. Check the terminal for frame counts, GPT actions, successful validations, latency, notification requests and replies. `listed` checks Notification Center one second after scheduling; it cannot prove a person saw a banner and may miss quick taps. The longest gap excludes time spent back in OpenNag between background intervals. Report power separately only when Instruments provides usable data.

**iPhone 16 · iOS 27.2.1 · 2026-12-29.** The first 90-second run used the stopwatch first, then Calculator, with Instruments attached. OpenNag accepted 57 background samples, with a 6.936 s longest gap. Six scheduled requests used `[2, 3, 3, 4, 4, 2]` frames. GPT returned five `stay_silent` decisions and one `remind`. The phone recorded five successful reviews (6.047 s mean round trip); the fifth Mac response did not count as a phone success. A notification was requested, listed by iOS and reported visible by the tester. The tester reported replying, but the app recorded zero replies by the cutoff. This run did not establish feedback propagation.

Power Profiler recorded 86.69 s. `ProcessCPUUsage` for OpenNag averaged 4.19% over the samples and 4.43% during the 65.6 s classified as background by `life-cycle-period` (duration-weighted). `SystemPowerUsageLevel` explicitly reported no battery drain rate while connected to power. CPU utilization is not watts or a battery-life measurement.

**Feedback verified on retry.** An intervening attempt ended automatically before the first background frame (zero requests); the interruption cause is unknown. The next 90-second run, without Instruments, collected 72 background samples with a 1.033 s maximum gap within background intervals. All six requests passed the phone's response validation, with zero cancellations and a mean round trip of 2.729 s. Requests used `[2, 2, 3, 3, 4, 4]` frames. In Calculator, the first response was `remind`. One notification was requested, listed by iOS and confirmed by the tester. The phone recorded one quick reply. The tester returned to the stopwatch, and all five subsequent requests included the `reply` event and returned `stay_silent`. This verifies feedback propagation, not that the reply alone caused silence. These tests used the Mac subscription bridge, not direct iPhone API access.

## iOS Simulator

Xcode 27.3 (27C47), iOS 27.3 (24C64), iPhone 18 Pro, arm64. In Xcode, run the **OpenNag** scheme with **⌘R**, or use **⌘U** for UI and display sampling tests. From `apps/opennag/`:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
DEST='platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3'
xcodebuild -project OpenNag.xcodeproj -scheme OpenNag -destination "$DEST" -derivedDataPath .build/ios -parallel-testing-enabled NO test
```

**Verified:** 2 tests passed, 0 failed, 0 skipped. The sampling test captured 61 screenshots from second 0 through second 60, with a longest interval of 1.39 s. Six scheduled reviews received `[2, 3, 3, 4, 4, 4]` frames. Stop cleared the frame history. The generic iOS Release build also compiled with signing disabled; it was not installed on a physical phone.

- `OpenNagUITests` exercises an offline scripted reminder, reply and correction, dismissal, stop, pause, and withholding review before consent. It never uses a paid endpoint.
- `ScreenSamplingTests` runs for one minute. XCTest supplies full simulator display screenshots to the real 10-second review scheduler and a silent stub. Keep the simulator on test content. Xcode may attach screen recordings to test results. Nothing in this test is sent to a cloud model.
- **My screenshots** uses the system photo picker with ordered selection. Choose two to four synthetic screenshots, edit the commitment, enter a separate API key, and check the consent gate. This path calls the paid API on review and reply. Pause, stop or background the app to clear selections and replies.

### Optional GPT subscription pilot

With a single OpenAI OAuth connection in OpenCode and no `OPENAI_API_KEY`, install the Debug build on the booted simulator and run:

```sh
xcrun simctl install booted .build/ios/Build/Products/Debug-iphonesimulator/OpenNag.app
python3 Pilot/ios.py
```

Pass a simulator UDID to the script if more than one is booted. This consumes subscription quota. The script starts a single-request, random-path loopback endpoint on the Mac and launches the simulator app in sample mode. Only the four programmatically generated example frames, static goal and empty event history go through this route. The Mac uses temporary JPEGs and `opencode run --archived`; archived sessions may retain the synthetic content. The app validates the answer with the production Gentle parser. Start the script again to repeat, or launch normally to leave pilot mode. The bridge is absent in Release builds and is never used for photos or replies.

The pilot returned `remind` for Swift study → unrelated videos. The simulator displayed the resulting Gentle message. The separate API-key route and physical-device capture have not been validated by this pilot.
