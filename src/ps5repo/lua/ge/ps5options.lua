-- Optional settings are read once at startup. No file means no overrides.
local P=require('ps5profiles')
local M={}
local options=FS:fileExists('/ps5-options.txt') and readFile('/ps5-options.txt') or ''
if not P.valid(options) then options=P.defaults end
local function choice(i) return tonumber(options:sub(i,i)) end
local backup,paused='/ps5-original.json','/ps5-paused.json'
local function writeChecked(path,data)
  local raw=jsonEncode(data)
  writeFile(path,raw)
  assert(readFile(path)==raw,'Could not save '..path)
end
local function graphics()
  local pro=Engine.Platform.getPlatform()=='ps5pro'
  local plan,err=P.plan(options,pro)
  if not plan then log('W','ps5options',err);plan={} end
  local saved=FS:fileExists(backup) and assert(jsonReadFile(backup)) or {}
  local current,why=P.snapshot(plan)
  assert(current,why)
  local target={}
  for key,value in pairs(saved) do
    if not (key:match('^Graphic%w+$') or key=='trafficAmount' or key=='fpsLimit' or key=='fpsLimitEnabled' or key=='vsync') then
      error('Unexpected saved option')
    end
    target[key]=value
  end
  local changed=false
  if next(plan) and not next(saved) then
    local name=settings.getValue('GraphicOverallQuality')
    -- Changing individual options clears the game's preset selection.
    -- Restore the named preset before restoring its individual values.
    if name and name~='' and core_settings_graphic.getOverallQualityPresets()[name] then
      saved.GraphicOverallQuality=name
    end
  end
  for key,value in pairs(plan) do
    if saved[key]==nil then saved[key]=current[key];changed=true end
    target[key]=value
  end
  if changed then writeChecked(backup,saved) end
  if next(target) then P.apply(target) end
  if not next(plan) and next(saved) then
    for k,v in pairs(saved) do
      local actual=settings.getValue(k)
      if actual~=v and not (type(v)=='number' and type(actual)=='number' and math.abs(actual-v)<0.0001) then
        error('Restore pending: '..k)
      end
    end
    FS:removeFile(backup)
  end
end
local function repoMod(m)
  return m.fullpath and m.fullpath:lower():match('^/mods/repo/[^/]+%.zip$')
end
local function safeMode()
  local saved=FS:fileExists(paused) and assert(jsonReadFile(paused)) or {}
  local mods=core_modmanager.getMods()
  if choice(14)==1 then
    for name,m in pairs(mods) do if m.active and repoMod(m) then saved[name]=m.fullpath end end
    if next(saved) then writeChecked(paused,saved) end
    for name,path in pairs(saved) do
      local m=mods[name]
      if m and m.active and repoMod(m) and m.fullpath==path then core_modmanager.deactivateMod(name) end
    end
  elseif next(saved) then
    for name,path in pairs(saved) do
      local m=mods[name]
      if m and repoMod(m) and m.fullpath==path and not m.active then
        core_modmanager.activateMod(name)
        assert(m.active,'Restore pending: '..name)
      end
    end
    FS:removeFile(paused)
  end
end

local function clean(value)
  return tostring(value or 'unknown'):gsub('[^%w_ .%-]','_'):sub(1,48)
end
local stage,level,vehicle
local function checkpoint(name)
  if choice(15)==0 then return end
  stage=name
  local ids,missing,invalid={},0,0
  for _,mod in pairs(core_modmanager.getMods()) do
    if repoMod(mod) and mod.active then
      local id=mod.modData and mod.modData.tagid
      if not FS:fileExists(mod.fullpath) then missing=missing+1 end
      if not id or not FS:isMounted(mod.fullpath) then invalid=invalid+1 end
      if id then ids[#ids+1]=clean(id) end
    end
  end
  table.sort(ids)
  local report={'BeamNG Mod Enabler 1.1.0-rc7', 'Platform '..clean(Engine.Platform.getPlatform()),
    'Game '..clean(beamng_version or 'unknown'),
    'Preset '..P.names[choice(1)+1], 'Last step '..stage, 'Level '..clean(level), 'Vehicle '..clean(vehicle),
    'Active download IDs '..table.concat(ids,', '):sub(1,240),
    'Missing files '..missing..' / unmounted or missing ID '..invalid}
  writeFile('/ps5-report.txt',table.concat(report,'\n'))
end
function M.pre(path)
  level=(path or ''):match('/levels/([^/]+)')
  vehicle=nil
  checkpoint('Loading map')
end
function M.spawn()
  if choice(15)==1 and level then
    local v=be:getPlayerVehicle(0)
    if v then vehicle=v:getJBeamFilename();checkpoint('Vehicle spawned') end
  end
end
function M.loaded()
  M.spawn()
  checkpoint('Mission started')
end
function M.finish()
  checkpoint('Mission ended')
  level=nil
end
function M.terrain() return choice(13) end
local tested={MGZA315LW='Loaded 1.0.5',MY1BGZKRU='Loaded 1.0.4',MZL89WVPH='Loaded 1.0.4',
 MJN24WYP3='Loaded 1.0.4',M1H9CWL7P='Loaded 1.0.4',MEHLFA14V='Crash reported',M617ZR342='Crash reported',
 MOQ7XJBN6='Crash reported',MQKXT1A59='Crash reported',MWX6AE9YP='Crash reported',M89XH4LQW='Crash reported',
 MNPDYKQ7G='Not listed',MNOUBGQS3='Not listed',MSNFG214D='Wrong map'}
function M.label(m)
  if choice(16)==0 or m.c~=9 then return m.t end
  return '['..(tested[m.i] or 'Untested')..'] '..m.t
end
local elapsed,frames,history=0,0,{}
local ready=false
local warmup=0
function M.update(dt)
  if not ready then
    warmup=warmup+(dt or 0)
    if warmup<2 then return end
  end
  if not ready and core_modmanager and core_modmanager.isReady and core_modmanager.isReady()
      and settings and settings.getValue and settings.getValue('GraphicDisplayResolutions') then
    ready=true
    for _,fn in ipairs({graphics,safeMode}) do
      local ok,e=pcall(fn)
      if not ok then log('E','ps5options',tostring(e)) end
    end
  end
  if choice(12)==0 or not level or not dt or dt<=0 then return end
  elapsed=elapsed+dt
  frames=frames+1
  if elapsed<0.5 then return end
  local fps=frames/elapsed
  history[#history+1]=math.min(60,elapsed*1000/frames)
  if #history>32 then table.remove(history,1) end
  local bars={}
  if choice(12)==2 then
    for _,ms in ipairs(history) do bars[#bars+1]=string.format('<i style="background:#ffa853;width:4px;display:inline-block;margin-right:1px;height:%dpx"></i>',math.floor(ms)) end
  end
  be:executeJS([[ (function(){var d=document.getElementById("ps5-meter");if(!d){d=document.createElement("div");d.id="ps5-meter";d.style.cssText="position:fixed;top:4%;right:3%;z-index:99999;color:white;background:#111c;padding:10px;font:18px monospace;pointer-events:none";document.body.appendChild(d)}d.innerHTML=']]..string.format('%.1f FPS / %.1f ms',fps,1000/fps)..'<br>'..table.concat(bars)..[[';})() ]])
  elapsed,frames=0,0
end
function M.hide()
  if choice(12)>0 then be:executeJS('document.getElementById("ps5-meter")?.remove()') end
end
return M
