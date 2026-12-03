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

## Manifest imports and the boot patcher

kora_lib itself does not require `ox_lib`, `qb-core` shared files or `PolyZone`.
Do not start resources with those names for kora_lib's sake. A legacy manifest
can still import their files, and the `MySQL` global of oxmysql or mysql-async:

```lua
shared_script '@ox_lib/init.lua'
shared_script '@qb-core/shared/locale.lua'
client_script '@PolyZone/client.lua'
server_script '@oxmysql/lib/MySQL.lua'
```

FXServer resolves an `@name/file` include, and a `dependency 'name'` line,
through `provide`: when no resource called `name` is running, it reads the same
relative path from the resource that provides `name`. kora_lib provides
`ox_lib` and kora_core provides `qb-core`, so two includes need no edit at all:

- `@ox_lib/init.lua` loads kora_lib's `init.lua`. That file sees the name it was
  included under and loads the hosted ox_lib loader, so the resource gets
  `lib`, `cache`, `SetInterval`, `ClearInterval` and `exports.ox_lib` from the
  [ox_lib 3.39.0 surface](./migration/ox-lib.md).
- `@qb-core/shared/locale.lua` loads kora_core's `shared/locale.lua`, the real
  qb-core `Locale` class.

`dependency 'ox_lib'` and the `ox_lib`/`ox_libs` preload keys also stay as they
are. A resource that uses ox_lib only this way is never written to and needs no
grant. Do not start a resource named `ox_lib`: a running one takes precedence
over kora_lib, and kora_lib refuses it.

The includes whose path is different in kora_lib, kora_core or kora_sql still
need a rewrite. `server/ox_patcher.lua` rewrites those on disk when kora_lib
starts and again on each resource list refresh. It runs once per event and skips manifests that mention none of
`ox_lib`, `@qb-core/`, `PolyZone`, `oxmysql` or `mysql-async`. The only thread it starts is a short one when it must start a
resource again after patching it; that thread waits at most 200 ticks for the
resource to stop, then starts it and ends.

| Import | Rewritten to | Behavior |
| --- | --- | --- |
| `@ox_lib/<file>` other than `init.lua` | `@kora_lib/compat/ox_lib/<file>` | Pinned upstream file. |
| `@qb-core/shared/main.lua`, `items.lua`, `jobs.lua`, `gangs.lua`, `vehicles.lua`, `weapons.lua`, `locations.lua`, `@qb-core/config.lua` | `@kora_lib/compat/qb-core/...` | Fills `QBShared`/`QBConfig` in the consumer from kora_core's `qb-core` export. If kora_core is not started yet, the table is empty and a warning is printed. |
| `@PolyZone/client.lua`, `BoxZone.lua`, `CircleZone.lua`, `ComboZone.lua`, `EntityZone.lua` | `@kora_lib/compat/PolyZone/<file>` | PolyZone 2.6.2 API over `Kora.zones`. |
| `@oxmysql/lib/MySQL.lua`, `@mysql-async/lib/MySQL.lua` | `@kora_sql/lib/MySQL.lua` | The `MySQL` global from kora_sql (server scripts only). Needs kora_sql, not kora_lib, at runtime. |

ox's client `cache` (`ped`, `vehicle`, `seat`, `weapon`, `playerId`, `serverId`)
is fed by `Kora.cache` (`compat/ox_lib/resource/cache/kora_client.lua`) rather
than upstream's own 100 ms loop, so ox consumers add no polling thread. Values
and the `ox_lib:cache:<key>` events match upstream, with two differences:
updates follow `Config.cache.tickInterval` (200 ms by default), and `mount`
(RedM only) is not provided.

`dependency 'PolyZone'` becomes `dependency 'kora_lib'`.
`dependency 'oxmysql'` and `dependency 'mysql-async'` become `dependency 'kora_sql'`.
`provide 'ox_lib'` in another resource is removed.
`exports.oxmysql:*` and `exports['mysql-async']:*` calls need no rewrite: kora_sql
serves those export names itself. The hosted `lib.checkDependency('oxmysql', ...)`
passes while kora_sql is started, so there is no `oxmysql` or `mysql-async`
placeholder resource to install. Do not run the real oxmysql or mysql-async
next to kora_sql. kora_lib registers
`exports.PolyZone:TriggerZoneEvent` and the `PolyZone:TriggerZoneEvent` server
event itself (`compat/PolyZone/relay.lua`). Do not start the standalone
`PolyZone` wrapper or a resource named `ox_lib` next to it.

Any other `@qb-core/...`, `@PolyZone/...`, `@oxmysql/...` or `@mysql-async/...`
path, such as `@qb-core/shared/functions.lua` or `@PolyZone/server.lua`, has no
equivalent. The patcher leaves it untouched and logs one line per resource and
path, for example `[kora_lib:ox_patcher] qb-doorlock: no kora_lib equivalent for
@qb-core/shared/functions.lua; left untouched`. That include still needs the
real resource, or the manifest needs editing.

