-- kora_lib answers to ox_lib and PolyZone through `provide`; FXServer resolves `@name/file` includes
-- through provide, so legacy manifests are used unmodified. These tests pin the files and manifest
-- entries that depends on, the ox_lib guard and the hosted lib.checkDependency.
local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local testDir = scriptDir .. '../'
local repoRoot = testDir .. '../../'
package.path = testDir .. '?.lua;' .. package.path

local harness = require('harness')

local function readFile(relative)
    local handle = io.open(repoRoot .. relative, 'rb')
    if not handle then
        return nil
    end
    local data = handle:read('a')
    handle:close()
    return data
end

local manifest = assert(readFile('fxmanifest.lua'), 'fxmanifest.lua')

local function listed(relative)
    return manifest:find("'" .. relative .. "'", 1, true) ~= nil
end

harness.test('kora_lib provides ox_lib and PolyZone', function()
    harness.assertTrue(manifest:find("\nprovide 'ox_lib'\n", 1, true) ~= nil, 'provide ox_lib')
    harness.assertTrue(manifest:find("\nprovide 'PolyZone'\n", 1, true) ~= nil, 'provide PolyZone')
end)

harness.test('ox_lib_version matches the vendored ox_lib surface', function()
    local declared = manifest:match("\nox_lib_version '([^']+)'")
    local vendored = assert(readFile('compat/ox_lib/fxmanifest.lua')):match("\nversion '([^']+)'")
    harness.assertTrue(declared ~= nil, 'ox_lib_version declared')
    harness.assertEqual(declared, vendored, 'same version as compat/ox_lib/fxmanifest.lua')
end)

harness.test('no manifest patcher or grant file is loaded', function()
    harness.assertTrue(manifest:find('ox_patcher', 1, true) == nil, 'patcher not listed')
    harness.assertTrue(readFile('server/ox_patcher.lua') == nil, 'patcher removed')
    harness.assertTrue(listed('server/ox_guard.lua'), 'guard listed')
end)

local POLYZONE = { 'client.lua', 'BoxZone.lua', 'CircleZone.lua', 'ComboZone.lua', 'EntityZone.lua' }

harness.test('every @PolyZone/<file> has a root forwarder that clients are sent', function()
    for _, file in ipairs(POLYZONE) do
        harness.assertTrue(readFile(file) ~= nil, 'missing forwarder ' .. file)
        harness.assertTrue(listed(file), 'fxmanifest files{} does not serve ' .. file)
        local target = 'compat/PolyZone/' .. file
        harness.assertTrue(readFile(target) ~= nil, 'missing ' .. target)
        harness.assertTrue(listed(target), 'fxmanifest files{} does not serve ' .. target)
    end
end)

harness.test('a forwarder runs its hosted PolyZone file in the including resource', function()
    for _, file in ipairs(POLYZONE) do
        local read
        local env = setmetatable({
            LoadResourceFile = function(resource, path)
                read = resource .. '/' .. path
                return 'RAN_FROM = (...) or debug.getinfo(1, "S").source'
            end,
        }, { __index = _G })
        assert(load(assert(readFile(file)), '@@PolyZone/' .. file, 't', env))()
        harness.assertEqual(read, 'kora_lib/compat/PolyZone/' .. file, 'reads the hosted file')
        harness.assertEqual(env.RAN_FROM, '@@kora_lib/compat/PolyZone/' .. file, 'chunk name')
    end
end)

harness.test('the qb-core forwarders kora_core loads exist and are served', function()
    for _, file in ipairs({
        'config.lua',
        'shared/main.lua',
        'shared/items.lua',
        'shared/jobs.lua',
        'shared/gangs.lua',
        'shared/vehicles.lua',
        'shared/weapons.lua',
        'shared/locations.lua',
        'shared/locale.lua',
    }) do
        local relative = 'compat/qb-core/' .. file
        harness.assertTrue(readFile(relative) ~= nil, 'missing ' .. relative)
        local served = listed(relative) or (file:match('^shared/') and listed('compat/qb-core/shared/*.lua'))
        harness.assertTrue(served, 'fxmanifest files{} does not serve ' .. relative)
    end
end)

-- ox_guard ------------------------------------------------------------------------------------

