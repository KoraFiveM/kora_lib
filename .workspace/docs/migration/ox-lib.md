---
title: ox_lib compatibility
sidebar_position: 1
---

# ox_lib compatibility

kora_lib hosts the ox_lib 3.39.0 surface, pinned to official Overextended
commit
[`b8f5a043`](https://github.com/overextended/ox_lib/tree/b8f5a04351b1d427e0e112150d36094e9889ec7b)
(2026-09-04). Do not start a separate resource named `ox_lib`. kora_lib provides
that name, and a real `ox_lib` folder is refused at startup.

Existing resources can keep this import:

```lua
shared_script '@ox_lib/init.lua'
```

That import is left as it is. kora_lib has `provide 'ox_lib'`, and FXServer
resolves `@name/file` includes through `provide`, so the line loads kora_lib's
`init.lua`. It sees that it was included as `@ox_lib/init.lua` and loads the ox
consumer. The manifest is not written, and no grant is needed. Resources patched
by an earlier kora_lib (`@kora_lib/init.lua` with `kora_compat 'ox'`, or
`kora_ox_compat 'yes'`) keep working through the marker. Native resources that
import `@kora_lib/init.lua` without the marker do not get `lib` or `cache`.
kora_lib's boot patcher still rewrites the includes whose path differs; see
[Manifest imports and the boot patcher](../legacy-compat.md).

Patched resources keep using `lib`, `cache`, `SetInterval`, `ClearInterval`, and
`exports.ox_lib` without source changes. Start `kora_lib` before other resources:

```text
kora_theme
kora_lib
consumer resources
```

The patcher is the fallback when that order is wrong. It rewrites stopped
resources, refreshes once, and restarts a resource that had already started.
Set `kora_ox_patcher` to `false` to disable rewriting. `kora_ox_patcher_ignore`
is a comma-separated list of resource names to leave alone. `kora_lib` is
always skipped.

## Start order and ox_lib identity

Full start order when the compatibility layer is in use:

```text
kora_theme
kora_lib
kora_sql
consumers       (ox_inventory, ...)
```

There is no `oxmysql` placeholder resource. The patcher rewrites
`@oxmysql/lib/MySQL.lua` to `@kora_sql/lib/MySQL.lua` and `dependency 'oxmysql'`
to `kora_sql`, and `lib.checkDependency('oxmysql', ...)` passes while kora_sql is
started.

kora_lib provides `ox_lib` once. `compat/ox_lib/host.lua` is the only file that
registers those exports, via `Kora.compat.provideExport`. Vendored handlers for
`ox_lib:*`, `__ox_cb_*` and `__ox_notify_*` live only under `compat/ox_lib/`.
`.workspace/test/smoke/ox_identity_guard.lua` enforces that.

A resource that does not import ox_lib, and therefore was not patched, sees
`GetResourceState('ox_lib')` as `missing`: there is no resource by that name.
Only a patched resource wraps that call. An `onResourceStop` handler in another
resource that listens for `ox_lib` does not run when kora_lib stops.

## Architecture

FXServer resolves `@ox_lib/init.lua` through `provide 'ox_lib'` when no resource
named `ox_lib` runs, so that import is used as it is. For the `@ox_lib/` files
whose path differs in kora_lib, the patcher rewrites the manifest on disk, keeps a one-time
`fxmanifest.lua.kora-orig` backup, and replaces the file through a temporary
name. `kora_ox_unpatch` restores those backups from the server console.
There is no `ox_lib` resource. A folder with that name is refused. `dependency
'ox_lib'` in any form is satisfied by kora_lib's `provide` and left as it is.
`provide 'ox_lib'` in another resource is removed, because kora_lib is the only
provider. Preload keys `ox_lib` and `ox_libs` stay; the loader reads them (and the
`kora_ox_lib`/`kora_ox_libs` names earlier kora_lib versions wrote). The name
`ox_lib` reports kora_lib's own version, so the hosted `lib.checkDependency('ox_lib', ...)`
compares against `ox_lib_version '3.39.0'` from kora_lib's manifest instead. Any other `@ox_lib/file` import is
rewritten to
`@kora_lib/compat/ox_lib/file`, with a warning if that file is not in the
vendored tree.

The vendored modules, collections,
callbacks, cache, zones, points, streaming helpers, vehicle properties,
locale files, settings, ACL, hooks, and other non-UI behavior are the pinned
upstream implementation.

The browser-facing alert, context, input, list menu, notification, progress,
radial, skill-check, TextUI, clipboard, and focus contracts are forwarded to
`Kora.ox` in kora_lib. This preserves a single NUI document, composable focus
leases, and owner-scoped cleanup instead of running a second permanent UI.
The bridge retains the original consuming resource name so stopping one script
only removes that script's registrations and active interactions.

## Compatibility guarantees

- All 50 resource-owned ox_lib 3.39.0 exports are present in their correct
  client/server realms.
- The upstream lazy module names and manifest metadata imports remain valid.
- UI registries, return values, live menu callbacks, cancellation, non-closing
  options, progress circles, temporal fields, nested radial state, and
  per-resource lifecycle cleanup are translated at the provider boundary.
- Existing kora_lib APIs are unchanged; the ox bridge is additive.
- Pinned-file hashes, export inventory, import behavior, provider behavior,
  Lua syntax, TypeScript types, UI tests, and startup order are checked by the
  repository test suites.

The exhaustive frozen contract and audit checklist live in
[the ox_lib 3.39.0 contract inventory](../migration/ox-lib-contract.md). When ox_lib
is upgraded, update that inventory, the pinned hash manifest, compatibility
tests, and this document together.

## Test-server caller audit

The vendored `resources/[test]` workspace had zero executable ox_lib callers
outside kora_lib and the compatibility resource when this bridge was added. A
few `kora_inventory` comments describe the upstream API for its existing adapter;
they do not execute `lib.*`. Repeat the audit with these exact patterns when a
resource is added or migrated:

```sh
rg -n -g '*.lua' -g 'fxmanifest.lua' -g '__resource.lua' \
  -g '!**/kora_lib/**' -g '!**/ox_lib/**' \
  "@ox_lib/init\\.lua|exports(\\[['\"]ox_lib['\"]\\]|\\.ox_lib)|dependency[[:space:]]+['\"]ox_lib['\"]|provide[[:space:]]+['\"]ox_lib['\"]|['\"]ox_lib:" \
  'resources/[test]'

rg -n -P -g '*.lua' -g '!**/kora_lib/**' -g '!**/ox_lib/**' \
  "(?<![.[:alnum:]_])(?:lib\\.(?:alertDialog|inputDialog|registerContext|showContext|registerMenu|showMenu|notify|progressBar|progressCircle|registerRadial|showRadialMenu|skillCheck|showTextUI|callback|zones|points|addKeybind|locale)|cache\\.(?:playerId|serverId|ped|vehicle|seat|weapon|coords|resource|game))" \
  'resources/[test]'
```

## Licensing

The compatibility resource includes its LGPL-3.0-or-later license and notice.
Pinned upstream files retain their original headers and are distributed as
source. kora_lib's provider code is a separately maintained adapter.
