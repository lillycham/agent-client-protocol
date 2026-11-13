# Vendored ACP schema

`v1/schema.json` and `v1/meta.json` are copies of the JSON schema of the
Agent Client Protocol, schema release 1.31.0, from
<https://github.com/agentclientprotocol/agent-client-protocol> (`schema/v1`).

The library does not read these files at build time. They are here as the
reference for `ACP.Types`, and `test/MethodTests.hs` checks the method names
against `meta.json`.

## Licence

These two files are licensed under the Apache License, Version 2.0, by the
authors of the Agent Client Protocol. The full text is in `LICENSE` in this
directory. The rest of this package is MIT (see `../LICENSE`).

To update: copy the two files from a new `schema-v1.x.y` tag, change the
version above, and add a line to `../CHANGELOG.md`.
