-- PS5 interface for the separately installed EarthNG mod. No third-party assets.
local places=require('earthPlaces')
local M={}
local savePath='/earthng-ps5.json'
local worldPath='/lua/ge/extensions/e2r/world.lua'
local skyPath='/levels/e2r_world/main/MissionGroup/Sky/items.level.json'
local prefs={stars={},recent={},auto=false}
local panels={'Places','Favourites','Recent','Settings'}
local pads,axes,books,rows={},{},{},{}
local page,at,pack,query,note=1,1,1,'',''
local w,s,native,point,pending,keyboard,active,opened,attempted,sky,initial,free
local oldState,clock,start=nil,0,0
local confirm,queued,hold,repeatAt
local preview,chosen,landing,unhook
local release
local function save()
  local raw=jsonEncode(prefs)
  writeFile(savePath..'.new',raw)
  if readFile(savePath..'.new')~=raw then note='Could not save preferences';return end
  writeFile(savePath,raw)
  if readFile(savePath)==raw then FS:removeFile(savePath..'.new') else note='Could not save preferences' end
end
local function readPrefs()
  for _,path in ipairs({savePath..'.new',savePath}) do
    if FS:fileExists(path) then
      local ok,p=pcall(jsonReadFile,path)
      if ok and type(p)=='table' and type(p.stars)=='table' and type(p.recent)=='table' then
        prefs=p
        for _,list in ipairs({p.stars,p.recent}) do
          for i=#list,1,-1 do local r=list[i]
            if type(r)~='table' or not places.valid(r.lat,r.lon) or type(r.name)~='string' then table.remove(list,i) end
          end
        end
        break
      end
    end
  end
end
local function limits(x,l,h) return math.max(l,math.min(h,x)) end
local function view(p,z)
  point={lat=p.lat,lon=p.lon,name=p.name,pack=p.pack or (books[pack] or {}).id}
  if preview then return end
  s.fitAll=nil;s.follow=false;s.viewDirty=true
  s.marker={lat=p.lat,lon=p.lon}
  s.center={lat=p.lat,lon=p.lon}
  s.zoom=z or 13;s.zoomTo=s.zoom;s.zoomSeen=s.zoom;s.anchor=nil
  w.mapmotion.stop(s)
end
local function refresh()
  confirm=false;free=false;at=1;note=''
  if page==1 then
    local b=books[pack]
    rows=b and places.search(b.rows,query) or {}
    for _,r in ipairs(rows) do r.pack=b.id end
    if #rows==0 then note='No match in this pack' end
  elseif page==2 then rows=prefs.stars
  elseif page==3 then rows=prefs.recent
  else
    rows={{name='Start at last location: '..(prefs.auto and 'On' or 'Off')},
          {name='Cursor speed: '..(prefs.fast and 'Fast' or 'Normal')},
          {name='Scenery: '..(prefs.quality or 'Default')},
          {name='Back to places'}}
  end
  if rows[1] and page~=4 then view(rows[1]) end
