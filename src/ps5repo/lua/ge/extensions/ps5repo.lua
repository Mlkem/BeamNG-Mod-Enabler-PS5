-- ps5repo: BeamNG mod repository on a console without a platform login.
--
-- The repository screen asks api.beamng.com for the list, details and
-- subscriptions; all three need a login the PS5 build cannot provide. This
-- extension answers those requests from a local index (built on a PC with
-- tools/build-repo-index.mjs from the public mod pages) and uses the stock
-- download path, which needs no login:
--   s1/v4/download/mods/<tagid>/<version>/<filename>
-- The zips are the original files from BeamNG's CDN, so the mod manager
-- recognises them by their mod_info/<ID>/info.json as usual.

local M = {}
local options
local earth
local function earthCall(name,...)
  if not earth then return end
  local ok,err=pcall(earth[name],...)
  if not ok then
    log('E','ps5earth',tostring(err))
    pcall(earth.detach)
    earth=nil
  end
end
function M.earthInput(k,v) earthCall('input',k,v) end
function M.earthStatus() return earth and earth.status() end
function M.onScreenKeyboardClosed(ok,text) earthCall('keyboardClosed',ok,text) end
local function optional(name,...)
  if not options or not options[name] then return end
  local ok,err=pcall(options[name],...)
  if not ok then
    log('W','ps5repo','Disabled '..name..' for this session: '..tostring(err))
    options[name]=nil
  end
end

local INDEX_ZIP = '/mods/ps5repo.zip'
local INDEX_ENTRY = 'ps5repo/index.json'
local INDEX_UNPACKED = '/mods/unpacked/ps5repo/index.json'
local INDEX_REFRESHED = '/ps5repo_cache/index.json'   -- written by an in-game index refresh
-- (not /ps5repo/: that path is the mounted entry of the mod zip itself)
local REFRESH_STAMP = '/ps5repo_cache/refresh.txt'
local REFRESH_INTERVAL = 24 * 60 * 60           -- seconds
local PAGE_SIZE = 12

local CAT_TITLE = {
  [3] = 'Land', [4] = 'Air', [5] = 'Props', [6] = 'Boats', [14] = 'Configurations',
  [8] = 'Scenarios', [9] = 'Terrains, Levels, Maps', [10] = 'User Interface Apps',
  [13] = 'Sounds', [15] = 'License Plates', [7] = 'Mods of Mods', [12] = 'Skins',
  [16] = 'Automation', [17] = 'Track Builder',
}

local repo = {}          -- the index
local byTag = {}         -- tagid -> mod
local loaded = false
local loadError = nil

local queue = {}         -- active downloads
local progressQueue = {}
local progressDirty = false
local active = 0

local function logMsg(msg) log('D', 'ps5repo', msg) end

-- ---------------------------------------------------------------------------
-- index loading
-- ---------------------------------------------------------------------------
local function decodeIndex(text)
  local data = jsonDecode(text)
  if type(data) ~= 'table' or type(data.mods) ~= 'table' then return nil end
  return data
end

