---Sends a notification to the local player.
---@param payload KoraNotifyPayload
function Kora.notify.send(payload)
    local ok, err = pcall(function()
        payload = Kora.notify.normalize(payload)
        Kora.notify.assert(payload)

        if Config.third_party_notify then
            TriggerEvent('kora_lib:notify:send', payload)
            return
        end

        Kora.nui.send('notify', Kora.notify.withDefaults(payload))
    end)

    if not ok then
        Kora.logging.error('lib.client.send_failed', ('[kora_lib:notify] send failed: %s'):format(tostring(err)))
    end
end

Kora.events.onPush('notify', Kora.notify.send)

---Builds a notify function that always sends with the same title and a default type.
---Replaces the per-file `local function notify(message, kind)` wrappers.
---@param title string|fun(): string|nil Fixed title, or a function resolved on every send (use it for `Kora.lang` so a language change is picked up).
---@param defaultType? string Used when the returned function is called without a type.
---@return fun(message: string, kind?: string)
function Kora.notify.scope(title, defaultType)
    return function(message, kind)
        if type(title) == 'function' then
            Kora.notify.send({ title = title(), message = message, type = kind or defaultType })
        else
            Kora.notify.send({ title = title, message = message, type = kind or defaultType })
        end
    end
end