end
local function catalogue()
  books={}
  for _,c in ipairs(native.status().countries or {}) do
    if c.available and c.id:match('^[%w_-]+$') then
      local name='/earthng/countries/'..c.id..'/map/places.json'
      local r=FS:fileExists(name) and jsonReadFile(name) or {}
      if type(r)~='table' then r={} end
      if c.id=='polygon' and c.polygon and c.polygon.zones then
        for _,z in ipairs(c.polygon.zones) do
          if z.at then table.insert(r,{z.at[1],z.at[2],12,z.id}) end
        end
      end
      if #r==0 and c.landing then r={{c.landing.lat,c.landing.lon,10,c.title or c.id}} end
      books[#books+1]={id=c.id,name=c.title or c.id,rows=r}
    end
  end
  table.sort(books,function(a,b)return a.id<b.id end)
  pack=1
  for i,b in ipairs(books) do if b.id==prefs.pack then pack=i end end
  page=1;query='';refresh()
end
local function packsPage()
  page=0;at=pack;rows=books;note='';query='';point=nil;confirm=false;free=false
end
local function finishPreview(p)
  local action=preview
  preview=nil
  release()
  chosen=p
  point=nil;page=1;rows={};confirm=false;note='';query=''
  if p and action.start then
    landing=chosen;chosen=nil
    action.start(action.config)
  end
end
local function land()
  if not point or not native.at(point.lat,point.lon) then note='Outside installed coverage';return end
  if w.devLand(point.lat,point.lon) then
    pending=point;confirm=false;opened=false;start=clock;note='';s.widgetHidden=false
  else note='Could not start this location' end
end
function M.keyboardClosed(applied,text)
  if not keyboard then return end
  keyboard=nil;hold=nil;axes={}
  if applied and type(text)=='string' then
    query=text:sub(1,96);page=1;refresh()
  end
end
local function cycle(i,count,d) return (i-1+d)%math.max(1,count)+1 end
local function key(k)
  if keyboard or not s then return end
  if k=='button13' then
    if preview then packsPage();return end
    s.bigMap=false;s.widgetHidden=false
    if s.state=='driving' then s.pickerOpen=not s.pickerOpen
    elseif s.state=='pick' then free=false;confirm=false;page=1;query='';refresh() end
    return
  end
  if not opened then return end
  if k=='button2' then
    if confirm then confirm=false;note=''
    elseif preview and page==0 then finishPreview(nil)
    elseif page~=1 or query~='' or free then page=1;query='';refresh()
    elseif preview then packsPage()
    elseif s.state=='driving' then s.pickerOpen=false
    else returnToMainMenu() end
  elseif k=='button0' and page~=0 then
    if not core_onScreenKeyboard.isOnScreenKeyboardAvailable() then note='Keyboard unavailable';return end
    keyboard=true;hold=nil;axes={}
    core_onScreenKeyboard.openOnScreenKeyboard('EarthNG','Town or latitude, longitude',query,96,'singleLine',0,0,600,48)
  elseif k=='button3' and point and page~=4 then
    local added=places.remember(prefs.stars,point,50,true)
    save();if page==2 then refresh() end
    note=added and 'Saved to favourites' or 'Removed from favourites'
  elseif k=='button9' and page~=0 then page=page==4 and 1 or 4;refresh()
  elseif k=='button4' or k=='button5' then
    pack=cycle(pack,#books,k=='button4' and -1 or 1)
    if page==0 then at=pack;return end
    prefs.pack=books[pack] and books[pack].id;save();page=1;query='';refresh()
  elseif k=='lpov' or k=='rpov' then
    if page==0 then return end
    page=cycle(page,#panels,k=='lpov' and -1 or 1);refresh()
  elseif (k=='upov' or k=='dpov') and #rows>0 then
    at=cycle(at,#rows,k=='upov' and -1 or 1)
    if page==0 then pack=at elseif page~=4 then view(rows[at]) end
    confirm=false;free=false;note=''
  elseif k=='button1' then
    if page==0 then
      if not books[at] then return end
      pack=at;prefs.pack=books[pack].id;save();page=1;query='';refresh()
    elseif page==4 then
      if at==1 then prefs.auto=not prefs.auto
      elseif at==2 then prefs.fast=not prefs.fast
      elseif at==3 then
        local nextLevel={Default='Minimum',Minimum='Low',Low='Balanced',Balanced='High',High='Maximum',Maximum='Minimum'}
        prefs.quality=nextLevel[prefs.quality or 'Default']
        w.ps5Quality(prefs.quality)
      else page=1 end
      save();local old=at;refresh();if page==4 then at=old end
    elseif (free or rows[at]) and point then
      if preview then
        if not native.at(point.lat,point.lon) then note='Outside installed coverage'
        elseif confirm then finishPreview(point)
        else confirm=true;note='X  Confirm location     Circle  Cancel' end
      elseif confirm then land() else confirm=true;note='X  Land here     Circle  Cancel' end
    end
  end
end
function M.input(k,v)
  if not active then return end
  if k:find('axis',1,true) then axes[k]=tonumber(v) or 0;return end
  if v==0 then if hold==k then hold=nil end;return end
  if k=='upov' or k=='dpov' then hold=k;repeatAt=clock+0.45 end
  if not keyboard then queued=k end
end
local function bind(map,dev,k)
  local ctx=ActionMapCommandContext();ctx.type=COMMAND_CONTEXT_TLUA
  local axis=k:find('axis',1,true)~=nil
  local centered=axis and k~='rxaxis' and k~='ryaxis'
  local prefix="extensions.ps5repo.earthInput('"..k.."',"
  map:bind(dev,'ps5Earth'..k,k,centered,0,0,1,0,0,false,false,false,false,0,0,0,'{}',
    axis,axis and prefix..'VALUE)' or '',not axis,prefix..'1)',not axis,prefix..'0)',-1,false,0,ctx)
end
release=function()
  for i=#pads,1,-1 do
    local m=pads[i]
    if m.pushed then pcall(function()m.obj:pop()end) end
    pcall(function()m.obj:delete()end)
  end
  pads={};axes={};active=false;opened=false;hold=nil;keyboard=nil;queued=nil
end
local function maps()
  if active then return end
  local keys={'button0','button1','button2','button3','button4','button5','button9','upov','dpov','lpov','rpov','xaxis','yaxis','zaxis','rzaxis','rxaxis','ryaxis'}
  local touch={obj=ActionMap('EarthTouchActionMap')}
  pads[1]=touch
  local panel={obj=ActionMap('EarthPickerActionMap')}
  pads[2]=panel
  for dev,d in pairs(core_input_bindings.devices) do
    if dev:match('^gamepad%d+$') or d[3]=='10700001' then
      bind(touch.obj,dev,'button13')
      for _,k in ipairs(keys) do bind(panel.obj,dev,k) end
    end
  end
  touch.obj:push();touch.pushed=true;active=true
end
local function axis(k)
  local n=axes[k] or 0
  return math.abs(n)>0.18 and n or 0
end
local function move(dt)
  if keyboard or page==4 or not point then return end
  local speed=math.min(dt,0.1)*(prefs.fast and 680 or 340)
  local z=axis('ryaxis')-axis('rxaxis')
  if z~=0 then s.zoom=limits(s.zoom+z*dt*3,2,18);s.zoomTo=s.zoom;s.zoomSeen=s.zoom end
  local x,y=axis('xaxis'),axis('yaxis')
  if x~=0 or y~=0 then
    places.move(point,x*speed,y*speed,s.zoom)
    point.name=string.format('%.5f, %.5f',point.lat,point.lon)
    s.marker={lat=point.lat,lon=point.lon};s.viewDirty=true
    free=true;confirm=false;note=''
  end
  local dx,dy=axis('zaxis'),axis('rzaxis')
  if dx~=0 or dy~=0 then places.move(s.center,dx*speed,dy*speed,s.zoom);s.viewDirty=true end
end
function M.panel(im)
  im.TextUnformatted('L1 / R1   '..(books[pack] and books[pack].name or 'No maps installed'))
  im.TextUnformatted('<  '..panels[page]..'  >     '..at..' / '..#rows)
  im.Separator()
  if query~='' and page==1 then im.TextUnformatted('Search: '..query) end
  local first=math.max(1,at-4)
  for i=first,math.min(#rows,first+7) do
    if i==at and not free then im.TextColored(im.ImVec4(1,0.65,0.18,1),'> '..rows[i].name:gsub('%%','%%%%'))
    else im.TextUnformatted('   '..rows[i].name) end
  end
  im.Separator()
  im.TextUnformatted('D-pad  Browse      X  Select')
  im.TextUnformatted('Square  Search     Triangle  Save')
  im.TextUnformatted('Left stick  Pin     Right stick  Pan')
  im.TextUnformatted('L2 / R2  Zoom      Options  Settings')
  im.TextUnformatted('Circle  Back       Touchpad  Map')
  if note~='' then im.TextUnformatted(note) end
end
function M.bar(im)
  im.TextUnformatted(confirm and 'X   LAND HERE     /     CIRCLE   CANCEL' or
    (point and string.format('%.5f, %.5f    X  Select',point.lat,point.lon) or 'Select a map pack'))
end
function M.status()
  return {active=active,opened=opened,preview=preview~=nil,destination=chosen or landing,page=panels[page] or 'Packs',pack=books[pack] and books[pack].id,
    selected=at,count=#rows,point=point,confirm=confirm,query=query,keyboard=keyboard,notice=note,
    favourites=#prefs.stars,recent=#prefs.recent,auto=prefs.auto,zoom=s and s.zoom,axes=axes}
end
function M.stop()
  preview=nil;chosen=nil
  release();initial=nil;pending=nil;oldState=nil;point=nil;books={};rows={}
  if sky and readFile(skyPath)==sky then FS:removeFile(skyPath) end
  sky=nil
end
function M.detach()
  if unhook then unhook();unhook=nil end
  landing=nil;M.stop()
end
function M.before(path)
  if not path or not path:find('/e2r_world/',1,true) or not w then return end
  local real=FS:getFileRealPath(skyPath) or ''
  if not real:find('earthng_planet.zip/',1,true) then return end
  local orig=readFile(skyPath)
  local stock=readFile('/levels/smallgrid/main/MissionGroup/Sky/items.level.json')
  local line=stock and stock:match('[^\n]*ScatterSky[^\n]*')
  if not line or not orig or not orig:find('\n') then return end
  local t=jsonDecode(line);t.persistentId=nil
  sky=jsonEncode(t)..orig:sub((orig:find('\n')))
  writeFile(skyPath,sky)
end
-- The PS5 annotation pass lacks the PNTT alpha-test shader used by
-- generated cutouts. Keep the opacity map and blend instead. Never
-- change stock material objects shared with other levels.
function M.material(name,def)
  if type(name)=='string' and name:match('^e2rf_') and type(def)=='table'
    and def.alphaTest==true and def.Stages and def.Stages[1]
    and def.Stages[1].opacityMap then
    def.alphaTest=false
    def.alphaRef=nil
    def.translucent=true
    def.translucentBlendOp='Lerp'
    def.translucentZWrite=false
  end
  return def
end
-- Adapt only known integration points in the installed copy. Remove
-- the staging file after loading so it cannot shadow a later update.
function M.adapt(source)
  local function replace(a,b)
    local i,j=source:find(a,1,true)
    assert(i and not source:find(a,j+1,true),'Unsupported EarthNG layout: '..a)
    source=source:sub(1,i-1)..b..source:sub(j+1)
  end
  replace('M.poolSize = 8','M.poolSize = 0')
  replace('fresh[name] = materialFor(def)', 'fresh[name] = M.ps5pad.material(name,materialFor(def))')
  -- The stock PS5 sky supplies the sun. Skip the additional synthetic
  -- quad and its forward-shaded material during both warmup and play.
  replace('showSun(env.sun ~= false and env.sun or nil)','showSun(nil)')
  replace('if okP and packs and packs.extra and not S.packsExtra then',[[if okP and packs and packs.extra then packs.extra.e2rf_synth_sun=nil end
    if okP and packs and packs.extra and next(packs.extra) and not S.packsExtra then]])
  replace('jsonWriteFile(tmp, defs, false)',[[for name,d in pairs(defs) do M.ps5pad.material(name,d) end
        jsonWriteFile(tmp, defs, false)]])
  replace('local G = LIMIT.PICK',[[local scale=math.max(1,math.min(im.GetIO().DisplaySize.y/620,im.GetIO().DisplaySize.x/1030))
  local G={top=46*scale,card=366*scale,edge=12*scale}]])
  replace('  im.SetWindowFontScale(1.25)','  im.SetWindowFontScale(1.25*scale)')
  replace('  im.SetWindowFontScale(1)\n  im.SameLine(0, 22)','  im.SetWindowFontScale(scale)\n  im.SameLine(0, 22)')
  replace("  im.Begin('EarthNG##planetcard', nil, float)","  im.Begin('EarthNG##planetcard', nil, float)\n  im.SetWindowFontScale(scale)")
  replace("  im.Begin('EarthNG##planetbar', nil, float + im.WindowFlags_AlwaysAutoResize)","  im.Begin('EarthNG##planetbar', nil, float + im.WindowFlags_AlwaysAutoResize)\n  im.SetWindowFontScale(scale)")
  replace('oy + h - G.edge - 26','oy + h - G.edge - 26*scale')
  replace('  im.SetNextWindowSize(im.ImVec2(W, 0), im.Cond_Always)',[[  local scale=math.max(1,math.min(im.GetIO().DisplaySize.y/620,im.GetIO().DisplaySize.x/1030))
  im.SetNextWindowSize(im.ImVec2(W*scale, 0), im.Cond_Always)]])
  replace("'###progress', im.WindowFlags_NoCollapse + im.WindowFlags_AlwaysAutoResize)","'###progress', im.WindowFlags_NoCollapse + im.WindowFlags_AlwaysAutoResize)\n  im.SetWindowFontScale(scale)")
  source=source:gsub('im.ImVec2%(W %- 24, 0%)','im.ImVec2(W*scale - 24, 0)')
  replace('if not S.watchdog and (test or','if false and not S.watchdog and (test or')
  local spawn='local function spawnItem(it, group, pause, tile, layer)'
  replace(spawn,spawn.."\n  if it.kind=='static' and (not it.shape or it.shape=='') and (it.decor or it.collision=='None') then return end")
  replace('  drawSidebar(mapW, mapH)','  if M.ps5pad then M.ps5pad.panel(im) else drawSidebar(mapW,mapH) end')
  replace('  drawLandingBar()','  if M.ps5pad then M.ps5pad.bar(im) else drawLandingBar() end')
  replace("tostring(job.stage or '')","M.ps5pad and M.ps5pad.progress(job) or tostring(job.stage or '')")
  replace('return M\n',[[function M.ps5Quality(name)
    for i,L in ipairs(quality.LEVELS) do
      if L.name.en==name then
        S.tune=quality.level(i)
        S.layers=quality.layers(i)
        applyTune()
        return true
      end
    end
  end
  return M
]])
  return source
end
function M.progress(job)
  local p=limits(job.progress or 0,0,1)
  local seconds=clock-start
  local eta=p>0 and p<1 and seconds>4 and string.format('   about %ds left',math.ceil(seconds*(1-p)/p)) or ''
  return string.format('%d%%   %s%s',math.floor(p*100),p==1 and 'Placing vehicle' or 'Building map',eta)
end
local function attach()
  local real=FS:getFileRealPath(worldPath) or ''
  if not real:find('earthng_planet.zip/',1,true) then error('Keep custom EarthNG scripts separate before enabling the controller adapter') end
  local src=M.adapt(assert(readFile(worldPath)))
  assert(loadstring(src,'EarthNG gamepad check'))
  FS:directoryCreate('/lua/ge/extensions/e2r',true)
  writeFile(worldPath,src)
  assert(readFile(worldPath)==src,'Cannot stage EarthNG adapter')
  local ok,err=pcall(extensions.reload,'e2r_world')
  if readFile(worldPath)==src then FS:removeFile(worldPath) end
  assert(ok,err)
  local nextWorld=extensions.e2r_world
  assert(nextWorld and nextWorld.ps5Quality,'EarthNG adapter unavailable')
  readPrefs()
  w=nextWorld;w.ps5pad=M
  local state=w.dbg()
  s,native=state.S,state.native
end
local function beginPreview(start,config)
  if preview then return end
  chosen=nil;landing=nil
  preview={start=start,config=config and deepcopy(config)}
  catalogue();packsPage();maps()
  pads[2].obj:push();pads[2].pushed=true;opened=true
end
local function bindFreeroam(f)
  local set,start=f.setSpawnPoint,f.startFreeroam
  if not set or not start then return end
  local function selectLevel(level,...)
    local result=set(level,...)
    if level=='e2r_world' and s.state=='off' then
      if not preview then beginPreview() end
    else
      if preview then finishPreview(nil) end
      chosen=nil;landing=nil
    end
    return result
  end
  local function launch(config)
    if config.levelName=='e2r_world' and s.state=='off' then
      if preview then return end
      if not chosen then beginPreview(start,config);return end
      landing=chosen;chosen=nil
    else landing=nil;chosen=nil end
    return start(config)
  end
  f.setSpawnPoint=selectLevel;f.startFreeroam=launch
  unhook=function()
    if f.setSpawnPoint==selectLevel then f.setSpawnPoint=set end
    if f.startFreeroam==launch then f.startFreeroam=start end
  end
end
local function drawPreview()
  local im=ui_imgui
  local display=im.GetIO().DisplaySize
  local scale=math.min(display.x/940,display.y/600)
  im.SetNextWindowPos(im.ImVec2(display.x*.5,display.y*.5),im.Cond_Always,im.ImVec2(.5,.5))
  im.SetNextWindowSize(im.ImVec2(570*scale,480*scale),im.Cond_Always)
  im.Begin('EarthNG##PS5Destination',nil,im.WindowFlags_NoTitleBar+im.WindowFlags_NoResize+im.WindowFlags_NoMove+im.WindowFlags_NoCollapse)
  im.SetWindowFontScale(scale*1.35)
  im.TextUnformatted('EarthNG   /   '..(page==0 and 'Choose a map pack' or (books[pack] and books[pack].name or 'Places')))
  im.SetWindowFontScale(scale)
  im.Separator()
  im.TextUnformatted((panels[page] or 'Installed packs')..'      '..(#rows==0 and 0 or at)..' / '..#rows)
  if page==1 and query~='' then im.TextUnformatted('Search: '..query) end
  local first=math.max(1,math.min(at-4,#rows-8))
  for i=first,math.min(first+8,#rows) do
    local name=rows[i].name
    if at==i then im.TextColored(im.ImVec4(1,.68,.22,1),'> '..name:gsub('%%','%%%%'))
    else im.TextUnformatted('    '..name) end
  end
  if #rows==0 then im.TextUnformatted(page==0 and 'Install a region in the EarthNG installer.' or 'No entries here.') end
  im.Separator()
  if page==0 then
    im.TextUnformatted('D-pad up/down   Browse     X   Open     Circle   Back')
  else
    im.TextUnformatted('D-pad   Browse / change tab      L1 / R1   Switch pack')
    im.TextUnformatted('Square   Search      Triangle   Favourite      Options   Settings')
    im.TextUnformatted('X   Select      Circle   Back      Touchpad   All packs')
  end
  if note~='' then im.TextUnformatted(note) end
  im.End()
end
function M.update(dt)
  clock=clock+dt
  if not attempted and extensions.e2r_world and core_modmanager.isReady() then
    attempted=true
    attach()
  end
  if not w then return end
  if w~=extensions.e2r_world then M.detach();w=nil;attempted=false;return end
  if not unhook and freeroam_freeroamConfigurator then bindFreeroam(freeroam_freeroamConfigurator) end
  if preview and s.state~='off' then finishPreview(nil) end
  if s.state=='off' and not preview then if active then M.stop() end;return end
  if not initial and s.state=='pick' then
    initial=true;catalogue();maps()
    local selected=landing;landing=nil
    if selected and native.at(selected.lat,selected.lon) then
      view(selected);land()
    elseif prefs.auto and prefs.recent[1] and native.at(prefs.recent[1].lat,prefs.recent[1].lon) then
      view(prefs.recent[1]);land()
    end
  end
  if not active then return end
  if oldState~='driving' and s.state=='driving' and pending then
    places.remember(prefs.recent,pending,12);pending=nil;save()
  end
  oldState=s.state
  local show=preview~=nil or s.state=='pick' or (s.state=='driving' and s.pickerOpen)
  local panel=pads[2]
  if show and not panel.pushed then panel.obj:push();panel.pushed=true
  elseif not show and panel.pushed then panel.obj:pop();panel.pushed=false;axes={};hold=nil end
  opened=show
  local pressed=queued;queued=nil
  if pressed then key(pressed)
  elseif hold and clock>=repeatAt then key(hold);repeatAt=clock+0.12 end
  if preview then drawPreview() elseif opened then move(dt) end
end
return M
