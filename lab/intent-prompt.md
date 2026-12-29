# Intent compilation experiment: sustained evidence

Use this prompt with the [synthetic intent](../benchmarks/feed/intent.txt). Compare the output to the [handwritten program](../benchmarks/feed/program.json) before replay. Record the compiler model and prompt revision separately. The offline benchmark does not contact a model.

```text
Translate the user's request into one sustained-condition check.
Available boolean signal: feed_scrolling (scrolling a recommendation feed).
Return only JSON: {"signal":"feed_scrolling","for_ms":<positive integer>}.
Use the continuous duration explicitly stated by the user, converted to milliseconds.
If the request needs other signals, exceptions, visit counting, or has no exact
duration, return null. Never infer a new condition or grant an action.

User request:
{{intent}}
```
