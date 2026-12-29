# Engineering decisions

These decisions guide development. See [architecture](architecture.md) for what runs today and [research](../research/03-method/README.md) for alternatives still under evaluation.

## D001 · Start with user-defined intent

The user defines what matters, exceptions and permissions. The engine chooses when to review evidence. This gives each routing decision a stated goal against which we can evaluate it.

## D002 · Separate routing from intervention

System 1 chooses `WAIT` or `DELEGATE`. Waiting already continues observation. Delegating asks System 2 to reason, and a useful review can end in silence. This lets us measure missed review opportunities separately from unwanted reminders.

## D003 · Compile once per intent revision

System 2 translates a standing intent into a reusable specification so the local router need not reinterpret the whole request on every frame. It can propose revisions from feedback, but cannot change the user's grants. The choice of compilation backend remains open.

## D004 · Keep local inference portable

Use Rust for new production local-model logic, Python for experiments and training, and Swift for Apple platform integration. This lets the runtime share model behavior across platforms while the host owns capture and permissions.
