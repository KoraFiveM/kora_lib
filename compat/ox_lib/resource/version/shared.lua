--[[
    https://github.com/overextended/ox_lib

    This file is licensed under LGPL-3.0 or higher <https://www.gnu.org/licenses/lgpl-3.0.en.html>

    Copyright © 2025 Linden <https://github.com/thelindat>
]]

-- Modified 2026-10-31 (kora): qbx_core and qbx_vehicles are satisfied by the
-- kora_core facade. The alias only rescues a check that upstream logic would
-- fail, and only while the alias target is started; messages are unchanged.
-- Disable with the convar `ox:dependencyAlias 0`.
-- Modified 2026-12-03 (kora): oxmysql is satisfied by kora_sql the same way, so
-- no placeholder resource named oxmysql is needed for version gates such as
-- ox_inventory's lib.checkDependency('oxmysql', '2.7.3').
local dependencyAliases = {
    qbx_core = 'kora_core',
    qbx_vehicles = 'kora_core',
    oxmysql = 'kora_sql',
}

-- Modified 2026-12-03 (kora): the name ox_lib resolves to kora_lib (`provide 'ox_lib'`), whose own
-- `version` is kora_lib's. A check on ox_lib reads the hosted surface version kora_lib declares as
-- `ox_lib_version` instead, so ox_target's lib.checkDependency('ox_lib', '3.30.0') passes.
local function resourceVersion(resource)
    if resource == 'ox_lib' then
        local hosted = GetResourceMetadata('kora_lib', 'ox_lib_version', 0)
        if hosted then return hosted end
    end

    return GetResourceMetadata(resource, 'version', 0)
end

local function checkDependency(resource, minimumVersion, printMessage)
	local currentVersion = resourceVersion(resource)
    currentVersion = currentVersion and currentVersion:match('%d+%.%d+%.%d+') or 'unknown'

	if currentVersion ~= minimumVersion then
		local cv = { string.strsplit('.', currentVersion) }
		local mv = { string.strsplit('.', minimumVersion) }
		local msg = ("^1%s requires version '%s' of '%s' (current version: %s)^0"):format(GetInvokingResource() or GetCurrentResourceName(), minimumVersion, resource, currentVersion)

		for i = 1, #cv do
            local current, minimum = tonumber(cv[i]), tonumber(mv[i])

            if current ~= minimum then
                if not current or current < minimum then
                    if printMessage then
                        return print(msg)
                    end

                    return false, msg
                else break end
            end
		end
	end

	return true
end

function lib.checkDependency(resource, minimumVersion, printMessage)
    local ok, msg = checkDependency(resource, minimumVersion, false)

    if ok == false then
        local alias = dependencyAliases[resource]

        if alias and GetConvarInt('ox:dependencyAlias', 1) ~= 0 and GetResourceState(alias) == 'started' then
            return true
        end

        if printMessage then return print(msg) end

        return false, msg
    end

    return ok
end
