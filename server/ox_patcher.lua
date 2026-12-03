---Rewrites ox_lib, qb-core locale/shared, PolyZone, oxmysql and mysql-async references in other
---resources' manifests before they start. There is no ox_lib resource. kora_lib provides that name.
---`@oxmysql/lib/MySQL.lua` and `@mysql-async/lib/MySQL.lua` go straight to kora_sql, so no
---placeholder resource named oxmysql or mysql-async is needed.
---Pure helpers are returned for the smoke tests. The runtime starts only inside FXServer.

local Patcher = {}

Patcher.HOST = 'kora_lib'
Patcher.ALIAS = 'ox_lib'
Patcher.COMPAT = 'compat/ox_lib/'
Patcher.MARKER_KEY = 'kora_compat'
Patcher.LEGACY_MARKER_KEY = 'kora_ox_compat'
Patcher.MARKER_COMMENT = '-- added by kora_lib; lists the compat shims this resource uses'
Patcher.TOKEN_ORDER = { 'ox', 'qb_locale', 'qb_shared', 'polyzone' }
Patcher.BACKUP_SUFFIX = '.kora-orig'

local TOKEN_KNOWN = {}
for _, token in ipairs(Patcher.TOKEN_ORDER) do
    TOKEN_KNOWN[token] = true
end

local QB_SHARED_FILES = {
    ['shared/locale.lua'] = 'qb_locale',
    ['shared/main.lua'] = 'qb_shared',
    ['shared/items.lua'] = 'qb_shared',
    ['shared/jobs.lua'] = 'qb_shared',
    ['shared/gangs.lua'] = 'qb_shared',
    ['shared/vehicles.lua'] = 'qb_shared',
    ['shared/weapons.lua'] = 'qb_shared',
    ['shared/locations.lua'] = 'qb_shared',
    ['config.lua'] = 'qb_shared',
}

local POLYZONE_FILES = {
    ['client.lua'] = true,
    ['BoxZone.lua'] = true,
    ['CircleZone.lua'] = true,
    ['ComboZone.lua'] = true,
    ['EntityZone.lua'] = true,
}

---Resource names whose `dependency` lines are redirected (ox_lib/PolyZone to kora_lib, the
---legacy SQL drivers to kora_sql).
local DEPENDENCY_ALIASES = {
    ox_lib = 'kora_lib',
    PolyZone = 'kora_lib',
    oxmysql = 'kora_sql',
    ['mysql-async'] = 'kora_sql',
}

---The SQL driver that serves `@oxmysql/lib/MySQL.lua` and `@mysql-async/lib/MySQL.lua`.
Patcher.SQL_HOST = 'kora_sql'
local SQL_INCLUDE = 'lib/MySQL.lua'
---Resource names whose `provide` lines are dropped because kora_lib is the only provider.
local PROVIDE_REMOVED = { ox_lib = true }
Patcher.TMP_SUFFIX = '.kora-tmp'
Patcher.MANIFESTS = { 'fxmanifest.lua', '__resource.lua' }

local function newlineOf(text)
    if text:find('\r\n', 1, true) then
        return '\r\n'
    end
    return '\n'
end

local function host(relative)
    return '@' .. Patcher.HOST .. '/' .. relative
end

---Maps one `@resource/rest` include to its replacement.
---@return string|nil include full `@resource/path` replacement, or nil to leave the include alone
---@return string|nil token the kora_lib shim this include needs (nil for kora_sql)
---@return string|nil warning
local function mapInclude(resource, rest, fileExists)
    if resource == 'ox_lib' then
        if rest == 'init.lua' then
            return host('init.lua'), 'ox'
        end
        local relative = Patcher.COMPAT .. rest
        local warning
        if fileExists and not fileExists(relative) then
            warning = ('missing @kora_lib/%s'):format(relative)
        end
        return host(relative), 'ox', warning
    end

    if resource == 'qb-core' then
        local token = QB_SHARED_FILES[rest]
        if token then
            return host('compat/qb-core/' .. rest), token
        end
        return nil, nil, ('no kora_lib equivalent for @qb-core/%s; left untouched'):format(rest)
    end

    if resource == 'oxmysql' or resource == 'mysql-async' then
        if rest == SQL_INCLUDE then
            return '@' .. Patcher.SQL_HOST .. '/' .. SQL_INCLUDE
        end
        return nil, nil, ('no kora_sql equivalent for @%s/%s; left untouched'):format(resource, rest)
    end

    if POLYZONE_FILES[rest] then
        return host('compat/PolyZone/' .. rest), 'polyzone'
    end
    return nil, nil, ('no kora_lib equivalent for @PolyZone/%s; left untouched'):format(rest)
