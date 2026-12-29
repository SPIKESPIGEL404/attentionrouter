# OpenNag

**An AI that says no. And means it.**

OpenNag is an open-source, privacy-first AI agent for self-control. You tell it what habit you want to break and what it's allowed to do about it. OpenNag decides when to step in, even when you'd rather it didn't.

> **Project status:** Native macOS MVP and iOS 27 prototype, built from source. A [wired iPhone test](development/acceptance.md#ios-device) confirmed background sampling, GPT inference through a Mac, a local notification and a reply carried into subsequent reviews. **Gentle** mode can ask a question or offer a dismissible reminder. The refusal and blocking in the story below illustrate a future policy.

## The first version

Set a commitment in your own words, including any exceptions. For example, “When I'm studying, let me watch tutorials but remind me if I drift into entertainment.” Choose a display and start supervision. OpenNag observes the **entire display**, so it can follow the task across apps.

Every 10 seconds, the agent checks whether it can review a few recent screenshots. The model can stay quiet, ask for context, or remind you. You can reply, dismiss it, or stop supervision at any time. Your commitment carries over to the next session; screenshots and conversation history don't.

OpenNag is the reference application for [AttentionRouter](../README.md). The [router study](research/04-experiments/README.md) will compare alternatives to this fixed schedule.

## Run locally

Use macOS 26 or later with Swift 6.3 and the macOS SDK (Xcode Command Line Tools are enough). No third-party packages are required. Run commands from the repository root.

```sh
make check
make run
```

`make check` builds and verifies an ad-hoc signed `apps/opennag/.build/OpenNag.app` and runs offline checks with synthetic inputs. `make run` opens the app. **Preview reminder** works without screen access or an API key. After picking a display, **Test locally · 60s** checks capture and estimated process power without saving or uploading images. This local test needs no API key.

1. Enter a commitment and optional exceptions. Click **Choose display** and grant macOS Screen Recording access so OpenNag can exclude its own windows. Reopen if prompted, then select **one entire display** with the system picker.
2. Enter an OpenAI API key. Saving or starting stores the key in Keychain and the commitment and observation preference in local settings. Use **Forget key** to remove the credential.
3. Review the sharing terms and opt in for this session. **Observe only** runs the same paid reviews without showing reminders. It still sends screenshots.
4. Click **Start watching**. The menu bar bell shows status and controls. Pause or stop to end capture, clear session history, and cancel pending reviews. To resume, choose the display and confirm sharing again.

The MVP uses OpenAI `gpt-4.1-mini` at `api.openai.com`. Each 10-second review can send up to four full-display screenshots, relative timestamps, the commitment, exceptions, and recent interactions. **API charges apply** (up to 360 reviews per hour). OpenNag sets `store: false`; provider-side [retention rules](https://platform.openai.com/docs/guides/your-data) still apply. It never changes providers automatically.

See the [current MVP](development/architecture.md#mvp-decisions) and [acceptance procedure](development/acceptance.md).

## iOS 27 · Xcode

Open `apps/opennag/OpenNag.xcodeproj` in Xcode 27, select **OpenNag**, choose a destination and press **⌘R**.

- **Physical iPhone:** select your Team in Signing & Capabilities. Choose **Live → Test locally · 60s**, share the entire display in the system picker, then switch apps. Return to see the total and background frame counts and longest interval. No API key or uploads are needed. See [device checks](development/acceptance.md#ios-device).
- **Live cloud reviews:** edit the commitment, provide an OpenAI API key, opt in for this session and tap **Start live review**. After sharing the entire display, switch apps. The same paid 10-second reviews described above run only in the background. **Observe only** still uploads screenshots. Otherwise allow notifications and open OpenNag to read, reply or dismiss. Pause or stop to end sharing.
- **Simulator or device:** **Play sample** replays a scripted example offline. **My screenshots** reviews 2–4 ordered images with an API key and consent. Backgrounding clears the replay. The iOS 27.3 simulator lacks ScreenCaptureKit, so **Live** is absent. See [simulator checks](development/acceptance.md#ios-simulator) for **⌘U** and the synthetic GPT subscription pilot.

## “Just five more minutes.”

**You:** I need X for work, but I keep losing afternoons to the feed. Stop me when I start scrolling aimlessly.

**OpenNag:** I'll leave you alone when you're doing research or talking to customers. If a reminder doesn't work, can I block X for up to 15 minutes?

**You:** Deal.

That afternoon, you spend 20 minutes replying to customers. OpenNag stays quiet. Then you drift into the feed.

**OpenNag:** You opened X to answer a pricing question. We're now six posts into a debate about air fryers.

**You:** Just five more minutes.

**OpenNag:** No. You asked me to stop you here.

*OpenNag blocks X for 15 minutes.*

## You set the goal. OpenNag makes the call.

A timer would have interrupted the customer conversation. A blocklist would have kept you from opening X in the first place. The hard part is noticing when the reason you opened an app stops being the reason you're still there.

That's the judgment you delegate to OpenNag. You don't have to define how many minutes, clicks, or scrolls count as a distraction.

- **You define the commitment.** Describe the behavior you want to change, the exceptions that matter, and the actions you'll allow.
- **OpenNag decides when to act.** It can stay quiet, ask for context, challenge an excuse, or temporarily block access. If the evidence is unclear, it should ask or hold off.
- **Your commitment carries more weight than an impulse.** OpenNag can turn down “five more minutes.” It should also listen when you point out that the air fryer company is your customer.

OpenNag doesn't decide what you should work on, set your priorities, or demand progress reports. You manage your life. You delegate a specific piece of self-control.

## What “no” means

Asking for an exception and withdrawing permission are different things. OpenNag can refuse an exception. **It can't refuse to give up its authority.**

If you authorize a 15-minute block on X, OpenNag can't turn it into an hour or start blocking Reddit. You can correct a mistake, pause supervision, change a commitment, or revoke access. An emergency exit must always be available.

OpenNag is for commitments you make for yourself. It isn't a way to monitor or control someone else.

## Privacy comes first

You should be able to choose where inference runs: **on your device**, **on infrastructure you control**, or **through a private cloud inference service**.

Whichever you choose, the same principles apply:

- Show the capture scope before starting. Full-display capture includes unrelated windows, private messages, and notifications on that display, even for a commitment about one site.
- Keep permissions and control of your device local. A remote model can propose an action; it can't execute one on its own.
- Show what data would leave your device, where it would go, and what privacy guarantees the provider offers. Sending screenshots or sensitive context requires separate consent.
- Cloud inference is an option from the first prototype. Sending screenshots requires explicit permission. Never silently switch providers.

## What would you trust OpenNag to do?

Our first test is whether OpenNag can stop mindless scrolling without getting in the way of legitimate work on the same site. The question we'd ask at the end of the day is: **Looking back, are you glad it stepped in?**

Have a case where that call would be hard to make? [Open an issue](https://github.com/SPIKESPIGEL404/attentionrouter/issues/new) with the commitment, when OpenNag should leave you alone, and what you'd let it do if you kept going.
