---
title: ox_lib
sidebar_position: 1
---

# ox_lib

kora_lib no longer hosts ox_lib. Earlier versions answered to the name `ox_lib`
(`provide 'ox_lib'`) with a vendored ox_lib 3.39.0 copy and refused to start a
real ox_lib. A provided name reports the provider's own `version`, so
third-party version checks saw 1.0.0 and failed, and resources that needed a newer
ox_lib could not run at all.

Resources that use ox_lib now run against the real ox_lib resource:

1. Install ox_lib from [overextended/ox_lib](https://github.com/overextended/ox_lib/releases)
   (the release zip, which contains the built web UI).
2. Start it before the resources that use it:

   ```cfg
   ensure ox_lib
   ensure [kora]
   ```

3. Leave their manifests as they are: `shared_script '@ox_lib/init.lua'` and
   `dependency 'ox_lib'` resolve to the real resource.

What changes for players: ox_lib's own UI (notifications, progress bars, context
menus, input dialogs) shows for resources that call ox_lib, instead of Kora's
themed versions. Kora resources use `Kora.*` and are not affected.

## Version checks

ox_lib reports its own version, so `lib.checkDependency('ox_lib', ...)` and
third-party checks of ox_lib pass or fail as upstream intends. `oxmysql` is
still provided by kora_sql, so a check such as
`lib.checkDependency('oxmysql', '2.7.3')` sees kora_sql's own version.

## Resources patched by an older kora_lib

A manifest rewritten by kora_lib's former patcher points at
`@kora_lib/init.lua` with `kora_compat 'ox'` (or `kora_ox_compat 'yes'`).
kora_lib now prints a warning for it and does not load `lib`. Restore the
original manifest from `fxmanifest.lua.kora-orig`, or add
`shared_script '@ox_lib/init.lua'`, and install ox_lib.

New Kora code should use the native `Kora` API rather than ox_lib. See
[Legacy compatibility](../legacy-compat.md).
