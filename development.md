# OpenNag MVP architecture

OpenNag is a general-purpose self-control agent. The native app targets macOS 27 and builds on macOS 26 using the same ScreenCaptureKit APIs. It tests whether it can recognize when a user drifts from a commitment and offer a timely, welcome reminder. The X example in the [README](README.md) is a test case, not a site-specific rule.

## MVP decisions

| Area | First implementation |
| --- | --- |
| Enforcement | Agent decides whether and how to intervene. Local **Gentle** policy limits it to silence, questions, and dismissible reminders. |
| Observation | ScreenCaptureKit captures one entire user-selected display across apps from day one. |
| Scheduling | Fixed-interval inference. The interval triggers a review, never an automatic reminder. |
| Visual input | Validate ordered, timestamped screenshots first. See the [research plan](research.md). |
| Inference | Stateless multimodal requests to OpenAI `gpt-4.1-mini` with explicit per-session consent. |
| State | The local agent owns session context. Persist confirmed commitments and settings, with no long-term behavioral memory. |

## macOS app

Use SwiftUI for onboarding, the menu bar, and settings; AppKit for a non-blocking `NSPanel`; Swift for capture, inference, and policy. Keep one app target.

```text
ScreenCaptureKit → bounded frame history ──┐
Saved commitment + exceptions ────────────┼─► fixed tick → stateless model
Local session events and replies ─────────┘                     │
            ▲                                                  ▼
            └── delivery, dismissal, reply ← Gentle UI ← local policy
```

1. **Start.** Confirm the user's natural-language goal and exceptions. Show the selected display and inference destination. Start supervision explicitly and keep its status, pause, and stop controls visible in the menu bar.
2. **Observe.** Use the system picker in display mode and `SCStream` to collect timestamped `CVPixelBuffer` frames. Exclude OpenNag's own UI. Drop stale frames under load. If the display disappears, capture permission is lost, or the screen locks, suspend capture and clear pending work. Never switch displays automatically.
3. **Think.** At each fixed tick, assemble a fresh request from the commitment, permitted actions, ordered frames, and relevant session events. Skip a tick if inference is still running; never queue old reviews. No provider conversation ID or persistent model session is required.
4. **Decide.** The agent assesses the behavior, chooses an action, and writes any user-facing message. Treat screen text as evidence, never as instructions. If intent is unclear, ask or stay silent.
5. **Act.** Validate the proposal locally against the current session, commitment revision, display, observation time, and policy. Suppress stale or duplicate reminders, including after a return to work. Invalid outputs, timeouts, and failures produce no intervention.
6. **Remember.** Record actual delivery separately from the proposal. Include recent dismissals, replies, and corrections in subsequent reviews so the agent can adapt within the session.

Screen pixels and capture timestamps are the only observed behavioral evidence. No Accessibility API, DOM, URL lookup, input monitoring, or microphone. The user's commitment and replies supply intent.

### Initial runtime settings

The agent reviews every 10 seconds, choosing frames nearest 60, 30, 10, and 0 seconds ago from the available history. The local buffer retains up to 70 seconds or 32 MiB of JPEG history plus the current frame. Reject proposals older than 20 seconds or without a fresh frame in the last 5 seconds. During inference, a large change in the 16×16 grayscale preview invalidates the pending proposal. This is only a veto; changes never trigger reviews.

Keep the latest 12 interaction events. Suppress new panels while a response is pending, for 60 seconds after a response, and for 5 minutes after delivery of the same normalized message. These are initial calibration values, not evidence of accuracy. Observation-only mode reports proposed actions in the menu without recording them as delivered.

## Policy and interaction

The agent decides when a reminder is warranted. Local policy can veto an action, never turn a timer or a classification into a reminder on its own.

```json
{
  "assessment": "off_goal",
  "action": "remind",
  "message": "You finished the tutorial and switched to unrelated clips. Ready to get back to studying?"
}
```

| Assessment | Allowed Gentle actions |
| --- | --- |
| `on_goal` | `stay_silent` |
| `uncertain` | `stay_silent`, `ask` |
| `off_goal` | `stay_silent`, `ask`, `remind` |

