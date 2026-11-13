# TODO

## Now: write the bodies

The scaffold type-checks; every body is `undefined`. A suggested order,
each step with the tests that turn green:

1. `ACP.JsonRpc`: error codes, the instances, framing. (`ACP.JsonRpc` tests)
2. `ACP.Types`: the JSON instances, from the plain records to the tagged
   unions. (`ACP.Types` tests)
3. `ACP.Method`: names, `withMethodJSON`, the `KnownSide` lists, lookup.
   (`ACP.Method` tests)
4. `ACP.Connection`: `handleTransport`, then `withConnection`, `request`,
   `notify`. (`ACP.Connection` tests; the permission-in-a-prompt test is
   the one that catches a deadlock)
5. `ACP.Client`. (`ACP.Client` tests; then try a real agent)

Run one group with `cabal test --test-options='-p "ACP.JsonRpc"'`.

## Later: the rest of schema v1

Add each as a type in `ACP.Types`, a constructor in `ACP.Method`, and a
fixture plus a test.

- `authenticate`, and typed `authMethods`
- `session/load` (needs the `loadSession` capability)
- `session/set_mode`, and the `current_mode_update` update
- `terminal/*` (create, output, release, wait_for_exit, kill)
- `_meta` on every type
- The other content blocks: `image`, `audio`, `resource`
- The unstable methods (`session/list`, `session/resume`, and others):
  decide whether to put them behind a module of their own
- `$/cancel_request`

## Later: the agent side

- `ACP.Agent`: the mirror of `ACP.Client`, for an agent written in Haskell
  (serve on stdin and stdout).

## Before Hackage

- Haddock for every export, and a module overview in `ACP`.
- An example program in `examples/`.
- Check the upper bounds with `cabal outdated`.