local function loadGuard(paths, states)
    local calls = { stopped = {}, cancelled = 0, handlers = {} }
    local env = setmetatable({
        KORA_OX_GUARD_EMBEDDED = true,
        GetResourcePath = function(name)
            return paths[name]
        end,
        GetResourceState = function(name)
            return states[name] or 'missing'
        end,
        StopResource = function(name)
            calls.stopped[#calls.stopped + 1] = name
        end,
        CancelEvent = function()
            calls.cancelled = calls.cancelled + 1
        end,
        AddEventHandler = function(name, fn)
            calls.handlers[name] = fn
        end,
        print = function() end,
    }, { __index = _G })
    local guard = assert(loadfile(repoRoot .. 'server/ox_guard.lua', 't', env))()
    return guard, calls
end

harness.test('the guard sees no real ox_lib when the name resolves to kora_lib', function()
    local guard = loadGuard(
        { ox_lib = '/srv/resources//[kora]/kora_lib', kora_lib = '/srv/resources/[kora]/kora_lib/' },
        {}
    )
    harness.assertTrue(guard.realOxPath() == nil, 'same folder (slashes normalised)')
    local none = loadGuard({ kora_lib = '/srv/resources/[kora]/kora_lib' }, {})
    harness.assertTrue(none.realOxPath() == nil, 'no ox_lib at all')
end)

harness.test('the guard refuses and stops a real ox_lib', function()
    local paths = { ox_lib = '/srv/resources/[ox]/ox_lib', kora_lib = '/srv/resources/[kora]/kora_lib' }
    local guard, calls = loadGuard(paths, { ox_lib = 'started' })
    guard.start()
    harness.assertEqual(table.concat(calls.stopped, ','), 'ox_lib', 'stopped at kora_lib start')
    calls.handlers.onResourceStarting('ox_lib')
    harness.assertEqual(calls.cancelled, 1, 'start cancelled')
    calls.handlers.onResourceStarting('ox_target')
    harness.assertEqual(calls.cancelled, 1, 'other resources untouched')
end)

-- hosted lib.checkDependency ------------------------------------------------------------------

local function loadVersionShared(state)
    local lib = {}
    local env = setmetatable({
        lib = lib,
        GetResourceMetadata = function(resource, key)
            if key == 'version' then
                return state.versions[resource]
            end
            return state.meta and state.meta[resource] and state.meta[resource][key]
        end,
        GetResourceState = function(resource)
            return state.states[resource] or 'missing'
        end,
        GetConvarInt = function(_, default)
            return state.aliasConvar or default
        end,
        GetInvokingResource = function()
            return 'ox_inventory'
        end,
        GetCurrentResourceName = function()
            return 'ox_inventory'
        end,
    }, { __index = _G })
    if not string.strsplit then
        -- CfxLua native; plain Lua lacks it.
        env.string = setmetatable({
            strsplit = function(sep, value)
                local out = {}
                for part in (value .. sep):gmatch('(.-)' .. sep:gsub('%p', '%%%0')) do
                    out[#out + 1] = part
                end
                return table.unpack(out)
            end,
        }, { __index = string })
    end
    local chunk = assert(loadfile(repoRoot .. 'compat/ox_lib/resource/version/shared.lua', 't', env))
    chunk()
    return lib
end

harness.test('lib.checkDependency treats oxmysql as satisfied while kora_sql is started', function()
    local state = { versions = {}, states = { kora_sql = 'started' } }
    local lib = loadVersionShared(state)
    harness.assertTrue(lib.checkDependency('oxmysql', '2.7.3'), 'aliased to kora_sql')

    state.states.kora_sql = 'stopped'
    local ok, msg = lib.checkDependency('oxmysql', '2.7.3')
    harness.assertFalse(ok, 'kora_sql stopped')
    harness.assertTrue(msg and msg:find("'oxmysql'", 1, true) ~= nil, 'upstream message')

    state.states.kora_sql = 'started'
    state.aliasConvar = 0
    harness.assertFalse(lib.checkDependency('oxmysql', '2.7.3'), 'ox:dependencyAlias 0 disables it')

    state.aliasConvar = nil
    state.versions.oxmysql = '2.7.3'
    state.states.kora_sql = 'missing'
    harness.assertTrue(lib.checkDependency('oxmysql', '2.7.3'), 'a real oxmysql still passes upstream logic')
end)

harness.test('lib.checkDependency on ox_lib uses the hosted ox_lib version, not kora_lib version', function()
    -- `provide 'ox_lib'` makes the name report kora_lib's own version (1.0.0).
    local state = { versions = { ox_lib = '1.0.0' }, states = {}, meta = { kora_lib = { ox_lib_version = '3.39.0' } } }
    local lib = loadVersionShared(state)
    harness.assertTrue(lib.checkDependency('ox_lib', '3.30.0'), "ox_target's 3.30.0 gate passes")
    harness.assertTrue(lib.checkDependency('ox_lib', '3.39.0'), 'equal version passes')
    local ok, msg = lib.checkDependency('ox_lib', '3.40.0')
    harness.assertFalse(ok, 'a newer requirement still fails')
    harness.assertTrue(msg and msg:find('current version: 3.39.0', 1, true) ~= nil, msg)

    state.meta = nil
    harness.assertFalse(
        lib.checkDependency('ox_lib', '3.30.0'),
        'without ox_lib_version it reads the version field as before'
    )
end)

harness.report('ox provide')
