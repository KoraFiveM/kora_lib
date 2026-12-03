# qb-core shared forwarders

Forwarders for `@qb-core/shared/*.lua` and `@qb-core/config.lua`, ported from the standalone KoraFiveM/qb-core
wrapper (GPL-3.0, see `LICENSE`). kora_core has `provide 'qb-core'`, so a consumer's unmodified include loads
kora_core's file at the same path, which runs the matching file here in the consumer's VM (kora_core's own
`shared/locale.lua` is the Locale class itself). Manifests patched by the former kora_lib patcher point here
directly and keep working.
`locale.lua` runs kora_core's `shared/locale.lua` in the consumer's VM. The data files read kora_core
through the `qb-core` export identity at load time. `shared/_forward.lua` holds the shared pull helpers.
Tests: `.workspace/test/smoke/qb_core_shared.lua`.
