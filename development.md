# OpenNag MVP architecture

**Decision: use ScreenCaptureKit as the only source of behavioral evidence.** Build a native macOS 27 app first. Run a smaller iOS 27 feasibility study alongside it. The [README](README.md) describes the product we want; this is the plan for testing it, not a list of shipped features.

Start with one commitment: *“Let me use X for customer support and research. Stop me when I drift into the feed.”* Can OpenNag recognize the transition, leave legitimate work alone, and interrupt continued scrolling without losing a draft?

## Scope

- **Input:** pixels from a user-selected window on macOS, capture timestamps, and the user's own commitment and corrections. No Accessibility API, browser extension, DOM, URL lookup, input monitoring, or microphone.
- **Judgment:** compare one screenshot, ordered screenshots, and a continuous visual stream. [Research plan](research.md) defines the comparison. Model, sampling rate, and when to wake the agent remain open.
- **Action:** a native reminder and an optional, reversible interruption over the selected window. A window overlay does **not** block a domain across tabs or browsers. The 15-minute site block in the README is a product goal, not a capability we can infer from pixels.

## One native app

Start with SwiftUI for the menu bar and settings, AppKit for the interruption, and Swift for capture, inference, and policy. Keep these responsibilities in one target until a second target needs shared code.

```text
User-confirmed commitment + permissions
             │                       │
             ▼                       ▼
ScreenCaptureKit → visual context → VLM proposal
       ▲                              │
       │                         local policy
       │                              │
       └── verify the outcome ── native intervention
```

1. **Capture.** Use the system picker and `SCStream` for the selected window. Extract `CVPixelBuffer` frames from `CMSampleBuffer`. Use window identity and visibility only to scope capture and placement, never as evidence of what the user is doing. Suspend when the target is lost, inactive, or ambiguous.
2. **Build context.** Keep only the bounded visual history required by the experiment, plus the last intervention and user correction. Drop stale frames under load. Don't feed OpenNag's own overlay back into the assessment.
3. **Assess.** Start with Apple Foundation Models on supported devices. Give the model the goal, exceptions, and permitted actions alongside the visual input. Treat text on screen as evidence, never as instructions. Use structured generation where available and validate every result locally.
4. **Act.** Recheck authority and current visual context. The model can propose an action; only local code can carry it out.
5. **Verify.** Confirm the UI actually appeared. After dismissal, check fresh evidence: returning to work ends the episode; continued drift may justify another decision. An undelivered reminder never counts toward escalation.

## Authority and failure handling

The user confirms a goal, exceptions, the capture target, permitted actions, and a maximum interruption duration. They start and stop supervision explicitly. Free text cannot grant more authority.

Example proposal:

```json
{
  "assessment": "off_goal",
  "action": "interrupt",
  "reason": "continued_feed_browsing",
  "seconds": 30
}
```

| Assessment | Allowed response |
| --- | --- |
| `on_goal` | Stay quiet. |
| `uncertain` | Stay quiet or ask for context. |
| `off_goal` | Remind. Interrupt only with a grant, a delivered reminder, and fresh evidence of continued drift. |

Use closed sets for actions and reason codes. Reject invalid combinations, unknown fields, and out-of-range durations. The model never supplies a target, executable command, or permission change. Timeouts and failures create no new restriction.

Bind each request locally to the session, grant revision, selected window, and observation time. A window ID alone cannot detect a tab switch. Before interrupting, confirm the relevant activity is still visible. Discard stale decisions; if the user might be editing, the target changed, or the evidence is unclear, stand down.

**An exception can be denied. Revocation cannot.** Provide keyboard-accessible release on the overlay and in the menu bar. Release requires no inference or network. End the interruption on expiry, target loss, pause, or revocation. Never close a tab or discard a draft. Clear pending work and visual history when supervision stops or consent changes.

## Privacy and inference

Window capture can include private messages and unrelated tabs. Show the actual capture scope before starting, keep supervision visible, and offer immediate pause. A model cannot reliably redact secrets before it sees them.

- Keep frames in memory by default. No screen recordings, prompt logs, or raw model responses in diagnostics. Save only confirmed settings needed across sessions; keep credentials in Keychain.
- Start on-device. Test user-controlled inference or Apple Private Cloud Compute only after explicit selection. Show the destination and whether goals, frames, or a live stream leave the device. Require separate permission for visual transmission. Never silently switch providers.
- A compatible API does not establish privacy. Document each provider's trust boundary before using real screen content. Use synthetic or explicitly authorized fixtures for external comparisons.

## Build order

1. **Prove capture and release.** With a manual trigger, test the overlay across tab switches, window movement, Spaces, full screen, multiple displays, sleep, and lost permissions. Verify that dismissal restores input without touching a draft. If targeting or release is unreliable, disable the overlay.
2. **Test policy independently.** Replay delayed, duplicate, malformed, and unauthorized proposals with a stub model. Verify revocation wins even during inference and a repeated proposal cannot extend an interruption.
3. **Run [A, B, and C](research.md) in observation-only mode.** Choose the simplest approach that meets the measured quality and resource requirements. If none does, document the missing evidence before adding permissions.
4. **Test real interventions.** Enable reminders first, then opt-in interruptions. Verify recovery, correction, cooldown, and network behavior. Ask afterward: *“Looking back, are you glad it stepped in?”*

### iOS 27 feasibility study

Test three things separately on a physical device: whether a user-started full-display stream survives backgrounding, whether inference remains viable under iOS resource limits, and whether a separately authorized `ManagedSettings` shield can be applied and reliably released. Capture permission does not grant execution authority. Never infer a Family Controls token from a screenshot. Use an explicitly selected target.

Full-display capture exposes more than a selected Mac window. Use staged content first. Stop the experiment if capture scope, background behavior, or release cannot be made clear to the user. Do not assume a continuously running agent or cross-app overlay on iOS.

## Apple references

[ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) · [iOS capture sample](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios) · [Multimodal prompting](https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting) · [Screen Time](https://developer.apple.com/documentation/screentimeapidocumentation)
