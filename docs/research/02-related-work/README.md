# 02 · Related work and references

## Learning from screens

- [UI-JEPA](https://machinelearning.apple.com/research/ui-intent) infers intent from UI activity. Our user supplies the intent; the unknown is when to delegate.
- [V-JEPA 2.1](https://arxiv.org/abs/2603.14482) learns dense video representations. Test whether the features retain details that distinguish similar screens.
- [GUI-JEPA](https://arxiv.org/abs/2610.36877) scores candidate GUI actions. Its use of accessibility data and its action-selection objective differ from our screen-only routing task. Test whether future-state pretraining actually improves routing.

## Deciding when to compute

- [VL-JEPA](https://arxiv.org/abs/2512.10942) studies semantic prediction and selective text decoding. Test online review timing separately from decoder savings.
- [HyperNetworks](https://arxiv.org/abs/1609.09106) motivates generating a per-intent head in R4b. Its usefulness on unseen user intents remains an open question.
- [StreamingWAS](https://arxiv.org/abs/2612.25971) and [NightWatch](https://arxiv.org/abs/2611.28947) offer comparisons for triggering and monitoring. Their benchmarks do not establish OpenNag's accuracy or device cost.

The [visual input protocol](../04-experiments/visual-input.md#test-material) lists candidate datasets and task-specific comparison results.
