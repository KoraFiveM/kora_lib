local path = 'compat/PolyZone/CircleZone.lua'
local chunk = LoadResourceFile('kora_lib', path)
assert(chunk, '[PolyZone] could not read kora_lib/' .. path .. ' -- is kora_lib present?')
assert(load(chunk, '@@kora_lib/' .. path))()
