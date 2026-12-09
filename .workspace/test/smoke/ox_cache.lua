-- compat/ox_lib/resource/cache/kora_client.lua: ox's `cache` is fed by Kora.cache instead of
-- upstream's own 100 ms loop. Same keys, same `ox_lib:cache:<key>` events, no extra thread.
local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local testDir = scriptDir .. '../'
local repoRoot = testDir .. '../../'
package.path = testDir .. '?.lua;' .. package.path

local harness = require('harness')
local mocks = require('mocks')

local m = mocks.install()

dofile(repoRoot .. 'config.lua')
dofile(repoRoot .. 'build/initiate.lua')
dofile(repoRoot .. 'modules/logging/shared.lua')
dofile(repoRoot .. 'modules/util/shared.lua')

local state = { ped = 100, vehicle = 0, seat = -1, weapon = joaat('WEAPON_UNARMED') }
_G.PlayerId = function()
    return 5
end
_G.GetPlayerServerId = function()
    return 42
end
_G.NetworkIsSessionStarted = function()
    return true
end
_G.PlayerPedId = function()
    return state.ped
end
_G.GetVehiclePedIsIn = function()
    return state.vehicle
end
_G.GetVehiclePedIsTryingToEnter = function()
    return 0
end
_G.GetSeatPedIsTryingToEnter = function()
    return -1
end
_G.GetVehicleMaxNumberOfPassengers = function()
    return 3
end
_G.GetPedInVehicleSeat = function(_, seat)
    if state.vehicle ~= 0 and seat == state.seat then
        return state.ped
    end
    return 0
end
_G.GetSelectedPedWeapon = function()
    return state.weapon
end
_G.GetEntityHealth = function()
    return 200
end
_G.IsPedFatallyInjured = function()
    return false
end
_G.GetPedArmour = function()
    return 0
end
_G.GetPlayerStamina = function()
    return 100
end
_G.GetEntityCoords = function()
    return { x = 0.0, y = 0.0, z = 0.0 }
end

dofile(repoRoot .. 'local/resources/client.lua')
dofile(repoRoot .. 'modules/cache/client.lua')

-- Record every ox cache event in order.
local events = {}
local realTrigger = _G.TriggerEvent
_G.TriggerEvent = function(name, value, old, ...)
    if type(name) == 'string' and name:find('^ox_lib:cache:') then
        events[#events + 1] = { key = name:sub(#'ox_lib:cache:' + 1), value = value, old = old }
    end
    if realTrigger then
        return realTrigger(name, value, old, ...)
    end
end

local createThreadCalls = 0
local realCreateThread = _G.CreateThread
_G.CreateThread = function(fn)
    createThreadCalls = createThreadCalls + 1
    return realCreateThread(fn)
end

-- Same environment shape host.lua gives the vendored ox scripts: `lib` and `cache` in a sandbox.
local env = setmetatable({ lib = {}, cache = { resource = 'ox_lib', game = 'gta5' } }, { __index = _G })
local source = assert(io.open(repoRoot .. 'compat/ox_lib/resource/cache/kora_client.lua')):read('a')
assert(load(source, '@@ox_lib/resource/cache/kora_client.lua', 't', env))()
local oxCache = env.cache

local function lastEvent(key)
    for i = #events, 1, -1 do
        if events[i].key == key then
            return events[i]
        end
    end
end

harness.test('starts no thread of its own', function()
    harness.assertEqual(createThreadCalls, 0, 'kora_client.lua must not create a thread')
end)

harness.test('initial values come from Kora.cache', function()
    harness.assertEqual(oxCache.playerId, 5, 'playerId')
    harness.assertEqual(oxCache.serverId, 42, 'serverId')
    harness.assertEqual(oxCache.ped, 100, 'ped')
    harness.assertEqual(oxCache.vehicle, false, 'vehicle false on foot')
    harness.assertEqual(oxCache.seat, false, 'seat false on foot')
    harness.assertEqual(oxCache.weapon, false, 'unarmed is false, as upstream')
    harness.assertEqual(env.lib.cache('ped'), 100, 'lib.cache reads the same table')
end)

harness.test('entering a vehicle updates vehicle and seat with ox events', function()
    events = {}
    state.vehicle, state.seat = 300, 0
    m.step()
    harness.assertEqual(oxCache.vehicle, 300, 'vehicle')
    harness.assertEqual(oxCache.seat, 0, 'seat')
    harness.assertEqual(lastEvent('vehicle').value, 300, 'ox_lib:cache:vehicle fired')
    harness.assertEqual(lastEvent('vehicle').old, false, 'with the old value')
    harness.assertEqual(lastEvent('seat').value, 0, 'ox_lib:cache:seat fired')
end)

harness.test('weapon changes map to ox values', function()
    state.weapon = joaat('WEAPON_PISTOL')
    m.step()
    harness.assertEqual(oxCache.weapon, joaat('WEAPON_PISTOL'), 'armed weapon hash')
    state.weapon = joaat('WEAPON_UNARMED')
    m.step()
    harness.assertEqual(oxCache.weapon, false, 'back to false when unarmed')
end)

harness.test('leaving the vehicle clears vehicle and seat', function()
    state.vehicle = 0
    m.step()
    harness.assertEqual(oxCache.vehicle, false, 'vehicle')
    harness.assertEqual(oxCache.seat, false, 'seat')
end)

harness.test('a ped of 0 (ped swap) is ignored, as upstream', function()
    state.ped = 0
    m.step()
    harness.assertEqual(oxCache.ped, 100, 'ped keeps the last real handle')
    state.ped = 101
    m.step()
    harness.assertEqual(oxCache.ped, 101, 'new ped once the swap finishes')
end)

harness.test('no event fires when nothing changed', function()
    events = {}
    m.step()
    harness.assertEqual(#events, 0, 'unchanged state is silent')
end)

harness.report('ox_cache')
