-- From the project root: lua dev/tests/terrain.lua
local root = '/levels/car_jump_arena/'
local mission = root .. 'main.level.json'
local scene = root .. 'main/MissionGroup/Groundmodel/items.level.json'
local materials = root .. 'art/terrain/main.materials.json'
local other = '{"class":"SFXEmitter","name":"KeepMe"}\n'
local terrain = '{"name":"Terrain","class":"TerrainBlock","__parent":"Groundmodel","position":[-800,-1300,0],"baseTexSize":2048,"lightMapSize":2048,"screenError":8,"terrainFile":"/levels/car_jump_arena/car_jump_arena.ter"}'
local original = other .. terrain .. '\n'
local mod = {modData={tagid='MY1BGZKRU', resource_version_id=72405}}
core_modmanager = {
  getModForFilename = function(path) if path == scene then return 'car_jump_arena', mod end end,
}

-- Resolve temporary archive entries before the installed map, like the game's VFS.
local legacy = root .. 'art/terrain/materials.cs'
local source = {[scene]=original, [legacy]='legacy terrain'}
local files, mounted, failMount = {}, nil, false
function readFile(path)
  return (mounted and files[mounted][path]) or files[path] or source[path]
end
function writeFile(path, data) files[path] = data; return true end
FS = {}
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
      assert(dest:match('^levels/car_jump_arena/'))
      entries['/' .. dest] = assert(files[src])
      return true
    end,
    close = function() end,
  }
end

local encoded, missing = {}, false
function jsonReadFile(path)
  local level = path:match('^/levels/([^/]+)/art/terrains/main%.materials%.json$')
  if not level or missing then return nil end
  local result = {set={class='TerrainMaterialTextureSet', baseTexSize={4096,4096},
                       detailTexSize={1024,1024}, macroTexSize={1024,1024}}}
  for _, name in ipairs({'Grass','BeachSand','Rock','forest_floor','mud','snow'}) do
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
  assert(readFile(scene) == original, label .. ' changed the original scene')
  assert(readFile(legacy) == 'legacy terrain', label .. ' changed the legacy materials')
end
compat.onClientPreStartMission('/levels/italy/main.level.json')
clean('Unrelated map')
mod.modData.resource_version_id = 72406
compat.onClientPreStartMission(mission)
clean('Other version')
mod.modData.resource_version_id = 72405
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
assert(readFile(legacy) ~= 'legacy terrain', 'Conflicting legacy materials remain active')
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
print('Terrain compatibility and cleanup passed')
