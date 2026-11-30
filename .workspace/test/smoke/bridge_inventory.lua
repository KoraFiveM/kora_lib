local scriptDir = debug.getinfo(1, 'S').source:match('^@(.*/)') or '.workspace/test/smoke/'
local root = scriptDir .. '../../../'

local failures = 0
local function check(condition, name)
    if condition then
        print('PASS bridge_inventory: ' .. name)
    else
        failures = failures + 1
        print('FAIL bridge_inventory: ' .. name)
    end
end

local calls, registered = {}, {}
local function recorder(resource)
    return setmetatable({}, {
        __index = function(_, method)
            return function(_, ...)
                calls[#calls + 1] = { resource = resource, method = method, args = { ... } }
                return resource == 'ox_inventory' and method == 'Search' and 2 or true
            end
        end,
    })
end

local function load(provider, server)
    calls, registered = {}, {}
    _G.Config = { Bridge = { inventory = provider } }
    _G.Kora = { bridge = {} }
    _G.IsDuplicityVersion = function()
        return server
    end
    _G.GetInvokingResource = function()
        return 'kora_test'
    end
    _G.LoadResourceFile = function(_, path)
        local file = io.open(root .. path, 'rb')
        if not file then
            return nil
        end
        local source = file:read('*a')
        file:close()
        return source
    end
    _G.exports = setmetatable({}, {
        __call = function(_, name, fn)
            registered[name] = fn
        end,
        __index = function(_, resource)
            return recorder(resource)
        end,
    })
    assert(loadfile(root .. 'modules/bridge/bridge_init.lua'))()
end

load('kora_inventory', true)
Kora.bridge.addItem(7, 'bread', 2, nil, { q = 1 })
check(calls[1].resource == 'qb-inventory' and calls[1].method == 'AddItem', 'addItem calls the qb-inventory export')
check(
    calls[1].args[6] == nil and calls[1].args[8] == 'kora_test',
    'addItem passes the invoking resource as the caller argument'
)
Kora.bridge.removeItem(7, 'bread', 1, nil, 'custom')
check(calls[2].args[5] == 'custom' and calls[2].args[7] == 'kora_test', 'an explicit reason is kept next to the caller')
Kora.bridge.setItemInfo(7, 'harness', { a = 1 }, 3)
check(
    calls[3].method == 'SetItemData' and calls[3].args[3] == 'info' and calls[3].args[5] == 3,
    'setItemInfo maps to SetItemData'
)
check(
    registered.bridge_hasItem == Kora.bridge.hasItem and registered.bridge_addItem == Kora.bridge.addItem,
    'bridge exports are registered'
)

load('kora_inventory', false)
Kora.bridge.hasItem('lockpick', 2)
check(
    calls[1].resource == 'qb-inventory' and calls[1].args[1] == 'lockpick' and calls[1].args[2] == 2,
    'client hasItem takes (item, amount)'
)
check(Kora.bridge.imageUrl('bread') == true and calls[2].method == 'imageUrl', 'client imageUrl asks kora_inventory')

load('ox_inventory', true)
check(Kora.bridge.hasItem(7, 'bread', 2) == true, 'ox hasItem compares Search count')
check(Kora.bridge.hasItem(7, 'bread', 3) == false, 'ox hasItem is false below the amount')
Kora.bridge.addItem(7, 'bread', 2, 4, { q = 1 })
local add = calls[#calls]
check(add.method == 'AddItem' and add.args[4].q == 1 and add.args[5] == 4, 'ox addItem passes metadata then slot')
load('ox_inventory', false)
check(Kora.bridge.imageUrl('bread') == 'nui://ox_inventory/web/images/bread.webp', 'ox imageUrl points at ox art')

if failures > 0 then
    os.exit(1)
end
