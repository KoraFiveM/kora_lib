---
title: Legacy resource compatibility
sidebar_position: 15
---

# Legacy resource compatibility

kora_lib can replace several older standalone resources while consumers migrate to the native `Kora` APIs. Its manifest uses `provide` so dependency checks succeed, and its compatibility bridge registers exports under each legacy resource identity.

The shims live in `modules/bridge/compat/qb/ui/`. Compatibility providers can use
`Kora.compat.provideExport(resourceName, exportName, callable)` in either realm.
It registers the hidden CFX export event that `provide` alone does not create;
the callable may be a Lua function or a FiveM funcref. Registration executes
inside the consuming resource, so the alias handler stops with its provider
instead of surviving as a stale kora_lib-owned reference.

These bridges preserve the documented call shape, but they cannot reproduce behavior for which kora_lib has no equivalent. Review the caveats below before removing the original resource.

## qb-menu

Provided client exports:

```lua
exports['qb-menu']:openMenu(items)
exports['qb-menu']:closeMenu()
exports['qb-menu']:showHeader(items)
```

The legacy `qb-menu:client:openMenu` and `qb-menu:client:closeMenu` events are also handled. Menus render through `Kora.nui.openMenu`. Legacy Font Awesome class names are not kora_lib's Lucide icon names, so unsupported icons are dropped. See the [NUI reference](./api/nui.md) for the field mapping and dispatch rules.

## qb-input

Provided client export:

```lua
local values = exports['qb-input']:ShowInput(definition)
```

The bridge maps supported text, number, password, radio, select, and checkbox fields to `Kora.nui.openInputDialog`. Radio groups become selects, a checkbox group becomes individual booleans, and Font Awesome icons are dropped. Cancellation returns `nil`.

## qb-radialmenu

Provided client exports:

```lua
exports['qb-radialmenu']:AddOption(option, id)
exports['qb-radialmenu']:RemoveOption(id)
```

The bridge keeps a registry and opens a kora_lib radial menu from its `kora_lib_radialmenu_open` keybind (default `F1`). The `qb-radialmenu:client:AddOption` and `qb-radialmenu:client:RemoveOption` events are also handled. kora_lib's radial menu is a one-shot interaction rather than a permanently open global menu, and it does not use screen coordinates. Unsupported icon names are dropped. Nested items and standard client/server command or event actions are translated at selection time.

## qb-minigames

Provided client exports:

```lua
exports['qb-minigames']:Hacking(...)
exports['qb-minigames']:KeyMinigame(...)
exports['qb-minigames']:Lockpick(...)
exports['qb-minigames']:StartPinpad(...)
exports['qb-minigames']:Quiz(...)
exports['qb-minigames']:Skillbar(...)
exports['qb-minigames']:WordGuess(...)
exports['qb-minigames']:WordScramble(...)
```

Calls render through `Kora.minigames.play`. These legacy client-only calls do not mint a server-consumable proof; use kora_lib's authorization flow when success gates a valuable server action. Lockpick and Skillbar have documented mechanic differences. See [Minigames](./api/minigames.md) for signatures and result mapping.

## progressbar

Provided client exports: `Progress`, `ProgressWithStartEvent`, `ProgressWithTickEvent`, `ProgressWithStartAndTick` and `isDoingSomething`. The matching `progressbar:client:progress`, `progressbar:client:ProgressWithStartEvent`, `progressbar:client:ProgressWithTickEvent`, `progressbar:client:ProgressWithStartAndTick` and `progressbar:client:cancel` events are also handled. Calls render through `Kora.progressbar.start`, with control-disable options mapped to `Kora.controls` leases and props created as networked props.

## screenshot-basic

Provided client exports:

```lua
exports['screenshot-basic']:requestScreenshot(options, callback)
exports['screenshot-basic']:requestScreenshotUpload(url, field, options, callback)
```

The bridge uses kora_lib's on-demand capture path. It captures the FiveM game render target; separate CEF/NUI layers cannot be included. See [Screenshots](./api/screenshot.md) for encodings, size limits, upload behavior, and the security boundary around server filenames.

## Manifest imports through provide

kora_lib itself does not require `ox_lib`, `qb-core` shared files or `PolyZone`.
Do not start resources with those names for kora_lib's sake. A legacy manifest
can still import their files, and the `MySQL` global of oxmysql or mysql-async:

```lua
shared_script '@ox_lib/init.lua'
shared_script '@qb-core/shared/locale.lua'
client_script '@PolyZone/client.lua'
server_script '@oxmysql/lib/MySQL.lua'
```

These manifests are used as they are. FXServer resolves an `@name/file`
include, and a `dependency 'name'` line, through `provide`: when no resource
called `name` is running, it reads the same relative path from the resource
that provides `name`. kora_lib provides `ox_lib` and `PolyZone`, kora_core
provides `qb-core`, and kora_sql provides `oxmysql` and `mysql-async`. No
manifest is read or written, and no filesystem grant is needed.

