-- ATT Export Test (v1, Nov 30 2026)
-- Exports the first 500, 200 and 50 photos of the open catalog (sorted by file name), back to back,
-- with fixed settings (JPEG quality 100, full size, sRGB, no sharpening, no watermark), and times
-- each export with Lightroom's own clock: started right before the export, stopped when it returns.
-- No key presses, no folder watching. Results: ~/Downloads/Adam Talks Tech Tests/Export/att-lr-results.txt
-- (one line per run: "RUN|count|seconds|files", then "DONE|lightroom version"); the shell script
-- Tools/att-lr-exports.zsh turns that into the card that auto-logs.
local LrTasks = import 'LrTasks'
local LrApplication = import 'LrApplication'
local LrExportSession = import 'LrExportSession'
local LrPathUtils = import 'LrPathUtils'
local LrFileUtils = import 'LrFileUtils'
local LrDate = import 'LrDate'
local LrDialogs = import 'LrDialogs'

local function child(a, b) return LrPathUtils.child(a, b) end
local ROOT = child(child(LrPathUtils.getStandardFilePath('home'), 'Downloads'), 'Adam Talks Tech Tests')
local EXPORT = child(ROOT, 'Export')
local RESULTS = child(EXPORT, 'att-lr-results.txt')
local COUNTS_FILE = child(EXPORT, 'att-lr-counts.txt')

local function writeLine(line)
  local f = io.open(RESULTS, 'a'); if f then f:write(line .. '\n'); f:close() end
end

local function readCounts()
  local counts = {}
  local f = io.open(COUNTS_FILE, 'r')
  if f then
    local s = f:read('*a') or ''; f:close()
    for n in s:gmatch('%d+') do counts[#counts + 1] = tonumber(n) end
  end
  if #counts == 0 then counts = { 500, 200, 50 } end
  return counts
end

local function countJpgs(dir)
  local n = 0
  for f in LrFileUtils.files(dir) do
    local ext = string.lower(LrPathUtils.extension(f) or '')
    if ext == 'jpg' or ext == 'jpeg' then n = n + 1 end
  end
  return n
end

LrTasks.startAsyncTask(function()
  LrFileUtils.createAllDirectories(EXPORT)
  local f = io.open(RESULTS, 'w'); if f then f:write('START|' .. LrDate.timeToUserFormat(LrDate.currentTime(), '%Y-%m-%d %H:%M:%S') .. '\n'); f:close() end

  local catalog = LrApplication.activeCatalog()
  -- Nov 30: make sure every real photo in Lightroom Test/RAWs is in the catalog (the 3 files that used to be
  -- empty are now real copies, filled by Tools/att-lr-fill.zsh). Adds only what's missing, no copying of files.
  local RAWS = child(child(ROOT, 'Lightroom Test'), 'RAWs')
  local added = 0
  if LrFileUtils.exists(RAWS) then
    local toAdd = {}
    for f in LrFileUtils.files(RAWS) do
      local ext = string.lower(LrPathUtils.extension(f) or '')
      local size = (LrFileUtils.fileAttributes(f) or {}).fileSize or 0
      if (ext == 'arw' or ext == 'rw2') and size > 0 and not catalog:findPhotoByPath(f) then toAdd[#toAdd + 1] = f end
    end
    if #toAdd > 0 then
      catalog:withWriteAccessDo('ATT Export Test: add missing test photos', function()
        for _, f in ipairs(toAdd) do if catalog:addPhoto(f) then added = added + 1 end end
      end)
    end
  end
  writeLine('ADDED|' .. added)
  local photos = catalog:getAllPhotos()
  local named = {}
  for _, p in ipairs(photos) do
    named[#named + 1] = { photo = p, name = p:getFormattedMetadata('fileName') or '' }
  end
  table.sort(named, function(a, b) return a.name < b.name end)
  writeLine('PHOTOS|' .. #named)

  for _, n in ipairs(readCounts()) do
    -- Nov 30: the "500" set has always been 497 photos (3 of the 500 RAW files are empty, 0 bytes, and never import).
    -- So the 500 run exports every photo in the catalog when it's within 5 of 500; 200 and 50 stay exact.
    local use = n
    if #named < n and n >= 500 and #named >= n - 5 then use = #named end
    if #named < use then
      writeLine('ERROR|' .. n .. '|only ' .. #named .. ' photos in this catalog')
    else
      local dest = child(EXPORT, 'LR-' .. n)
      LrFileUtils.createAllDirectories(dest)
      for old in LrFileUtils.files(dest) do LrFileUtils.delete(old) end   -- test JPGs from an earlier run
      local subset = {}
      for i = 1, use do subset[i] = named[i].photo end
      local session = LrExportSession {
        photosToExport = subset,
        exportSettings = {
          LR_export_destinationType = 'specificFolder',
          LR_export_destinationPathPrefix = dest,
          LR_export_useSubfolder = false,
          LR_collisionHandling = 'overwrite',
          LR_renamingTokensOn = false,
          LR_format = 'JPEG',
          LR_jpeg_quality = 1,
          LR_export_colorSpace = 'sRGB',
          LR_size_doConstrain = false,
          LR_outputSharpeningOn = false,
          LR_useWatermark = false,
          LR_reimportExportedPhoto = false,
          LR_includeVideoFiles = false,
        },
      }
      local t0 = LrDate.currentTime()
      session:doExportOnCurrentTask()
      local t1 = LrDate.currentTime()
      writeLine(string.format('RUN|%d|%.2f|%d', n, t1 - t0, countJpgs(dest)))
    end
  end
  writeLine('DONE|' .. (LrApplication.versionString() or '?'))
  LrDialogs.showBezel('ATT Export Test done')
end)
