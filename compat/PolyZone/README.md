# PolyZone shim

PolyZone 2.6.2 API over `Kora.zones`, ported from the standalone KoraFiveM/PolyZone wrapper
(MIT, see `LICENSE`). kora_lib has `provide 'PolyZone'`, so a consumer's unmodified
`@PolyZone/client.lua`, `BoxZone.lua`, `CircleZone.lua`, `ComboZone.lua` and `EntityZone.lua` includes load
kora_lib's root forwarders of the same name, which run these files in the consumer's VM. Manifests patched
by the former kora_lib patcher point here directly and keep working. `relay.lua` runs once in kora_lib and serves `TriggerZoneEvent`.
Tests: `.workspace/test/smoke/polyzone_shim.lua` and `polyzone_relay.lua`.
