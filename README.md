# agent-client-protocol

A Haskell library for the [Agent Client Protocol](https://agentclientprotocol.com)
(ACP): the JSON-RPC protocol that editors and other clients use to drive
coding agents over stdio.

Status: work in progress. Nothing is on Hackage yet.

## What is in it

- `ACP.Types`: the protocol messages of schema v1, with JSON instances.
- `ACP.Method`: the methods as a GADT, indexed by the side that answers
  them and by their request and response types.
- `ACP.JsonRpc`: JSON-RPC 2.0 messages and newline framing.
- `ACP.Connection`: a typed, two-way connection. Both sides can send
  requests at the same time (an agent asks for permission in the middle of
  a prompt turn).
- `ACP.Client`: start an agent as a subprocess and drive it.

```haskell
import ACP
import System.Process (proc)

main :: IO ()
main =
  withAgentProcess (proc "some-agent" ["--acp"]) defaultClientHandlers $ \agent -> do
    Right _ <- initialize agent (initializeRequestFor defaultClientHandlers)
    Right s <- newSession agent (NewSessionRequest "/abs/path" [])
    r <- prompt agent (PromptRequest s.sessionId [TextBlock (TextContent "hi")])
    print r
```

The types cover the stable core of the protocol. The rest (terminals,
session modes, `session/load`, authentication) is in [TODO.md](TODO.md).

## Build

```sh
nix develop
cabal build
cabal test
```

## Licence

MIT. The vendored schema in `schema/` is Apache-2.0; see
[schema/README.md](schema/README.md).
