local P=dofile('src/ps5repo/lua/ge/ps5profiles.lua')
assert(P.valid(P.defaults) and not next(P.plan(P.defaults,false)))
assert(not P.valid('123') and not P.valid(string.rep('9',16)))
for i=1,16 do
  local digits=P.defaults:sub(1,i-1)..P.limits:sub(i,i)..P.defaults:sub(i+1)
  assert(P.valid(digits) and P.plan(digits,true))
  assert(not P.valid(digits:sub(1,i-1)..'9'..digits:sub(i+1)))
end
for i=0,6 do
  local digits=i..P.defaults:sub(2)
  assert(P.plan(digits,true))
  if i>=3 and i<=5 then assert(not P.plan(digits,false)) end
end
local v=P.plan('6320000000000000',true)
assert(v.fpsLimitEnabled and v.fpsLimit==60 and v.vsync==false)
local m=P.plan('4000000000000000',true)
assert(m.GraphicUpscalingQuality==0.5 and m.GraphicAntialiasType=='pssr')
local original={vsync=true,fpsLimitEnabled=true,GraphicGrassDensity=0.5,GraphicShadowsQuality='Normal',
  GraphicDynReflectionQuality='Disabled',GraphicUpscalingQuality=0.67,GraphicAnisotropic=8,
  GraphicAntialiasType='pssr',fpsLimit=60}
settings={getValue=function(k)return original[k] end}
assert(P.snapshot(m).GraphicGrassDensity==0.5)
assert(not P.snapshot({UnknownSetting=1}))
print('Profile validation and precedence passed')
