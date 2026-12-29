# OpenNag MVP architecture

**Decision:** Build a macOS app with a Safari Web Extension. Start with one commitment on `https://x.com`: *let me use X for work, but stop me when I drift into the feed.*

The [README](README.md) describes the product. This document defines the first build, not features already shipping. The test is whether someone can reply to customers uninterrupted, get a timely “no” when they start scrolling, and regain access without asking a model for permission.

## What ships

- One active commitment, written in the user's words, with work exceptions and an explicit grant for reminders and an optional temporary block.
- One supported surface: X in regular browsing in one Safari profile. No native X app, other browsers, iOS, desktop recording, or system-wide filtering.
- One real intervention: a reversible interaction shield over X, including already open tabs. No closing tabs, discarding drafts, or claiming a network-level block.
- One inference connection at a time. No OpenNag backend, account, model catalog, or activity dashboard.

Safari gives us a signal a desktop app alone would struggle to see: the same tab can change from a reply editor to an endless feed without a window switch. The price is a small amount of JavaScript and a site integration that can break when X changes its UI.

## Components

Use one Xcode project with a SwiftUI host app and a Safari Web Extension target. Share Swift source files between targets. Split out packages only when a second implementation needs them.

```text
macOS app (SwiftUI)                      Safari extension (JavaScript)
  commitment, permissions, endpoint       X tab: observe + render reminder/shield
  pause, revoke, emergency release          ↕
           │                              background: tab identity + fan-out
           │                               ↕ native messaging
           └── shared local state ────── Swift extension handler
                                          ├─ build minimal context
                                          ├─ request one model proposal
                                          └─ validate + commit local decision
```

| Owner | Responsibility |
| --- | --- |
| Host app | Show the exact grant and data disclosure before enabling. Let the user edit or revoke either without inference. |
| Content script | Read only the permitted X page. Summarize visible activity, show interventions, and report whether the shield actually mounted. Never receive provider credentials. |
| Extension background | Derive tab and origin from browser APIs, route observations, and reconcile all matching tabs with local state. Treat page content as untrusted. |
| Swift handler | Own the model request, strict decoding, policy checks, and local state transitions. Return a bounded UI instruction, never executable model output. |

The handler serves requests; it is not a persistent daemon. No decision yet on polling, event triggers, or model-requested follow-ups. Whichever scheduler we choose must preserve the same contracts below.

## The unit of authority: a commitment

Example of what the user confirms, not a configuration file they have to write:

```yaml
goal: Stop me from mindlessly scrolling on X while I work.
exceptions: Customer replies, research, and publishing are fine.
scope: https://x.com
actions: [remind, shield]
maxShieldMinutes: 15
```

The user starts and stops supervision explicitly. The MVP doesn't infer working hours. Free text describes intent; it never grants a capability. The model cannot edit the commitment, expand the site list, or set its own time limit.

Keep a revision for the grant and inference consent. Editing either, pausing, or revoking invalidates outstanding requests. Store the confirmed settings, revision, and any active shield's absolute expiry in an App Group container. Use a coordinated read–check–write across the app and extension so a late decision cannot overwrite a revocation. Store credentials in a shared Keychain access group.

Keep only a bounded recent activity summary and the last intervention in session memory. If that context is lost, start fresh. Don't reconstruct history by saving browsing logs.

## One decision, end to end

1. **Observe.** Only count activity in the focused, visible X tab. Identify feed, thread, editor, messages, or unknown; summarize active time, scrolling, composing, and transitions. Detect same-tab navigation. Never read drafts, DMs, cookies, or keystrokes. If the page is unrecognizable, report `unknown`.
2. **Assess.** Send the goal, relevant exceptions, permitted actions, recent summary, and response to the last reminder to the selected model. Attach the grant revision, tab identity, and current activity generation locally to the request. A change of task or tab invalidates the observation.
3. **Decide.** The model may propose `allow`, `ask`, `remind`, or `shield`. The local policy can reject or reduce the proposed action, never escalate it. Unclear evidence warrants a question or silence.
4. **Act.** Recheck the current grant, tab, origin, activity, and expiry immediately before committing. A shield requires a delivered reminder and fresh evidence of continued off-goal behavior in that episode. A request for “five more minutes” alone isn't evidence. Never shield over an active editor or on unknown page state.
5. **Verify.** Confirm the intervention appeared. If the user returns to work, end the episode. If the reminder was ignored, include that fact in the next assessment. Failure to render is not a successful block.

