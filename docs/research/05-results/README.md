# 05 · Results

## What the pilots established

| Pilot | Observation | Scope |
| --- | --- | --- |
| [Visual input on Apple M4](../../development/acceptance.md#first-visual-pilot--apple-m4) | Four ordered frames: 8/8 expected actions. Last frame alone: 6/8. | Eight synthetic cases, one run per condition; no comparison of review schedules. |
| [macOS capture](../../development/acceptance.md#capture-and-energy) | 60 callbacks in 60.2 seconds; longest gap 1.0 second. | One display on AC power, capture only. |
| [iPhone 16 feedback run](../../development/acceptance.md#ios-device) | Six validated reviews, 2.729 s mean round trip. One reply appeared in all five subsequent requests. | GPT via USB and a Mac. A separate attempt ended before the first frame. |

## Held-out evaluations

**Pending.** No learned or program-based router has been benchmarked. Report each arm against its own control, including failed runs and unsupported device/model combinations. Link each row to a [run record](../08-reproducibility/README.md).

| Routing run / arm | Opportunities | Timely / missed | Calls/hour | Delay p50/p95 | Energy/hour | False interventions/hour |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| R0 baseline | — | — | — | — | — | — |

| Visual run / arm | Device / model | Episodes | Precision / recall | False alerts per hour | Delay p50/p95 | Energy / peak memory |
| --- | --- | ---: | --- | ---: | --- | --- |
| A/B comparison | — | — | — | — | — | — |

Report denominators and uncertainty across independent sessions. Never count overlapping frames as independent trials. Record interpretation and decisions in [Discussion](../06-discussion/README.md).
