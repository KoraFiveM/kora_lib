local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local testDir = scriptDir .. '../'
local repoRoot = testDir .. '../../'
package.path = testDir .. '?.lua;' .. package.path

local harness = require('harness')

_G.KORA_OX_PATCHER_EMBEDDED = true
local patcher = dofile(repoRoot .. 'server/ox_patcher.lua')

local function existsAlways()
    return true
end

local function memoryFs(seed)
    local files = {}
    for key, value in pairs(seed or {}) do
        files[key] = value
    end
    return {
        files = files,
        read = function(path)
            if files.corrupt == path then
                files.corrupt = nil
                return 'CORRUPT'
            end
            return files[path]
        end,
        write = function(path, data)
            if files.failWrite == path then
                return nil, 'disk full'
            end
            files[path] = data
            return true
        end,
        exists = function(path)
            return files[path] ~= nil
        end,
        remove = function(path)
            files[path] = nil
            return true
        end,
        rename = function(from, to)
            if files.blockRename then
                return nil, 'Permission denied'
            end
            if not files[from] then
                return nil, 'missing source'
            end
            files[to] = files[from]
            files[from] = nil
            if files.corruptOnRename == to then
                files.corrupt = to
                files.corruptOnRename = nil
            end
            return true
        end,
    }
end

harness.test('leaves @ox_lib/init.lua to provide and maps other ox_lib files', function()
    local text = [[
shared_script '@ox_lib/init.lua'
shared_script "@ox_lib/init.lua"
shared_scripts {
    '@ox_lib/init.lua',
    "@ox_lib/imports/locale/shared.lua",
}
]]
    local out, changed = patcher.rewriteManifest(text, existsAlways)
    harness.assertTrue(changed, 'changed')
    harness.assertEqual(select(2, out:gsub('@ox_lib/init%.lua', '')), 3, 'init includes stay')
    harness.assertTrue(out:find('@kora_lib/init.lua', 1, true) == nil, 'not pointed at kora_lib')
    harness.assertTrue(out:find('"@kora_lib/compat/ox_lib/imports/locale/shared.lua"', 1, true) ~= nil, 'other path')
    harness.assertTrue(out:find("kora_compat 'ox'", 1, true) ~= nil, 'marker for the other path')
    harness.assertTrue(out:find('kora_ox_compat', 1, true) == nil, 'new marker only')
end)

