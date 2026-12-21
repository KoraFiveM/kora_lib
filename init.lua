local library = exports.kora_lib
local requireModule
local configModule
local compatModule
local loggingFallbacks = 0
local diagnosticMethods =
    { trace = true, debug = true, info = true, warn = true, error = true, fatal = true, isEnabled = true, nui = true }

local consumerModuleFiles = {
    loops = { 'modules/loops/shared.lua' },
    util = { 'modules/util/shared.lua' },
}

local isServer = type(IsDuplicityVersion) == 'function' and IsDuplicityVersion()
if not isServer then
    consumerModuleFiles.stream = { 'modules/stream/client.lua' }
    consumerModuleFiles.util[#consumerModuleFiles.util + 1] = 'modules/util/client.lua'
end

local consumerLabels = {}

-- Only the bundled chunks that need Kora's validation text receive this helper.
local function translateConsumerLabel(key, ...)
    if select('#', ...) > 0 then
        return library:locale_translate('kora_lib', key, ...)
    end
    local text = consumerLabels[key]
    if text then
        return text
    end
    text = library:locale_translate('kora_lib', key)
    if type(text) == 'string' and text ~= key then
        consumerLabels[key] = text
    end
    return text
end

local function compileKoraFile(path)
    local source = assert(LoadResourceFile('kora_lib', path), ('Unable to load @kora_lib/%s'):format(path))
    local chunk, compileError = load(source, ('@@kora_lib/%s'):format(path), 't', _ENV)
    assert(chunk, compileError)
    return chunk
end

local function loadConsumerModule(namespace, name, paths)
    local module = {}
    local previous = rawget(namespace, name)

    rawset(namespace, name, module)

    local ok, loadError = pcall(function()
        for index = 1, #paths do
            compileKoraFile(paths[index])(translateConsumerLabel)
        end

        assert(next(module), ('Consumer module Kora.%s did not register any functions.'):format(name))
    end)

    if not ok then
        rawset(namespace, name, previous)
        error(loadError, 2)
    end

    return module
end

local function getRequireModule()
    if requireModule then
        return requireModule
    end

    local path = 'local/require/loader.lua'
    local createRequire = compileKoraFile(path)()
    assert(type(createRequire) == 'function', ('@kora_lib/%s must return a factory function'):format(path))

    requireModule = createRequire(GetCurrentResourceName(), translateConsumerLabel)
    return requireModule
end

local function getConfigModule()
    if configModule then
        return configModule
    end

    local path = 'modules/config/consumer.lua'
    local createConfig = compileKoraFile(path)()
    assert(type(createConfig) == 'function', ('@kora_lib/%s must return a factory function'):format(path))
    configModule = createConfig(library)
    return configModule
end

-- initiate.lua owns isCallable inside kora_lib itself; a consumer gets its own copy of that
-- check plus the shared provideExport implementation, run against a private `Kora.compat`.
local function isCallable(value, seen)
    if type(value) == 'function' then
        return true
    end
    if type(value) ~= 'table' then
        return false
    end
    if type(rawget(value, '__cfx_functionReference')) == 'string' then
        return true
    end

    seen = seen or {}
    if seen[value] then
        return false
    end
    seen[value] = true
    local mt = getmetatable(value)
    return type(mt) == 'table' and isCallable(mt.__call, seen)
end

local function getCompatModule()
    if compatModule then
        return compatModule
    end
    local path = 'modules/bridge/compat/shared/provide_export.lua'
    local source = assert(LoadResourceFile('kora_lib', path), ('Unable to load @kora_lib/%s'):format(path))
    compatModule = { isCallable = isCallable }
    local env = setmetatable({ Kora = { compat = compatModule } }, { __index = _ENV })
    local chunk, compileError = load(source, ('@@kora_lib/%s'):format(path), 't', env)
    assert(chunk, compileError)
    chunk()
    return compatModule
end

local function makeColonCall(name)
    assert(name:match('^[%a_][%w_]*$'), ('Invalid Kora export name: %s'):format(name))

    local chunk = assert(load(('return (select(1, ...)):%s(select(2, ...))'):format(name)))

    return function(...)
        return chunk(library, ...)
    end
end

---@type kora_lib
Kora = setmetatable({}, {
    __index = function(t, k)
        if k == 'require' then
            local module = getRequireModule()
            rawset(t, k, module)
            return module
        end

        if k == 'config' then
            local module = getConfigModule()
            rawset(t, k, module)
            return module
        end
        if k == 'compat' then
            local module = getCompatModule()
            rawset(t, k, module)
            return module
        end

        local consumerFiles = consumerModuleFiles[k]
        if consumerFiles then
            return loadConsumerModule(t, k, consumerFiles)
        end

        local moduleCall = makeColonCall(k)

        local proxy = setmetatable({}, {
            __call = function(_, ...)
                return moduleCall(...)
            end,
            __index = function(subProxy, k2)
                local wrapper = makeColonCall(('%s_%s'):format(k, k2))
                if k == 'callback' and k2 == 'trigger' then
                    -- Multiple export return values lose everything after a
                    -- leading nil (`return nil, "reason"`), so ask for one
                    -- envelope and unpack it here, in the caller's own VM.
                    local packedCall = makeColonCall('callback_triggerPacked')
                    wrapper = function(...)
                        local packed = packedCall(...)
                        if type(packed) ~= 'table' then
                            return packed
                        end
                        -- A rejected request is re-raised here, in the caller's VM,
                        -- so its message survives (see local/callback envelope()).
                        if packed.__kora_lib_rejected then
                            error(packed.error, 0)
                        end
                        return table.unpack(packed, 1, tonumber(packed.n) or #packed)
                    end
                elseif k == 'callback' and k2 == 'register' then
                    -- The handler runs here but kora_lib calls it through a
                    -- function reference, whose return values cross the same
                    -- msgpack boundary: `return nil, "reason"` would reach
                    -- kora_lib as nothing. Return one marked envelope instead;
                    -- local/callback unpacks it before replying.
                    local registerCall = wrapper
                    wrapper = function(name, handler, ...)
                        local original = handler
                        local meta = type(original) == 'table' and getmetatable(original)
                        if type(original) == 'function' or (meta and meta.__call) then
                            -- Errors are caught here too: a raised error crossing a
                            -- function reference arrives in kora_lib as nil, so the
                            -- requester would never learn why it failed.
                            handler = function(...)
                                local trace
                                local packed = table.pack(xpcall(original, function(err)
                                    trace = debug.traceback(nil, 2)
                                    return err
                                end, ...))
                                if not packed[1] then
                                    -- Reported on this resource's console as before.
                                    print(
                                        ('^1SCRIPT ERROR: %s^7\n%s'):format(tostring(packed[2]), tostring(trace or ''))
                                    )
                                    return {
                                        __kora_lib_callback_envelope = true,
                                        failed = true,
                                        error = tostring(packed[2]),
                                    }
                                end
                                local out = { __kora_lib_callback_envelope = true, n = packed.n - 1 }
                                for index = 2, packed.n do
                                    out[index - 1] = packed[index]
                                end
                                return out
                            end
                        end
                        return registerCall(name, handler, ...)
                    end
                elseif
                    (k == 'logging' and diagnosticMethods[k2])
                    or (k == 'print' and (diagnosticMethods[k2] or k2 == 'success'))
                then
                    local dispatch = wrapper
                    wrapper = function(...)
                        local ok, result = pcall(dispatch, ...)
                        if ok then
                            return result
                        end
                        if k2 ~= 'isEnabled' and loggingFallbacks < 3 and GetResourceState('kora_lib') ~= 'started' then
                            loggingFallbacks = loggingFallbacks + 1
                            print('[Kora/logging] shared logger unavailable; diagnostic dropped')
                        end
                        return false
                    end
                end
                rawset(subProxy, k2, wrapper)
                return wrapper
            end,
        })

        rawset(t, k, proxy)
        return proxy
    end,
})

AddEventHandler('kora_lib:client:localeChanged', function()
    consumerLabels = {}
end)

-- A manifest that still says `@ox_lib/init.lua` reaches this file unchanged: kora_lib has
-- `provide 'ox_lib'`, and FXServer resolves `@name/file` includes through `provide`. The chunk
-- keeps the name it was included under (`@ox_lib/init.lua`, with one or two leading `@`), so
-- that alone switches the ox loader on. No manifest edit, marker or grant is needed.
local function includedAsOxLib()
    if type(debug) ~= 'table' or type(debug.getinfo) ~= 'function' then
        return false
    end
    local info = debug.getinfo(2, 'S')
    local source = info and info.source
    return type(source) == 'string' and source:match('^@*ox_lib/init%.lua$') ~= nil
end

-- Resources patched by kora_lib's former manifest patcher (removed 2026-12) still carry
-- `kora_compat 'ox,qb_locale,...'` and point at @kora_lib/init.lua; older ones carry
-- `kora_ox_compat 'yes'`, which means `ox`. One metadata read per key, once at load. Only the
-- listed shims are loaded.
local consumerName = GetCurrentResourceName()
local shims = GetResourceMetadata(consumerName, 'kora_compat', 0)
if shims then
    local wanted = {}
    for token in shims:gmatch('[^,%s]+') do
        wanted[token] = true
    end
    shims = wanted
elseif GetResourceMetadata(consumerName, 'kora_ox_compat', 0) == 'yes' then
    shims = { ox = true }
end
if includedAsOxLib() then
    shims = shims or {}
    shims.ox = true
end

if shims then
    if shims.ox then
        compileKoraFile('compat/ox_lib/init.lua')()
    end
    if shims.qb_locale and rawget(_G, 'Locale') == nil then
        compileKoraFile('compat/qb-core/shared/locale.lua')()
    end
end

AddEventHandler(isServer and 'kora_lib:server:updated' or 'kora_lib:client:updated', function()
    consumerLabels = {}
    for name, paths in pairs(consumerModuleFiles) do
        local current = rawget(Kora, name)
        if current then
            local updated = loadConsumerModule(Kora, name, paths)

            for key in pairs(current) do
                current[key] = nil
            end
            for key, value in pairs(updated) do
                current[key] = value
            end
            rawset(Kora, name, current)
        end
    end
end)
