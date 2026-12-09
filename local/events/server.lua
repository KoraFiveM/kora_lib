local events = {
    gateway = 'kora_lib:events:invoke',
    handshake = 'kora_lib:events:handshake',
    handshakeResponse = 'kora_lib:events:handshake:response',
    push = 'kora_lib:events:push',
}

local tokens = {}
local registry = {}
local rateBuckets = {}
local isInteger = Kora.util.isInteger
local MAX_RATE_LIMIT = 10000
local MAX_RATE_WINDOW = 86400000
local HANDSHAKE_LIMIT = { max = 5, window = 60000 }

local DEFAULT_RATE_LIMIT = { max = 120, window = 10000 }

-- Registrations without an explicit `rateLimit` get Config.guard.defaultRateLimit
-- (120 calls per 10 s per player). `rateLimit = false` opts a registration out,
-- `defaultRateLimit = false` turns the default off server-wide, and names listed
-- in `exempt` (exact) or `exemptPrefixes` keep the old unlimited behaviour.
local function defaultRateLimit(name)
    local cfg = Config and Config.guard
    local default
    if type(cfg) == 'table' then
        if cfg.rateLimits == false then
            return nil
        end
        default = cfg.defaultRateLimit
    end
    if default == nil then
        default = DEFAULT_RATE_LIMIT
    end
    if type(default) ~= 'table' then
        return nil
    end
    if type(default.exempt) == 'table' then
        for _, exempt in ipairs(default.exempt) do
            if exempt == name then
                return nil
            end
        end
    end
    if type(default.exemptPrefixes) == 'table' then
        for _, prefix in ipairs(default.exemptPrefixes) do
            if name:sub(1, #prefix) == prefix then
                return nil
            end
        end
    end
    return { max = default.max or DEFAULT_RATE_LIMIT.max, window = default.window or DEFAULT_RATE_LIMIT.window }, true
end

local function normalizeRateLimit(opts, name)
    if opts ~= nil then
        assert(type(opts) == 'table', KoraLang('Local.Events.registration_options_must_be_table'))
    end
    local limit = opts and opts.rateLimit
    if limit == nil then
        return defaultRateLimit(name)
    end
    if limit == false then
        return nil
    end
    assert(type(limit) == 'table', KoraLang('Local.Events.rate_limit_table_or_false'))
    assert(
        isInteger(limit.max) and limit.max >= 1 and limit.max <= MAX_RATE_LIMIT,
        KoraLang('Local.Events.rate_limit_max', MAX_RATE_LIMIT)
    )
    assert(
        isInteger(limit.window) and limit.window > 0 and limit.window <= MAX_RATE_WINDOW,
        KoraLang('Local.Events.rate_limit_window', MAX_RATE_WINDOW)
    )
    return { max = limit.max, window = limit.window }
end

local function clearRateLimit(name)
    rateBuckets[name] = nil
end

local function pruneTimestamps(bucket, cutoff)
    while bucket.count > 0 and bucket.timestamps[bucket.head] <= cutoff do
        bucket.timestamps[bucket.head] = nil
        bucket.head = bucket.head % bucket.max + 1
        bucket.count = bucket.count - 1
    end
    return bucket.count
end

local function scheduleBucketCleanup(name, src, bucket, limit, delay)
    if bucket.cleanupScheduled then
        return
    end
    bucket.cleanupScheduled = true

    SetTimeout(delay, function()
        local bySource = rateBuckets[name]
        if not bySource or bySource[src] ~= bucket then
            return
        end

        local count = pruneTimestamps(bucket, GetGameTimer() - limit.window)
        if count == 0 then
            bySource[src] = nil
            if next(bySource) == nil then
                rateBuckets[name] = nil
            end
            return
        end

        bucket.cleanupScheduled = false
        scheduleBucketCleanup(
            name,
            src,
            bucket,
            limit,
            math.max(1, math.ceil(limit.window - (GetGameTimer() - bucket.timestamps[bucket.head])))
        )
    end)
end

local function consumeRateLimit(name, src, limit)
    if not limit then
        return true
    end
    local bySource = rateBuckets[name]
    if not bySource then
        bySource = {}
        rateBuckets[name] = bySource
    end

    local bucket = bySource[src]
    if not bucket then
        bucket = { timestamps = {}, head = 1, tail = 0, count = 0, max = limit.max }
        bySource[src] = bucket
    end

    local now = GetGameTimer()
    local count = pruneTimestamps(bucket, now - limit.window)

    if count >= limit.max then
        return false, math.max(1, math.ceil(limit.window - (now - bucket.timestamps[bucket.head])))
    end
    bucket.tail = bucket.tail % bucket.max + 1
    bucket.timestamps[bucket.tail] = now
    bucket.count = count + 1
    scheduleBucketCleanup(name, src, bucket, limit, limit.window)
    return true
end

local eventOwnership = Kora.resources.serverRegistry(function(name)
    registry[name] = nil
    clearRateLimit(name)
end)

local generateToken = Kora.compat.generateToken

local isCallable = Kora.compat.isCallable

---Registers a handler callable from the client via Kora.events.trigger.
---Requests carrying a missing or invalid per-player token are dropped silently.
---Automatically unregistered if the calling resource stops (see onResourceStop below) --
---most callers don't need to call Kora.events.unregister themselves.
---@param name string
---@param handler fun(src: integer, ...: any)
---@param opts? KoraRegistrationOptions
function Kora.events.register(name, handler, opts)
    Kora.events.assertName(name)
    assert(isCallable(handler), KoraLang('Local.Events.handler_must_be_function'))
    local rateLimit, isDefaultLimit = normalizeRateLimit(opts, name)

    local owner = GetInvokingResource() or GetCurrentResourceName()

    local previousOwner = eventOwnership.owner(name)
    if previousOwner and previousOwner ~= owner then
        Kora.logging.warn('lib.server.diagnostic', KoraLang('Local.Events.overwritten', name, previousOwner, owner))
    end

    registry[name] = { handler = handler, rateLimit = rateLimit, defaulted = isDefaultLimit }
    clearRateLimit(name)
    eventOwnership.track(owner, name)
end

---Unregisters an event handler registered with Kora.events.register.
---@param name string
---@return boolean removed
function Kora.events.unregister(name)
    Kora.events.assertName(name)
    local invoker = GetInvokingResource()
    if invoker and eventOwnership.owner(name) ~= invoker then
        return false
    end
    registry[name] = nil
    clearRateLimit(name)
    eventOwnership.untrack(name)
    return true
end

local function acceptHandshake(responseEvent)
    local src = source
    if type(src) ~= 'number' or src < 1 or src % 1 ~= 0 or src ~= src or src == math.huge or src == -math.huge then
        return
    end
    if not consumeRateLimit(events.handshake, src, HANDSHAKE_LIMIT) then
        return
    end
    local token = generateToken()

    tokens[src] = token

    TriggerClientEvent(responseEvent, src, token)
end

RegisterNetEvent(events.handshake, function()
    acceptHandshake(events.handshakeResponse)
end)

local function dispatchGateway(token, name, ...)
    local src = source

    if type(src) ~= 'number' or src < 1 or src % 1 ~= 0 or src ~= src or src == math.huge or src == -math.huge then
        return
    end
    if type(token) ~= 'string' or type(name) ~= 'string' or #name > 128 then
        return
    end
    if tokens[src] ~= token then
        return
    end

    local definition = registry[name]
    if definition == nil then
        return
    end
    if not consumeRateLimit(name, src, definition.rateLimit) then
        if definition.defaulted then
            Kora.guard.violation(src, 'rate_limit', name)
        end
        return
    end

    local ok, err = pcall(definition.handler, src, ...)
    if not ok then
        Kora.logging.error('lib.server.handler_for', KoraLang('Local.Events.handler_errored', name, tostring(err)))
    end
end

RegisterNetEvent(events.gateway, dispatchGateway)

AddEventHandler('playerDropped', function()
    tokens[source] = nil
    for name, bySource in pairs(rateBuckets) do
        bySource[source] = nil
        if next(bySource) == nil then
            rateBuckets[name] = nil
        end
    end
end)

---Pushes a named action to a client's Kora.events.onPush handler.
---Server-authoritative, like any other TriggerClientEvent — there's no client to
---authenticate against, since the server is always the trusted party here.
---@param target integer Server ID of the target player, or -1 for every connected player.
---@param name string
---@param ... any
function Kora.events.push(target, name, ...)
    Kora.events.assertName(name)
    assert(target == -1 or (isInteger(target) and target >= 1), KoraLang('Local.Events.target_must_be_valid'))

    TriggerClientEvent(events.push, target, name, ...)
end
