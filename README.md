# OpenNag

**An AI that says no. And means it.**

OpenNag is an open-source, privacy-first AI agent for self-control. You tell it what habit you want to break and what it's allowed to do about it. OpenNag decides when to step in, even when you'd rather it didn't.

> **Project status:** Early design. The examples below describe the experience we're building. There's no installable release yet.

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

- Observe only what's needed for the commitment. A reminder about X shouldn't require access to your entire desktop.
- Keep permissions and control of your device local. A remote model can propose an action; it can't execute one on its own.
- Show what data would leave your device, where it would go, and what privacy guarantees the provider offers. Sending screenshots or sensitive context requires separate consent.
- Never silently switch to a cloud service if a local model is unavailable.

## What would you trust OpenNag to do?

Our first test is whether OpenNag can stop mindless scrolling without getting in the way of legitimate work on the same site. The question we'd ask at the end of the day is: **Looking back, are you glad it stepped in?**

Have a case where that call would be hard to make? [Open an issue](https://github.com/SPIKESPIGEL404/opennag/issues/new) with the commitment, when OpenNag should leave you alone, and what you'd let it do if you kept going.

## License

[MIT](LICENSE)
