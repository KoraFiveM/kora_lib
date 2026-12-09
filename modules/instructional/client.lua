local displays, nextId = {}, 0
local ownership
local activeIds = {}

local function token(button)
    if button.control ~= nil then
        assert(type(button.control) == 'number', KoraLang('Modules.Instructional.control_invalid'))
        return GetControlInstructionalButton(0, button.control, true)
    end
    local name = button.command or (button.keybind and button.keybind.name)
    assert(type(name) == 'string' and name ~= '', KoraLang('Modules.Instructional.source_required'))
    if name:sub(1, 1) ~= '+' then
        name = '+' .. name
    end
    return GetControlInstructionalButton(0, joaat(name) | 0x80000000, true)
end

local function validate(buttons)
    assert(type(buttons) == 'table' and #buttons > 0, KoraLang('Modules.Instructional.buttons_invalid'))
    for index = 1, #buttons do
        local button = buttons[index]
        assert(
            type(button) == 'table' and type(button.label) == 'string' and button.label ~= '',
            KoraLang('Modules.Instructional.label_invalid', index)
        )
        local count = (button.control ~= nil and 1 or 0)
            + (button.command ~= nil and 1 or 0)
            + (button.keybind ~= nil and 1 or 0)
        assert(
            button.group == nil or (type(button.group) == 'string' and button.group ~= ''),
            KoraLang('Modules.Instructional.group_invalid', index)
        )
        assert(
            button.keyFallback == nil or (type(button.keyFallback) == 'string' and button.keyFallback ~= ''),
            'Instructional button keyFallback must be a non-empty string.'
        )
        assert(count == 1, KoraLang('Modules.Instructional.source_count_invalid', index))
        token(button)
    end
end

local ICONS = {
    b_100 = 'LMB',
    b_101 = 'RMB',
    b_102 = 'MMB',
    b_199 = 'Esc',
    b_1000 = 'Shift',
    b_1013 = 'Ctrl',
    b_1015 = 'Alt',
    b_1002 = '⇥',
    b_1003 = '↵',
    b_1004 = '⌫',
    b_194 = '↑',
    b_195 = '↓',
    b_1009 = 'PgUp',
    b_1010 = 'PgDn',
}

-- GetControlInstructionalButton returns `t_<n>` (bare control id) or `b_<n>`
-- (glyph slot with no friendly name in our map). Neither number is a key name:
-- prefer ICONS, then the button's `keyFallback`, and never show the raw id.
local function keyLabel(button)
    local value = token(button)
    if type(value) ~= 'string' or value == '' then
        return button.keyFallback or '?'
    end
    if value:match('^t_%d+$') then
        return button.keyFallback
    end
    local name = value:gsub('^t_', '', 1)
    local icon = ICONS[name] or ICONS[value]
    if icon then
        return icon
    end
    if button.keyFallback then
        return button.keyFallback
    end
    if name:match('^b_%d+$') or value:match('^b_%d+$') then
        return nil
    end
    return name
end

local lastPayload

local function publish()
    local rows, byLabel = {}, {}
    for index = 1, #activeIds do
        local display = displays[activeIds[index]]
        if display then
            for _, button in ipairs(display.buttons) do
                local label = button.group or button.label
                local row = byLabel[label]
                if not row then
                    row = { label = label, keys = {} }
                    byLabel[label] = row
                    rows[#rows + 1] = row
                end
                local key = keyLabel(button)
                local seen = key == nil
                for _, existing in ipairs(row.keys) do
                    if existing == key then
                        seen = true
                        break
                    end
                end
                if not seen then
                    row.keys[#row.keys + 1] = key
                end
            end
        end
    end
    local parts = {}
    for _, row in ipairs(rows) do
        parts[#parts + 1] = row.label .. '=' .. table.concat(row.keys, '+')
    end
    local encoded = table.concat(parts, '\n')
    if encoded == lastPayload then
        return
    end
    lastPayload = encoded
    Kora.nui.send('instructional:set', { buttons = rows })
end

local function hide(id)
    if not displays[id] then
        return false
    end
    displays[id] = nil
    for index = 1, #activeIds do
        if activeIds[index] == id then
            table.remove(activeIds, index)
            break
        end
    end
    ownership.untrack(id)
    publish()
    return true
end

ownership = Kora.resources.registry(hide)

---@param buttons KoraInstructionalButton[]
---@return KoraInstructionalHandle
function Kora.instructional.show(buttons)
    validate(buttons)
    nextId = nextId + 1
    local id, display = nextId, { buttons = buttons }
    displays[id] = display
    activeIds[#activeIds + 1] = id
    ownership.track(GetInvokingResource() or GetCurrentResourceName(), id)
    publish()
    return {
        setButtons = function(updated)
            validate(updated)
            if displays[id] ~= display then
                return false
            end
            display.buttons = updated
            publish()
            return true
        end,
        hide = function()
            return hide(id)
        end,
        isVisible = function()
            return displays[id] == display
        end,
    }
end
