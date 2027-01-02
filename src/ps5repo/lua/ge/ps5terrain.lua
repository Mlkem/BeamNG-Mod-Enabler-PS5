-- Convert legacy map terrain at load time, without editing the downloaded map.
local M = {}
local setName = 'ps5LegacyTerrainMaterialTextureSet'
local tmp = '/temp/ps5repo-legacy-terrain'
local archive, staging = tmp .. '.zip', tmp .. '.tmp'
local owned = false

-- Use palettes with matching texture resolutions. Preserve physics even
-- when a custom surface has no exact visual equivalent.
local function layer(name, model)
  local ground = model or name
  local key = ground:lower()
  local level, texture = 'italy', 'dirt_loose'
  if key:find('snow') then level, texture = 'snowy_mountain', 'snow'
  elseif key:find('ice') then level, texture = 'snowy_mountain', 'ice'
  elseif key:find('mud') then level, texture = 'snowy_mountain', 'mud'
  elseif key:find('grass') then texture = 'Grass'
  elseif key:find('sand') then texture = 'BeachSand'
  elseif key:find('forest') then texture = 'forest_floor'
  elseif key:find('rock') then texture = 'Rock'
  elseif key:find('asphalt') then texture = 'asphalt'
  elseif key:find('gravel') then level, texture = 'snowy_mountain', 'gravel_wet'
  end
  return {level, texture, ground}
end

local function materials(layers)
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
    out['ps5_' .. name] = copy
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

local function buildLayer(changes)
  local zip = ZipArchive()
  owned = true
  zip:openArchiveName(archive, 'w')
  local function add(path, text)
    writeFile(staging, text)
    assert(readFile(staging) == text and zip:addFile(staging, path:sub(2)), path)
  end
  local ok, err = pcall(function()
    for path, text in pairs(changes) do add(path, text) end
  end)
  zip:close()
  FS:removeFile(staging)
  assert(ok, err)
  assert(FS:mountList({{srcPath = archive}}), 'mount failed')

  for path, text in pairs(changes) do assert(readFile(path) == text, 'layer not visible') end
end

local function prepare(root, aggressive)
  local changes, layers, referenced = {}, {}, {}
  local function files(dir, pattern)
    local matches = {}
    for _, path in ipairs(FS:findFiles(dir, pattern, -1, true, false) or {}) do
      if path:sub(1,#dir) == dir and not path:find('..',1,true) and not path:find('\\',1,true)
          and core_modmanager.getModForFilename(path) then
        matches[#matches+1] = path
      end
    end
    return matches
  end
  for _, path in ipairs(files(root..'main/', 'items.level.json')) do
    local src = readFile(path)
    if src and src:find('TerrainBlock',1,true) then
      local patched = src:gsub('[^\r\n]+', function(line)
        if not line:find('"class"%s*:%s*"TerrainBlock"') then return line end
        if line:find('"materialTextureSet"%s*:%s*"[^"]+"') then return line end
        line = line:gsub('"materialTextureSet"%s*:%s*""%s*,', '')
        if line:find('"materialTextureSet"') then return line end
        local terrain = line:match('"terrainFile"%s*:%s*"([^"]+%.ter)"')
        if terrain then referenced[terrain:lower()] = true end
        return (line:gsub('("class"%s*:%s*"TerrainBlock")','%1,"materialTextureSet":"'..setName..'"',1))
      end)
      if src ~= patched then changes[path] = patched end
    end
  end
  if not next(changes) then return end
  -- Remove only terrain definitions from the temporary view of each file.
  for _, path in ipairs(files(root, '*materials.cs')) do
    local src = readFile(path) or ''
    local patched = src:gsub('(%w+)%s+TerrainMaterial%s*%b()%s*(%b{})%s*;', function(kind, block)
      if kind ~= 'new' and kind ~= 'singleton' then return end
      local name = block:match('internalName%s*=%s*"([^"]+)"')
      if not name then return end
      layers[name] = layer(name, block:match('groundmodelName%s*=%s*"([^"]+)"'))
      return '// Converted terrain material'
    end)
    if patched ~= src then changes[path] = patched end
  end
  for _, path in ipairs(files(root, '*materials.json')) do
    local src = readFile(path) or ''
    if src:find('TerrainMaterial',1,true) then
      local data = assert(jsonReadFile(path))
      local changed = false
      for id, mat in pairs(data) do
        if type(mat)=='table' and mat.class=='TerrainMaterialTextureSet' then return end
        if type(mat)=='table' and mat.class=='TerrainMaterial' and mat.internalName then
          if not aggressive and (mat.baseColorBaseTex or mat.baseColorDetailTex) then return end
          layers[mat.internalName] = layer(mat.internalName, mat.groundmodelName)
          data[id], changed = nil, true
        end
      end
      if changed then changes[path] = next(data) and jsonEncode(data) or '{}' end
    end
  end
  -- A .ter can reference layers the author never shipped. Keep their
  -- internal names so the terrain indices still resolve, using stock art.
  for _, path in ipairs(files(root, '*.terrain.json')) do
    local data = jsonReadFile(path)
    if type(data)=='table' and type(data.datafile)=='string'
        and referenced[data.datafile:lower()] and type(data.materials)=='table' then
      for _, name in ipairs(data.materials) do
        if type(name)=='string' and name~='' and not layers[name] then
          local ground = name:lower()=='warning_material' and 'DIRT' or name
          layers[name] = layer(name, ground)
          log('I','ps5terrain','Using stock terrain for missing layer '..name)
        end
      end
    end
  end
  if not next(layers) then return end
  local target = root .. 'ps5repo.materials.json'
  if FS:fileExists(target) then return end
  changes[target] = assert(materials(layers), 'missing stock terrain palette')
  buildLayer(changes)
  log('I','ps5terrain','Applied legacy terrain compatibility layer for '..root)
end

function M.onClientPreStartMission(levelPath, aggressive)
  cleanup()
  local root = (levelPath or ''):match('^(/levels/[^/\\]+/)main%.level%.json$')
  if not root or root:find('..',1,true) or FS:isMounted(archive) then return end
  local ok, err = pcall(prepare, root, aggressive)
  if not ok then cleanup(); log('E','ps5terrain',tostring(err)) end
end

M.onClientPostStartMission = cleanup
M.onExtensionUnloaded = cleanup
return M
