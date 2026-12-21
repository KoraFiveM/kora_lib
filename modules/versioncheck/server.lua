local function normalizeVersion(value)
    if type(value) ~= 'string' then
        return nil
    end

    local version = value:match('^%s*(.-)%s*$')
    version = version and version:gsub('^[vV]', '')
    if not version or not version:match('^%d+%.%d+%.%d+[%w%.%+%-]*$') then
        return nil
    end

    return version
end

--- Splits a normalized version (`1.2.3`, `1.2.3-dev.4`, `1.2.3+build`) into numeric core parts and prerelease identifiers.
local function parseVersion(version)
    local base = version:gsub('%+.*$', '')
    local major, minor, patch, pre = base:match('^(%d+)%.(%d+)%.(%d+)(.*)$')
    local identifiers = {}
    pre = pre:gsub('^%-', '')
    for identifier in pre:gmatch('[^.]+') do
        identifiers[#identifiers + 1] = identifier
    end
    return { tonumber(major), tonumber(minor), tonumber(patch) }, identifiers
end

--- Semver-style comparison: returns -1 if a < b, 0 if equal, 1 if a > b.
--- A release outranks its own prereleases (1.0.0 > 1.0.0-dev.1).
local function compareVersions(a, b)
    local coreA, preA = parseVersion(a)
    local coreB, preB = parseVersion(b)

    for i = 1, 3 do
        if coreA[i] ~= coreB[i] then
            return coreA[i] < coreB[i] and -1 or 1
        end
    end

    if #preA == 0 and #preB == 0 then
        return 0
    end
    if #preA == 0 then
        return 1
    end
    if #preB == 0 then
        return -1
    end

    for i = 1, math.max(#preA, #preB) do
        local x, y = preA[i], preB[i]
        if x == nil then
            return -1
        end
        if y == nil then
            return 1
        end

        local xNumeric, yNumeric = x:match('^%d+$') ~= nil, y:match('^%d+$') ~= nil
        if xNumeric and yNumeric then
            if tonumber(x) ~= tonumber(y) then
                return tonumber(x) < tonumber(y) and -1 or 1
            end
        elseif xNumeric then
            return -1
        elseif yNumeric then
            return 1
        elseif x ~= y then
            return x < y and -1 or 1
        end
    end

    return 0
end

local function readManifestVersion(manifest)
    for line in manifest:gmatch('[^\r\n]+') do
        local declared = line:match([[^%s*version%s+['"]([^'"]+)['"]%s*$]])
            or line:match([[^%s*version%s*%(%s*['"]([^'"]+)['"]%s*%)%s*$]])
            or line:match([[^%s*version%s*=%s*['"]([^'"]+)['"]%s*$]])
        local version = normalizeVersion(declared)
        if version then
            return version
        end
    end
end

local function toGitHubPageUrl(rawUrl)
    local owner, repository, branch, filePath =
        rawUrl:match('^https://raw%.githubusercontent%.com/([^/]+)/([^/]+)/([^/]+)/(.*)$')

    if not owner then
        return rawUrl
    end

    return ('https://github.com/%s/%s/blob/%s/%s'):format(owner, repository, branch, filePath)
end

local function printFailure(resource, message)
    print(('[kora_lib/versioncheck] %s: %s'):format(resource or 'unknown resource', message))
end

local function printOutdated(resource, installedVersion, latestVersion, notesUrl)
    if compareVersions(installedVersion, latestVersion) >= 0 then
        return
    end

    print(('%s is out of date: your version %s | current version %s'):format(resource, installedVersion, latestVersion))
    print(('Update notes: %s'):format(notesUrl))
end

local function checkManifest(resource, installedVersion, remoteManifestUrl, patchNotesUrl)
    PerformHttpRequest(remoteManifestUrl, function(statusCode, body, _, errorData)
        if statusCode ~= 200 or type(body) ~= 'string' then
            Kora.print.debug(
                ('[kora_lib/versioncheck] %s: could not fetch remote fxmanifest.lua (HTTP %s): %s'):format(
                    resource or 'unknown resource',
                    tostring(statusCode),
                    tostring(errorData or 'no response body')
                )
            )
            return
        end

        local latestVersion = readManifestVersion(body)
        if not latestVersion then
            printFailure(resource, 'remote fxmanifest.lua does not contain a valid version declaration.')
            return
        end

        printOutdated(resource, installedVersion, latestVersion, toGitHubPageUrl(patchNotesUrl))
    end, 'GET')
end

--- Checks the invoking resource's manifest version against the version in the raw `main` fxmanifest.lua.
--- Only raw.githubusercontent.com is read (no GitHub API call, so no API rate limit). When out of date,
--- prints the update-notes link.
---@param remoteManifestUrl string Raw URL for the latest fxmanifest.lua.
---@param patchNotesUrl string Update-notes link, only printed and never fetched (recommended: `https://github.com/KoraFiveM/<repo>/releases`). Raw GitHub file URLs are shown as their GitHub page URL.
---@return boolean started Whether the asynchronous version request was started.
function Kora.versioncheck.check(remoteManifestUrl, patchNotesUrl)
    assert(
        type(remoteManifestUrl) == 'string' and remoteManifestUrl ~= '',
        'remoteManifestUrl must be a non-empty string.'
    )
    assert(type(patchNotesUrl) == 'string' and patchNotesUrl ~= '', 'patchNotesUrl must be a non-empty string.')

    local resource = GetInvokingResource() or GetCurrentResourceName()
    if not resource then
        printFailure(nil, 'check must be called from another resource.')
        return false
    end

    local installedVersion = normalizeVersion(GetResourceMetadata(resource, 'version', 0))
    if not installedVersion then
        printFailure(resource, 'no valid version metadata was found in its fxmanifest.lua.')
        return false
    end

    checkManifest(resource, installedVersion, remoteManifestUrl, patchNotesUrl)

    return true
end
