-- Simulate Freeroam menu callbacks and controller input without starting a level.
package.path='src/ps5repo/lua/ge/?.lua;'..package.path
local pad=require('earthPad')
local function noop() end
local state={state='off'}
local native={status=function()return {countries={
  {available=true,id='ns',title='Nova Scotia'},
  {available=true,id='cornwall',title='Cornwall'},
  {available=false,id='notinstalled'}}} end,at=function(lat,lon)return lat>40 end}
local world={dbg=function()return{S=state,native=native}end,ps5Quality=noop,mapmotion={stop=noop}}
local calls=0
local config={levelName='e2r_world',vehicle={model='covet'}}
local f={setSpawnPoint=noop,startFreeroam=function(c)calls=calls+1;assert(c.vehicle.model=='covet')end}
freeroam_freeroamConfigurator=f
extensions={e2r_world=world,reload=noop}
core_modmanager={isReady=function()return true end}
FS={getFileRealPath=function()return '/mods/earthng_planet.zip/world.lua' end,directoryCreate=noop,removeFile=noop,
fileExists=function(_,path)return path:find('places.json')~=nil end}
local files={}
function readFile(p)return files[p] or 'return {}' end
function writeFile(p,t)files[p]=t end
function jsonEncode()return '{}' end
function jsonReadFile(p)if p:find('/ns/') then return {{44,-63,12,'Halifax'},{44.68,-63.57,12,'Dartmouth'}} end return {{50,-5,12,'Truro'}} end
function deepcopy(c)return {levelName=c.levelName,vehicle={model=c.vehicle.model}} end
loadstring=loadstring or load
pad.adapt=function(s)return s end
local pushes=0
function ActionMap()return {bind=noop,push=function()pushes=pushes+1 end,pop=function()pushes=pushes-1 end,delete=noop} end
ActionMapCommandContext=function()return {} end
core_input_bindings={devices={gamepad1={}}}
core_onScreenKeyboard={isOnScreenKeyboardAvailable=function()return true end,openOnScreenKeyboard=noop}
ui_imgui=setmetatable({WindowFlags_NoTitleBar=1,WindowFlags_NoResize=2,WindowFlags_NoMove=4,WindowFlags_NoCollapse=8,
GetIO=function()return {DisplaySize={x=1920,y=1080}} end},{__index=function()return noop end})
local function tap(k)pad.input(k,1);pad.update(.02);pad.input(k,0)end
pad.update(.02)
f.setSpawnPoint('gridmap_v2')
assert(not pad.status().preview)
f.setSpawnPoint('e2r_world')
assert(pushes==2 and pad.status().count==2 and pad.status().page=='Packs')
tap('dpov');tap('button1');tap('button0')
assert(pad.status().keyboard)
pad.keyboardClosed(true,'Dartmouth')
assert(pad.status().count==1 and pad.status().point.name=='Dartmouth')
tap('button1');tap('button2');assert(not pad.status().confirm)
tap('button1');tap('button1')
assert(pushes==0 and calls==0 and pad.status().destination.name=='Dartmouth')
f.startFreeroam(config);assert(calls==1)
function world.devLand(lat,lon)assert(lat==44.68 and lon==-63.57);state.state='generating';return true end
state.state='pick';pad.update(.02)
assert(state.state=='generating')
pad.stop();state.state='off';assert(pushes==0)
f.startFreeroam(config);tap('button2')
assert(calls==1 and pushes==0)
f.startFreeroam(config);tap('button1');tap('button1');tap('button1')
assert(calls==2 and pushes==0)
pad.detach()
print('Freeroam picker: pack selection, keyboard, cancel, landing, resume and input release passed')
