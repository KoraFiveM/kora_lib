-- Forwarder: populates QBShared.Locations in the including resource's VM from
-- kora_core (live legacy-shaped view). See README.
QBShared = QBShared or {}
local F = assert(
    load(
        assert(
            LoadResourceFile('kora_lib', 'compat/qb-core/shared/_forward.lua'),
            '[kora_lib:qb-core] missing compat/qb-core/shared/_forward.lua'
        ),
        '@kora_lib/compat/qb-core/shared/_forward.lua'
    )
)()
QBShared.Locations = F.shared('Locations')
