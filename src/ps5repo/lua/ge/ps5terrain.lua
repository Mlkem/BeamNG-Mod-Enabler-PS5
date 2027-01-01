-- Car Jump Arena 72405 uses legacy TerrainMaterial objects. On PS5 0.41
-- deserializing its TerrainBlock exits the game before a car can spawn.
-- Build a short-lived layer from the mounted map and shipped PBR materials.
local M = {}
local root = '/levels/car_jump_arena/'
local scene = root .. 'main/MissionGroup/Groundmodel/items.level.json'
local legacy = root .. 'art/terrain/materials.cs'
local modern = root .. 'art/terrain/main.materials.json'
local setName = 'cjaTerrainMaterialTextureSet'
local tmp = '/temp/ps5repo-cja-72405'
local archive = tmp .. '.zip'
local staging = tmp .. '.tmp'
local owned = false

-- Preserve the layer names used by the .ter file and the map's physics.
-- Both source palettes use the same base, detail and macro resolutions.
local layers = {
  Grass                 = {'italy', 'Grass', 'GRASS'},
  BeachSand             = {'italy', 'BeachSand', 'BEACHSAND'},
  Rock                  = {'italy', 'Rock', 'ROCK'},
  Mud                   = {'snowy_mountain', 'mud', 'MUD'},
  ['CJA Mountain']      = {'italy', 'Rock', 'ROCK'},
  ['Forest Floor']      = {'italy', 'forest_floor', 'FOREST_FLOOR'},
  ['CJA Mountain Snow'] = {'snowy_mountain', 'snow', 'SNOW'},
}

local function materials()
  local out, palettes = {}, {}
  for name, spec in pairs(layers) do
    local level, source, ground = spec[1], spec[2], spec[3]
    if not palettes[level] then
      local palette = {}
      local data = jsonReadFile('/levels/' .. level .. '/art/terrains/main.materials.json')
      for _, mat in pairs(data or {}) do
        if mat.class == 'TerrainMaterial' and mat.internalName then
          palette[mat.internalName] = mat
        elseif mat.class == 'TerrainMaterialTextureSet' and not out[setName] then
          out[setName] = {name = setName, class = mat.class, baseTexSize = mat.baseTexSize,
                          detailTexSize = mat.detailTexSize, macroTexSize = mat.macroTexSize}
        end
      end
      palettes[level] = palette
    end
    local original = palettes[level][source]
    if not original or not original.baseColorBaseTex then return end
    local copy = {}
    for key, value in pairs(original) do copy[key] = value end
    copy.name, copy.persistentId = nil, nil
    copy.internalName, copy.groundmodelName = name, ground
    out['cja_' .. name] = copy
  end
  if out[setName] then return jsonEncode(out) end
end

local function cleanup()
  if owned and FS:isMounted(archive) then FS:unmount(archive) end
  if owned and not FS:isMounted(archive) then
    owned = false
    FS:removeFile(archive)
  end
end

local function buildLayer(objects, definitions)
  local zip = ZipArchive()
  owned = true
  zip:openArchiveName(archive, 'w')
  local function add(path, text)
    writeFile(staging, text)
    assert(readFile(staging) == text and zip:addFile(staging, path:sub(2)), path)
  end
  local ok, err = pcall(function()
    add(scene, objects)
    add(legacy, '// Materials supplied by main.materials.json')
    add(modern, definitions)
  end)
  zip:close()
  FS:removeFile(staging)
  assert(ok, err)
  assert(FS:mountList({{srcPath = archive}}), 'mount failed')

  assert(readFile(scene) == objects and readFile(modern) == definitions, 'layer not visible')
end

function M.onClientPreStartMission(levelPath)
  cleanup()
  if levelPath ~= root .. 'main.level.json' or FS:isMounted(archive) then return end
  local _, mod = core_modmanager.getModForFilename(scene)
  local meta = mod and mod.modData
  if not meta or meta.tagid ~= 'MY1BGZKRU' or tonumber(meta.resource_version_id) ~= 72405 then return end
  if FS:fileExists(modern) or not FS:fileExists(legacy) then return end
  local original = readFile(scene)
  if not original or original:find('"materialTextureSet"', 1, true) then return end
  -- Change just this field. Leave the other scene objects and terrain data intact.
  local objects, count = original:gsub('"class":"TerrainBlock"',
    '"class":"TerrainBlock","materialTextureSet":"' .. setName .. '"')
  if count ~= 1 then return end
  local ok, err = pcall(function()
    local definitions = assert(materials(), 'missing stock terrain palette')
    buildLayer(objects, definitions)
  end)
  if not ok then
    cleanup()
    log('E', 'ps5terrain', tostring(err))
    return
  end
  log('I', 'ps5terrain', 'Applied Car Jump Arena terrain compatibility layer')
end

M.onClientPostStartMission = cleanup
M.onExtensionUnloaded = cleanup
return M
