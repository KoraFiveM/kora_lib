local RESOURCE = 'kora_skills'

local function isStarted()
    return type(GetResourceState) == 'function' and GetResourceState(RESOURCE) == 'started'
end

local function assertSource(src)
    assert(
        Kora.util.isInteger(src) and src > 0,
        KoraLang('Modules.Skills.validation_src_must_be_a_positive_integer_player_id')
    )
end

local function assertSkill(skill)
    assert(
        type(skill) == 'string' and skill ~= '',
        KoraLang('Modules.Skills.validation_skill_must_be_a_non_empty_string')
    )
end

local function assertLocation(location, distance)
    if location ~= nil then
        assert(
            location
                and Kora.util.isFiniteNumber(location.x)
                and Kora.util.isFiniteNumber(location.y)
                and Kora.util.isFiniteNumber(location.z),
            KoraLang('Modules.Skills.validation_location_must_have_finite_x_y_and_z_values')
        )
    end
    assert(
        distance == nil or (Kora.util.isFiniteNumber(distance) and distance > 0),
        KoraLang('Modules.Skills.validation_distance_must_be_a_positive_finite_number')
    )
end

---@return boolean
function Kora.skills.isAvailable()
    return isStarted()
end

---@param src integer
---@param skill? string
---@return table|nil
function Kora.skills.get(src, skill)
    assertSource(src)
    if skill ~= nil then
        assertSkill(skill)
    end
    if not isStarted() then
        return nil
    end
    return exports[RESOURCE]:getRep(src, skill)
end

---@param src integer
---@return table|nil
function Kora.skills.getAll(src)
    assertSource(src)
    if not isStarted() then
        return nil
    end
    return exports[RESOURCE]:getAllRep(src)
end

---@param src integer
---@param skill string
---@param level integer
---@return boolean
function Kora.skills.hasLevel(src, skill, level)
    assertSource(src)
    assertSkill(skill)
    assert(
        Kora.util.isInteger(level) and level > 0,
        KoraLang('Modules.Skills.validation_level_must_be_a_positive_integer')
    )
    if not isStarted() then
        return false
    end
    return exports[RESOURCE]:isLevel(src, skill, level) == true
end

---@param src integer
---@param skill string
---@param amount number
---@param location? vector3|table
---@param distance? number
---@return boolean, string|nil
function Kora.skills.add(src, skill, amount, location, distance)
    assertSource(src)
    assertSkill(skill)
    assert(
        Kora.util.isInteger(amount) and amount > 0,
        KoraLang('Modules.Skills.validation_amount_must_be_a_positive_integer')
    )
    assertLocation(location, distance)
    if not isStarted() then
        return false, 'kora_skills is not started'
    end
    return exports[RESOURCE]:addRep(src, skill, amount, location, distance)
end

---@param src integer
---@param skill string
---@param gameType string
---@param resolvedOptions table
---@return table, table|nil
function Kora.skills.adjustMinigame(src, skill, gameType, resolvedOptions)
    assertSource(src)
    assertSkill(skill)
    assert(
        type(gameType) == 'string' and gameType ~= '',
        KoraLang('Modules.Skills.validation_gametype_must_be_a_non_empty_string')
    )
    assert(type(resolvedOptions) == 'table', KoraLang('Modules.Skills.validation_resolvedoptions_must_be_a_table'))
    if not isStarted() then
        return resolvedOptions, nil
    end

    local adjusted, skillData = exports[RESOURCE]:getSkillCheckOptions(src, skill, gameType, resolvedOptions)
    if type(adjusted) ~= 'table' then
        return resolvedOptions, skillData
    end
    return adjusted, skillData
end
