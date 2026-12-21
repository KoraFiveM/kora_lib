---
title: Troubleshooting
sidebar_position: 17
---

# Troubleshooting

| Symptom | Likely cause and fix |
| --- | --- |
| kora_lib refuses to start | `kora_theme` is missing or started later. Ensure `kora_theme` first (it is declared with `dependency`). |
| `Kora` is nil in a consumer | The consumer manifest lacks `shared_script '@kora_lib/init.lua'`. See [Installation](./installation.md). |
| `No such export` for a `Kora` function | Function is in a different realm, or kora_lib is not started. Check the realm on its reference page. |
| `attempt to call a table value` on a throttle handle | Handles from `Kora.timers.throttle` lose their `__call` across the export boundary; call `.run(...)`. See [Timers](./api/timers.md). |
| `/kora_zonecreator` or `/kora_place` says you lack access | Grant `kora_lib.editor`. See [Permissions and ACE](./permissions.md). |
| Configuration editor will not open | The player lacks `kora_lib.config.edit` and `admin`, or `kora_admin` denies. |
| Discord bot helpers return false without a request | `kora_lib_discord_bot_token` is unset or empty. See [Configuration](./configuration.md). |
| Discord role data is not persisted | `kora_sql` is not started or not ready; a warning is printed. See [Database](./database.md). |
| A legacy resource cannot import `@qb-core/shared/...`, `@PolyZone/...` or `@oxmysql/lib/MySQL.lua` | These resolve through `provide` to kora_lib, kora_core and kora_sql. Check that the provider is installed and that no resource with the legacy name (`qb-core`, `PolyZone`, `oxmysql`, `mysql-async`) exists or runs: a real one takes precedence. A path with no Kora copy, such as `@qb-core/shared/functions.lua`, is reported missing; edit that manifest. See [Legacy compatibility](./legacy-compat.md). |
| A resource cannot import `@ox_lib/init.lua`, or `dependency 'ox_lib'` fails | kora_lib no longer provides ox_lib. Install the real ox_lib (overextended) and start it before that resource. |
| The console logs `[kora_lib] <resource> asks for the ox_lib shim, which kora_lib no longer hosts` | The resource was patched by an older kora_lib (`kora_compat 'ox'` or `kora_ox_compat 'yes'`). Restore its original manifest (`fxmanifest.lua.kora-orig`) or add `shared_script '@ox_lib/init.lua'`, and install ox_lib. |
| `No such config file: resources/[kora]/kora_lib/grants.cfg` | `server.cfg` still has the line from earlier versions. Remove `exec resources/[kora]/kora_lib/grants.cfg`. |
| ox_inventory prints `requires version '2.7.3' of 'oxmysql'` | kora_sql is not started when ox_inventory checks. Ensure kora_sql before it, and keep `ox:dependencyAlias` at its default. |
| `Locale` is nil in a `@qb-core/shared/locale.lua` consumer | kora_core is not started, so its `shared/locale.lua` cannot be read. Start `kora_core` before the consumer. |
| Blank NUI | `web/build/` missing from the deployed folder, or the manifest `files` globs were changed. |
