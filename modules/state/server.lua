local listeners = {}

local isCallable = Kora.compat.isCallable

local function removeListener(id)
    local listener = listeners[id]
    if not listener then
        return false
    end
    listeners[id] = nil
    pcall(RemoveStateBagChangeHandler, listener.cookie)
    return true
end

local ownership = Kora.resources.serverRegistry(removeListener)

---Subscribe to state-bag changes in the server realm.
---@param keyFilter? string
---@param bagFilter? string
---@param handler fun(context: KoraStateChange)
---@return integer listenerId
function Kora.state.onChange(keyFilter, bagFilter, handler)
    assert(
        keyFilter == nil or type(keyFilter) == 'string',
        KoraLang('Modules.State.validation_state_keyfilter_must_be_a_string_or_nil')
    )
    assert(
        bagFilter == nil or type(bagFilter) == 'string',
        KoraLang('Modules.State.validation_state_bagfilter_must_be_a_string_or_nil')
    )
    assert(isCallable(handler), KoraLang('Modules.State.validation_state_change_handler_must_be_callable'))

    local owner = GetInvokingResource() or GetCurrentResourceName()
    local cookie
    cookie = AddStateBagChangeHandler(keyFilter, bagFilter, function(bagName, key, value, reserved, replicated)
        if not listeners[cookie] then
            return
        end

        local entity = 0
        if type(bagName) == 'string' and bagName:sub(1, 7) == 'entity:' then
            local okEntity, resolved = pcall(GetEntityFromStateBagName, bagName)
            if okEntity and type(resolved) == 'number' then
                entity = resolved
            end
        end

        local ok, err = pcall(handler, {
            entity = entity,
            bagName = bagName,
            key = key,
            value = value,
            reserved = reserved,
            replicated = replicated,
        })
        if not ok then
            Kora.logging.error(
                'lib.server.listener_errored',
                ('^3[kora_lib:state]^7 listener %s errored: %s'):format(tostring(cookie), tostring(err))
            )
        end
    end)

    assert(type(cookie) == 'number', 'AddStateBagChangeHandler did not return a listener id.')
    listeners[cookie] = { cookie = cookie, resource = owner }
    ownership.track(owner, cookie)
    return cookie
end

---@param listenerId integer
---@return boolean removed
function Kora.state.offChange(listenerId)
    assert(
        Kora.util.isInteger(listenerId) and listenerId > 0,
        KoraLang('Modules.State.validation_state_listenerid_must_be_a_positive_integer')
    )
    local invoker = GetInvokingResource()
    if invoker and ownership.owner(listenerId) ~= invoker then
        return false
    end

    ownership.untrack(listenerId)
    return removeListener(listenerId)
end