| Include | Resolves to | Behavior |
| --- | --- | --- |
| `@ox_lib/init.lua` | kora_lib's `init.lua` | It sees the name it was included under and loads the hosted loader: `lib`, `cache`, `SetInterval`, `ClearInterval` and `exports.ox_lib` from the [ox_lib 3.39.0 surface](./migration/ox-lib.md). |
| `@qb-core/shared/locale.lua` | kora_core's `shared/locale.lua` | The real qb-core `Locale` class. |
| `@qb-core/shared/main.lua`, `items.lua`, `jobs.lua`, `gangs.lua`, `vehicles.lua`, `weapons.lua`, `locations.lua`, `@qb-core/config.lua` | kora_core's file at that path | Loaded by another resource, the file runs kora_lib's `compat/qb-core/` forwarder instead of kora_core's own data. That fills `QBShared`/`QBConfig` from kora_core's `qb-core` export. If kora_core is not started yet, the table is empty and a warning is printed. |
| `@PolyZone/client.lua`, `BoxZone.lua`, `CircleZone.lua`, `ComboZone.lua`, `EntityZone.lua` | kora_lib's root file of the same name | Runs `compat/PolyZone/<file>`: the PolyZone 2.6.2 API over `Kora.zones`. |
| `@oxmysql/lib/MySQL.lua`, `@mysql-async/lib/MySQL.lua` | kora_sql's `lib/MySQL.lua` | The `MySQL` global from kora_sql (server scripts only). |

`dependency 'ox_lib'`, `'PolyZone'`, `'qb-core'`, `'oxmysql'` and
`'mysql-async'` are satisfied the same way, and the `ox_lib`/`ox_libs` preload
keys are read as they are. A provided name reports the provider's state and
`version`. The hosted `lib.checkDependency` allows for that: `ox_lib` is
compared against `ox_lib_version` in kora_lib's manifest (3.39.0), and
`oxmysql` passes while kora_sql is started.

A real resource with one of these names takes precedence over the provider,
so do not run `ox_lib`, the standalone PolyZone or qb-core wrappers, oxmysql or
mysql-async next to Kora. kora_lib refuses to start a real `ox_lib`
(`server/ox_guard.lua`).

ox's client `cache` (`ped`, `vehicle`, `seat`, `weapon`, `playerId`, `serverId`)
is fed by `Kora.cache` (`compat/ox_lib/resource/cache/kora_client.lua`) rather
than upstream's own 100 ms loop, so ox consumers add no polling thread. Values
and the `ox_lib:cache:<key>` events match upstream, with two differences:
updates follow `Config.cache.tickInterval` (200 ms by default), and `mount`
(RedM only) is not provided.

`exports.oxmysql:*` and `exports['mysql-async']:*` calls are served by kora_sql
itself. kora_lib registers `exports.PolyZone:TriggerZoneEvent` and the
`PolyZone:TriggerZoneEvent` server event (`compat/PolyZone/relay.lua`).

Any other path under these names has no file at the provider, for example
`@ox_lib/imports/zones/client.lua`, `@qb-core/shared/functions.lua`,
`@PolyZone/server.lua` or `@oxmysql/dist/build.js`. FXServer reports the file as
missing when that resource starts. Edit that manifest: an `@ox_lib/` file is
available as `@kora_lib/compat/ox_lib/<file>`.

### Manifests patched by earlier versions

Before 2026-12, kora_lib rewrote these manifests on disk. A patched manifest
points at `@kora_lib/init.lua`, `@kora_lib/compat/...` or
`@kora_sql/lib/MySQL.lua`, carries a marker line, and has a
`fxmanifest.lua.kora-orig` backup next to it. Those manifests keep working:
the compat files stay, and `@kora_lib/init.lua` still reads the marker once
when the resource loads (one `GetResourceMetadata` call per key).

```lua
kora_compat 'ox,qb_locale,qb_shared,polyzone'
```

| Token | Loads at init |
| --- | --- |
| `ox` | the ox consumer (`lib`, `cache`) |
| `qb_locale` | the `Locale` class, when it is not already defined |
| `qb_shared`, `polyzone` | nothing; the patched includes run on their own |

An older `kora_ox_compat 'yes'` line still means `ox`. To return to the original
manifest, copy `fxmanifest.lua.kora-orig` over `fxmanifest.lua` and delete the
backup. The Kora installer does this on update when the only differences are the
ones the patcher made. The generated `kora_lib/grants.cfg` file and the
`exec resources/[kora]/kora_lib/grants.cfg` line in `server.cfg` are no longer
used; the installer removes both.

Native kora_lib resources should use `Kora.nui` and `Kora.zones` directly;
`Kora.ox` is private to the ox_lib surface hosted in kora_lib. PolyZone
EntityZone uses model-local containment so it follows a moving or rotating
entity without rebuilding grid entries, and `destroy()`/`remove()` stops any
transition or custom-point polling owned by that wrapper.

### PolyZone bridge coverage

Includes run in the order of the consumer's manifest. Upstream PolyZone order,
which a consumer using every shape needs, is:

