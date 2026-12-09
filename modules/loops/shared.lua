local KoraLang = type((...)) == 'function' and (...) or KoraLang

---Repeatedly invokes `call` until it returns a truthy value (returned first), or tries/timeout run out. `false`/`nil` means not ready yet.
---@param call fun(): any Predicate to poll. Truthy return ends the loop.
---@param tries? integer | false Max attempts, or false to disable. Defaults to 10.
---@param timeout? integer | false Max milliseconds, or false to disable. Defaults to 10000.
---@param backoff? boolean | integer How long to wait between attempts: `true` backs off exponentially (25ms -> 1s), a number waits that many ms every attempt, and `false`/omitted waits a single frame.
---@return any | false result The truthy value from `call`, or false on failure.
---@return string? error Reason the loop gave up.
function Kora.loops.controlled(call, tries, timeout, backoff)
    assert(Kora.compat.isCallable(call), KoraLang('Modules.Loops.predicate_invalid'))
    assert(
        tries == nil
            or tries == false
            or (
                type(tries) == 'number'
                and tries >= 1
                and tries % 1 == 0
                and tries == tries
                and tries ~= math.huge
                and tries ~= -math.huge
            ),
        KoraLang('Modules.Loops.tries_invalid')
    )
    assert(
        timeout == nil
            or timeout == false
            or (
                type(timeout) == 'number'
                and timeout >= 0
                and timeout % 1 == 0
                and timeout == timeout
                and timeout ~= math.huge
                and timeout ~= -math.huge
            ),
        KoraLang('Modules.Loops.timeout_invalid')
    )
    assert(
        backoff == nil
            or type(backoff) == 'boolean'
            or (
                type(backoff) == 'number'
                and backoff >= 0
                and backoff % 1 == 0
                and backoff == backoff
                and backoff ~= math.huge
                and backoff ~= -math.huge
            ),
        KoraLang('Modules.Loops.backoff_invalid')
    )

    if timeout ~= false then
        timeout = timeout or 10000
    end

    if tries ~= false then
        tries = tries or 10
    end

    local isExponential = backoff == true
    local fixedInterval = type(backoff) == 'number' and backoff or nil

    local timer = GetGameTimer()

    local attempt = 0

    while true do
        local value = call()

        attempt = attempt + 1

        if value then
            return value
        end

        if timeout and (GetGameTimer() - timer) >= timeout then
            return false, KoraLang('Modules.Loops.timed_out')
        end

        if tries and attempt >= tries then
            return false, KoraLang('Modules.Loops.tries_exceeded')
        end

        if isExponential or fixedInterval then
            local delay = isExponential and math.floor(math.min(1000, 2 ^ (attempt - 1) * 25)) or fixedInterval or 0

            if timeout then
                local remaining = timeout - (GetGameTimer() - timer)
                if remaining <= 0 then
                    return false, KoraLang('Modules.Loops.timed_out')
                end
                delay = math.min(delay, remaining)
            end

            Wait(delay)
        else
            Wait(0)
        end
    end
end
