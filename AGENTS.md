# kora_lib agent guide

## Project overview
This repository is a lightweight Lua library for FiveM-style export registration. The public API is built around a global `Kora` table that is populated by modules and exposed via the `exports` system.

## File layout
- `client/fft_hooks.lua` is the optional FFT test hook (client). Convention for Kora resources: `client/fft_hooks.lua` and `server/fft_hooks_server.lua`.
- `.workspace/patchnotes.md` and `.workspace/CHANGELOG.md` hold release notes; resources keep their version check in `server/kora_versioncheck.lua`.
- `init.lua` initializes the dynamic `Kora` namespace proxy.
- `build/initiate.lua` creates the base `Kora` table.
- `build/finalise.lua` exports each top-level `Kora` function/table to the resource environment.
- `modules/` contains feature modules, each under its own subfolder.
- `local/locales/shared.lua` defines the internal `KoraLang` helper and loads first in both realms.
- `local/` contains infrastructure modules (`locales`, `resources`, `callback`, `events`) that other modules build on — same per-folder `shared`/`client`/`server` layout and same `Kora.<module>` registration as `modules/`, just loaded from a separate tree. `modules/**` is globbed in `fxmanifest.lua`, but `local/**` is listed file-by-file instead: `local/resources` must load before `local/callback`/`local/events` (they call `Kora.resources.registry()`/`serverRegistry()` at their own load time), and a `local/**/client.lua`-style glob expands alphabetically — "resources" would sort after both. Add a new `local/` module's `client.lua`/`server.lua` to that explicit list in `fxmanifest.lua`, after `local/resources`, and its `shared.lua` to the explicit `local/*/shared.lua` entries in `shared_scripts`.
- `modules/bridge/compat/shared/provider.lua` is loaded into each consumer by `init.lua`; this keeps
  provided export aliases owned by the resource that registered them.

## Conventions
- Use one module per folder inside `modules/`.
- Keep module names lowercase and namespaced under `Kora.<module>`.
- Exported functions should be attached to the module table, for example `Kora.stream.loadModel`.
- Prefer simple, explicit Lua APIs with doc comments.
- Validate arguments early and fail with clear assertions.
- Keep utility functions small and deterministic.

## Module registration pattern
A module should be defined like this:

```lua
function Kora.stream.loadModel(model, cb)
    -- implementation
end
```

`Kora.<module>` does not need to be initialized manually. The `__index` metatable on `Kora` (`build/initiate.lua`) auto-creates the module table the first time it's referenced.

The finalization step automatically converts each module entry into an exported function name like `stream_loadModel` when the build script runs.

## UI conventions

All NUI is **headless**:
- The NUI page renders nothing and holds no input/mouse focus by default. It only becomes visible/focused in direct response to an explicit message from Lua, and must give up focus the instant that interaction ends.
- Prefer world-space/game-input interaction (raycasts, `RegisterKeyMapping`, scroll wheel) over NUI mouse focus wherever focus would otherwise fight the player's camera control — e.g. `modules/zones`' in-world creator places points by aiming + a keypress rather than clicking through a menu.
- Every module that talks to the NUI goes through `Kora.nui.*` (`modules/nui/`) rather than calling `SendNUIMessage`/`RegisterNUICallback` directly, so focus handling and the message contract stay in one place.

### UI (`web/`) layout
The NUI frontend is a React app under `web/`, built with Vite to `web/build/` (source in `web/src/`). `web/build/` is committed — FiveM serves it statically, there's no build step at resource-start time — while `web/node_modules/` is not. Rebuild with `pnpm install && pnpm build` inside `web/` after any UI change and commit the result.

