# Contributing to kora_lib · Kora Framework

Humans and agents use the [shared Kora Framework contribution standards](https://github.com/KoraFiveM/kora_docker_dev/blob/main/CONTRIBUTING.md)
(revision **2026-11-12.2**) and the self-contained [local Lua tooling guide](../.workspace/standards/README.md).
Read this resource's README where present, AGENTS.md and relevant module guides first.

For new and relevant changed code: use four spaces, camelCase and StyLua's single-quote/120-column
style; keep transport handlers thin, server authority explicit, and compatibility adapters
on the owning implementation. Reuse Kora Framework APIs and validators; place generic mechanics in
kora_lib and domain rules with their owner. Document public APIs, yielding/failure behavior
and cleanup. Keep comments brief and focused on public contracts or non-obvious behavior; do not
repeat the code in prose. Keep unrelated reformats and restructuring separate.

## Diagnostic logging

Use the [shared logging API and rollout guide](../modules/logging/docs.md) for
new diagnostics. Choose stable event names and the appropriate severity; use
structured, minimal fields and operation IDs. Never include credentials, raw
network payloads, SQL parameters or full player objects. Check `isEnabled`
before constructing expensive fields. Preserve domain audit persistence.
Legacy logging calls remain supported; resource migration is independent.

## Local commands

Install the pinned StyLua/LuaLS releases from the local tooling guide and Python 3.10+.
Run from this repository root:

```sh
python3 .workspace/tools/lua_quality.py list
python3 .workspace/tools/lua_quality.py check
python3 .workspace/tools/lua_quality.py lint
python3 .workspace/tools/lua_quality.py check local/callback/server.lua
python3 .workspace/tools/lua_quality.py format local/callback/server.lua
```

Formatting requires explicit targets. Check/lint never rewrite source; full-resource
checks expose existing debt and may fail before your change. Fix introduced findings,
report pre-existing failures, and use `--realm client` or `--realm server` for focused diagnostics.
Add new Lua files to `.workspace/standards/resource.json` with their actual realm and update the
runtime manifest where needed. No pipeline enforcement or automatic hooks are installed.

## Behavior tests

- `bash .workspace/test/run.sh` (follow the local guide for interpreter/dependency requirements).

Add focused regression coverage for meaningful rules, public contracts, adapters and
failure/lifecycle paths. State in-game checks separately. Update matching docs in the
same change, inspect the diff, and report what passed, failed or was not run.

## Local constraints and policy reconciliation

Local/module AGENTS.md constraints remain binding. The shared manifest policy
requires explicit ordering where it matters; kora_lib's existing order-independent
module globs remain supported. Older local wording that says every manifest must
be non-globbed does not require rewriting unrelated manifests. LuaLS CLI contexts
are isolated even when an existing smoke test intentionally loads both realms.

Preserve Kora Framework module registration, consumer-local helpers and headless NUI ownership. Refresh public API definition snapshots when changing types.lua.


Changes belong to this resource repository, separately from Docker setup and docs-site
changes. Shared tooling is a local snapshot; do not introduce a dependency on the setup
checkout. Keep resource-specific inventory and definitions when refreshing the snapshot.

`types.lua` is annotation-only, not runtime source. It is excluded from runtime
inventories because its realm-filtered snapshot is already loaded as a declaration
library. Refresh and review those snapshots when changing this public type surface.

---

Copyright © 2026 Kora Framework.