harness.test('a typical ox_lib manifest is not changed at all', function()
    local text = table.concat({
        "fx_version 'cerulean'",
        "game 'gta5'",
        "lua54 'yes'",
        "dependency 'ox_lib'",
        "dependencies { 'ox_lib', '/onesync' }",
        "ox_lib 'locale'",
        "ox_libs { 'table', 'math' }",
        "shared_script '@ox_lib/init.lua'",
        "shared_script '@qb-core/shared/locale.lua'",
        "client_script 'client.lua'",
        '',
    }, '\n')
    local out, changed, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(out, text, 'untouched')
    harness.assertFalse(changed, 'unchanged')
    harness.assertEqual(#warnings, 0, 'no warnings')
end)

harness.test('keeps CRLF and does not rewrite comments', function()
    local text =
        "client_script '@PolyZone/client.lua'\r\n-- client_script '@PolyZone/client.lua'\r\n--[[\r\nclient_script '@PolyZone/client.lua'\r\n]]\r\n"
    local out = patcher.rewriteManifest(text, existsAlways)
    harness.assertTrue(out:find('\r\n') ~= nil, 'crlf kept')
    harness.assertEqual(select(2, out:gsub('@PolyZone/client%.lua', '')), 2, 'comment copies stay')
    harness.assertTrue(out:find("'@kora_lib/compat/PolyZone/client.lua'", 1, true) ~= nil, 'code copy rewritten')
end)

harness.test('ox_lib names stay, a stray provide ox_lib goes, and it is idempotent', function()
    local text = [[
dependency 'ox_lib'
dependency "ox_lib"
dependency('ox_lib')
dependencies { 'ox_lib', 'oxmysql' }
provide 'ox_lib'
provides { 'ox_lib', 'qb-menu' }
ox_lib 'locale'
ox_libs { 'table', 'math' }
shared_script '@ox_lib/init.lua'
shared_script '@kora_lib/init.lua'
-- dependency 'ox_lib'
]]
    local once, _, warnings = patcher.rewriteManifest(text, existsAlways)
    local twice, changed = patcher.rewriteManifest(once, existsAlways)
    harness.assertTrue(once:find("^dependency 'ox_lib'") ~= nil, 'single dependency stays')
    harness.assertTrue(once:find('dependency "ox_lib"', 1, true) ~= nil, 'double dependency stays')
    harness.assertTrue(once:find("dependency('ox_lib')", 1, true) ~= nil, 'call dependency stays')
    harness.assertTrue(once:find("'ox_lib', 'kora_sql'", 1, true) ~= nil, 'dependency table: only oxmysql changes')
    harness.assertTrue(once:find('qb%-menu') ~= nil, 'other provide stays')
    harness.assertTrue(once:find("provides { 'ox_lib'", 1, true) == nil, 'ox_lib dropped from provides')
    harness.assertTrue(once:find("\nprovide 'ox_lib'") == nil, 'no provide ox_lib')
    harness.assertTrue(once:find("\nox_lib 'locale'") ~= nil, 'preload directive stays')
    harness.assertTrue(once:find("\nox_libs { 'table', 'math' }") ~= nil, 'preload list stays')
    harness.assertTrue(once:find('kora_ox_lib', 1, true) == nil, 'no renamed directive')
    harness.assertTrue(once:find("shared_script '@ox_lib/init.lua'", 1, true) ~= nil, 'init include stays')
    harness.assertTrue(once:find('kora_compat', 1, true) == nil, 'no marker needed')
    harness.assertTrue(once:find('}}') == nil, 'tables are not doubled')
    harness.assertTrue(once:find("%-%- dependency 'ox_lib'") ~= nil, 'comment stays')
    harness.assertTrue(#warnings >= 1, 'provide removal is warned')
    harness.assertEqual(once, twice, 'second pass')
    harness.assertFalse(changed, 'second pass reports no change')
end)

harness.test('warns when the mapped file is missing', function()
    local text = "files { '@ox_lib/does-not-exist.lua' }\n"
    local _, _, warnings = patcher.rewriteManifest(text, function()
        return false
    end)
    harness.assertEqual(#warnings, 1, 'one warning')
    harness.assertTrue(warnings[1]:find('does%-not%-exist%.lua') ~= nil, warnings[1])
end)

-- The file-handling tests use a PolyZone include: it is one the patcher still rewrites.
local SAMPLE = "client_script '@PolyZone/client.lua'\n"

harness.test('patches __resource.lua once and never overwrites the backup', function()
    local path = '/res/__resource.lua'
    local fs = memoryFs({ [path] = SAMPLE })
    local status = patcher.applyFile(path, fs, existsAlways)
    harness.assertEqual(status, 'patched', 'first')
    local backup = fs.files[path .. '.kora-orig']
    harness.assertEqual(backup, SAMPLE, 'backup')
    fs.files[path] = SAMPLE .. '-- edited after backup\n'
    patcher.applyFile(path, fs, existsAlways)
    harness.assertEqual(fs.files[path .. '.kora-orig'], backup, 'backup not overwritten')
end)

harness.test('an ox_lib-only manifest is not written and gets no backup', function()
    local path = '/res/fxmanifest.lua'
    local original = "dependency 'ox_lib'\nshared_script '@ox_lib/init.lua'\n"
    local fs = memoryFs({ [path] = original })
    harness.assertEqual(patcher.applyFile(path, fs, existsAlways), 'unchanged', 'status')
    harness.assertEqual(fs.files[path], original, 'untouched')
    harness.assertTrue(fs.files[path .. '.kora-orig'] == nil, 'no backup')
end)

harness.test('a write failure restores the backup', function()
    local path = '/res/fxmanifest.lua'
    local original = SAMPLE
    local fs = memoryFs({
        [path] = original,
        corruptOnRename = path,
    })
    local status, detail = patcher.applyFile(path, fs, existsAlways)
    harness.assertEqual(status, 'restored', detail or status)
    harness.assertEqual(fs.files[path], original, 'original restored')
    harness.assertEqual(fs.files[path .. '.kora-orig'], original, 'backup kept')
end)

harness.test('a blocked rename never deletes the manifest', function()
    local path = '/res/fxmanifest.lua'
    local fs = memoryFs({ [path] = SAMPLE, blockRename = true })
    local status = patcher.applyFile(path, fs, existsAlways)
    harness.assertEqual(status, 'patched', 'patched in place')
    harness.assertTrue(
        fs.files[path] ~= nil and fs.files[path]:find('@kora_lib/compat/PolyZone/client.lua', 1, true) ~= nil,
        'manifest present'
    )
    harness.assertTrue(fs.files[path .. '.kora-tmp'] == nil, 'temp removed')
end)

harness.test('a failed temporary write leaves the manifest untouched', function()
    local path = '/res/fxmanifest.lua'
    local original = SAMPLE
    local fs = memoryFs({
        [path] = original,
        failWrite = path .. '.kora-tmp',
    })
    local status = patcher.applyFile(path, fs, existsAlways)
    harness.assertEqual(status, 'error', 'status')
    harness.assertEqual(fs.files[path], original, 'untouched')
end)

harness.test('always skips kora_lib and honours the ignore list', function()
    harness.assertTrue(patcher.shouldSkip('kora_lib', ''), 'self')
    harness.assertTrue(patcher.shouldSkip('ox_inventory', ' ox_inventory , other '), 'ignore')
    harness.assertFalse(patcher.shouldSkip('ox_inventory', 'other'), 'not ignored')
end)

local function paths(text)
    local found = {}
    for path in text:gmatch('@kora_lib/([^\'"]+)') do
        found[#found + 1] = path
    end
    return found
end

harness.test('rewrites qb-core shared data includes and leaves the locale to provide', function()
    local text = [[
shared_scripts {
    '@qb-core/shared/locale.lua',
    '@qb-core/shared/items.lua',
    "@qb-core/config.lua",
}
]]
    local out, changed, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertTrue(changed, 'changed')
    harness.assertTrue(out:find("'@qb-core/shared/locale.lua'", 1, true) ~= nil, 'locale stays (kora_core provides qb-core)')
    harness.assertTrue(out:find("'@kora_lib/compat/qb-core/shared/items.lua'", 1, true) ~= nil, 'items')
    harness.assertTrue(out:find('"@kora_lib/compat/qb-core/config.lua"', 1, true) ~= nil, 'config')
    harness.assertTrue(out:find("kora_compat 'qb_shared'", 1, true) ~= nil, 'tokens')
    harness.assertEqual(#warnings, 0, 'no warnings')
end)

harness.test('leaves unmapped qb-core and PolyZone includes alone and warns once each', function()
    local text = "shared_script '@qb-core/shared/functions.lua'\nclient_script '@PolyZone/server.lua'\n"
    local out, changed, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(out, text, 'untouched')
    harness.assertFalse(changed, 'unchanged')
    harness.assertEqual(#warnings, 2, 'one warning per path')
    harness.assertTrue(warnings[1]:find('@qb-core/shared/functions.lua', 1, true) ~= nil, warnings[1])
    harness.assertTrue(warnings[2]:find('@PolyZone/server.lua', 1, true) ~= nil, warnings[2])
end)

harness.test('rewrites PolyZone includes in order and redirects the dependency', function()
    local text = [[
dependency 'PolyZone'
client_scripts {
    '@PolyZone/client.lua',
    '@PolyZone/BoxZone.lua',
    '@PolyZone/EntityZone.lua',
    '@PolyZone/CircleZone.lua',
    '@PolyZone/ComboZone.lua',
}
]]
    local out = patcher.rewriteManifest(text, existsAlways)
    local found = paths(out)
    harness.assertEqual(
        table.concat(found, ','),
        table.concat({
            'compat/PolyZone/client.lua',
            'compat/PolyZone/BoxZone.lua',
            'compat/PolyZone/EntityZone.lua',
            'compat/PolyZone/CircleZone.lua',
            'compat/PolyZone/ComboZone.lua',
        }, ','),
        'order kept'
    )
    harness.assertTrue(out:find("dependency 'kora_lib'", 1, true) ~= nil, 'dependency')
    harness.assertTrue(out:find('@PolyZone', 1, true) == nil, 'no PolyZone import left')
    harness.assertTrue(out:find("kora_compat 'polyzone'", 1, true) ~= nil, 'token')
end)

harness.test('a dependency-only PolyZone manifest gets no marker', function()
    local out = patcher.rewriteManifest("dependency 'PolyZone'\n", existsAlways)
    harness.assertEqual(out, "dependency 'kora_lib'\n")
end)

harness.test('every mapped qb-core and PolyZone target exists and is served by fxmanifest', function()
    local manifestFile = assert(io.open(repoRoot .. 'fxmanifest.lua', 'rb'))
    local manifest = manifestFile:read('a')
    manifestFile:close()

    local text = table.concat({
        "'@qb-core/config.lua'",
        "'@qb-core/shared/main.lua'",
        "'@qb-core/shared/items.lua'",
        "'@qb-core/shared/jobs.lua'",
        "'@qb-core/shared/gangs.lua'",
        "'@qb-core/shared/vehicles.lua'",
        "'@qb-core/shared/weapons.lua'",
        "'@qb-core/shared/locations.lua'",
        "'@PolyZone/client.lua'",
        "'@PolyZone/BoxZone.lua'",
        "'@PolyZone/CircleZone.lua'",
        "'@PolyZone/ComboZone.lua'",
        "'@PolyZone/EntityZone.lua'",
    }, '\n')
    local out, _, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(#warnings, 0, 'all mapped')
    local found = paths(out)
    harness.assertEqual(#found, 13, 'all rewritten')
    for _, relative in ipairs(found) do
        local handle = io.open(repoRoot .. relative, 'rb')
        harness.assertTrue(handle ~= nil, 'missing file ' .. relative)
        if handle then
            handle:close()
        end
        local listed = manifest:find("'" .. relative .. "'", 1, true)
            or (relative:match('^compat/qb%-core/shared/') and manifest:find("'compat/qb-core/shared/*.lua'", 1, true))
        harness.assertTrue(listed, 'fxmanifest files{} does not serve ' .. relative)
    end
end)

harness.test('the marker merges tokens, stays idempotent and keeps its comment', function()
    local first = patcher.rewriteManifest(SAMPLE, existsAlways)
    harness.assertTrue(first:find("kora_compat 'polyzone' %-%- added by kora_lib") ~= nil, first)

    local grown = first .. "shared_script '@qb-core/shared/items.lua'\nfiles { '@ox_lib/imports/locale/shared.lua' }\n"
    local second = patcher.rewriteManifest(grown, existsAlways)
    harness.assertTrue(second:find("kora_compat 'ox,qb_shared,polyzone' %-%- added by kora_lib") ~= nil, second)
    harness.assertEqual(select(2, second:gsub('kora_compat', '')), 1, 'one marker directive')

    local third, changed = patcher.rewriteManifest(second, existsAlways)
    harness.assertEqual(third, second, 'idempotent')
    harness.assertFalse(changed, 'no change')
end)

harness.test('a marker mentioned in a comment or string does not count', function()
    local text = "-- kora_compat 'polyzone'\nlocal x = \"kora_compat 'polyzone'\"\n" .. SAMPLE
    local out = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(select(2, out:gsub("\nkora_compat 'polyzone'", '')), 1, 'real marker added')
end)

harness.test('a legacy kora_ox_compat manifest keeps working and is not rewritten for ox', function()
    local legacy = "shared_script '@kora_lib/init.lua'\nkora_ox_compat 'yes' -- added by kora_lib\n"
    local out, changed = patcher.rewriteManifest(legacy, existsAlways)
    harness.assertEqual(out, legacy, 'untouched')
    harness.assertFalse(changed, 'unchanged')
    harness.assertTrue(patcher.readTokens(legacy).ox, 'legacy marker reads as ox')

    local patched = patcher.rewriteManifest(legacy .. "shared_script '@qb-core/shared/items.lua'\n", existsAlways)
    harness.assertTrue(patched:find("kora_ox_compat 'yes'", 1, true) ~= nil, 'legacy line stays')
    harness.assertTrue(patched:find("kora_compat 'ox,qb_shared'", 1, true) ~= nil, 'new marker adds ox and qb_shared')
    local tokens = patcher.readTokens(patched)
    harness.assertTrue(tokens.ox and tokens.qb_shared, 'both read back')
    local again = patcher.rewriteManifest(patched, existsAlways)
    harness.assertEqual(again, patched, 'idempotent')
end)

harness.test('manifests that mention none of the shim names are returned untouched', function()
    local text = "fx_version 'cerulean'\nclient_script 'client.lua'\n"
    local out, changed, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(out, text)
    harness.assertFalse(changed)
    harness.assertEqual(#warnings, 0)
end)

harness.test('a combined manifest is patched once on disk and the second pass writes nothing', function()
    local path = '/res/fxmanifest.lua'
    local fs =
        memoryFs({ [path] = "shared_script '@qb-core/shared/locale.lua'\nclient_script '@PolyZone/client.lua'\n" })
    harness.assertEqual(patcher.applyFile(path, fs, existsAlways), 'patched', 'first')
    local written = fs.files[path]
    harness.assertEqual(patcher.applyFile(path, fs, existsAlways), 'unchanged', 'second')
    harness.assertEqual(fs.files[path], written, 'file stable')
    harness.assertTrue(fs.files[path .. '.kora-orig'] ~= nil, 'backup kept')
end)

harness.test('rewrites oxmysql and mysql-async includes and dependencies to kora_sql', function()
    local text = [[
dependencies { 'oxmysql', "mysql-async", 'kora_core' }
dependency 'oxmysql'
dependency('mysql-async')
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    "@mysql-async/lib/MySQL.lua",
    'server.lua',
}
-- server_script '@oxmysql/lib/MySQL.lua'
]]
    local out, changed, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertTrue(changed, 'changed')
    harness.assertEqual(#warnings, 0, 'no warnings')
    harness.assertTrue(out:find("dependencies { 'kora_sql', \"kora_sql\", 'kora_core' }", 1, true) ~= nil, out)
    harness.assertTrue(out:find("dependency 'kora_sql'", 1, true) ~= nil, 'single dependency')
    harness.assertTrue(out:find("dependency('kora_sql')", 1, true) ~= nil, 'call dependency')
    harness.assertTrue(out:find("'@kora_sql/lib/MySQL.lua'", 1, true) ~= nil, 'oxmysql include')
    harness.assertTrue(out:find('"@kora_sql/lib/MySQL.lua"', 1, true) ~= nil, 'mysql-async include')
    harness.assertTrue(out:find("-- server_script '@oxmysql/lib/MySQL.lua'", 1, true) ~= nil, 'comment stays')
    harness.assertTrue(out:find('kora_compat', 1, true) == nil, 'kora_sql needs no kora_lib marker')
    local again, changedAgain = patcher.rewriteManifest(out, existsAlways)
    harness.assertEqual(again, out, 'idempotent')
    harness.assertFalse(changedAgain, 'second pass unchanged')
end)

harness.test('an SQL include next to @ox_lib/init.lua changes only the SQL line', function()
    local text = "shared_script '@ox_lib/init.lua'\nserver_script '@oxmysql/lib/MySQL.lua'\n"
    local out = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(out, "shared_script '@ox_lib/init.lua'\nserver_script '@kora_sql/lib/MySQL.lua'\n", out)
end)

harness.test('unmapped oxmysql and mysql-async paths stay and are warned', function()
    local text = "server_script '@oxmysql/dist/build.js'\nserver_script '@mysql-async/lib/other.lua'\n"
    local out, changed, warnings = patcher.rewriteManifest(text, existsAlways)
    harness.assertEqual(out, text, 'untouched')
    harness.assertFalse(changed, 'unchanged')
    harness.assertEqual(#warnings, 2, 'one warning per path')
    harness.assertTrue(warnings[1]:find('@oxmysql/dist/build.js', 1, true) ~= nil, warnings[1])
    harness.assertTrue(warnings[2]:find('@mysql-async/lib/other.lua', 1, true) ~= nil, warnings[2])
end)

harness.test('the kora_sql include target exists in kora_sql', function()
    local path = repoRoot .. '../kora_sql/lib/MySQL.lua'
    local handle = io.open(path, 'rb')
    if not handle then
        -- kora_lib can be checked out on its own; the sibling is only checked when present.
        return
    end
    -- server_script includes read straight from disk, so kora_sql needs no files {} entry.
    handle:close()
end)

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
    harness.assertFalse(lib.checkDependency('ox_lib', '3.30.0'), 'without ox_lib_version it reads the version field as before')
end)

harness.test('grants.cfg renders only validated grant lines and round-trips', function()
    local text = patcher.renderGrants({ ox_inventory = true, ['qb-doorlock'] = true, ['bad name'] = true, ['x;quit'] = true },
        'resources/[kora]/kora_lib/grants.cfg')
    harness.assertTrue(text:find('add_filesystem_permission kora_lib write ox_inventory\n', 1, true) ~= nil, text)
    harness.assertTrue(text:find('add_filesystem_permission kora_lib write qb-doorlock\n', 1, true) ~= nil, text)
    harness.assertTrue(text:find('bad name', 1, true) == nil, 'name with a space refused')
    harness.assertTrue(text:find('[;\'"]') == nil, 'no ; or quotes anywhere (FXServer would run what follows a ;)')
    harness.assertTrue(text:find('exec resources/[kora]/kora_lib/grants.cfg', 1, true) ~= nil, 'header names the exec line')
    for line in text:gmatch('[^\n]+') do
        harness.assertTrue(line:sub(1, 1) == '#' or line:match('^add_filesystem_permission kora_lib write [%w_%.%-]+$') ~= nil, line)
    end
    local parsed = patcher.parseGrants(text)
    harness.assertTrue(parsed.ox_inventory and parsed['qb-doorlock'], 'parsed back')
    harness.assertEqual(patcher.renderGrants(parsed, 'resources/[kora]/kora_lib/grants.cfg'), text, 'stable')
end)

harness.test('parseGrants ignores anything but kora_lib write lines', function()
    local parsed = patcher.parseGrants(table.concat({
        'add_filesystem_permission kora_lib write ok_one',
        'add_filesystem_permission other write nope',
        'add_filesystem_permission kora_lib read nope2',
        '#add_filesystem_permission kora_lib write commented',
        'add_ace group.admin command allow',
        'add_filesystem_permission kora_lib write two words',
    }, '\r\n'))
    local names = {}
    for name in pairs(parsed) do
        names[#names + 1] = name
    end
    harness.assertEqual(table.concat(names, ','), 'ok_one')
end)

harness.test('mergeGrants adds new names, keeps recorded ones and drops missing resources', function()
    local recorded = { ox_inventory = true, gone = true }
    local wanted = { ox_inventory = true, ['qb-doorlock'] = true, ['bad name'] = true }
    local merged, added, changed = patcher.mergeGrants(recorded, wanted, function(name)
        return name ~= 'gone'
    end)
    harness.assertTrue(changed, 'changed')
    harness.assertEqual(table.concat(added, ','), 'qb-doorlock')
    harness.assertTrue(merged.ox_inventory and merged['qb-doorlock'] and not merged.gone and not merged['bad name'])
    local _, again, changedAgain = patcher.mergeGrants(merged, wanted, function()
        return true
    end)
    harness.assertEqual(#again, 0, 'nothing new')
    harness.assertFalse(changedAgain, 'stable')
end)

harness.test('grantsExecPath is relative to the server folder', function()
    harness.assertEqual(patcher.grantsExecPath('/srv/fx/resources/[kora]/kora_lib'), 'resources/[kora]/kora_lib/grants.cfg')
    harness.assertEqual(patcher.grantsExecPath('C:\\fx\\resources\\[pre]\\kora_lib\\'), 'resources/[pre]/kora_lib/grants.cfg')
    harness.assertEqual(patcher.grantsExecPath('/opt/other/kora_lib'), '/opt/other/kora_lib/grants.cfg')
    harness.assertEqual(patcher.grantsExecPath('/srv/fx/resources//[kora]/kora_lib'), 'resources/[kora]/kora_lib/grants.cfg')
end)

harness.test('the permission line names kora_lib and the resource', function()
    harness.assertEqual(patcher.grantLine('qb-doorlock'), 'add_filesystem_permission kora_lib write qb-doorlock')
end)

harness.report('ox patcher')
