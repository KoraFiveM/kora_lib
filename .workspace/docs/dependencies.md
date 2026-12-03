---
title: Dependencies and compatibility
sidebar_position: 12
---

# Dependencies and compatibility

| Resource | Required | Used for |
| --- | --- | --- |
| `kora_theme` | Yes (`dependency` in the manifest) | Shared palette; its `client/bridge.lua` is loaded as a client script and `Kora.theme` forwards to it. |
| `kora_sql` | Optional | Persistence of the Discord role directory. See [Database](./database.md). |
| `kora_admin` | Optional | If started, its `canEditConfig` export decides who may use the configuration editor. See [Permissions and ACE](./permissions.md). |
| `kora_core` | Optional | The qb-menu, qb-radialmenu and interaction bridges read item, job and player data through `kora_core` exports inside `pcall`; they degrade when it is absent. |
| `chat` | Optional | Receives command suggestions from the editor commands. |

Resources provided through the manifest: `qb-menu`, `qb-input`, `progressbar`, `qb-radialmenu`, `qb-minigames`, `screenshot-basic`, and `ox_lib`. `provide` only satisfies `dependency` checks; the exports are registered by the compat files. `ox_lib`, `@qb-core/shared/...` and `@PolyZone/...` file imports are rewritten by the boot patcher rather than served from a second resource; `@oxmysql/lib/MySQL.lua` and `@mysql-async/lib/MySQL.lua` are rewritten to kora_sql's copy. Details and caveats are in [Legacy compatibility](./legacy-compat.md) and [ox_lib compatibility](./migration/ox-lib.md).

Game: `gta5`, `fx_version 'cerulean'`, `lua54 'yes'`. See `version` in `fxmanifest.lua` for the release version.
