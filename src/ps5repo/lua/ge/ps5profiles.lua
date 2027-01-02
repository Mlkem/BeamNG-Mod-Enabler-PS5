-- Digits in the installer preference file are indexes, never executable values.
local M = {}
M.defaults = '0000000000000000'
M.limits = '6523333344222111'
M.names = {'Original','Performance','Balanced','Pro Enhanced','Pro Performance','Ultra','Unlocked'}
function M.valid(s)
  if type(s) ~= 'string' or #s ~= #M.defaults or s:find('%D') then return false end
  for i=1,#s do if s:byte(i)>M.limits:byte(i) then return false end end
  return true
end
function M.plan(s, pro)
  assert(M.valid(s),'Invalid options')
  local function index(i) return tonumber(s:sub(i,i)) end
  local p=index(1)
  if (p==3 or p==4 or p==5) and not pro then return nil,'PS5 Pro preset' end
  local v={}
  if p==1 or p==4 then
    v.GraphicGrassDensity=0.2
    v.GraphicShadowsQuality='Low'
    v.GraphicDynReflectionQuality='Disabled'
    v.GraphicUpscalingQuality=p==4 and 0.5 or 0.6
    v.GraphicAnisotropic=8
    v.fpsLimitEnabled=true
    v.fpsLimit=60
    if p==4 then v.GraphicAntialiasType='pssr' end
  elseif p==2 or p==3 or p==5 then
    v.GraphicAnisotropic=16
    v.GraphicDynMirrorsQuality='Low'
    v.GraphicTextureQuality='Normal'
    if p~=2 then
      v.GraphicAntialiasType='pssr'
      v.GraphicMeshQuality='High'
      v.GraphicShadowsQuality='High'
      v.GraphicDynReflectionQuality=p==5 and 'Normal' or 'Low'
      v.GraphicUpscalingQuality=p==5 and 0.75 or 0.67
      if p==5 then v.GraphicDisplayResolutions='3840 2160' end
    end
  elseif p==6 then
    v.vsync=false
    v.fpsLimitEnabled=false
  end
  local cap=({30,40,60,120,0})[index(2)]
  if cap then
    v.fpsLimitEnabled=cap>0
    if cap>0 then v.fpsLimit=cap end
  end
  if index(3)>0 then v.vsync=index(3)==1 end
  local function option(n,key,choices)
    if index(n)>0 then v[key]=choices[index(n)] end
  end
  option(4,'GraphicDisplayResolutions',{'1920 1080','2240 1260','2880 1620'})
  option(5,'GraphicUpscalingQuality',{0.5,0.67,0.75})
  option(6,'GraphicTextureQuality',{'Lowest','Low','Normal'})
  option(7,'GraphicShadowsQuality',{'Low','Normal','High'})
  option(8,'GraphicDynReflectionQuality',{'Disabled','Low','Normal'})
  option(9,'trafficAmount',{0,2,4,6})
  option(10,'GraphicAnisotropic',{2,4,8,16})
  option(11,'GraphicAntialiasType',{'fsrCustom','pssr'})
  if not pro and v.GraphicAntialiasType=='pssr' then return nil,'PSSR requires PS5 Pro' end
  return v
end
function M.snapshot(plan)
  local data={}
  for key in pairs(plan) do
    local value=settings.getValue(key)
    if value==nil then return nil,'Unavailable: '..key end
    data[key]=value
  end
  return data
end
function M.apply(data)
  settings.setState(data)
  if data.GraphicDisplayResolutions then core_settings_graphic.applyGraphicsState() end
end
return M
