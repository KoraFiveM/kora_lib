local H = dofile('.workspace/test/harness.lua')
H.test('pinned legacy UI exports are present', function()
    local contract = dofile('.workspace/test/contracts/legacy_ui.lua')
    local function read(path)
        local f = assert(io.open(path, 'r'))
        local value = f:read('*a')
        f:close()
        return value
    end
    local menu, input =
        read('modules/bridge/compat/qb/ui/qb-menu.lua'), read('modules/bridge/compat/qb/ui/qb-input.lua')
    for _, name in ipairs(contract.koraMenu.exports) do
        H.assertTrue(
            menu:find('"' .. name .. '"', 1, true) or menu:find("'" .. name .. "'", 1, true),
            'qb-menu export ' .. name
        )
    end
    for _, name in ipairs(contract.koraInput.exports) do
        H.assertTrue(input:find('"' .. name .. '"', 1, true), 'qb-input export ' .. name)
    end
end)
H.test('pinned legacy qb-minigames exports are present', function()
    local contract = dofile('.workspace/test/contracts/legacy_ui.lua')
    local function read(path)
        local f = assert(io.open(path, 'r'))
        local value = f:read('*a')
        f:close()
        return value
    end
    local minigames = read('modules/bridge/compat/qb/ui/qb-minigames.lua')
    for _, name in ipairs(contract.koraMinigames.exports) do
        H.assertTrue(
            minigames:find('"' .. name .. '"', 1, true) or minigames:find("'" .. name .. "'", 1, true),
            'qb-minigames export ' .. name
        )
    end
end)
H.report('bridge_compat_contract')
