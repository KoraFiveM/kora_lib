local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local testDir = scriptDir .. '../'
local repoRoot = testDir .. '../../'
package.path = testDir .. '?.lua;' .. package.path

local harness = require('harness')
local mocks = require('mocks')
mocks.install()

local convars = { kora_locale = 'en', kora_locales = 'en,de' }
local kvps = {}
local events = {}
local files = {
    ['example/locales/en.lua'] = "return { greeting = 'Hello %{name}', positional = 'Hello %s', fallback = 'English', literal = 'Value: %{a.b}' }",
    ['example/locales/de.lua'] = "return { greeting = 'Hallo %{name}', positional = 'Hallo %s' }",
    ['legacy/locales/en.lua'] = "local Translations = { greeting = 'Legacy English' }\nLang = Lang or Locale:new({ warnOnMissing = true })\nLang:addLocale('en', Translations)\nreturn Translations",
}

local englishFile = assert(io.open(repoRoot .. 'locales/en.lua', 'rb'))
files['kora_lib/locales/en.lua'] = englishFile:read('*a')
englishFile:close()

_G.GetConvar = function(name, fallback)
    return convars[name] or fallback
end
_G.GetResourceKvpString = function(key)
    return kvps[key]
end
_G.SetResourceKvp = function(key, value)
    kvps[key] = value
end
_G.TriggerEvent = function(name, ...)
    events[#events + 1] = { name = name, ... }
end
_G.LoadResourceFile = function(resource, path)
    return files[resource .. '/' .. path]
end
_G.GetCurrentResourceName = function()
    return 'kora_lib'
end
dofile(repoRoot .. 'local/locales/shared.lua')
_G.GetCurrentResourceName = function()
    return 'example'
end
dofile(repoRoot .. 'build/initiate.lua')
dofile(repoRoot .. 'modules/logging/shared.lua')
dofile(repoRoot .. 'modules/locales/shared.lua')
dofile(repoRoot .. 'modules/locales/client.lua')

harness.test('uses the configured fallback before a player preference exists', function()
    harness.assertEqual(Kora.lang('greeting', { name = 'Ada' }), 'Hello Ada')
end)

harness.test('treats named placeholders and replacements as literal text', function()
    harness.assertEqual(Kora.lang('literal', { ['a.b'] = '50% complete' }), 'Value: 50% complete')
end)

harness.test('falls back to English when the configured language is invalid', function()
    local configured = convars.kora_locale
    convars.kora_locale = '../outside'
    Kora.locale._language = nil

    harness.assertEqual(Kora.locale.getLanguage(), 'en')
    harness.assertEqual(Kora.lang('greeting', { name = 'Ada' }), 'Hello Ada')

    convars.kora_locale = configured
end)

harness.test('rejects malformed explicit resource names before locale file lookup', function()
    harness.assertThrows(function()
        Kora.locale.translate('../legacy', 'greeting')
    end)
end)

harness.test('stores a player language in client KVP and switches lookup immediately', function()
    local ok, err = Kora.locale.setLanguage('de')
    harness.assertTrue(ok, err)
    harness.assertEqual(kvps.locale, 'de', 'language should be stored in kora_lib client KVP')
    harness.assertEqual(Kora.locale.getLanguage(), 'de')
    harness.assertEqual(Kora.lang('greeting', { name = 'Ada' }), 'Hallo Ada')
    harness.assertEqual(Kora.lang('positional', 'Ada'), 'Hallo Ada')
    harness.assertEqual(Kora.lang('fallback'), 'English', 'missing selected-language keys should fall back to English')
    harness.assertEqual(events[#events].name, 'kora_lib:client:localeChanged')
end)

harness.test('rejects a language the server has not offered', function()
    local ok = Kora.locale.setLanguage('fr')
    harness.assertFalse(ok)
    harness.assertEqual(Kora.locale.getLanguage(), 'de', 'a rejected choice must not overwrite the preference')
end)

harness.test('loads compatibility locale tables without executing their side effects', function()
    harness.assertEqual(Kora.locale.translate('legacy', 'greeting'), 'Legacy English')
end)

harness.test('every bundled English key resolves through both Lua loaders', function()
    local catalog = dofile(repoRoot .. 'locales/en.lua')
    local function check(values, prefix)
        for name, value in pairs(values) do
            local key = prefix .. name
            if type(value) == 'table' then
                check(value, key .. '.')
            else
                harness.assertTrue(type(value) == 'string' and value:match('%S') ~= nil and value ~= key, key)
                harness.assertEqual(KoraLang(key), value, key)
                harness.assertEqual(Kora.locale.translate('kora_lib', key), value, key)
            end
        end
    end
    check(catalog, '')
end)

harness.report('locales')
