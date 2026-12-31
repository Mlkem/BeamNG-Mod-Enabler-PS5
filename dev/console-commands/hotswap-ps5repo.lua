-- name: repo2
local r = {}
local zip = ZipArchive()
local ok = zip:openArchiveName('/mods/ps5repo.zip', 'R')
r.open = ok
local code
if ok then
  local files = zip:getFileList()
  for idx, name in pairs(files) do
    if tostring(name):lower():match('extensions/ps5repo%.lua$') then code = zip:readFileEntryByIdx(idx); break end
  end
  zip:close()
end
if code then
  local chunk, err = loadstring(tostring(code), '=ps5repo')
  if chunk then
    local ok2, mod = pcall(chunk)
    if ok2 and type(mod) == 'table' then
      for k, v in pairs(mod) do extensions.ps5repo[k] = v end
      local R = extensions.core_repository
      for _, name in ipairs({ 'requestMods', 'requestMyMods', 'requestMod', 'requestModOffline', 'requestSubscriptions',
        'modSubscribe', 'modUnsubscribe', 'updateOneMod', 'updateAllMods', 'updateAllMissing', 'installMod', 'onUpdate' }) do
        R[name] = mod[name]
      end
      r.patched = true
      extensions.core_modmanager.checkUpdate = mod.checkUpdate
    else r.runErr = tostring(mod) end
  else r.loadErr = tostring(err) end
end
return jsonEncode(r)
