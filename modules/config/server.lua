local registry = {}
local discoverRegistrations

local function copy(value, seen)
    if type(value) ~= 'table' then
        return value
    end
    seen = seen or {}
    if seen[value] then
        return seen[value]
    end
    local out = {}
    seen[value] = out
    for key, child in pairs(value) do
        out[copy(key, seen)] = copy(child, seen)
    end
    return out
end

local function validResource(resource)
    return type(resource) == 'string' and resource:match('^[%w_%-]+$') ~= nil
end

local function validRevision(revision)
    return type(revision) == 'number'
        and revision >= 1
        and revision % 1 == 0
        and revision == revision
        and revision ~= math.huge
        and revision ~= -math.huge
end

local function assertRegistered(resource)
    assert(validResource(resource), KoraLang('Modules.Config.errors.resource_name_required'))
    local entry = registry[resource]
    if not entry and discoverRegistrations then
        discoverRegistrations()
        entry = registry[resource]
    end
    assert(entry, KoraLang('Modules.Config.errors.resource_not_registered', resource))
    return entry
end

local function isRegistrationFrom(resource, definition)
    return type(definition) == 'table'
        and definition.resource == resource
        and validResource(resource)
        and type(definition.schema) == 'table'
        and type(definition.configured) == 'table'
        and type(definition.client) == 'table'
        and validRevision(definition.revision)
end

discoverRegistrations = function()
    if
        type(GetNumResources) ~= 'function'
        or type(GetResourceByFindIndex) ~= 'function'
        or type(GetResourceState) ~= 'function'
    then
        return
    end

    for index = 0, GetNumResources() - 1 do
        local resource = GetResourceByFindIndex(index)
        if resource and not registry[resource] and GetResourceState(resource) == 'started' then
            local target = exports[resource]
            if target then
                local ok, definition = pcall(function()
                    return target:kora_lib_configRead()
                end)
                if ok and isRegistrationFrom(resource, definition) then
                    registry[resource] = copy(definition)
                end
            end
        end
    end
end

local function callResource(resource, method, request)
    local target = exports[resource]
    assert(target, KoraLang('Modules.Config.errors.resource_unavailable', resource))
    local ok, result = pcall(function()
        if method == 'kora_lib_configRead' then
            return target:kora_lib_configRead()
        end
        if method == 'kora_lib_configCommit' then
            return target:kora_lib_configCommit(request)
        end
        if method == 'kora_lib_configReset' then
            return target:kora_lib_configReset(request)
        end
        error(KoraLang('Modules.Config.errors.bridge_method_unknown', method), 0)
    end)
    if ok then
        return result
    end
    if not tostring(result):find('No such export', 1, true) then
        error(result, 0)
    end
    if method == 'kora_lib_configRead' then
        return target:kora_lib_configRead()
    end
    if method == 'kora_lib_configCommit' then
        return target:kora_lib_configCommit(request)
    end
    return target:kora_lib_configReset(request)
end

---@param definition table `{resource, schema, configured, client, revision}`
local function register(definition, caller)
    assert(type(definition) == 'table', KoraLang('Modules.Config.errors.registration_table'))
    assert(validResource(definition.resource), KoraLang('Modules.Config.errors.registration_resource'))
    assert(type(definition.schema) == 'table', KoraLang('Modules.Config.errors.registration_schema'))
    assert(type(definition.configured) == 'table', KoraLang('Modules.Config.errors.registration_configured'))
    assert(type(definition.client) == 'table', KoraLang('Modules.Config.errors.registration_client'))
    assert(validRevision(definition.revision), KoraLang('Modules.Config.errors.registration_revision'))

    local selfRegistration = caller == nil and definition.resource == GetCurrentResourceName()
    assert(
        caller == definition.resource or selfRegistration,
        KoraLang('Modules.Config.errors.registration_owner', tostring(caller), definition.resource)
    )

    registry[definition.resource] = copy(definition)
    return true
end

---@param definition table `{resource, schema, configured, client, revision}`
function Kora.config.register(definition)
    return register(definition, GetInvokingResource())
end

