# AttentionRouter research notebook

## Abstract

Can a large model compile a standing intent into a local strategy that requests fewer reviews without missing time-sensitive events? We plan to compare explicit temporal programs and neural routers on the same screen timelines. OpenNag supplies a fixed-interval baseline. Its device pilots demonstrate the review loop; the routing comparison is pending.

This notebook follows a paper-style reading order informed by the [ICLR author guide](https://iclr.cc/Conferences/2026/AuthorGuide). The folders are our working convention, not an official submission template.

| Section | What to record |
| --- | --- |
| [01 · Introduction](01-introduction/README.md) | Problem, motivation and testable hypotheses |
| [02 · Related work](02-related-work/README.md) | Prior results, references and differences in task or evidence |
| [03 · Method](03-method/README.md) | Shared inputs, competing approaches and feedback loop |
| [04 · Experiments](04-experiments/README.md) | Controls, datasets, metrics and decision rules for [routing](04-experiments/README.md) and [visual input](04-experiments/visual-input.md) |
| [05 · Results](05-results/README.md) | Measurements, uncertainty and negative results, keyed by study and arm |
| [06 · Discussion](06-discussion/README.md) | Limitations, competing explanations and conclusions justified by evidence |
| [07 · Ethics](07-ethics/README.md) | Consent, data handling and risks to participants |
| [08 · Reproducibility](08-reproducibility/README.md) | Run records, artifact versions and replication instructions |

For a new study, specify the comparison and scoring rules in **04** before testing. Link its run record in **08** and report measurements in **05**. Put interpretations in **06** and adopted engineering decisions in [development](../development/README.md).
