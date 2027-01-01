-- From the project root: lua dev/tests/repository.lua
local function mod(id, title, category, downloads, rating)
  return { i = id, t = title, c = category, d = downloads, g = rating,
           ver = '1', f = id .. '.zip' }
end

local mods = {
  mod('C', 'Beta',  4, 100, 5),
  mod('B', 'alpha', 6, 100, 5),
  mod('A', 'alpha', 4, 100, 5),
  mod('D', 'Zulu',  3, 110, 5),
  mod('E', 'Pack', 14, 900, 3),
}
mods[1].l, mods[1].s = 10, '1.5 MB'
mods[2].l, mods[2].s = 20, '50 KB'
mods[3].l, mods[3].s = 30, '1 GB'
-- Put the least downloaded mod on the first unsorted page.
for i = 1, 8 do
  mods[#mods + 1] = mod(tostring(i), 'Map ' .. i, 9, i, 0)
end

-- Mock just the engine calls used to read the bundled index and return a page.
function log() end
FS = { fileExists = function() return false end }
function ZipArchive()
  return {
    openArchiveName = function() return true end,
    getFileList = function() return { 'ps5repo/index.json' } end,
    readFileEntryByIdx = function() return 'fixture' end,
    close = function() end,
  }
end
function jsonDecode(text)
  assert(text == 'fixture')
  return { mods = mods }
end
local installed = { A = 'alpha', D = 'zulu', E = 'pack' }
core_modmanager = {
  getModNameFromID = function(id) return installed[id] end,
  modIsUnpacked = function() return false end,
}
local event, result
guihooks = { trigger = function(name, payload) event, result = name, payload end }

local repo = dofile('src/ps5repo/lua/ge/extensions/ps5repo.lua')
local function check(request, key, order, page, categories, count, expected)
  event, result = nil, nil
  request('', key, order, page, categories)
  local hook = request == repo.requestMyMods and 'MyModsReceived' or 'ModListReceived'
  local label = hook .. ' ' .. key .. ' ' .. order .. ' page ' .. page
  assert(event == hook, label .. ' got event ' .. tostring(event))
  assert(result.count == count, label .. ' expected count ' .. count .. ', got ' .. tostring(result.count))
  local ids = {}
  for i, entry in ipairs(result.data) do ids[i] = entry.tagid end
  local actual = table.concat(ids, ' ')
  assert(actual == expected, label .. ' expected [' .. expected .. '], got [' .. actual .. ']')
end

-- Stock shortcuts send "1". Equal ratings prefer downloads, then title and tag ID.
check(repo.requestMods, 'downloads', '1', 1, {}, 13, 'E D A B C 8 7 6 5 4 3 2')
check(repo.requestMods, 'downloads', '1', 2, {}, 13, '1')
check(repo.requestMods, 'rating', '1', 1, {}, 13, 'D A B C E 8 7 6 5 4 3 2')
check(repo.requestMods, 'rating', '1', 2, {}, 13, '1')
check(repo.requestMods, 'downloads', 'asc', 1, {9}, 8, '1 2 3 4 5 6 7 8')
check(repo.requestMods, 'downloads', 'desc', 1, {4, 6}, 3, 'A B C')
check(repo.requestMods, 'update', '1', 1, {4, 6}, 3, 'A B C')
check(repo.requestMods, 'update', 'asc', 1, {4, 6}, 3, 'C B A')
check(repo.requestMods, 'size', 'desc', 1, {4, 6}, 3, 'A C B')
check(repo.requestMods, 'size', 'asc', 1, {4, 6}, 3, 'B C A')
check(repo.requestMods, 'title', 'desc', 1, {4, 6}, 3, 'C A B')
check(repo.requestMods, 'rating', '1', 1, {14}, 1, 'E')
check(repo.requestMyMods, 'rating', '1', 1, {}, 3, 'D A E')
check(repo.requestMyMods, 'downloads', '1', 1, {4, 14}, 2, 'E A')
check(repo.requestMyMods, 'rating', 'asc', 1, {3, 14}, 2, 'E D')
check(repo.requestMyMods, 'downloads', '1', 1, {6}, 0, '')
print('Repository sorting, filtering and pagination passed')
