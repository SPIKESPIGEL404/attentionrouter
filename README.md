# AttentionRouter

**When should a personal AI take a closer look?**

You ask an AI to notice when you keep checking a feed. One minute of continuous scrolling and six short visits can look identical in a screenshot. A useful router needs to know what you asked for, what happened over time and what the AI has already reviewed.

AttentionRouter explores a **Personal Attention Engine (PAE)** that acts on intents you define. A larger model compiles the intent once per revision. During an authorized session, a small local router chooses whether to keep observing (`WAIT`) or request a closer review (`DELEGATE`). A review can still end in silence.

## What's here

- **Reference application:** [OpenNag](docs/opennag.md), a self-control agent for macOS and iOS 27. Its fixed 10-second review schedule gives us a baseline for comparing routers. A [wired iPhone pilot](docs/development/acceptance.md#ios-device) verified background sampling, GPT review through a Mac, a notification and a reply carried into later reviews.
- **Under study:** [Attention Programs and Neural Compilation](docs/research/03-method/README.md). We'll compare explicit timing rules, a shared intent-conditioned model and generated per-intent decision heads on the same timelines. No router has been selected or deployed.

## Run OpenNag

On macOS 26 or later with Swift 6.3 and the macOS SDK, run from the repository root:

```sh
make check
make run
```

**Preview reminder** and **Test locally · 60s** need no API key. Live cloud reviews can send up to four full-display screenshots per review and incur API charges. **Observe only** still uploads images. See the [macOS setup](docs/opennag.md#run-locally) and [iPhone and simulator instructions](docs/opennag.md#ios-27--xcode).

## Documentation

| [Development](docs/development/README.md) | [Research](docs/research/README.md) |
| --- | --- |
| [Architecture and runtime boundaries](docs/development/architecture.md) | [Research questions](docs/research/01-introduction/README.md) |
| [Engineering decisions](docs/development/decisions.md) and [roadmap](docs/development/roadmap.md) | [Experiment design](docs/research/04-experiments/README.md) |
| [Acceptance checks](docs/development/acceptance.md) | [Evidence and open measurements](docs/research/05-results/README.md) |

[MIT license](LICENSE)