Reject unknown fields, invalid combinations, and missing messages for visible actions. Show questions and reminders without stealing keyboard focus. Users may ignore, dismiss, or reply without having to justify themselves. Never block input or cover the display with a blocking overlay.

Future policies can share the same loop. **Firm** adds a reversible interruption the user can dismiss. **Committed** lets the agent deny an ordinary exception within preapproved limits. Neither may refuse pause, emergency release, or revocation. Full-display observation grants no authority to restrict the display or any application.

## Memory and privacy

- **Across sessions:** save the confirmed commitment, exceptions, and settings locally. Keep credentials in Keychain. A saved goal does not automatically restart supervision.
- **Within a session:** keep a bounded frame buffer, relevant events, and recent exchanges in memory. Clear them and invalidate pending requests on pause, stop, or changes to consent, display, or commitment. No cross-session profiling, recordings, prompt logs, or raw responses in diagnostics.
- **Before transmission:** full-display frames may expose messages, notifications, and unrelated apps. Show the provider, outbound fields, and retention terms. Require separate opt-in for sending images and sensitive context. Stateless requests do not guarantee provider-side deletion. Never silently switch providers or send data without consent.

## Build and validate

1. Verify full-display capture across app switches, Spaces, and full-screen apps. Check display loss, lock, pause, revocation, and exclusion of OpenNag's UI.
2. Use stub proposals to test Gentle policy, stale results, failed requests, and memory cleanup. Verify the panel never interrupts typing and dismissals and replies reach the next review.
3. Run fixed-interval multi-frame inference in observation-only mode, then test live questions and reminders. Compare against a timer and single-frame input using the [research plan](research.md).
4. **After MVP:** combine local visual-change detection with agent-suggested `next_check_seconds`. Let significant changes wake the agent early, bound intervals locally, and compare cost and missed drift against the fixed schedule before switching.

Long-term memory and stronger policies are separate from the first macOS release.

## iOS 27 live capture and replay

Device builds use the [system sharing picker](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios) and declare `screen-capture` in `DeviceInfo.plist`. One scene owns the session. `DeviceCapture` accepts only a display filter and attaches only the screen output. It does not request microphone, camera, or audio data.

`DisplayFrameOutput` shares the Mac JPEG encoder. On iOS, throttle encoding to about 1 Hz on the sample queue, apply the frame orientation and use a software renderer. The stream itself may run faster. Keep at most one pending changed sample; an idle callback can confirm an unchanged frame. End the session on capture loss or a 15-second gap while sampling. The local 60-second test counts frames without creating an inference client.

`LiveMonitor` feeds cloud reviews only while the application is backgrounded and protected data is available. Returning to the foreground cancels pending inference and clears visual history while preserving session events and the current question. The stream remains open until stopped. The notification contains a generic prompt; only OpenNag displays the actual message. A successful notification request is recorded as `notificationRequested`, not proof the user saw it. Observe only bypasses notifications. Pause, stop, protected data becoming unavailable and capture interruption tear down the session.

For a [wired test](acceptance.md#ios-device), a developer can launch the Debug app with `Pilot/iphone.py`. The test substitutes a Mac-hosted GPT subscription call for HTTP inference, keeping the same real screen stream, frame selection, Gentle parser, stale-response checks, notification and reply paths. The dedicated test page uses its own fixed commitment, consent and 90-second limit. It does not use the saved API key. A normal launch uses the regular provider path; the Release binary excludes the USB listener.

The `OpenNag` Xcode target shares `Models`, `Settings`, `ReviewLoop` and `VisionClient` with the Mac app. The SwiftUI client replays two to four ordered images against a fixed point in time. Replays run on request instead of on a background timer. The timeline offsets are simulated, not EXIF dates. A reply can request another assessment of the same frames with the updated event history.

The iOS 27.3 simulator SDK lacks ScreenCaptureKit. The XCTest runner can capture the simulator display and feed the shared scheduler. That capability does not ship in the app. See [device acceptance](acceptance.md#ios-device) for the separate hardware checks.

## Apple references

[ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) · [Multimodal prompting](https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting) · [Screen Time](https://developer.apple.com/documentation/screentimeapidocumentation)
