-- From the project root: lua dev/tests/terrain.lua
local root = '/levels/car_jump_arena/'
local mission = root .. 'main.level.json'
local scene = root .. 'main/MissionGroup/Groundmodel/items.level.json'
local materials = root .. 'ps5repo.materials.json'
local other = '{"class":"SFXEmitter","name":"KeepMe"}\n'
local terrain = '{"name":"Terrain","class":"TerrainBlock","__parent":"Groundmodel","position":[-800,-1300,0],"baseTexSize":2048,"lightMapSize":2048,"screenError":8,"terrainFile":"/levels/car_jump_arena/car_jump_arena.ter"}'
local original = other .. terrain .. '\n'
local legacy
local mod = {modData={tagid='MY1BGZKRU', resource_version_id=72405}}
core_modmanager = {
  getModForFilename = function(path) if path == scene or path == legacy or path == root..'art/main.materials.json' or path == root..'art/terrain.terrain.json' then return 'car_jump_arena', mod end end,
}

-- Resolve temporary archive entries before the installed map, like the game's VFS.
legacy = root .. 'art/terrain/materials.cs'
local legacyData = 'keepOtherMaterial();\n'
for name,ground in pairs({Grass='GRASS',BeachSand='BEACHSAND',Mud='MUD',Rock='ROCK',['CJA Mountain']='ROCK',['Forest Floor']='FOREST_FLOOR',['CJA Mountain Snow']='SNOW'}) do
  legacyData=legacyData..'new TerrainMaterial() { internalName = "'..name..'"; groundmodelName = "'..ground..'"; };\n'
end
local source = {[scene]=original, [legacy]=legacyData}
local files, mounted, failMount = {}, nil, false
function readFile(path)
  return (mounted and files[mounted][path]) or files[path] or source[path]