```lua
client_scripts {
    '@PolyZone/client.lua',
    '@PolyZone/BoxZone.lua',
    '@PolyZone/EntityZone.lua',
    '@PolyZone/CircleZone.lua',
    '@PolyZone/ComboZone.lua',
    'client.lua',
}
```

| Legacy surface | kora_lib-backed behavior |
| --- | --- |
| `PolyZone`, `BoxZone`, `CircleZone` | Containment, `onPlayerInOut`, `onPointInOut`, pausing, `addEvent`/`removeEvent`, debug blips, manual `draw(forceDraw)`, and destruction. PolyZones and BoxZones without explicit `minZ`/`maxZ` remain XY-only; flat CircleZones use kora_lib's exact shared-grid 2D circle; `useZ = true` uses a 3D sphere. Both preserve PolyZone's exclusive radius boundary. PolyZones retain bounding-box fields, `drawPoly`, and `ensureMetatable`; BoxZones retain heading, mutable size/center helpers, directional `scale`/`offset`, points/`TransformPoint`, and legacy geometry helpers. |
| `EntityZone` | Moving model-bounds containment, validated player-transition polling, damage callbacks, and on-demand current-bounds drawing. Its debug blip follows the entity. |
| `ComboZone` | Child-backed containment with no duplicate zone registration; dynamic add/remove, exhaustive containment/transition APIs, optional event filtering by child name, child debug blips, `draw(forceDraw)`, and `printInfo()`. |

The bridge keeps expensive work opt-in: normal static zones stay in kora_lib's
shared spatial grid; ComboZone reuses its children and adds only a lightweight
reference grid for static candidate lookup (moving children remain fallback
candidates); polling only begins when a legacy polling API is explicitly
called; and entity/debug updates only run while those optional features are active. It is
a migration aid, not a reason to add PolyZone to a new kora_lib resource.
Every shape also accepts PolyZone's `debugBlip = true` creation option (and
rejects non-boolean values). It creates only the requested blip; it does not
enable general zone rendering. Use the shared-grid `onPlayerInOut(callback)`
form for static zones; an explicit finite, non-negative `waitInMS` starts a
per-zone legacy poll and should be reserved for timing compatibility.

For example, start kora_lib above the legacy resources and nothing else:

```cfg
ensure kora_theme
ensure kora_lib
# @ox_lib/init.lua, @PolyZone/..., @qb-core/shared/... and @oxmysql/@mysql-async
# lib/MySQL.lua resolve through provide (kora_lib, kora_core, kora_sql).
# Do not ensure ox_lib, the PolyZone wrapper, the qb-core wrapper, oxmysql or mysql-async.
```

Remove the legacy resource's compatibility reliance once its final consumer has
migrated to the native `Kora` API. Default configurations must use explicit
resource lines, not a broad `ensure [compat]` group start, because that group
can also start unrelated resources.

### Verify the shims

The provide wiring, the ox consumer loader, the qb-core forwarders and the
PolyZone copies are covered by kora_lib's own suite:

```sh
bash .workspace/test/run.sh
```

`ox_provide.lua`, `ox_consumer.lua`, `qb_core_shared.lua`, `polyzone_shim.lua`
and `polyzone_relay.lua` under `.workspace/test/smoke/` exercise the provide
files, the ox_lib guard, the marker, the forwarders and the PolyZone shape
behavior. The ox_lib
suite compares vendored upstream files and exports against the declared ox_lib
release. These checks validate compatibility coverage; they do not make any
of these resources a default dependency.

## Names that other resources may depend on

Several identifiers are public contracts. Changing them breaks other resources or players' saved settings.

| Surface | Names |
| --- | --- |
| Fallback convar | `kora_core_log_webhook` is read when `kora_lib_log_webhook` is empty. No other legacy-named convars, ACEs, events or files are read. |
| ACEs | `kora_lib.config.edit`, `kora_lib.editor` (see [Permissions and ACE](./permissions.md)) |
| Public gateway event | `kora_lib:events:invoke` and its handshake |
| Blip category KVP | `kora_lib:blips:category:<id>` |
| Key mappings | `kora_lib_zonecreator_*`, `kora_lib_placement_*`, `kora_lib_radialmenu_open`, `kora_lib_command:*`, which players' saved bindings are stored under |
| Config bridge exports | `kora_lib_configRead`, `kora_lib_configCommit`, `kora_lib_configReset` |
| Lookup override file | `kora_lib.lookup.json` in a resource |
| Database tables | `kora_lib_discord_roles`, `kora_lib_discord_members`, `kora_lib_discord_member_roles` (see [Database](./database.md)) |

## Migration order

1. Start kora_lib in a test environment while the consumer still uses its legacy calls.
2. Exercise every menu, input, radial action, minigame, or screenshot path the resource owns.
3. Check the relevant mapping caveats above.
4. Replace legacy calls with native `Kora.nui`, `Kora.minigames`, or `Kora.screenshot` calls when you need a kora_lib-only capability.
5. Remove the standalone legacy resource only after all consumers work through kora_lib's provided identity.