---@return table[]
function Kora.config.catalog()
    discoverRegistrations()
    local out = {}
    for resource, entry in pairs(registry) do
        out[#out + 1] = { resource = resource, schema = copy(entry.schema), revision = entry.revision }
    end
    table.sort(out, function(a, b)
        return a.resource < b.resource
    end)
    return out
end

---@param resource string
---@return table|nil
function Kora.config.read(resource)
    local entry = assertRegistered(resource)
    local fresh = callResource(resource, 'kora_lib_configRead')
    if type(fresh) == 'table' then
        entry.schema = copy(fresh.schema or entry.schema)
        entry.configured = copy(fresh.configured or entry.configured)
        entry.values = copy(fresh.values or entry.values)
        entry.client = copy(fresh.client or entry.client)
        if validRevision(fresh.revision) then
            entry.revision = fresh.revision
        end
    end
    return copy({
        resource = resource,
        schema = entry.schema,
        configured = entry.configured,
        values = entry.values,
        revision = entry.revision,
    })
end

---@param resource string
---@param request table `{path: string[], value: any, revision: integer}`
---@return table
function Kora.config.commit(resource, request)
    local entry = assertRegistered(resource)
    assert(type(request) == 'table', KoraLang('Modules.Config.errors.commit_table'))
    local result = callResource(resource, 'kora_lib_configCommit', request)
    if type(result) ~= 'table' then
        return { ok = false, error = KoraLang('Modules.Config.errors.response_invalid') }
    end
    if result.ok and not validRevision(result.revision) then
        return { ok = false, error = KoraLang('Modules.Config.errors.revision_invalid') }
    end

    if result.ok then
        entry.revision = result.revision
        entry.configured = copy(result.configured or entry.configured)
        entry.values = copy(result.values or entry.values)
        TriggerEvent('kora_lib:server:configChanged', resource, copy(entry.values), entry.revision)
    end
    return copy(result)
end

---@param resource string
---@param request table `{path: string[], revision: integer}`
---@return table
function Kora.config.reset(resource, request)
    local entry = assertRegistered(resource)
    assert(type(request) == 'table', KoraLang('Modules.Config.errors.reset_table'))
    local result = callResource(resource, 'kora_lib_configReset', request)
    if type(result) ~= 'table' then
        return { ok = false, error = KoraLang('Modules.Config.errors.response_invalid') }
    end
    if result.ok and not validRevision(result.revision) then
        return { ok = false, error = KoraLang('Modules.Config.errors.revision_invalid') }
    end

    if result.ok then
        entry.revision = result.revision
        entry.configured = copy(result.configured or entry.configured)
        entry.values = copy(result.values or entry.values)
        TriggerEvent('kora_lib:server:configChanged', resource, copy(entry.values), entry.revision)
    end
    return copy(result)
end

local SNAPSHOT_MAX_REQUESTS = 30
local SNAPSHOT_WINDOW = 10000
local snapshotRequests = {}

local function allowSnapshotRequest(src)
    local now = GetGameTimer()
    local window = snapshotRequests[src]
    if not window or now - window.startedAt >= SNAPSHOT_WINDOW then
        snapshotRequests[src] = { startedAt = now, count = 1 }
        return true
    end
    window.count = window.count + 1
    return window.count <= SNAPSHOT_MAX_REQUESTS
end

AddEventHandler('playerDropped', function()
    snapshotRequests[source] = nil
end)

local function onConfigRequested(resource, requestId)
    local src = source
    if type(src) ~= 'number' or src < 1 or src % 1 ~= 0 or src ~= src or src == math.huge or src == -math.huge then
        return
    end
    if not allowSnapshotRequest(src) then
        return
    end
    if not validRevision(requestId) then
        return
    end
    if not validResource(resource) then
        return
    end
    local entry = registry[resource]
    if not entry then
        return
    end
    local client = copy(entry.client)
    TriggerClientEvent('kora_lib:client:configSnapshot', src, resource, client, entry.revision, requestId)
end

RegisterNetEvent('kora_lib:server:configRequested', onConfigRequested)

AddEventHandler('onResourceStop', function(resource)
    registry[resource] = nil
end)

local function registerKoraLibConfig()
    if
        type(Config) ~= 'table'
        or type(GetCurrentResourceName) ~= 'function'
        or GetCurrentResourceName() ~= 'kora_lib'
    then
        return
    end

    local source = assert(LoadResourceFile('kora_lib', 'modules/config/consumer.lua'))
    local factory = assert(load(source, '@@kora_lib/modules/config/consumer.lua', 't', _ENV))()
    local bridge = factory({
        config_register = function(_, definition)
            return register(definition, 'kora_lib')
        end,
    })
    if type(Config.Bridge) == 'table' then
        for _, area in ipairs({
            'banking',
            'bossmenu',
            'clothing',
            'dispatch',
            'doorlock',
            'fuel',
            'helptext',
            'notify',
            'vehiclekeys',
        }) do
            local provider = Config.Bridge[area]
            if type(provider) == 'string' then
                Config.Bridge[area] = bridge.string(provider, {
                    live = true,
                    minLength = 1,
                    maxLength = 128,
                    pattern = '^[%w_.%-]+$',
                })
            end
        end
    end
    local discord = Config.discord
    Config.discord = nil
    local guard = Config.guard
    Config.guard = nil
    if type(Config.notify) == 'table' then
        Config.notify.defaultType = bridge.enum(Config.notify.defaultType, {
            live = true,
            label = KoraLang('Modules.Config.editor.schema_notify_type'),
            description = KoraLang('Modules.Config.editor.schema_notify_type_description'),
            options = { 'info', 'success', 'warning', 'error' },
        })
        Config.notify.defaultPosition = bridge.enum(Config.notify.defaultPosition, {
            live = true,
            label = KoraLang('Modules.Config.editor.schema_notify_position'),
            description = KoraLang('Modules.Config.editor.schema_notify_position_description'),
            options = { 'top-left', 'top-center', 'top-right', 'bottom-left', 'bottom-center', 'bottom-right' },
        })
    end
    for _, key in ipairs({ 'callback', 'cache', 'screenshot', 'drawing', 'zones', 'radialmenuCompat' }) do
        if type(Config[key]) == 'table' then
            Config[key] = bridge.object(Config[key], { advanced = true })
        end
    end
    Config = bridge.adopt(Config)
    if type(discord) == 'table' then
        Config.discord = discord
        bridge.extend({ discord = discord }, { scope = 'server' })
    end
    if type(guard) == 'table' then
        Config.guard = guard
    end
end

registerKoraLibConfig()
