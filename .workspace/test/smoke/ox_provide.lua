-- kora_lib answers to PolyZone through `provide`; FXServer resolves `@name/file` includes through
-- provide, so legacy manifests are used unmodified. These tests pin the files and manifest entries
-- that depends on, and that kora_lib no longer hosts ox_lib.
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

harness.test('kora_lib provides PolyZone and no longer hosts ox_lib', function()
    harness.assertTrue(manifest:find("\nprovide 'PolyZone'\n", 1, true) ~= nil, 'provide PolyZone')
    harness.assertTrue(manifest:find("provide 'ox_lib'", 1, true) == nil, 'no provide ox_lib')
    harness.assertTrue(manifest:find('ox_lib_version', 1, true) == nil, 'no ox_lib_version')
    harness.assertTrue(manifest:find('compat/ox_lib/', 1, true) == nil, 'no hosted ox_lib files')
    harness.assertTrue(readFile('server/ox_guard.lua') == nil, 'ox_lib guard removed')
end)

harness.test('no manifest patcher or grant file is loaded', function()
    harness.assertTrue(manifest:find('ox_patcher', 1, true) == nil, 'patcher not listed')
    harness.assertTrue(readFile('server/ox_patcher.lua') == nil, 'patcher removed')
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

harness.report('ox provide')
