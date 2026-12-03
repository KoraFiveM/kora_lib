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
| A legacy resource cannot import `@ox_lib/...`, `@qb-core/shared/...` or `@PolyZone/...` | `@ox_lib/init.lua` resolves to kora_lib through `provide 'ox_lib'`; check that no resource named `ox_lib` exists or runs. The other paths are rewritten by kora_lib's boot patcher: start kora_lib first, and check the console for `kora_lib:ox_patcher` lines. See [Legacy compatibility](./legacy-compat.md). |
| The patcher logs `failed to patch` and `needs a write grant` | kora_lib has recorded the grant in its `grants.cfg`. Restart the server once and the resource is patched automatically. |
| The patcher logs `is granted in grants.cfg but the write was still refused` | `server.cfg` does not run kora_lib's `grants.cfg`. Add the logged `exec resources/.../kora_lib/grants.cfg` line above the `ensure` lines and restart. |
| The patcher logs `no kora_lib equivalent for @qb-core/...` or `@PolyZone/...`, or `no kora_sql equivalent for @oxmysql/...` | That include has no Kora copy and was left untouched. It still needs the real resource, or the manifest must change. |
| ox_inventory prints `requires version '2.7.3' of 'oxmysql'` | kora_sql is not started when ox_inventory checks. Ensure kora_sql before it, and keep `ox:dependencyAlias` at its default. |
| `Locale` is nil in a `@qb-core/shared/locale.lua` consumer | kora_core is not started, so its `shared/locale.lua` cannot be read. Start `kora_core` before the consumer. |
| Blank NUI | `web/build/` missing from the deployed folder, or the manifest `files` globs were changed. |
