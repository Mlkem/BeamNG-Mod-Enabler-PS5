-- PS5 BeamNG dev bridge: file-based remote Lua execution.
-- The game's VFS root "/" is the (now writable) user folder, so a command dropped
-- at <userpath>/ps5dev/cmd.lua is executed and its result written to
-- <userpath>/ps5dev/out/<name>.txt. On disk this is
-- /data/beamng/user/current/ps5dev (ShadowMount+ exposes /data in-sandbox).
--
-- Format of cmd.lua:
--   -- name: <identifier>        (first line, optional; default "result")
--   <lua code>                   (return value(s) are dumped)
local M = {}

local ROOT = '/ps5dev'
local CMD_FILE = ROOT .. '/cmd.lua'
local OUT_DIR = ROOT .. '/out'
local LOG_FILE = ROOT .. '/log.txt'
local pollAccum = 0
local POLL_INTERVAL = 0.5
local lastCommand = nil

local function ensureDir(d)
  if not FS:directoryExists(d) then FS:directoryCreate(d) end
end

local function appendLog(line)
  local f = io.open(LOG_FILE, 'a')
  if f then f:write(os.date('%H:%M:%S ') .. line .. '\n'); f:close() end
end

local function writeFile(path, data)
  local f = io.open(path, 'w')
  if not f then return false end
  f:write(data); f:close()
  return true
end

local function readFile(path)
  local f = io.open(path, 'r')
  if not f then return nil end
  local d = f:read('*a'); f:close()
  return d
end

local function safeDumps(v)
  local ok, res = pcall(dumps, v)
  if ok then return res end
  return tostring(v)
end

local function runCommand(code, name)
  local chunk, err = loadstring(code, '=' .. tostring(name))
  if not chunk then
    return 'LOAD ERROR: ' .. tostring(err)
  end
  local results = { pcall(chunk) }
  local out = {}
  if results[1] then
    for i = 2, #results do out[#out + 1] = safeDumps(results[i]) end
    return table.concat(out, '\n')
  end
  return 'ERROR: ' .. tostring(results[2])
end

local function processCommandFile()
  local content = readFile(CMD_FILE)
  if not content or content == lastCommand then return end
  lastCommand = content
  local name = content:match('^%-%-%s*name:%s*([%w_%-%.]+)')
  local code = content
  if name then
    code = content:gsub('^%-%-%s*name:[^\n]*\n', '', 1)
  else
    name = 'result'
  end
  local result = runCommand(code, name)
  ensureDir(OUT_DIR)
  writeFile(OUT_DIR .. '/' .. name .. '.txt', result .. '\n')
  appendLog('ran ' .. name .. ' -> ' .. tostring(result):sub(1, 200))
end

local function onInit()
  ensureDir(ROOT); ensureDir(OUT_DIR)
  -- a command left over from the last session is not run again
  lastCommand = readFile(CMD_FILE)
  local info = {
    loadedAt = os.time(),
    userPath = FS:getUserPath(),
    gamePath = FS:getGamePath(),
    simpleMenu = Engine.UI and Engine.UI.isSimpleMenu and Engine.UI.isSimpleMenu(),
    onlineAuthenticated = Engine.Online and Engine.Online.isAuthenticated and Engine.Online.isAuthenticated(),
    onlineFeatures = settings and settings.getValue and settings.getValue('onlineFeatures'),
    modManagerReady = extensions.core_modmanager and extensions.core_modmanager.isReady and extensions.core_modmanager.isReady(),
  }
  writeFile(ROOT .. '/hello.txt', jsonEncode(info) .. '\n')
  appendLog('ps5dev initialized')
end

local function onUpdate(dt)
  pollAccum = pollAccum + dt
  if pollAccum < POLL_INTERVAL then return end
  pollAccum = 0
  local ok, err = pcall(processCommandFile)
  if not ok then appendLog('poll error: ' .. tostring(err)) end
end

M.onInit = onInit
M.onUpdate = onUpdate
return M
