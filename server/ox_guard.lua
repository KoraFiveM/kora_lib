-- kora_lib answers to the name ox_lib (`provide 'ox_lib'` in fxmanifest.lua). FXServer resolves an
-- `@ox_lib/init.lua` include and a `dependency 'ox_lib'` line to kora_lib only while no resource
-- actually named ox_lib runs: a running one takes precedence, and it would register the same
-- exports twice. This file refuses to start a real ox_lib and stops one that started first.
-- No manifest is read or written.

local Guard = {}
Guard.HOST = 'kora_lib'
Guard.ALIAS = 'ox_lib'

local function normalise(path)
    return (path:gsub('\\', '/'):gsub('/+', '/'):gsub('/$', ''))
end

---The folder of a resource really named ox_lib, or nil when the name only resolves to kora_lib.
function Guard.realOxPath()
    local alias = GetResourcePath(Guard.ALIAS)
    if not alias or alias == '' then
        return nil
    end
    local host = GetResourcePath(Guard.HOST)
    if host and host ~= '' and normalise(alias) == normalise(host) then
        return nil
    end
    return alias
end

local function log(message)
    print(('[kora_lib:ox_guard] %s'):format(message))
end

---Stops a real ox_lib if it runs. Returns true when one was found.
function Guard.refuse(reason)
    local path = Guard.realOxPath()
    if not path then
        return false
    end
    log(('refusing ox_lib at %s. kora_lib provides ox_lib. Remove that resource. (%s)'):format(path, reason))
    local state = GetResourceState(Guard.ALIAS)
    if state == 'started' or state == 'starting' then
        StopResource(Guard.ALIAS)
    end
    return true
end

function Guard.start()
    AddEventHandler('onResourceStarting', function(resource)
        if resource == Guard.ALIAS and Guard.realOxPath() then
            CancelEvent()
            Guard.refuse('onResourceStarting')
        end
    end)
    Guard.refuse('kora_lib start')
end

-- Tests load this file with KORA_OX_GUARD_EMBEDDED set and call Guard.start() themselves.
if type(GetResourcePath) == 'function' and not KORA_OX_GUARD_EMBEDDED then
    Guard.start()
end

return Guard
