local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local repoRoot = scriptDir .. '../../../'
package.path = scriptDir .. '../?.lua;' .. package.path

local harness = require('harness')
local handlers = {}

_G.AddEventHandler = function(name, handler)
    handlers[name] = handler
end

dofile(repoRoot .. 'build/initiate.lua')
dofile(repoRoot .. 'modules/logging/shared.lua')
dofile(repoRoot .. 'modules/util/shared.lua')
dofile(repoRoot .. 'modules/bridge/compat/shared/provide_export.lua')

harness.test('provideExport registers callable values under another identity', function()
    local expected = function()
        return true
    end
    Kora.compat.provideExport('legacy-resource', 'action', expected)
    local provided
    handlers['__cfx_export_legacy-resource_action'](function(value)
        provided = value
    end)
    harness.assertEqual(provided, expected)
end)

harness.report('bridge_compat_shared')
