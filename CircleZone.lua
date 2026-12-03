-- '@PolyZone/CircleZone.lua' resolves to this file through kora_lib's `provide 'PolyZone'` (FXServer
-- resolves @name/file includes through provide) and runs in the resource that included it.
-- It runs the hosted PolyZone file, compat/PolyZone/CircleZone.lua, in that same resource.
local path = 'compat/PolyZone/CircleZone.lua'
local chunk = LoadResourceFile('kora_lib', path)
assert(chunk, '[PolyZone] could not read kora_lib/' .. path .. ' -- is kora_lib present?')
assert(load(chunk, '@@kora_lib/' .. path))()