end

local INCLUDE_PATTERNS = {
    { 'ox_lib', '@ox_lib/([^\r\n\'"]*)' },
    { 'qb-core', '@qb%-core/([^\r\n\'"]*)' },
    { 'PolyZone', '@PolyZone/([^\r\n\'"]*)' },
    { 'oxmysql', '@oxmysql/([^\r\n\'"]*)' },
    { 'mysql-async', '@mysql%-async/([^\r\n\'"]*)' },
}

---Rewrites one quoted or long-string path. `@ox_lib/init.lua` maps to the consumer loader.
---@param inner string
---@param fileExists fun(relative: string): boolean
---@return string rewritten
---@return string[] warnings
---@return table<string, boolean> tokens shims the rewritten includes need
function Patcher.rewritePath(inner, fileExists)
    local warnings = {}
    local tokens = {}
    local rewritten = inner

    for index = 1, #INCLUDE_PATTERNS do
        local resource, pattern = INCLUDE_PATTERNS[index][1], INCLUDE_PATTERNS[index][2]
        rewritten = rewritten:gsub(pattern, function(rest)
            local include, token, warning = mapInclude(resource, rest, fileExists)
            if warning then
                warnings[#warnings + 1] = warning
            end
            if not include then
                return nil
            end
            if token then
                tokens[token] = true
            end
            return include
        end)
    end

    return rewritten, warnings, tokens
end

local function skipSpace(text, pos)
    local _, finish = text:find('^%s*', pos)
    return (finish or (pos - 1)) + 1
end

local function readQuoted(text, pos)
    local quote = text:sub(pos, pos)
    if quote ~= "'" and quote ~= '"' then
        return nil
    end
    local cursor = pos + 1
    while cursor <= #text do
        local ch = text:sub(cursor, cursor)
        if ch == '\\' then
            cursor = cursor + 2
        elseif ch == quote then
            return text:sub(pos + 1, cursor - 1), cursor + 1, quote
        else
            cursor = cursor + 1
        end
    end
    return nil
end

local function copyComment(text, pos)
    if text:sub(pos, pos + 1) ~= '--' then
        return nil
    end
    local eqs = text:match('^%[(=*)%[', pos + 2)
    if eqs then
        local close = ']' .. eqs .. ']'
        local start = pos + 2 + #eqs + 2
        local found = text:find(close, start, true)
        if not found then
            return text:sub(pos), #text + 1
        end
        local stop = found + #close - 1
        return text:sub(pos, stop), stop + 1
    end
    local newline = text:find('\n', pos, true) or (#text + 1)
    return text:sub(pos, newline), newline + 1
end

---Finds the marker directives at code level (not in comments or strings).
---@return { value: string, valueStart: integer, valueEnd: integer }|nil compat the kora_compat directive
---@return boolean legacy whether a kora_ox_compat directive exists
local function scanMarkers(text)
    local compat, legacy = nil, false
    local cursor = 1
    local n = #text
    while cursor <= n do
        local comment, nextPos = copyComment(text, cursor)
        if comment then
            cursor = nextPos
        else
            local ch = text:sub(cursor, cursor)
            if ch == "'" or ch == '"' then
                local _, after = readQuoted(text, cursor)
                cursor = after or (cursor + 1)
            else
                local eqs = text:match('^%[(=*)%[', cursor)
                if eqs then
                    local close = ']' .. eqs .. ']'
                    local found = text:find(close, cursor + 2 + #eqs, true)
                    cursor = found and (found + #close) or (n + 1)
                else
                    local word = text:match('^([%a_][%w_]*)', cursor)
                    if word then
                        local before = cursor > 1 and text:sub(cursor - 1, cursor - 1) or ''
                        if not before:match('[%w_@]') then
                            if word == Patcher.MARKER_KEY and not compat then
                                local pos = skipSpace(text, cursor + #word)
                                if text:sub(pos, pos) == '(' then
                                    pos = skipSpace(text, pos + 1)
                                end
                                local value, after = readQuoted(text, pos)
                                if value then
                                    compat = { value = value, valueStart = pos + 1, valueEnd = after - 2 }
                                end
                            elseif word == Patcher.LEGACY_MARKER_KEY then
                                legacy = true
                            end
                        end
                        cursor = cursor + #word
                    else
                        cursor = cursor + 1
                    end
                end
            end
        end
    end
    return compat, legacy
end

local function parseTokens(value)
    local set = {}
    for token in (value or ''):gmatch('[^,%s]+') do
        set[token] = true
    end
    return set
end

local function formatTokens(set)
    local out = {}
    for _, token in ipairs(Patcher.TOKEN_ORDER) do
        if set[token] then
            out[#out + 1] = token
        end
    end
    -- Unknown tokens from a newer kora_lib stay in the marker, after the known ones.
    local extra = {}
    for token in pairs(set) do
        if not TOKEN_KNOWN[token] then
            extra[#extra + 1] = token
        end
    end
    table.sort(extra)
    for index = 1, #extra do
        out[#out + 1] = extra[index]
    end
    return table.concat(out, ',')
end

---Returns the shim tokens a manifest records. A bare `kora_ox_compat 'yes'` means `ox`.
---@param text string
---@return table<string, boolean>
function Patcher.readTokens(text)
    local compat, legacy = scanMarkers(text)
    local set = compat and parseTokens(compat.value) or {}
    if legacy and not compat then
        set.ox = true
    end
    return set
end

---Adds the tokens to the manifest marker. Rewrites the existing kora_compat value in place,
---appends one directive when there is none, and never touches a legacy kora_ox_compat line.
local function applyMarker(text, tokens, newline)
    if next(tokens) == nil then
        return text
    end

    local compat, legacy = scanMarkers(text)
    if compat then
        local merged = parseTokens(compat.value)
        local before = formatTokens(merged)
        for token in pairs(tokens) do
            merged[token] = true
        end
        local after = formatTokens(merged)
        if after == before then
            return text
        end
        return text:sub(1, compat.valueStart - 1) .. after .. text:sub(compat.valueEnd + 1)
    end

    local merged = {}
    for token in pairs(tokens) do
        merged[token] = true
    end
    if legacy then
        local onlyOx = true
        for token in pairs(tokens) do
            if token ~= 'ox' then
                onlyOx = false
            end
        end
        if onlyOx then
            return text
        end
        merged.ox = true
    end

    if text ~= '' and not text:match('[\r\n]$') then
        text = text .. newline
    end
    return ("%s%s '%s' %s%s"):format(text, Patcher.MARKER_KEY, formatTokens(merged), Patcher.MARKER_COMMENT, newline)
end

local function aliasFor(mode, name)
    if mode == 'provide' then
        return PROVIDE_REMOVED[name] and name or nil
    end
    return DEPENDENCY_ALIASES[name]
end

---Drops aliased entries from a manifest table. Other entries keep their text.
local function rewriteNameTable(text, openPos, mode)
    local depth = 1
    local cursor = openPos + 1
    local entries = {}
    local entryStart = cursor
    local changed = false
    local removed = 0

    local function push(limit)
        entries[#entries + 1] = text:sub(entryStart, limit - 1)
        entryStart = limit
    end

    while cursor <= #text and depth > 0 do
        local comment, nextPos = copyComment(text, cursor)
        if comment then
            cursor = nextPos
        else
            local ch = text:sub(cursor, cursor)
            if ch == "'" or ch == '"' then
                local _, after = readQuoted(text, cursor)
                cursor = after or (cursor + 1)
            elseif ch == '{' then
                depth = depth + 1
                cursor = cursor + 1
            elseif ch == '}' and depth == 1 then
                push(cursor)
                cursor = cursor + 1
                depth = 0
            elseif ch == ',' and depth == 1 then
                push(cursor)
                entryStart = cursor + 1
                cursor = cursor + 1
            else
                cursor = cursor + 1
            end
        end
    end

    if depth ~= 0 then
        return nil
    end

    local kept = {}
    for index = 1, #entries do
        local code = entries[index]:gsub('%-%-%[(=*)%[.-%]%1%]', ''):gsub('%-%-[^\n]*', '')
        local quote, name = code:match('^%s*([\'"])([^\'"]*)%1%s*$')
        local target = name and aliasFor(mode, name)
        if target then
            changed = true
            if mode == 'provide' then
                removed = removed + 1
            else
                kept[#kept + 1] = entries[index]:gsub(quote .. name:gsub('%W', '%%%0') .. quote, function()
                    return quote .. target .. quote
                end)
            end
        else
            kept[#kept + 1] = entries[index]
        end
    end

    if not changed then
        return text:sub(openPos, cursor), cursor, false, false
    end

    if mode == 'provide' and #kept == 0 then
        return '', cursor, true, true
    end

    local body = table.concat(kept, ',')
    return '{' .. body .. '}', cursor, true, #kept == 0
end

---Rewrites resource-name references. Paths have already been rewritten.
---dependency ox_lib and dependency PolyZone become kora_lib; dependency oxmysql and
---dependency mysql-async become kora_sql. provide ox_lib is removed.
---ox_lib / ox_libs preload directives become kora_ox_lib / kora_ox_libs.
function Patcher.rewriteResourceRefs(text)
    local warnings = {}
    local parts = {}
    local changed = false
    local directiveChanged = false
    local i = 1
    local n = #text

    local function emit(value)
        parts[#parts + 1] = value
    end

    while i <= n do
        local comment, nextPos = copyComment(text, i)
        if comment then
            emit(comment)
            i = nextPos
        else
            local word = text:match('^([%a_][%w_]*)', i)
            local before = i > 1 and text:sub(i - 1, i - 1) or ''
            local wordBoundary = word and not before:match('[%w_@]')
            if
                wordBoundary
                and (word == 'dependency' or word == 'dependencies' or word == 'provide' or word == 'provides')
            then
                local after = i + #word
                local pos = skipSpace(text, after)
                local mode = (word == 'provide' or word == 'provides') and 'provide' or 'dependency'
                local open = text:sub(pos, pos)
                if open == '(' then
                    local innerPos = skipSpace(text, pos + 1)
                    local inner, afterString, quote = readQuoted(text, innerPos)
                    local target = inner and aliasFor(mode, inner)
                    if target then
                        changed = true
                        if mode == 'provide' then
                            warnings[#warnings + 1] = "removed provide 'ox_lib'; kora_lib is the only provider"
                            local closePos = skipSpace(text, afterString)
                            i = text:sub(closePos, closePos) == ')' and (closePos + 1) or closePos
                        else
                            emit(text:sub(i, innerPos - 1))
                            emit(quote .. target .. quote)
                            i = afterString
                        end
                    else
                        emit(word)
                        i = after
                    end
                elseif open == "'" or open == '"' then
                    local inner, afterString, quote = readQuoted(text, pos)
                    local target = inner and aliasFor(mode, inner)
                    if target then
                        changed = true
                        if mode == 'provide' then
                            warnings[#warnings + 1] = "removed provide 'ox_lib'; kora_lib is the only provider"
                            i = afterString
                        else
                            emit(text:sub(i, pos - 1))
                            emit(quote .. target .. quote)
                            i = afterString
                        end
                    else
                        emit(word)
                        i = after
                    end
                elseif open == '{' then
                    local replacement, afterTable, tableChanged, emptied = rewriteNameTable(text, pos, mode)
                    if tableChanged then
                        changed = true
                        if mode == 'provide' then
                            warnings[#warnings + 1] = "removed provide 'ox_lib'; kora_lib is the only provider"
                        end
                        if emptied then
                            i = afterTable
                        else
                            emit(text:sub(i, pos - 1))
                            emit(replacement)
                            i = afterTable
                        end
                    else
                        emit(word)
                        i = after
                    end
                else
                    emit(word)
                    i = after
                end
            elseif wordBoundary and (word == 'ox_lib' or word == 'ox_libs') then
                local after = i + #word
                local look = skipSpace(text, after)
                local nextCh = text:sub(look, look)
                if nextCh == "'" or nextCh == '"' or nextCh == '{' or nextCh == '(' then
                    emit(word == 'ox_libs' and 'kora_ox_libs' or 'kora_ox_lib')
                    changed = true
                    directiveChanged = true
                    i = after
                else
                    emit(text:sub(i, i))
                    i = i + 1
                end
            else
                emit(text:sub(i, i))
                i = i + 1
            end
        end
    end

    return table.concat(parts), changed, warnings, directiveChanged
end

---Rewrites a manifest body. Comments are left alone. Line endings are preserved.
---@param text string
---@param fileExists fun(relative: string): boolean|nil
---@return string rewritten
---@return boolean changed
---@return string[] warnings
function Patcher.rewriteManifest(text, fileExists)
    -- Most manifests mention none of these names; skip the scan for them.
    if
        not (
            text:find('ox_lib', 1, true)
            or text:find('@qb-core/', 1, true)
            or text:find('PolyZone', 1, true)
            or text:find('oxmysql', 1, true)
            or text:find('mysql-async', 1, true)
        )
    then
        return text, false, {}
    end

    local warnings = {}
    local parts = {}
    local changed = false
    local tokens = {}
    local i = 1
    local n = #text

    local function emit(value)
        parts[#parts + 1] = value
    end

    local function takeString(quote)
        local j = i + 1
        local buf = { quote }
        while j <= n do
            local ch = text:sub(j, j)
            buf[#buf + 1] = ch
            if ch == '\\' then
                j = j + 1
                if j <= n then
                    buf[#buf + 1] = text:sub(j, j)
                end
            elseif ch == quote then
                break
            end
            j = j + 1
        end
        local literal = table.concat(buf)
        local inner = literal:sub(2, -2)
        local newInner, found, foundTokens = Patcher.rewritePath(inner, fileExists)
        if newInner ~= inner then
            changed = true
            for token in pairs(foundTokens) do
                tokens[token] = true
            end
            literal = quote .. newInner .. quote
        end
        for index = 1, #found do
            warnings[#warnings + 1] = found[index]
        end
        emit(literal)
        return j + 1
    end

    while i <= n do
        local two = text:sub(i, i + 1)
        if two == '--' then
            local eqs = text:match('^%[(=*)%[', i + 2)
            if eqs then
                local close = ']' .. eqs .. ']'
                local start = i + 2 + #eqs + 2
                local j = text:find(close, start, true)
                if not j then
                    emit(text:sub(i))
                    i = n + 1
                else
                    local stop = j + #close - 1
                    emit(text:sub(i, stop))
                    i = stop + 1
                end
            else
                local j = text:find('\n', i, true) or (n + 1)
                emit(text:sub(i, j))
                i = j + 1
            end
        elseif text:sub(i, i) == "'" or text:sub(i, i) == '"' then
            i = takeString(text:sub(i, i))
        else
            local eqs = text:match('^%[(=*)%[', i)
            if eqs then
                local close = ']' .. eqs .. ']'
                local start = i + 2 + #eqs
                local j = text:find(close, start, true)
                if not j then
                    emit(text:sub(i))
                    i = n + 1
                else
                    local stop = j + #close - 1
                    local literal = text:sub(i, stop)
                    local inner = text:sub(start, j - 1)
                    local newInner, found, foundTokens = Patcher.rewritePath(inner, fileExists)
                    if newInner ~= inner then
                        changed = true
                        for token in pairs(foundTokens) do
                            tokens[token] = true
                        end
                        literal = '[' .. eqs .. '[' .. newInner .. close
                    end
                    for index = 1, #found do
                        warnings[#warnings + 1] = found[index]
                    end
                    emit(literal)
                    i = stop + 1
                end
            else
                emit(text:sub(i, i))
                i = i + 1
            end
        end
    end

    local result = table.concat(parts)
    local named, namesChanged, nameWarnings, directiveChanged = Patcher.rewriteResourceRefs(result)
    if namesChanged then
        result = named
        changed = true
    end
    for index = 1, #nameWarnings do
        warnings[#warnings + 1] = nameWarnings[index]
    end
    if directiveChanged then
        tokens.ox = true
    end
    result = applyMarker(result, tokens, newlineOf(text))

    return result, result ~= text, warnings
end

---The server.cfg line that lets kora_lib edit another resource's manifest.
function Patcher.grantLine(resource)
    return ('add_filesystem_permission kora_lib write %s'):format(resource)
end

function Patcher.shouldSkip(name, ignoreCsv)
    if name == Patcher.HOST or name == '' then
        return true
    end
    ignoreCsv = ignoreCsv or ''
    for item in ignoreCsv:gmatch('[^,]+') do
        if item:match('^%s*(.-)%s*$') == name then
            return true
        end
    end
    return false
end

local function defaultFs()
    return {
        read = function(path)
            local handle = io.open(path, 'rb')
            if not handle then
                return nil
            end
            local data = handle:read('a')
            handle:close()
            return data
        end,
        write = function(path, data)
            local handle, err = io.open(path, 'wb')
            if not handle then
                return nil, err
            end
            local ok, writeErr = handle:write(data)
            handle:close()
            if not ok then
                return nil, writeErr
            end
            return true
        end,
        exists = function(path)
            local handle = io.open(path, 'rb')
            if not handle then
                return false
            end
            handle:close()
            return true
        end,
        remove = function(path)
            return os.remove(path)
        end,
        rename = function(from, to)
            return os.rename(from, to)
        end,
    }
end

local function atomicReplace(path, contents, fs)
    local tmp = path .. Patcher.TMP_SUFFIX
    local ok, err = fs.write(tmp, contents)
    if not ok then
        fs.remove(tmp)
        return nil, err or 'could not write temporary manifest'
    end

    local readback = fs.read(tmp)
    if readback ~= contents then
        fs.remove(tmp)
        return nil, 'temporary manifest did not match what was written'
    end

    -- The sandbox may block os.rename. Never delete the original: fall back to
    -- writing it in place. The caller holds a verified backup either way.
    local callOk, renameResult = pcall(fs.rename, tmp, path)
    local renamed = callOk and renameResult
    if not renamed then
        fs.remove(tmp)
        local written, writeErr = fs.write(path, contents)
        if not written then
            return nil, writeErr or 'could not replace the manifest'
        end
    end

    if fs.read(path) ~= contents then
        return nil, 'manifest read-back did not match what was written'
    end

    return true
end

---Patches one manifest path. The backup is written once and never overwritten.
---@return string status unchanged|patched|restored|error
---@return string|nil detail
---@return string[]|nil warnings
function Patcher.applyFile(path, fs, fileExists)
    fs = fs or defaultFs()
    local original = fs.read(path)
    if not original then
        return 'unchanged', nil, {}
    end

    local rewritten, _, warnings = Patcher.rewriteManifest(original, fileExists)
    if rewritten == original then
        return 'unchanged', nil, warnings
    end

    local backup = path .. Patcher.BACKUP_SUFFIX
    if not fs.exists(backup) then
        local backed, backupErr = fs.write(backup, original)
        if not backed then
            return 'error', backupErr or 'could not write the backup', warnings
        end
        if fs.read(backup) ~= original then
            fs.remove(backup)
            return 'error', 'backup read-back failed; the manifest was not changed', warnings
        end
    end

    local replaced, replaceErr = atomicReplace(path, rewritten, fs)
    if replaced then
        return 'patched', nil, warnings
    end

    local saved = fs.read(backup)
    if saved and fs.read(path) ~= original then
        local restored = atomicReplace(path, saved, fs)
        if restored then
            return 'restored', replaceErr, warnings
        end
    end

    return 'error', replaceErr, warnings
end

function Patcher.manifestPaths(resourcePath)
    local paths = {}
    if not resourcePath or resourcePath == '' then
        return paths
    end
    local base = resourcePath:gsub('\\', '/'):gsub('/+$', '')
    for index = 1, #Patcher.MANIFESTS do
        paths[#paths + 1] = base .. '/' .. Patcher.MANIFESTS[index]
    end
    return paths
end

local function log(message)
    print(('[kora_lib:ox_patcher] %s'):format(message))
end

local function enabled()
    local value = GetConvar('kora_ox_patcher', 'true'):lower()
    return value ~= 'false' and value ~= '0' and value ~= 'no' and value ~= 'off'
end

local function ignoreList()
    return GetConvar('kora_ox_patcher_ignore', '')
end

local function compatExists(relative)
    local root = GetResourcePath(Patcher.HOST)
    if not root or root == '' then
        return false
    end
    local path = root:gsub('\\', '/'):gsub('/+$', '') .. '/' .. relative
    local handle = io.open(path, 'rb')
    if not handle then
        return false
    end
    handle:close()
    return true
end

local scanning = false
local rescan = false
local refreshed = false
local restarted = {}
local pendingStart = {}

local function realOxPath()
    local alias = GetResourcePath(Patcher.ALIAS)
    local host = GetResourcePath(Patcher.HOST)
    if not alias or alias == '' then
        return nil
    end
    local function norm(path)
        return path:gsub('\\', '/'):gsub('/+$', '')
    end
    if host and norm(alias) == norm(host) then
        return nil
    end
    return alias
end

local function blockRealOx(reason)
    local path = realOxPath()
    if not path then
        return false
    end
    log(('refusing ox_lib at %s. kora_lib provides ox_lib. Remove that resource. (%s)'):format(path, reason))
    if GetResourceState(Patcher.ALIAS) == 'started' or GetResourceState(Patcher.ALIAS) == 'starting' then
        StopResource(Patcher.ALIAS)
    end
    return true
end

local warned = {}
local warnedGrant = {}

local function patchResource(name)
    if Patcher.shouldSkip(name, ignoreList()) then
        return false
    end
    local resourcePath = GetResourcePath(name)
    if not resourcePath or resourcePath == '' then
        return false
    end

    local changed = false
    local paths = Patcher.manifestPaths(resourcePath)
    for index = 1, #paths do
        local status, detail, warnings = Patcher.applyFile(paths[index], nil, compatExists)
        if warnings then
            for warning = 1, #warnings do
                local line = ('%s: %s'):format(name, warnings[warning])
                if not warned[line] then
                    warned[line] = true
                    log(line)
                end
            end
        end
        if status == 'patched' then
            changed = true
            log(('patched %s (%s)'):format(name, paths[index]))
        elseif status == 'restored' or status == 'error' then
            log(('failed to patch %s: %s'):format(name, detail or status))
            if not warnedGrant[name] then
                warnedGrant[name] = true
                log(('if kora_lib may not write to %s, add to server.cfg: %s'):format(name, Patcher.grantLine(name)))
            end
            return false, detail or status
        end
    end

    return changed
end

local function needsPatch(name)
    if Patcher.shouldSkip(name, ignoreList()) then
        return false
    end
    local resourcePath = GetResourcePath(name)
    if not resourcePath or resourcePath == '' then
        return false
    end
    local fs = defaultFs()
    local paths = Patcher.manifestPaths(resourcePath)
    for index = 1, #paths do
        local original = fs.read(paths[index])
        if original then
            local rewritten = Patcher.rewriteManifest(original, compatExists)
            if rewritten ~= original then
                return true
            end
        end
    end
    return false
end

local function refreshOnce()
    if refreshed then
        return
    end
    refreshed = true
    ExecuteCommand('refresh')
end

local function startLater(name)
    pendingStart[name] = true
    CreateThread(function()
        local tries = 0
        while
            GetResourceState(name) == 'started'
            or GetResourceState(name) == 'starting'
            or GetResourceState(name) == 'stopping'
        do
            Wait(0)
            tries = tries + 1
            if tries > 200 then
                break
            end
        end
        StartResource(name)
    end)
end

local function scan(reason)
    if not enabled() then
        return
    end
    if scanning then
        rescan = true
        return
    end
    scanning = true

    blockRealOx(reason)
    local changed = {}
    local startedBefore = {}
    local count = GetNumResources()
    for index = 0, count - 1 do
        local name = GetResourceByFindIndex(index)
        if name and not Patcher.shouldSkip(name, ignoreList()) then
            if GetResourceState(name) == 'started' then
                startedBefore[name] = true
            end
            local ok, err = patchResource(name)
            if ok then
                changed[#changed + 1] = name
            elseif err then
                log(('left %s stopped: %s'):format(name, err))
            end
        end
    end

    if #changed > 0 then
        refreshOnce()
        for index = 1, #changed do
            local name = changed[index]
            if startedBefore[name] and not restarted[name] then
                restarted[name] = true
                log(
                    ('restarting %s once. It started before kora_lib, so its old manifest was already loaded. Ensure kora_lib above other resources.'):format(
                        name
                    )
                )
                StopResource(name)
                startLater(name)
            end
        end
    end

    scanning = false
    if rescan then
        rescan = false
        scan(reason .. ' follow-up')
    end
end

function Patcher.unpatch(name)
    local resourcePath = GetResourcePath(name)
    if not resourcePath or resourcePath == '' then
        return false, 'resource was not found'
    end

    local fs = defaultFs()
    local restored = 0
    local paths = Patcher.manifestPaths(resourcePath)
    for index = 1, #paths do
        local path = paths[index]
        local backup = path .. Patcher.BACKUP_SUFFIX
        local saved = fs.read(backup)
        if saved then
            local ok, err = atomicReplace(path, saved, fs)
            if not ok then
                return false, err
            end
            restored = restored + 1
            log(('restored %s from %s'):format(path, backup))
        end
    end

    if restored == 0 then
        return false, 'no backup'
    end
    ExecuteCommand('refresh')
    return true
end

function Patcher.start()
    AddEventHandler('onResourceStarting', function(resource)
        if resource == Patcher.ALIAS then
            if realOxPath() then
                CancelEvent()
                blockRealOx('onResourceStarting')
            end
            return
        end

        if pendingStart[resource] then
            pendingStart[resource] = nil
            return
        end

        if not enabled() or Patcher.shouldSkip(resource, ignoreList()) then
            return
        end
        if not needsPatch(resource) then
            return
        end

        CancelEvent()
        local _, err = patchResource(resource)
        if err then
            log(('refusing to start %s: %s'):format(resource, err))
            return
        end

        ExecuteCommand('refresh')
        log(('patched %s before start and will start it on the next tick'):format(resource))
        startLater(resource)
    end)

    AddEventHandler('onResourceListRefresh', function()
        scan('onResourceListRefresh')
    end)

    RegisterCommand('kora_ox_unpatch', function(source, args)
        if source ~= 0 then
            print('kora_ox_unpatch is console-only')
            return
        end

        local target = args[1]
        if not target or target == '' then
            print('usage: kora_ox_unpatch <resource|all>')
            return
        end

        if target == 'all' then
            local count = GetNumResources()
            for index = 0, count - 1 do
                local name = GetResourceByFindIndex(index)
                if name and name ~= Patcher.HOST then
                    Patcher.unpatch(name)
                end
            end
            return
        end

        local ok, err = Patcher.unpatch(target)
        if not ok then
            print(err)
        end
    end, true)

    scan('kora_lib start')
end

if type(GetNumResources) == 'function' and not rawget(_G, 'KORA_OX_PATCHER_EMBEDDED') then
    Patcher.start()
end

return Patcher