local function adoptIndex(data)
  repo = data
  byTag = {}
  for _, m in ipairs(repo.mods) do
    if m.i and m.ver and m.f then byTag[m.i] = m end
  end
  logMsg('index loaded: ' .. tostring(#repo.mods) .. ' mods, built ' .. tostring(repo.built))
end

local function readIndexFile(p)
  if not FS:fileExists(p) then return nil end
  local f = io.open(p, 'rb')
  if not f then return nil end
  local text = f:read('*a')
  f:close()
  return text and decodeIndex(text) or nil
end

-- Newer means a later build date, or the same date with more mods (the test
-- index shipped with the sources is built the same day as the full one).
local function isNewer(data, than)
  if not than then return true end
  local a, b = tostring(data.built or ''), tostring(than.built or '')
  if a ~= b then return a > b end
  return #data.mods > #than.mods
end

local function loadIndex()
  if loaded then return repo end
  loaded = true
  -- order: refreshed copy (newest), the copy inside the mod zip, unpacked dev copy
  local data = readIndexFile(INDEX_REFRESHED)
  do
    local zip = ZipArchive()
    if zip:openArchiveName(INDEX_ZIP, 'R') then
      local files = zip:getFileList()
      for idx, name in pairs(files) do
        if tostring(name):lower():match('^/?ps5repo/index%.json$') then
          local text = zip:readFileEntryByIdx(idx)
          local bundled = text and decodeIndex(tostring(text)) or nil
          if bundled and isNewer(bundled, data) then data = bundled end
          break
        end
      end
      zip:close()
    end
  end
  if not data then data = readIndexFile(INDEX_UNPACKED) end
  if not data then
    loadError = 'Repository index not found - reinstall the ps5repo mod'
    logMsg(loadError)
    repo = { mods = {} }
    return repo
  end
  loadError = nil
  adoptIndex(data)
  return repo
end

-- ---------------------------------------------------------------------------
-- index refresh: the UI fetches index/repo-index.json from GitHub (the game's
-- own HTTP client can only reach api.beamng.com) and streams it here in chunks.
-- ---------------------------------------------------------------------------
local refreshBuffer = {}

local function writeStamp()
  local f = io.open(REFRESH_STAMP, 'w')
  if f then f:write(tostring(os.time())); f:close() end
end

local function upToDateMsg()
  guihooks.trigger('toastrMsg', { type = 'info', title = 'Repository', msg = 'Mod list is up to date (' .. tostring(#repo.mods) .. ' mods)' })
end

function M.indexRefreshDue()
  local last = 0
  local f = io.open(REFRESH_STAMP, 'r')
  if f then last = tonumber(f:read('*l')) or 0; f:close() end
  return (os.time() - last) >= REFRESH_INTERVAL
end

-- Cheap check before the download: the build date alone tells whether the
-- stored list is current. Returns true when the UI should download the index.
function M.indexRefreshStamp(built)
  loadIndex()
  if #repo.mods > 0 and tostring(built or '') <= tostring(repo.built or '') then
    writeStamp()
    upToDateMsg()
    return false
  end
  return true
end

function M.indexRefreshStart()
  if not FS:directoryExists('/ps5repo_cache') then FS:directoryCreate('/ps5repo_cache') end
  refreshBuffer = {}
  return true
end

-- Every chunk is acknowledged through executeJS, and the UI sends the next
-- chunk only after that: one message in flight at a time.
function M.indexChunk(str)
  refreshBuffer[#refreshBuffer + 1] = str
  be:executeJS('window.ps5repoChunkDone && window.ps5repoChunkDone(' .. #refreshBuffer .. ')')
  return #refreshBuffer
end

function M.indexRefreshEnd()
  local data = decodeIndex(table.concat(refreshBuffer))
  refreshBuffer = {}
  if not data then
    guihooks.trigger('toastrMsg', { type = 'error', title = 'Repository', msg = 'Mod list update failed: invalid data' })
    return false
  end
  -- remember the check time only now, so a failed transfer is retried next time
  writeStamp()
  loadIndex()
  if not isNewer(data, repo) then
    upToDateMsg()
    return false
  end
  local f = io.open(INDEX_REFRESHED, 'wb')
  if f then f:write(jsonEncode(data)); f:close() end
  loaded = true
  loadError = nil
  adoptIndex(data)
  guihooks.trigger('toastrMsg', { type = 'info', title = 'Repository', msg = 'Mod list updated: ' .. tostring(#repo.mods) .. ' mods, ' .. tostring(data.built) })
  return true
end

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------
local function inQueue(id)
  for k, v in pairs(queue) do if v.id == id then return v end end
  return nil
end

local function isInstalled(m)
  return core_modmanager.getModNameFromID(m.i) ~= nil
end

local function sizeToBytes(s)
  if type(s) ~= 'string' then return 0 end
  local n, unit = s:match('([%d.]+)%s*([KMGT]B)')
  n = tonumber(n)
  if not n then return 0 end
  local mult = { B = 1, KB = 1024, MB = 1024 ^ 2, GB = 1024 ^ 3, TB = 1024 ^ 4 }
  return math.floor(n * (mult[unit] or 1))
end

local function entryFor(m)
  local q = inQueue(m.i)
  return {
    tagid = m.i,
    title = options and options.label(m) or m.t,
    tag_line = m.m,
    path = m.i .. '/' .. m.ver .. '/',
    filename = m.f,
    filesize = sizeToBytes(m.s),
    download_count = m.d or 0,
    rating_avg = m.g or 0,
    prefix_title = m.p or '',
    sub = isInstalled(m),
    pending = q ~= nil,
    unpacked = core_modmanager.modIsUnpacked(m.f),
    downState = q and q.state or false,
  }
end

local function detailFor(m)
  local e = entryFor(m)
  e.message = (m.m or ''):gsub('\n', '<br>')
  e.username = m.a or ''
  e.version_string = m.v or ''
  e.last_update = m.l or 0
  e.discussion_thread_id = m.h or 0
  e.category_title = CAT_TITLE[m.c] or 'Other'
  e.subscribed = e.sub
  return e
end

local function trim(s) return (s:gsub('^%s+', ''):gsub('%s+$', '')) end

local function sortMods(list, order_by, order)
  -- The shortcut buttons send '1' for descending. Only the direction
  -- toggle sends 'asc'. Keep the keys positive and apply direction once.
  local function downloads(m) return tonumber(m.d) or 0 end
  local function rating(m) return tonumber(m.g) or 0 end
  local function title(m) return (m.t or ''):lower() end
  local key = {
    rating = rating,
    reviews = rating,
    title = title,
    update = function(m) return tonumber(m.l) or 0 end,
    size = function(m) return sizeToBytes(m.s) end,
    downloads = downloads,
  }
  local k = key[order_by] or key.update
  table.sort(list, function(a, b)
    local ka, kb = k(a), k(b)
    if ka == kb then
      -- The index stores whole stars. Rank equal ratings by popularity
      -- and keep page boundaries stable even for duplicate titles.
      if k == rating and downloads(a) ~= downloads(b) then return downloads(a) > downloads(b) end
      local ta, tb = title(a), title(b)
      if ta == tb then return tostring(a.i) < tostring(b.i) end
      return ta < tb
    end
    if order == 'asc' then return ka < kb end
    return ka > kb
  end)
end

local function filterMods(query, categories, subscribedOnly)
  loadIndex()
  local q = trim((query or ''):lower())
  local cats = nil
  if type(categories) == 'table' and #categories > 0 then
    cats = {}
    for _, c in ipairs(categories) do cats[tonumber(c)] = true end
  end
  local out = {}
  for _, m in ipairs(repo.mods) do
    if m.i and m.ver and m.f then
      if not cats or cats[m.c] then
        if not subscribedOnly or isInstalled(m) then
          local hay = (m.t or ''):lower() .. '\n' .. (m.m or ''):lower() .. '\n' .. (m.a or ''):lower()
          if q == '' or hay:find(q, 1, true) then out[#out + 1] = m end
        end
      end
    end
  end
  return out
end

local function respond(kind, count, mods)
  local data = {}
  for _, m in ipairs(mods) do data[#data + 1] = entryFor(m) end
  guihooks.trigger(kind, {
    count = count,
    data = data,
    metered = false,
    updatingRepo = false,
    repoMsg = {},
    automationMsg = {},
  })
end

local function pageOf(list, order_by, order, page)
  sortMods(list, order_by, order)
  local from = ((tonumber(page) or 1) - 1) * PAGE_SIZE + 1
  local slice = {}
  for i = from, math.min(from + PAGE_SIZE - 1, #list) do slice[#slice + 1] = list[i] end
  return slice
end

-- ---------------------------------------------------------------------------
-- repository API used by the Angular UI (same names/signatures as stock)
-- ---------------------------------------------------------------------------
function M.requestMods(query, order_by, order, page, categories)
  local list = filterMods(query, categories, false)
  respond('ModListReceived', #list, pageOf(list, order_by, order, page))
end

function M.requestMyMods(query, order_by, order, page, categories)
  local list = filterMods(query, categories, true)
  respond('MyModsReceived', #list, pageOf(list, order_by, order, page))
end

function M.requestMod(mod_id)
  loadIndex()
  local m = byTag[mod_id]
  if m then
    guihooks.trigger('ModReceived', { data = detailFor(m) })
  elseif loadError then
    guihooks.trigger('repoError', loadError)
  else
    logMsg('requestMod: unknown id ' .. tostring(mod_id))
  end
end

M.requestModOffline = M.requestMod
M.requestSubscriptions = function() end

-- ---------------------------------------------------------------------------
-- downloads
-- ---------------------------------------------------------------------------
local function status(e, state, sub)
  e.state = state
  guihooks.trigger('RepoModChangeStatus', { id = e.id, state = state, sub = sub, filename = e.filename })
end

local function pump()
  local par = math.max(1, tonumber(settings.getValue('modNumParallelDownload', 3)) or 3)
  for _, e in pairs(queue) do
    if active < par and e.state == 'updating' then
      local target = '/mods/repo/' .. e.filename
      status(e, 'downloading', false)
      active = active + 1
      local uri = e.id .. '/' .. e.ver .. '/' .. e.filename
      logMsg('download ' .. uri .. ' -> ' .. target)
      local function progress(r)
        local p = {}
        for k, v in pairs(r or {}) do p[k] = v end
        p.filename = e.filename
        p.id = e.id
        p.state = 'working'
        local replaced = false
        for k, v in pairs(progressQueue) do
          if v.id == e.id then progressQueue[k] = p; replaced = true end
        end
        if not replaced then progressQueue[#progressQueue + 1] = p end
        progressDirty = true
      end
      local function finished(r)
        active = math.max(0, active - 1)
        for k = #progressQueue, 1, -1 do
          if progressQueue[k].id == e.id then table.remove(progressQueue, k) end
        end
        progressDirty = true
        for k, v in pairs(queue) do if v == e then table.remove(queue, k) end end
        local ok = r ~= nil and r.responseCode == 200 and FS:fileExists(target)
        logMsg('download finished: ' .. e.filename .. ' ok=' .. tostring(ok) .. ' code=' .. tostring(r and r.responseCode))
        if ok then
          if e.oldModName and e.oldModName ~= e.modname then core_modmanager.deleteMod(e.oldModName) end
          status(e, 'done', true)
        else
          if FS:fileExists(target) then FS:removeFile(target) end
          guihooks.trigger('repoError', 'Could not download ' .. e.filename .. ' (HTTP ' .. tostring(r and r.responseCode) .. ')')
        end
        guihooks.trigger('ModDownloaded', { modID = e.id, state = ok and 'done' or 'error', filename = e.filename })
        if #queue == 0 and active == 0 then
          core_modmanager.enableAutoMount()
          guihooks.trigger('UpdateFinished')
        end
        pump()
      end
      core_online.apiCall('s1/v4/download/mods/' .. uri, finished, nil, target, nil, progress)
      break
    end
  end
end

local function enqueue(m, oldModName)
  if inQueue(m.i) then logMsg('already queued: ' .. m.i) return true end
  if not FS:directoryExists('/mods/repo') then FS:directoryCreate('/mods/repo') end
  core_modmanager.disableAutoMount()
  queue[#queue + 1] = {
    id = m.i, ver = m.ver, filename = m.f,
    modname = m.f:gsub('%.zip$', ''),
    oldModName = oldModName,
    state = 'updating',
    update = true,
    reason = 'subscription',
  }
  status(queue[#queue], 'updating', false)
  pump()
  return true
end

function M.modSubscribe(mod_id)
  loadIndex()
  local m = byTag[mod_id]
  if not m then
    guihooks.trigger('repoError', 'Unknown mod id ' .. tostring(mod_id))
    return
  end
  if inQueue(mod_id) then return end
  enqueue(m)
  guihooks.trigger('ModSubscribed', { ok = 1, modData = { id = mod_id, filename = m.f } })
end

function M.modUnsubscribe(mod_id)
  for k, e in pairs(queue) do
    if e.id == mod_id then
      if e.state == 'downloading' then
        guihooks.trigger('repoError', 'Cannot remove while downloading')
        return
      end
      table.remove(queue, k)
    end
  end
  local name = core_modmanager.getModNameFromID(mod_id)
  if name then core_modmanager.deleteMod(name) end
  guihooks.trigger('ModUnsubscribed', { ok = 1 })
  guihooks.trigger('RepoModChangeStatus', { id = mod_id, state = false, sub = false })
end

function M.updateOneMod(mod_id)
  local m = byTag[mod_id]
  if m then enqueue(m) end
end

-- "Check for updates" in the mod manager. Stock asks the account server; here
-- the index version is compared with the installed resource_version_id.
function M.checkUpdate()
  loadIndex()
  local found, old = {}, {}
  for _, mdb in pairs(core_modmanager.getMods()) do
    local id = mdb.modData and mdb.modData.tagid
    if id and mdb.modData.resource_version_id then
      local m = byTag[id]
      if m and tonumber(m.ver) > tonumber(mdb.modData.resource_version_id) then
        found[#found + 1] = m
        old[m.i] = mdb.modname
      end
    end
  end
  for _, m in ipairs(found) do enqueue(m, old[m.i]) end
  if #found == 0 then
    guihooks.trigger('toastrMsg', { type = 'info', title = 'Mods', msg = 'All repository mods are up to date' })
  end
  return #found
end

M.updateAllMods = function() end
M.updateAllMissing = function() end

-- kept for compatibility: direct install "<tagid>/<ver>/<file>"
function M.installMod(uri, filename)
  local id = tostring(uri):match('^(%w+)')
  local m = byTag[id]
  if m then enqueue(m) end
end

local fakeAuth = function() return true end
local onlineTicks = 0

-- The game checks this before every repository download; without a platform
-- login it is always false. Only Lua reads it, so a local override is enough.
-- On the first start with a new user folder, Engine.Online does not exist yet
-- when this extension loads, so it is checked again from onUpdate.
local function hookOnline()
  if type(Engine.Online) ~= 'table' then return false end
  if Engine.Online.isAuthenticated ~= fakeAuth then
    Engine.Online.isAuthenticated = fakeAuth
    logMsg('online hook installed')
  end
  return true
end

function M.onUpdate(dt, dtSim, dtRaw)
  earthCall('update',dtRaw or dt)
  optional('update',dtRaw or dt)
  onlineTicks = onlineTicks + 1
  if onlineTicks % 30 == 0 then hookOnline() end
  if progressDirty then
    guihooks.trigger('downloadStatesChanged', progressQueue)
    progressDirty = false
  end
end

-- ---------------------------------------------------------------------------
-- install hook
-- ---------------------------------------------------------------------------
local function onExtensionLoaded()
  if FS:fileExists('/mods/earthng_planet.zip') then
    local loaded,pad=pcall(require,'earthPad')
    if loaded then earth=pad else log('E','ps5earth',tostring(pad)) end
  end
  local ok,module=pcall(require,'ps5options')
  if ok and type(module)=='table' then options=module
  else log('W','ps5repo','Optional settings unavailable') end
  -- A reload during mission startup misses the pre-start terrain hook.
  setExtensionUnloadMode(M, 'manual')
  hookOnline()
  if settings.getValue('onlineFeatures') ~= 'enable' then
    settings.setValue('onlineFeatures', 'enable')
  end
  local R = extensions.core_repository
  if type(R) == 'table' then
    for _, name in ipairs({ 'requestMods', 'requestMyMods', 'requestMod', 'requestModOffline', 'requestSubscriptions',
      'modSubscribe', 'modUnsubscribe', 'updateOneMod', 'updateAllMods', 'updateAllMissing', 'installMod', 'onUpdate' }) do
      -- The engine already ticks this extension once per frame.
      R[name] = name == 'onUpdate' and function() end or M[name]
    end
  end
  if type(extensions.core_modmanager) == 'table' then
    extensions.core_modmanager.checkUpdate = M.checkUpdate
  end
  loadIndex()
  logMsg('installed')
end

M.onExtensionLoaded = onExtensionLoaded

local terrain
function M.onClientPreStartMission(levelPath)
  earthCall('before',levelPath)
  optional('pre',levelPath)
  local mode=options and options.terrain() or 0
  if mode==1 then return end
  if levelPath and levelPath:match('^/levels/') then
    terrain = terrain or require('ps5terrain')
  end
  if terrain then terrain.onClientPreStartMission(levelPath, mode==2) end
end

function M.onClientPostStartMission()
  if terrain then terrain.onClientPostStartMission() end
  optional('loaded')
end

function M.onVehicleSpawned()
  optional('spawn')
end

function M.onClientEndMission()
  earthCall('stop')
  optional('finish')
  optional('hide')
end

function M.onExtensionUnloaded()
  earthCall('detach')
  if terrain then terrain.onExtensionUnloaded() end
end

return M
