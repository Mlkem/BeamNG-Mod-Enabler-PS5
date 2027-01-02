package.path='src/ps5repo/lua/ge/?.lua;'..package.path
local p=require('earthPlaces')
local rows={{44,-63,15,'Downtown Halifax'},{45,-62,12,'Halifax'},{46,-61,10,'Dartmouth',0,0,0,0,'Dart'}}
local r=p.search(rows,' HALIFAX ')
assert(#r==2 and r[1].name=='Halifax')
assert(p.search(rows,'dart')[1].lat==46)
assert(#p.search(rows,'[')==0)
assert(p.coords('44.65, -63.57').lon==-63.57 and not p.coords('91 0'))
local stars={}
assert(p.remember(stars,r[1],1,true))
assert(not p.remember(stars,r[1],1,true) and #stars==0)
p.remember(stars,r[1],1)
p.remember(stars,r[2],1)
assert(#stars==1 and stars[1].name=='Downtown Halifax')
local a=require('earthPad')
local cutout={alphaTest=true,alphaRef=128,Stages={{opacityMap='mask.dds',baseColorMap='paint.dds'}}}
assert(a.material('stock',cutout).alphaTest)
assert(a.material('e2rf_mark',cutout).translucent and not cutout.alphaTest)
assert(cutout.Stages[1].opacityMap=='mask.dds' and cutout.Stages[1].baseColorMap=='paint.dds')
assert(a.material('e2rf_mark',cutout).translucentBlendOp=='Lerp')
assert(not pcall(a.adapt,'unknown version'))
if arg[1] then
  local src=a.adapt(dofile(arg[1]))
  assert((loadstring or load)(src))
  assert(src:find('im.SetWindowFontScale(scale)',1,true))
  assert(src:find('packs.extra.e2rf_synth_sun=nil',1,true))
  assert(not src:find('showSun(env.sun',1,true))
end
print('EarthNG checks passed')
