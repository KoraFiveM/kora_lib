---Sends a notification to a specific player.
---@param src integer Server ID of the target player, or -1 for every connected player (what sendToAll passes).
---@param payload KoraNotifyPayload
function Kora.notify.send(src, payload)
    local ok, err = pcall(function()
        assert(src == -1 or (Kora.util.isInteger(src) and src >= 1), KoraLang('Modules.Notify.target_invalid'))
        payload = Kora.notify.normalize(payload)
        Kora.notify.assert(payload)

        if Config.third_party_notify then
            TriggerClientEvent('kora_lib:notify:send', src, payload)
            return
        end

        Kora.events.push(src, 'notify', payload)
    end)

    if not ok then
        Kora.logging.error(
            'lib.server.send_to_failed',
            ('[kora_lib:notify] send to %s failed: %s'):format(tostring(src), tostring(err))
        )
    end
end

---Sends a notification to every connected player.
---@param payload KoraNotifyPayload
function Kora.notify.sendToAll(payload)
    Kora.notify.send(-1, payload)
end

---Builds a notify function that always sends with the same title and a default type.
---Replaces the per-file `local function notify(src, message, kind)` wrappers.
---@param title string|fun(): string|nil Fixed title, or a function resolved on every send.
---@param defaultType? string Used when the returned function is called without a type.
---@return fun(src: integer, message: string, kind?: string)
function Kora.notify.scope(title, defaultType)
    return function(src, message, kind)
        if type(title) == 'function' then
            Kora.notify.send(src, { title = title(), message = message, type = kind or defaultType })
        else
            Kora.notify.send(src, { title = title, message = message, type = kind or defaultType })
        end
    end
end
