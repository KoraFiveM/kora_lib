local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local testDir = scriptDir .. '../'
local repoRoot = testDir .. '../../'
package.path = testDir .. '?.lua;' .. package.path

local harness = require('harness')

local initSource
local function readInit()
    if not initSource then
        local handle = assert(io.open(repoRoot .. 'init.lua', 'rb'))
        initSource = handle:read('a')
        handle:close()
    end
    return initSource
end

-- `chunkName` is the name FXServer gives the file: '@@ox_lib/init.lua' when a manifest includes
-- '@ox_lib/init.lua' and kora_lib's `provide 'ox_lib'` resolves it (seen on artifact 38781).
local function runInit(marker, legacy, existingLocale, chunkName)
    local loaded = {}
    local metadataReads = {}
    _G.OX_LOADER_RAN = false
    _G.Locale = existingLocale
    _G.exports = { kora_lib = {} }
    _G.IsDuplicityVersion = function()
        return true
    end
    _G.AddEventHandler = function() end
    _G.GetCurrentResourceName = function()
        return 'consumer'
    end
    _G.GetResourceMetadata = function(_, key)
        metadataReads[#metadataReads + 1] = key
        if key == 'kora_compat' then
            return marker
        end
        if key == 'kora_ox_compat' then
            return legacy
        end
    end
    _G.LoadResourceFile = function(resource, path)
        loaded[#loaded + 1] = path
        if path == 'compat/ox_lib/init.lua' then
            return 'OX_LOADER_RAN = true\n'
        end
        if path == 'compat/qb-core/shared/locale.lua' then
            return 'Locale = { loaded = true }\n'
        end
        error('unexpected LoadResourceFile ' .. tostring(resource) .. ':' .. tostring(path))
    end

    if chunkName then
        assert(load(readInit(), chunkName))()
    else
        dofile(repoRoot .. 'init.lua')
    end
    return loaded, _G.OX_LOADER_RAN == true, metadataReads
end

harness.test('included as @ox_lib/init.lua through provide, the ox loader runs without a marker', function()
    local loaded, ran = runInit(nil, nil, nil, '@@ox_lib/init.lua')
    harness.assertEqual(table.concat(loaded, ','), 'compat/ox_lib/init.lua', 'loader path')
    harness.assertTrue(ran, 'loader ran')
end)

harness.test('a single leading @ in the chunk name is also recognised', function()
    local _, ran = runInit(nil, nil, nil, '@ox_lib/init.lua')
    harness.assertTrue(ran, 'loader ran')
end)

harness.test('included as @kora_lib/init.lua, no ox loader runs', function()
    local loaded, ran = runInit(nil, nil, nil, '@@kora_lib/init.lua')
    harness.assertEqual(#loaded, 0, 'no file loaded')
    harness.assertFalse(ran, 'loader did not run')
end)

harness.test('a lookalike path does not count as ox_lib', function()
    local _, ran = runInit(nil, nil, nil, '@@not_ox_lib/init.lua')
    harness.assertFalse(ran, 'loader did not run')
end)

harness.test('included as ox_lib next to another marker token, both apply', function()
    local loaded, ran = runInit('qb_locale', nil, nil, '@@ox_lib/init.lua')
    harness.assertTrue(ran, 'ox loader ran')
    harness.assertTrue(
        table.concat(loaded, ','):find('compat/qb-core/shared/locale.lua', 1, true) ~= nil,
        'locale loaded'
    )
end)

harness.test('no shim loads without a marker, and each key is read once', function()
    local loaded, ran, reads = runInit(nil, nil)
    harness.assertEqual(#loaded, 0, 'no file loaded')
    harness.assertFalse(ran, 'loader did not run')
    harness.assertEqual(table.concat(reads, ','), 'kora_compat,kora_ox_compat', 'one read per key')
end)

harness.test('a legacy marker that is not yes loads nothing', function()
    local loaded, ran = runInit(nil, 'no')
    harness.assertEqual(#loaded, 0, 'no file loaded')
    harness.assertFalse(ran, 'loader did not run')
end)

harness.test('a legacy kora_ox_compat yes still loads the ox loader only', function()
    local loaded, ran = runInit(nil, 'yes')
    harness.assertEqual(table.concat(loaded, ','), 'compat/ox_lib/init.lua', 'loader path')
    harness.assertTrue(ran, 'loader ran')
end)

harness.test('kora_compat ox loads the ox loader and nothing else', function()
    local loaded, ran, reads = runInit('ox', nil)
    harness.assertEqual(table.concat(loaded, ','), 'compat/ox_lib/init.lua')
    harness.assertTrue(ran, 'loader ran')
    harness.assertEqual(#reads, 1, 'the legacy key is not read when kora_compat exists')
end)

harness.test('kora_compat qb_locale defines Locale without the ox loader', function()
    local loaded, ran = runInit('qb_locale', nil)
    harness.assertEqual(table.concat(loaded, ','), 'compat/qb-core/shared/locale.lua')
    harness.assertFalse(ran, 'ox loader did not run')
    harness.assertTrue(_G.Locale and _G.Locale.loaded, 'Locale defined')
end)

harness.test('qb_locale does not replace a Locale that already exists', function()
    local original = { existing = true }
    local loaded = runInit('qb_locale', nil, original)
    harness.assertEqual(#loaded, 0, 'locale file not loaded again')
    harness.assertEqual(_G.Locale, original, 'class untouched')
end)

harness.test('qb_shared and polyzone tokens load nothing at init', function()
    local loaded, ran = runInit('qb_shared,polyzone', nil)
    harness.assertEqual(#loaded, 0, 'no file loaded')
    harness.assertFalse(ran, 'loader did not run')
end)

harness.test('a combined marker loads ox and qb_locale', function()
    local loaded, ran = runInit('ox,qb_locale,polyzone', nil)
    harness.assertEqual(#loaded, 2, 'two files')
    harness.assertTrue(ran, 'ox ran')
    harness.assertTrue(_G.Locale ~= nil, 'Locale defined')
end)

harness.report('ox consumer')
