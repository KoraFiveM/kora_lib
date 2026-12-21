# Changelog

All notable changes to this project are documented in this file. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Removed
- The hosted ox_lib: `provide 'ox_lib'`, `ox_lib_version`, the vendored `compat/ox_lib/` (3.39.0), `compat/ox_lib/host.lua`, the `server/ox_guard.lua` guard that refused a real ox_lib, and the private `Kora.ox` module that backed it. A provided name reports kora_lib's own version (1.0.0), which broke third-party ox_lib version checks (#84) and pinned servers to 3.39.0 (#87). Resources that use ox_lib now need the real ox_lib resource, started before them; they show ox_lib's own UI. Manifests patched with `kora_compat 'ox'` or `kora_ox_compat 'yes'` get a console warning instead of `lib`.

### Removed
- The manifest patcher (`server/ox_patcher.lua`), its `kora_ox_unpatch` command and `kora_ox_patcher`/`kora_ox_patcher_ignore` convars, and the generated `grants.cfg` with its `exec resources/[kora]/kora_lib/grants.cfg` line. FXServer resolves `@name/file` includes and `dependency` lines through `provide`, so legacy manifests are used unmodified: kora_lib provides `ox_lib` and `PolyZone` (root forwarders `client.lua`, `BoxZone.lua`, `CircleZone.lua`, `ComboZone.lua`, `EntityZone.lua` run `compat/PolyZone/`), kora_core provides `qb-core`, kora_sql provides `oxmysql` and `mysql-async`. Manifests patched earlier keep working (compat paths and the `kora_compat` marker stay); the Kora installer restores their `.kora-orig` originals and removes the `exec` line and `grants.cfg`. A real `ox_lib` resource is still refused, now by `server/ox_guard.lua`.

### Changed
- `@ox_lib/init.lua`, `dependency 'ox_lib'` and the `ox_lib`/`ox_libs` preload keys are no longer rewritten. FXServer resolves `@name/file` includes through `provide`, so kora_lib's `provide 'ox_lib'` loads kora_lib's `init.lua`, which sees it was included as `@ox_lib/init.lua` and loads the ox consumer without a `kora_compat` marker. A resource that uses ox_lib only this way is never written to and needs no grant. `@qb-core/shared/locale.lua` is likewise left to kora_core's `provide 'qb-core'`. Resources patched earlier keep working through their marker.

### Fixed
- `lib.checkDependency('ox_lib', ...)` compared against kora_lib's own version (1.0.0), so ox_target's `checkDependency('ox_lib', '3.30.0')` failed and its server script stopped. It now compares against the hosted surface version, `ox_lib_version '3.39.0'` in kora_lib's manifest.
- Font Awesome icons in the NUI (notify, menus, dialogs) always rendered the fallback circle: the lazy lookup used the icon name (`user-shield`) as a key, but Font Awesome packs are keyed by export name (`faUserShield`). Icons are now found by name and alias. The class form ox_lib resources pass, `fa-solid fa-user-shield` (and `fas`, `fa-regular`/`far`, `fa-brands`/`fab`), is accepted too.

### Added
- kora_lib hosts the ox_lib 3.39.0 surface and rewrites `@ox_lib/...` manifest imports at boot.
- The same patcher rewrites `@qb-core/shared/*` and `@qb-core/config.lua` includes (including the `Locale` class) and `@PolyZone/*` includes to kora_lib-hosted copies, so the standalone qb-core and PolyZone wrappers are no longer needed. `dependency 'PolyZone'` is redirected to kora_lib.
- `kora_compat` manifest marker listing the shims a resource uses (`ox`, `qb_locale`, `qb_shared`, `polyzone`). `@kora_lib/init.lua` reads it once and loads only those shims. `kora_ox_compat 'yes'` is still read as `ox`.
- The patcher records the `add_filesystem_permission kora_lib write <resource>` grants it needs in a generated, gitignored `grants.cfg` in kora_lib's folder; `server.cfg` runs it with `exec resources/[kora]/kora_lib/grants.cfg` above the `ensure` lines. No hand-written grant lines are needed: a resource the patcher cannot write yet is patched after the next server restart. It warns once per resource and path for `@qb-core/...` or `@PolyZone/...` includes it cannot map.
- `PolyZone:TriggerZoneEvent` server event and `exports.PolyZone:TriggerZoneEvent` are served by kora_lib.
- The patcher rewrites `@oxmysql/lib/MySQL.lua` and `@mysql-async/lib/MySQL.lua` to `@kora_sql/lib/MySQL.lua`, and `dependency 'oxmysql'` / `dependency 'mysql-async'` to `kora_sql`, so the `[compat]/oxmysql` and `[compat]/mysql-async` placeholder resources are no longer needed. These rewrites add no `kora_compat` token. Other `@oxmysql/...` or `@mysql-async/...` paths are left untouched and warned once.
- The hosted `lib.checkDependency` treats `oxmysql` as satisfied while `kora_sql` is started (same alias as `qbx_core` to `kora_core`; `ox:dependencyAlias 0` disables it), so ox_inventory's `checkDependency('oxmysql', '2.7.3')` passes without a resource named oxmysql.

### Changed
- ox's client `cache` (`ped`, `vehicle`, `seat`, `weapon`) is fed by `Kora.cache` instead of upstream's own 100 ms loop, so hosting ox_lib adds no polling thread. Updates follow `Config.cache.tickInterval` (200 ms by default); `mount` (RedM only) is not provided.

## [1.0.0]

First stable release as part of the Kora 1.0 suite.