### The marker

A patched manifest gets one extra line recording the shims it uses:

```lua
kora_compat 'ox,qb_locale,qb_shared,polyzone'
```

| Token | Set by |
| --- | --- |
| `ox` | `@ox_lib/<file>` includes other than `init.lua` |
| `qb_locale` | `@qb-core/shared/locale.lua` (written by earlier kora_lib versions; the include is no longer rewritten) |
| `qb_shared` | the other mapped `@qb-core/...` includes |
| `polyzone` | mapped `@PolyZone/...` includes |

The oxmysql and mysql-async rewrites point at kora_sql and add no token.

A later patch adds tokens to the existing line and never removes one.
Manifests patched by an earlier kora_lib carry `kora_ox_compat 'yes'`, which
still means `ox`; that line is left in place. `@kora_lib/init.lua` reads the
marker once when the resource loads (one `GetResourceMetadata` call per key).
`ox` loads the ox consumer, and `qb_locale` defines `Locale` when it is not
already defined. The other tokens load nothing at init: the rewritten includes
run on their own, and the PolyZone files load `init.lua` themselves if `Kora`
is missing. A resource without the marker gets no `lib`, `cache` or `Locale`
unless it includes `@ox_lib/init.lua` itself, which loads the ox consumer
without a marker.
Nothing is built until a patched resource asks for it.

### Writing manifests

The patcher writes `fxmanifest.lua` or `__resource.lua` in place. It keeps a
one-time `.kora-orig` backup and replaces the file through a `.kora-tmp` file.
`kora_ox_unpatch <resource|all>` restores the backups from the server console.
Set the convar `kora_ox_patcher` to `false` to turn patching off, and list
resource names in `kora_ox_patcher_ignore` to skip them.

FXServer's sandbox lets a resource write only to its own folder unless
`server.cfg` grants more, and it accepts `add_filesystem_permission` only while
`server.cfg` runs at boot. kora_lib therefore keeps the grants it needs in
`grants.cfg` in its own folder, and `server.cfg` runs that file once, above the
`ensure` lines:

```cfg
exec resources/[kora]/kora_lib/grants.cfg
```

The file is generated and gitignored. kora_lib adds a line
`add_filesystem_permission kora_lib write <resource>` for every resource it
patches or fails to patch, keeps it so a later update of that resource can be
patched again, and drops lines for resources that no longer exist. Only names
made of letters, digits, `_`, `-` and `.` are written. A resource that appears
while the server runs (for example after `refresh`) and cannot be written yet
stays stopped: kora_lib records its grant and logs that one server restart
finishes the patch. If a resource is already in `grants.cfg` and the write is
still refused, `server.cfg` is not running the file, and the patcher logs the
`exec` line to add. A resource name the generator refuses is logged with the
line to add to `server.cfg` by hand.

Because `server.cfg` runs this file at boot, only kora_lib should be able to
write to kora_lib's folder. Do not grant another resource
`add_filesystem_permission <resource> write kora_lib`.

Put `ensure kora_lib` above the resources it patches. A resource that already
started with its old manifest is restarted once after patching.

Native kora_lib resources should use `Kora.nui` and `Kora.zones` directly;
`Kora.ox` is private to the ox_lib surface hosted in kora_lib. PolyZone
EntityZone uses model-local containment so it follows a moving or rotating
entity without rebuilding grid entries, and `destroy()`/`remove()` stops any
transition or custom-point polling owned by that wrapper.

### PolyZone bridge coverage

The patcher keeps the include order of the consumer's manifest. Upstream
PolyZone order, which a consumer using every shape needs, is:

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
# @ox_lib/..., @qb-core/shared/..., @PolyZone/... and @oxmysql/@mysql-async MySQL.lua
# imports are rewritten by kora_lib.
# Do not ensure ox_lib, the PolyZone wrapper, the qb-core wrapper, oxmysql or mysql-async.
```

Remove the legacy resource's compatibility reliance once its final consumer has
migrated to the native `Kora` API. Default configurations must use explicit
resource lines, not a broad `ensure [compat]` group start, because that group
can also start unrelated resources.

### Verify the shims

The patcher, the ox consumer loader, the qb-core forwarders and the PolyZone
copies are covered by kora_lib's own suite:

```sh
bash .workspace/test/run.sh
```

`ox_patcher.lua`, `ox_consumer.lua`, `qb_core_shared.lua`, `polyzone_shim.lua`
and `polyzone_relay.lua` under `.workspace/test/smoke/` exercise the rewrite
rules, the marker, the forwarders and the PolyZone shape behavior. The ox_lib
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