The NUI has exactly one permanent theme (dark) — it's a fixed game overlay, not a user-configurable app, so there's no light/dark toggle to serve (`web/src/styles/globals.css`). Every `Kora.nui.request` call carries a random per-request token the NUI must echo back in its response (`web/src/lib/fetchNui.ts`'s `respondToNui`) — see `modules/nui/AGENTS.md` for why.

The palette and token derivation live in the standalone `kora_theme` resource.
`modules/theme` permanently forwards the legacy `Kora.theme` API to kora_theme;
kora_lib must not introduce a second palette or token implementation.

### ox_lib host

`compat/ox_lib/` is the vendored ox_lib 3.39.0 surface (LGPL). `compat/ox_lib/host.lua`
loads it in a sandbox after the modules and before `build/finalise.lua`, and is the
only file that registers `ox_lib` exports. A consumer's `@ox_lib/init.lua` is NOT rewritten:
FXServer resolves `@name/file` includes and `dependency` lines through `provide` (checked on
artifact 38781), so it loads kora_lib's `init.lua`, which detects that chunk name
(`debug.getinfo(...).source` is `@@ox_lib/init.lua`) and loads `compat/ox_lib/init.lua`.
`lib.checkDependency('ox_lib', ...)` compares against `ox_lib_version` in `fxmanifest.lua`
(the name ox_lib reports kora_lib's own `version`). `server/ox_patcher.lua` is the first server
script and rewrites only includes whose path differs in kora_lib. Do not add a second
`provide 'ox_lib'` or call `provideExport('ox_lib', ...)`
outside `host.lua`. Native consumers must not receive `lib` unless they include `@ox_lib/init.lua` or their manifest has
`kora_compat` listing `ox` (or the older `kora_ox_compat 'yes'`).

Write grants: FXServer only accepts `add_filesystem_permission` while server.cfg runs, so the
patcher keeps its grants in the generated, gitignored `grants.cfg` (kora_lib's own folder, the only
place it may write) and server.cfg runs `exec resources/[kora]/kora_lib/grants.cfg` above the ensure
lines. That file is executed as server commands: it must only ever contain lines rendered by
`Patcher.renderGrants` (validated names, no `;` or quotes).

### Manifest patcher shims

The same patcher rewrites `@qb-core/shared/*.lua` and `@qb-core/config.lua` to
`compat/qb-core/` (forwarders onto kora_core's QBCore compat; `locale.lua` runs kora_core's
`Locale` class in the consumer) and `@PolyZone/{client,BoxZone,CircleZone,ComboZone,EntityZone}.lua`
to `compat/PolyZone/` (over `Kora.zones`). `@oxmysql/lib/MySQL.lua` and `@mysql-async/lib/MySQL.lua`
go to `@kora_sql/lib/MySQL.lua` and `dependency 'oxmysql'`/`'mysql-async'` to `kora_sql` (no token;
`lib.checkDependency` aliases `oxmysql` to kora_sql), so no oxmysql/mysql-async placeholder resource exists. `compat/PolyZone/relay.lua` is the only server file
there and registers the `TriggerZoneEvent` export and net event. Unmapped `@qb-core/...` and
`@PolyZone/...` paths stay untouched and are warned once per resource and path.

One marker, `kora_compat 'ox,qb_locale,qb_shared,polyzone'`, records the shims. `init.lua` reads it
once (a single `GetResourceMetadata` per key, falling back to `kora_ox_compat 'yes'` as `ox`) and loads
only the matching files. Rules: no threads, ticks or polling in the patcher or the shims' load path;
nothing is built until first use; a manifest that names none of `ox_lib`, `@qb-core/`, `PolyZone`,
`oxmysql`, `mysql-async` is returned unparsed. Every file the patcher can point at must exist and be listed in `fxmanifest.lua`
`files {}` (enforced by `.workspace/test/smoke/ox_patcher.lua`). Add a token to `Patcher.TOKEN_ORDER`
and the docs when adding a shim; never remove or rename an existing token.

### Legacy compat (`compat/`)
The standalone `qb-menu`, `qb-input` and `qb-minigames` resources are deprecated in favour of `Kora.nui.openMenu`/`openContextMenu`/`openRadialMenu`/`openInputDialog` and `Kora.minigames.play`. `modules/bridge/compat/qb/ui/qb-menu.lua` and `modules/bridge/compat/qb/ui/qb-input.lua` keep `exports['qb-menu']:openMenu/closeMenu` and `exports['qb-input']:ShowInput` working unmodified by translating them onto those same `Kora.nui.*` calls and registering under the `qb-menu`/`qb-input` export identities (`provide 'qb-menu'`/`provide 'qb-input'` plus the `__cfx_export_` hijack — same pattern as `kora_target/client/compat/ox-target.lua` and `kora_core/compat/*`). `modules/bridge/compat/qb/ui/qb-minigames.lua` does the same for `exports['qb-minigames']:Hacking/KeyMinigame/Lockpick/StartPinpad/Quiz/Skillbar/WordGuess/WordScramble` against `Kora.minigames.play` — see `modules/minigames/docs.md`'s "Legacy compat" section for its two documented mechanic divergences (Lockpick, Skillbar). They load after `modules/**/client.lua` (they call `Kora.nui.*`/`Kora.minigames.*`) and before `build/finalise.lua`, same ordering rule kora_core's own `compat/*` uses. See `modules/nui/docs.md`'s "Legacy compat" section for the qb-menu/qb-input field mapping and caveats.

## Bridge

`modules/bridge/bridge_init.lua` loads each configured provider folder from `Config.Bridge` and loads only its `shared.lua` plus the current realm file from `modules/bridge/modules/<area>/<provider>/`. Each adapter file assigns public methods directly to `Kora.bridge.<method>`; bridge_init loads the configured provider files during initialization. Use the area key and provider folder name from `Config.Bridge`; no provider catalog is needed. Keep export calls in these adapter files; consumers use `Kora.bridge`. Update config descriptors in both realms, types, docs, and `.workspace/standards/resource.json` when adding an area or provider. Provider functions are declared and exported from the selected module files.

## Naming guidance
- Module names should be nouns or domain names such as `stream`, `inventory`, `player`, `vehicle`.
- Function names should be camelCase, with descriptive verbs where possible.
- Avoid creating deeply nested namespaces beyond `Kora.<module>.<function>`.

## Maintenance rules
- Update the module docs when adding or removing public functions.
- Keep examples minimal and grounded in current usage.
- Prefer consistency over clever abstractions.
- Do not introduce hidden global state unless it is clearly intended and documented.

## Testing
- `.workspace/test/smoke/` has one plain-Lua smoke test file per module (`.workspace/test/smoke/<module>.lua`), covering its public `Kora.<module>` API against mocked FiveM natives. `.workspace/test/mocks.lua` holds natives shared across modules (CreateThread/Wait, RegisterNetEvent/TriggerServerEvent/TriggerClientEvent, promise, joaat, ...); natives specific to one module (e.g. `CreatePed`, `glm.vec3`) are mocked directly in that module's own smoke test file. `.workspace/test/harness.lua` is the tiny assert/report framework they share.
- Run the full suite with `.workspace/test/run.sh` (needs `lua` on PATH; set `LUA=lua5.4` etc. to pick a specific interpreter). Each file is also runnable on its own, e.g. `lua .workspace/test/smoke/zones.lua`.
- When adding a new module, add a matching `.workspace/test/smoke/<module>.lua` alongside it. When changing a module's public API, update its smoke test in the same change — don't let it silently fall out of sync with the code or its docs.md.
- `mocks.install()` returns a handle with helpers worth knowing before hand-rolling your own: `fire(name, ...)` dispatches a lifecycle event (`playerDropped`, `onClientResourceStop`), `lastEntry(entries, name)` pulls the most recent recorded event of a given name out of `triggeredServerEvents`/`triggeredClientEvents`, and `step()` resumes every still-suspended `CreateThread` coroutine once. `step()` is what makes tick-driven behavior testable at all — the mock `CreateThread` resumes each thread exactly once, so anything a `while true ... Wait() end` loop does on later iterations (zone enter/exit tracking, the cache refresh) only happens if a test asks for it.
- Two client/server files that both define the *same* `Kora.<module>.<fn>` name (e.g. `Kora.notify.send`, `Kora.callback.register`) will collide if loaded into one mocked process, since the second file's definition wins that table slot. Existing smoke tests (`.workspace/test/smoke/notify.lua`, `.workspace/test/smoke/callback.lua`) work around this by capturing a direct reference to each realm's function right after its file loads, before the other realm's file overwrites it — follow that pattern rather than assuming `Kora.<module>.<fn>` is stable across both dofiles.

## Documentation

User-facing documentation lives in `.workspace/docs/` (Markdown, published via the Kora Docusaurus site, kora_docs_next). Read `.workspace/docs/index.md` first; it links every page.

Docs layout (update the matching page when behaviour changes):
- `.workspace/docs/index.md` - hub: overview, features, documentation map.
- `.workspace/docs/installation.md` - install order, adding the proxy to a resource, step-by-step manifest walkthrough, troubleshooting start-up, optional legacy imports.
- `.workspace/docs/how-to-use.md` - how to read the API pages and make a first call.
- `.workspace/docs/commands.md` - commands and key mappings kora_lib registers.
- `.workspace/docs/api/index.md` and `.workspace/docs/api/<module>.md` - one page per `Kora` module: parameter tables, returns, examples, then "Additional notes from the module guide".
- Topic pages: `configuration.md`, `events.md`, `exports.md`, `permissions.md`, `database.md`, `dependencies.md`, `ui.md`, `performance.md`, `legacy-compat.md`, `using-the-api.md`, `troubleshooting.md`, `contributing.md`, `reference.md` (module path map) and `migration/` (ox_lib).

Feature and behaviour changes must update the matching docs in the same change. When you add, change, or remove a feature, config option, command, export, event, item, permission, or database table/column, update the matching page in `.workspace/docs/` in the same change. Keep docs accurate to the code; do not document behaviour that does not exist.

Each module's guide exists twice: `modules/<name>/docs.md` or `local/<name>/docs.md` (required by `.workspace/test/smoke/api_contract.lua`) and its published page `.workspace/docs/api/<name>.md`, which is what the documentation site imports. Change both in the same commit and keep their content in step. `.workspace/docs/reference.md` must keep listing `/reference/<name>/` for every module (the smoke test reads it).

Docs live in `.workspace/docs/`, internal notes in `.workspace/notes/`.

Docs rules: plain Markdown with `title`/`sidebar_position` front matter (no `id`/`slug`), relative links only between docs pages, assets inside `.workspace/docs/`, fenced code blocks with a language, and no raw `<`, `>`, `{`, `}` outside code (pages are parsed as MDX). The release version comes from `fxmanifest.lua`'s `version` field.

## Shared contribution standards

Read [CONTRIBUTING.md](.github/CONTRIBUTING.md) before editing. Humans and agents follow
the same Kora standards and self-contained local Lua checks. Preserve the domain
constraints above and in module guides; record policy conflicts explicitly.

Copyright © 2026 Kora Framework (new contribution guidance).
