-- name: repo3
local r = {}
local orig = guihooks.trigger
local cap = {}
pcall(function() guihooks.trigger = function(name, data)
  if name == 'ModListReceived' or name == 'MyModsReceived' or name == 'ModReceived' then cap[#cap + 1] = { name = name, count = data.count, n = data.data and #data.data, data = (name == 'ModReceived') and data.data or nil, first = data.data and data.data[1] } else return orig(name, data) end
end end)
extensions.core_repository.requestMods('', 'update', 'desc', 1, {})
extensions.core_repository.requestMods('font', 'downloads', 'asc', 1, {})
extensions.core_repository.requestMods('', 'update', 'desc', 1, {9})
extensions.core_repository.requestMyMods('', 'update', 'desc', 1, {})
pcall(function() extensions.core_repository.requestMod('M4RPC6EU7') end)
pcall(function() guihooks.trigger = orig end)
r.restored = guihooks.trigger == orig
r.list = {}
for _, c in ipairs(cap) do
  if c.name ~= 'ModReceived' then
    local f = c.first
    r.list[#r.list + 1] = { name = c.name, count = c.count, n = c.n, first = f and { tagid = f.tagid, title = f.title, sub = f.sub, size = f.filesize, dc = f.download_count } }
  else
    local d = c.data
    r.detail = { tagid = d.tagid, title = d.title, cat = d.category_title, msg = tostring(d.message):sub(1, 50), ver = d.version_string, user = d.username, sub = d.subscribed, size = d.filesize, ts = d.discussion_thread_id, lu = d.last_update }
  end
end
return jsonEncode(r)
