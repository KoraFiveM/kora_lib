fx_version('cerulean')
game('gta5')
lua54('yes')

name('kora_lib')
author('Jamie')
version('1.0.0')
description('Lightweight Lua library exposing a shared Kora namespace over FiveM exports')

dependency('kora_theme')
dependency('/server:7290')

-- `provide` only satisfies another resource's `dependency` check; the exports themselves are
-- bridged by the __cfx_export_ identity registration in modules/bridge/compat/qb/ui/* via Kora.compat.provideExport.
provide('qb-menu')
provide('qb-input')
provide('progressbar')
provide('qb-radialmenu')
provide('qb-minigames')
-- kora_lib's screenshot module implements screenshot-basic's public exports so
-- existing resources can migrate without a second, permanently-rendering NUI
-- resource. The legacy export identities are registered by the module itself.
provide('screenshot-basic')
-- kora_lib answers to the names ox_lib and PolyZone. FXServer resolves `@name/file` includes and
-- `dependency` lines through `provide` (reading the same relative path here), so legacy manifests are
-- used unmodified: `@ox_lib/init.lua` loads this resource's init.lua, which sees the name it was
-- included under and loads the hosted ox_lib loader; `@PolyZone/<file>.lua` loads the root forwarders
-- (client.lua, BoxZone.lua, ...) that run compat/PolyZone/. No manifest is read or written, and no
-- filesystem grant is needed. The ox_lib exports are registered by compat/ox_lib/host.lua; a real
-- resource named ox_lib is refused by server/ox_guard.lua.
provide('ox_lib')
provide('PolyZone')
-- The name ox_lib reports this resource's `version`, so lib.checkDependency('ox_lib', ...) compares
-- against the ox_lib surface kora_lib hosts instead (keep in step with compat/ox_lib/fxmanifest.lua).
ox_lib_version('3.39.0')

-- Consumers pull the Kora proxy in with: shared_script '@kora_lib/init.lua'
-- It must be listed here so the client can fetch it.
files({
    'init.lua',
    'modules/logging/nui.lua',
    'modules/logging/adapters/browser.js',
    'modules/logging/adapters/browser.d.ts',
    -- Bridge adapters are loaded on demand; recursively include them in the resource packfile.
    'modules/bridge/modules/**/client.lua',
    'modules/bridge/modules/**/server.lua',
    -- Kora.require executes in each consumer's Lua environment rather than as a
    -- kora_lib export, so init.lua loads this small factory on demand.
    'local/require/loader.lua',
    -- Like Kora.require, Kora.config executes in each consuming resource so it
    -- can safely own that resource's Config table and config.local.lua.
    'modules/config/consumer.lua',
    -- Loaded into each consumer so compatibility handlers belong to and stop
    -- with the resource that provides the alias.
    'modules/bridge/compat/shared/provide_export.lua',
    -- Stateless hot-path helpers execute in the consumer that imports
    -- init.lua. stream is client-only so model/asset natives belong to the
    -- calling script; init.lua selects only files valid for the current realm.
    'modules/loops/shared.lua',
    'modules/util/shared.lua',
    'modules/util/client.lua',
    'modules/stream/client.lua',
    'types.lua', -- annotation-only LuaLS API declarations; never loaded as a runtime script
    -- Lookup bundles are loaded on demand with LoadResourceFile; source JSON
    -- stays out of the runtime resource (source.json only records provenance).
    'modules/lookup/data/*.lua',
    'modules/lookup/data/source.json',
    'locales/*.json',
    'locales/en.lua',
    'locales/*.lua',
    'compat/ox_lib/init.lua',
    'compat/ox_lib/resource/settings.lua',
    'compat/ox_lib/resource/**/*.lua',
    'compat/ox_lib/imports/**/*.lua',
    'compat/ox_lib/locales/*.json',
    'compat/ox_lib/modules/**/*.lua',
    -- Run in the including resource's VM, so FiveM must serve them to clients: the qb-core
    -- forwarders (loaded by kora_core's files at the '@qb-core/...' paths), the PolyZone files and
    -- their root forwarders ('@PolyZone/<file>.lua' through provide 'PolyZone'). Manifests patched
    -- by kora_lib before 2026-12 point at compat/ directly and keep working.
    'client.lua',
    'BoxZone.lua',
    'CircleZone.lua',
    'ComboZone.lua',
    'EntityZone.lua',
    'compat/qb-core/config.lua',
    'compat/qb-core/shared/*.lua',
    'compat/PolyZone/client.lua',
    'compat/PolyZone/BoxZone.lua',
    'compat/PolyZone/CircleZone.lua',
    'compat/PolyZone/ComboZone.lua',
    'compat/PolyZone/EntityZone.lua',
    'web/build/index.html',
    -- A bare trailing '**' does NOT match files in FiveM's resource globber; it needs '/*'
    -- (otherwise the hashed JS/CSS bundles are never served and the NUI never mounts).
    'web/build/assets/**/*',
})

-- web/build is committed (see AGENTS.md "UI (web/) layout") -- FiveM serves it
-- statically, there's no build step at resource-start time.
ui_page('web/build/index.html')

