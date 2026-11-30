local scriptDir = debug.getinfo(1, 'S').source:match('@?(.*/)') or './'
local testDir = scriptDir .. '../'
local repoRoot = testDir .. '../../'
package.path = testDir .. '?.lua;' .. package.path

local harness = require('harness')
local mocks = require('mocks')

mocks.install()

local now = 0
_G.GetGameTimer = function()
    return now
end
local timeouts = {}
_G.SetTimeout = function(ms, fn)
    timeouts[#timeouts + 1] = { ms = ms, fn = fn }
end
local dropped = {}
_G.DropPlayer = function(src, reason)
    dropped[#dropped + 1] = { src = src, reason = reason }
end
local players = { [1] = 'one', [2] = 'two' }
_G.GetPlayerName = function(id)
    return players[id]
end
_G.GetPlayerPed = function(id)
    return id
end
_G.GetCurrentResourceName = function()
    return 'kora_lib'
end
local saved
_G.LoadResourceFile = function()
    return nil
end
_G.SaveResourceFile = function(_, path, data)
    saved = { path = path, data = data }
end
_G.PerformHttpRequest = function() end
_G.Config = { guard = { kickAfter = 3, kickWindow = 1, logFile = 'logs/guard.log', discordWebhook = '' } }

dofile(repoRoot .. 'build/initiate.lua')
dofile(repoRoot .. 'modules/logging/shared.lua')
dofile(repoRoot .. 'modules/util/shared.lua')
Kora.logging.warn = function()
    return true
end
local nearby = true
Kora.distance.player = function()
    return nearby
end
Kora.distance.entity = function()
    return nearby
end
dofile(repoRoot .. 'modules/guard/server.lua')

harness.test('rate allows up to max per window, then resets', function()
    for _ = 1, 3 do
        harness.assertTrue(Kora.guard.rate(1, 'k', 3, 1000), 'within limit')
    end
    harness.assertFalse(Kora.guard.rate(1, 'k', 3, 1000), 'over limit')
    harness.assertTrue(Kora.guard.rate(2, 'k', 3, 1000), 'other players are independent')
    now = now + 1000
    harness.assertTrue(Kora.guard.rate(1, 'k', 3, 1000), 'a new window starts')
end)

harness.test('rateLimits=false makes rate always allow', function()
    Config.guard.rateLimits = false
    for _ = 1, 10 do
        harness.assertTrue(Kora.guard.rate(1, 'off', 1, 1000), 'allowed while the switch is off')
    end
    Config.guard.rateLimits = nil
    harness.assertTrue(Kora.guard.rate(1, 'off', 1, 1000), 'first call counts again')
    harness.assertFalse(Kora.guard.rate(1, 'off', 1, 1000), 'limit applies again')
end)

harness.test('amount rejects out-of-range and non-finite values', function()
    harness.assertEqual(Kora.guard.amount(5, { min = 1, max = 10 }), 5)
    harness.assertEqual(Kora.guard.amount(0), nil)
    harness.assertEqual(Kora.guard.amount(11, { max = 10 }), nil)
    harness.assertEqual(Kora.guard.amount(1.5), nil)
    harness.assertEqual(Kora.guard.amount(1.5, { integer = false }), 1.5)
    harness.assertEqual(Kora.guard.amount(math.huge), nil)
    harness.assertEqual(Kora.guard.amount(0 / 0), nil)
    harness.assertEqual(Kora.guard.amount('5'), nil)
end)

harness.test('string enforces type, length, control characters and pattern', function()
    harness.assertEqual(Kora.guard.string('abc', { max = 5 }), 'abc')
    harness.assertEqual(Kora.guard.string('abcdef', { max = 5 }), nil)
    harness.assertEqual(Kora.guard.string(''), nil)
    harness.assertEqual(Kora.guard.string('a\nb'), nil)
    harness.assertEqual(Kora.guard.string('a b', { pattern = '^[%w_]+$' }), nil)
    harness.assertEqual(Kora.guard.string(5), nil)
end)

harness.test('player validates online, self and distance', function()
    harness.assertEqual(Kora.guard.player(1, 2), 2)
    harness.assertEqual(Kora.guard.player(1, '2'), 2)
    harness.assertEqual(Kora.guard.player(1, 1), nil)
    harness.assertEqual(Kora.guard.player(1, 1, { allowSelf = true }), 1)
    harness.assertEqual(Kora.guard.player(1, 9), nil)
    nearby = false
    harness.assertEqual(Kora.guard.player(1, 2), nil)
    harness.assertEqual(Kora.guard.player(1, 2, { maxDistance = false }), 2)
    nearby = true
end)

harness.test('near never raises', function()
    Kora.distance.player = function()
        error('no ped')
    end
    local ok, reason = Kora.guard.near(1, { x = 0, y = 0, z = 0 })
    harness.assertFalse(ok)
    harness.assertEqual(reason, 'position_unavailable')
    Kora.distance.player = function()
        return nearby
    end
    harness.assertTrue(Kora.guard.near(1, { x = 0, y = 0, z = 0 }))
end)

harness.test('job checks name, duty and grade', function()
    local job = { name = 'police', type = 'leo', onduty = true, grade = { level = 2 } }
    _G.exports = { kora_core = {
        getJob = function()
            return job
        end,
    } }
    harness.assertTrue(Kora.guard.job(1, { names = { 'police' }, onduty = true, minGrade = 2 }))
    harness.assertFalse(Kora.guard.job(1, { names = { 'ems' } }))
    harness.assertFalse(Kora.guard.job(1, { minGrade = 3 }))
    job.onduty = false
    harness.assertFalse(Kora.guard.job(1, { onduty = true }))
end)

harness.test('busy holds until released', function()
    local release = Kora.guard.busy(1, 'x')
    harness.assertTrue(release ~= nil, 'first lock')
    harness.assertEqual(Kora.guard.busy(1, 'x'), nil)
    release()
    harness.assertTrue(Kora.guard.busy(1, 'x') ~= nil, 'lock again after release')
end)

harness.test('violations kick after the configured count and never ban', function()
    dropped = {}
    Kora.guard.violation(2, 'test.code')
    Kora.guard.violation(2, 'test.code')
    harness.assertEqual(#dropped, 0)
    Kora.guard.violation(2, 'test.code')
    harness.assertEqual(#dropped, 1)
    harness.assertEqual(dropped[1].src, 2)
end)

harness.report('guard')