Example model response:

```json
{
  "assessment": "off_goal",
  "action": "shield",
  "reason": "continued_feed_browsing",
  "minutes": 10
}
```

Use closed sets for assessment, action, and reason. Only `off_goal` can justify a shield. Reject invalid combinations, unknown fields, and durations outside the grant. Render local copy keyed by reason. The response cannot supply a URL, script, selector, or device command.

**An important limitation:** scrolling patterns alone cannot tell customer research from entertainment. Ask for context rather than guessing. The README's joke about air fryers would require content access the first build doesn't have. Measure what the coarse signals miss before requesting more data.

## Blocking and getting out

A shield is applied across the authorized X tabs, not just the tab that triggered it. Before starting a site-wide block, check every open X tab for an active editor or unknown state. If any tab cannot confirm it is safe, stay at a reminder. Keep the page in place, prevent pointer and keyboard interaction with the underlying content, and provide an accessible release control with keyboard focus. Restore interaction and focus on release. Test new tabs, reloads, and Safari's back/forward cache.

- **Exception:** “This is customer research” can change the assessment. A request for more time can be declined.
- **Override:** “End block” releases the current shield and clears the episode. A fresh reminder and new evidence are required before another block.
- **Pause or revoke:** stop observation, cancel pending work, clear the shield, and notify open tabs. Provide a local escape in the shield itself even if native messaging fails. Never require a model or network round trip to exit.
- **Expiry:** use the stored deadline, not an in-memory countdown. Reconcile on page activation, resume, and restart. Never extend an active shield automatically. If authority can't be verified, release rather than trap the user.

An extension can be disabled. The goal is enough friction to interrupt an impulse, not tamper resistance.

## Inference and privacy

Start with a single Swift client for a non-streaming, OpenAI-compatible chat completion returning JSON. Exercise it first against a user-run loopback model. The same request shape may work against a user-controlled HTTPS endpoint. No automatic fallback or redirects to a different destination.

Before enabling remote inference, show the destination and a sample of the exact fields leaving the device, including the user's own goal and exceptions. Require opt-in for that destination. Changing it resets consent. Keep page text, screenshots, raw URLs, and account identifiers out of the MVP payload. Don't log prompts, responses, or secrets.

**Private cloud is a trust guarantee, not an API format.** A custom endpoint is not automatically private. Before labeling a service private, document its data handling, what the client can verify, and who can read the request. If the guarantee requires attestation, verify the execution environment and bind the request to it before sending data. Otherwise leave that mode unavailable.

Timeouts, unavailable models, and invalid output produce no new restriction. A previously authorized shield can run to its original deadline. Release controls always work locally.

## Build order and release gates

| Step | Build | Pass condition |
| --- | --- | --- |
| 1. Prove the action | Safari extension, native bridge, shared grant, manually triggered test shield | Two open X tabs and a new tab are covered. Release, revoke, and expiry restore them without losing a draft. Verify behavior with the app closed and after sleep. |
| 2. Prove the boundary | Local policy with a stub model | A delayed result after a tab switch, edit, or revocation cannot act. Concurrent proposals cannot extend a block. Malformed or unauthorized proposals do nothing. |
| 3. Prove the judgment | Real model in observation-only mode | Replay matched examples of customer work, research, idle tabs, and feed drift. Compare with a simple time limit. Record wrong interventions and missed drift separately; inspect only volunteered examples. |
| 4. Close the loop | Enable reminders, corrections, and opt-in shields | A reminder followed by a return to work never escalates. Continued drift can lead to a verified block. Test provider failure, permission loss, and the emergency exit. Audit outbound traffic against the consent preview. |

Start with the riskiest platform assumption: can Safari reliably apply **and remove** a shield across tabs while the host app is closed? Confirm native handler request lifetime and permission-revocation behavior on real hardware before relying on them. If the action cannot be undone reliably, don't ship blocking.

The product gate is retrospective: **“Looking back, are you glad it stepped in?”** Ask about missed interventions too. If the model doesn't improve on a timer without interrupting legitimate work, revisit the signals before adding more sites or platforms.
