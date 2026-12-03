- 0.3.0
  - test

- 0.3.1
  - added bridge modules
  - added version check modules

  

- Unreleased
  - manifest patcher and grants.cfg removed: legacy includes resolve through provide (ox_lib, PolyZone, qb-core, oxmysql)
  - @ox_lib/init.lua works unmodified through provide 'ox_lib'; no manifest edit or grant
  - lib.checkDependency('ox_lib', ...) checks the hosted ox_lib version (3.39.0)
  - hosts ox_lib and patches @ox_lib imports at boot
  - patches @qb-core/shared and @PolyZone imports to kora_lib-hosted copies
  - ox cache is fed by Kora.cache (no separate 100 ms loop)
  - kora_compat marker lists the shims a resource uses