-- Load order is significant:
--   0. local/locales/shared.lua makes KoraLang available to both realms
--   1. build/initiate.lua  creates the empty Kora table
--   2. local/** + modules/**  populate Kora.<module>.<function>
--   3. build/finalise.lua  turns every entry into a `<module>_<function>` export
--
-- finalise must be the LAST file loaded in each environment, so it lives in
-- client_scripts/server_scripts rather than shared_scripts (shared always
-- loads before the environment-specific block).
shared_scripts({
    'local/locales/shared.lua',
    'config.lua',
    'build/initiate.lua',
    'modules/logging/shared.lua',
    'modules/bridge/bridge_init.lua',
    -- local/<module>/shared.lua in the order the old 'local/**/shared.lua' glob gave, minus
    -- local/locales/shared.lua, which is listed first above (the glob loaded it a second time).
    'local/callback/shared.lua',
    'local/events/shared.lua',
    'local/resources/shared.lua',
    'modules/blips/shared.lua',
    'modules/locales/shared.lua',
    'modules/lookup/shared.lua',
    'modules/loops/shared.lua',
    'modules/minigames/shared.lua',
    'modules/notify/shared.lua',
    'modules/ox/shared.lua',
    'modules/prints/shared.lua',
    'modules/qa/shared.lua',
    'modules/random/shared.lua',
    'modules/rewards/shared.lua',
    'modules/state/shared.lua',
    'modules/status/shared.lua',
    'modules/theme/shared.lua',
    'modules/timers/shared.lua',
    'modules/util/shared.lua',
    'modules/vehicle/shared.lua',
    -- Shared so compatibility providers can register aliases in either realm.
    'modules/bridge/compat/shared/provide_export.lua',
    'modules/qa/audit.lua',
})

-- local/resources must load before every other local/ module: callback and events call
-- Kora.resources.registry()/serverRegistry() at load time. A `local/**/client.lua` glob would sort
-- "resources" after them alphabetically, so local/ is listed explicitly; add new local/ modules here, after resources.
-- modules/bridge/compat/qb/ui/* load after the explicit modules client list (they call Kora.nui.*/Kora.minigames.* directly) and before
-- finalise. Calling those modules directly, not via exports.kora_lib, keeps GetInvokingResource() pointing at
-- the real external caller.
client_scripts({
    '@kora_theme/client/bridge.lua',
    'local/resources/client.lua',
    'local/callback/client.lua',
    'local/events/client.lua',
    -- Explicit top-level module paths avoid runtime glob expansion differences.
    'modules/actions/client.lua',
    'modules/anim/client.lua',
    'modules/blips/client.lua',
    'modules/cache/client.lua',
    'modules/camera/client.lua',
    'modules/closest/client.lua',
    'modules/config/client.lua',
    'modules/controls/client.lua',
    'modules/distancecheck/client.lua',
    'modules/drawing/client.lua',
    'modules/entities/client.lua',
    'modules/freecam/client.lua',
    'modules/fx/client.lua',
    'modules/instructional/client.lua',
    'modules/interact/client.lua',
    'modules/keybind/client.lua',
    'modules/locales/client.lua',
    'modules/logging/client.lua',
    'modules/lookup/client.lua',
    'modules/minigames/client.lua',
    'modules/notify/client.lua',
    'modules/nui/client.lua',
    'modules/ox/client.lua',
    'modules/placement/client.lua',
    'modules/progressbar/client.lua',
    'modules/qa/client.lua',
    'modules/raycast/client.lua',
    'modules/screenshot/client.lua',
    'modules/skills/client.lua',
    'modules/sound/client.lua',
    'modules/state/client.lua',
    'modules/status/client.lua',
    'modules/stream/client.lua',
    'modules/teleport/client.lua',
    'modules/textui/client.lua',
    'modules/theme/client.lua',
    'modules/util/client.lua',
    'modules/vehicle/client.lua',
    'modules/visuals/client.lua',
    'modules/world/client.lua',
    'modules/zones/client.lua',
    'modules/config/editor_client.lua',
    'modules/logging/nui.lua',
    -- Loaded after every module client so the built-in settings app can use
    -- both the blip registry and the shared AppShell without load-order races.
    'modules/blips/settings.lua',
    'modules/bridge/compat/qb/ui/qb-menu.lua',
    'modules/bridge/compat/qb/ui/qb-input.lua',
    'modules/bridge/compat/qb/ui/progressbar.lua',
    'modules/bridge/compat/qb/ui/qb-radialmenu.lua',
    'modules/bridge/compat/qb/ui/qb-minigames.lua',
    -- Optional FFT hooks: returns immediately unless fft_kora_hooks is true. Must
    -- precede finalise.lua so the exported Kora.nui.send carries its observer.
    'client/fft_hooks.lua',
    'compat/ox_lib/host.lua',
    'build/finalise.lua',
})

server_scripts({
    'server/ox_guard.lua',
    'server/config.lua',
    'local/resources/server.lua',
    'local/callback/server.lua',
    'local/events/server.lua',
    -- Explicit top-level module paths avoid runtime glob expansion differences.
    'modules/blips/server.lua',
    'modules/closest/server.lua',
    'modules/commands/server.lua',
    'modules/config/server.lua',
    'modules/discord/server.lua',
    'modules/distancecheck/server.lua',
    'modules/editor/server.lua',
    'modules/entities/server.lua',
    'modules/guard/server.lua',
    'modules/logging/server.lua',
    'modules/lookup/server.lua',
    'modules/minigames/server.lua',
    'modules/notify/server.lua',
    'modules/ox/server.lua',
    'modules/permissions/server.lua',
    'modules/qa/server.lua',
    'modules/screenshot/server.lua',
    'modules/skills/server.lua',
    'modules/state/server.lua',
    'modules/status/server.lua',
    'modules/versioncheck/server.lua',
    'modules/world/server.lua',
    'modules/config/editor_server.lua',
    'compat/ox_lib/host.lua',
    'compat/PolyZone/relay.lua',
    'build/finalise.lua',
})