end
function writeFile(path, data) files[path] = data; return true end
FS = {}
function FS:findFiles(dir, pattern)
  local results = {}
  for path in pairs(source) do
    if path:sub(1,#dir)==dir and path:match(pattern:gsub('^%*','')..'$') then results[#results+1]=path end
  end
  return results
end
function FS:fileExists(path) return readFile(path) ~= nil end
function FS:removeFile(path) files[path] = nil end
function FS:isMounted(path) return mounted == path end
function FS:mountList(list)
  if failMount then failMount = false; return false end
  mounted = list[1].srcPath
  return true
end
function FS:unmount(path) if mounted == path then mounted = nil end end
function ZipArchive()
  local entries = {}
  return {
    openArchiveName = function(_, path, mode)
      assert(mode == 'w' and path:match('^/temp/'))
      files[path] = entries
      return true
    end,
    addFile = function(_, src, dest)
      assert(dest:sub(1,#root-1)==root:sub(2))
      entries['/' .. dest] = assert(files[src])
      return true
    end,
    close = function() end,
  }
end

local encoded, missing = {}, false
function jsonReadFile(path)
  if path == root..'art/terrain.terrain.json' then
    return {datafile=root..'art/terrain.ter',materials={'warning_material','Grass'}}
  end
  if path == root..'art/main.materials.json' then
    return {soil={class='TerrainMaterial', internalName='Custom dirt', groundmodelName='GRASS'},
            tree={class='Material', name='KeepTree'}}
  end
  local level = path:match('^/levels/([^/]+)/art/terrains/main%.materials%.json$')
  if not level or missing then return nil end
  local result = {set={class='TerrainMaterialTextureSet', baseTexSize={4096,4096},
                       detailTexSize={1024,1024}, macroTexSize={1024,1024}}}
  for _, name in ipairs({'Grass','BeachSand','Rock','forest_floor','mud','snow','dirt_loose'}) do
    result[name] = {class='TerrainMaterial', internalName=name, persistentId='stock-' .. name,
                    baseColorBaseTex='/' .. level .. '/' .. name .. '.png'}
  end
  return result
end
function jsonEncode(data)
  local token = tostring(data)
  encoded[token] = data
  return token
end
function log() end

local compat = dofile('src/ps5repo/lua/ge/ps5terrain.lua')
local function clean(label)
  assert(not mounted and not next(files), label .. ' left a temporary mount or file')
  assert(readFile(scene) == source[scene], label .. ' changed the original scene')
  assert(readFile(legacy) == legacyData, label .. ' changed the legacy materials')
end
compat.onClientPreStartMission('/levels/italy/main.level.json')
clean('Unrelated map')
source[scene]=other
compat.onClientPreStartMission(mission)
clean('No terrain')
source[scene]=original
source[materials] = 'modern'
compat.onClientPreStartMission(mission)
clean('Modern terrain')
source[materials] = nil
missing = true
compat.onClientPreStartMission(mission)
clean('Unavailable stock textures')
missing = false
failMount = true
compat.onClientPreStartMission(mission)
assert(not failMount, 'Failed mount test never reached the mount step')
clean('Failed mount')

compat.onClientPreStartMission(mission)
assert(mounted, 'Legacy map did not receive a temporary terrain overlay')
local patched = readFile(scene)
assert(patched:gsub(',"materialTextureSet":"[^"]+"', '') == original, 'Other scene data changed')
assert(readFile(legacy) ~= legacyData, 'Conflicting legacy materials remain active')
local setName = assert(patched:match('"materialTextureSet"%s*:%s*"([^"]+)"'))
local entries = assert(encoded[readFile(materials)])
assert(entries[setName].class == 'TerrainMaterialTextureSet')
local layers = {}
for _, m in pairs(entries) do
  if m.class == 'TerrainMaterial' then
    assert(m.baseColorBaseTex and not m.persistentId, 'Expected a distinct copy of a stock texture')
    layers[m.internalName] = m.groundmodelName
  end
end
assert(layers.Grass == 'GRASS' and layers.BeachSand == 'BEACHSAND' and layers.Mud == 'MUD')
assert(layers.Rock == 'ROCK' and layers['CJA Mountain'] == 'ROCK')
assert(layers['Forest Floor'] == 'FOREST_FLOOR' and layers['CJA Mountain Snow'] == 'SNOW')
compat.onClientPostStartMission()
clean('Successful load')
compat.onClientPreStartMission(mission)
assert(mounted, 'Map could not load a second time')
compat.onExtensionUnloaded()
clean('Extension unload')
root='/levels/another_map/'
scene=root..'main/Custom/items.level.json'
legacy=root..'art/terrains/materials.cs'
source[scene]='{"class" : "TerrainBlock"}'
source[legacy]=legacyData
mod.modData={tagid='OTHER',resource_version_id=1}
compat.onClientPreStartMission(root..'main.level.json')
assert(mounted and readFile(scene):find('materialTextureSet') and readFile(legacy):find('keepOtherMaterial'))
compat.onClientPostStartMission()
clean('Second map')
source[legacy]=nil
local jsonPath=root..'art/main.materials.json'
source[jsonPath]='{"soil":{"class":"TerrainMaterial"}}'
compat.onClientPreStartMission(root..'main.level.json')
assert(mounted and encoded[readFile(jsonPath)].tree.name=='KeepTree')
assert(encoded[readFile(root..'ps5repo.materials.json')]['ps5_Custom dirt'].groundmodelName=='GRASS')
compat.onClientPostStartMission()
assert(not mounted and not next(files))
source[scene]='{"class":"TerrainBlock","materialTextureSet":"MapProvided"}'
compat.onClientPreStartMission(root..'main.level.json')
assert(not mounted and not next(files))
source[jsonPath] = nil
source[root..'art/terrain.terrain.json'] = 'descriptor'
source[scene]='{"class":"TerrainBlock","terrainFile":"'..root..'art/unrelated.ter"}'
compat.onClientPreStartMission(root..'main.level.json')
assert(not mounted and not next(files), 'Ignored unrelated descriptor')
source[scene]='{"class":"TerrainBlock","terrainFile":"'..root..'art/terrain.ter"}'
compat.onClientPreStartMission(root..'main.level.json')
local fallback = assert(encoded[readFile(root..'ps5repo.materials.json')])
assert(fallback.ps5_warning_material.internalName=='warning_material')
assert(fallback.ps5_warning_material.groundmodelName=='DIRT')
assert(fallback.ps5_Grass.baseColorBaseTex=='/italy/Grass.png')
compat.onClientPostStartMission()
assert(not mounted and not next(files))
print('Terrain compatibility, missing layers and cleanup passed')
