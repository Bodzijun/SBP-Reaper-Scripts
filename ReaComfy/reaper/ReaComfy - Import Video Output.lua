-- @description ReaComfy - Import latest Video Output node result
-- @version 0.1.1
-- @noindex

local source_path = debug.getinfo(1, "S").source:sub(2):gsub("^@", "")
local root = source_path:match("^(.*)[\\/]reaper[\\/][^\\/]+$")
local function log(message) reaper.ShowConsoleMsg("ReaComfy: " .. tostring(message) .. "\n") end
if not root then log("Could not locate the ReaComfy folder."); return end
local cache = dofile(root .. "/reaper/ReaComfy Cache.lua")
-- Importing here means this is the project being worked on: ComfyUI's next
-- results go to its cache. The newest result is taken from every cache (this
-- project, the folder ComfyUI wrote to, the home cache), and a file made in
-- another cache is copied into this project's cache before it is placed.
cache.point_here()
local function newest_manifest(name) return cache.newest(name, root) end
local function describe(path, made)
  return tostring(path) .. " (made " .. cache.when(made) .. ")"
end
local content, manifest_path, made = newest_manifest("reacomfy_video.json")
if not content then log("Video output manifest was not found."); return end
log("Importing " .. describe(manifest_path, made))
local path = content:match('"video_path"%s*:%s*"(.-)"')
local label = content:match('"label"%s*:%s*"(.-)"') or "ComfyUI Video"
if not path then log("Video output manifest has no video_path."); return end
path = path:gsub("\\\\", "\\"):gsub('\\"', '"')
if not reaper.file_exists(path) then log("Video output file was not found: " .. path); return end
local track
for i = 0, reaper.CountTracks(0) - 1 do
  local candidate = reaper.GetTrack(0, i)
  local _, name = reaper.GetSetMediaTrackInfo_String(candidate, "P_NAME", "", false)
  if name == label then track = candidate; break end
end
if not track then
  reaper.InsertTrackAtIndex(reaper.CountTracks(0), false)
  track = reaper.GetTrack(0, reaper.CountTracks(0) - 1)
  reaper.GetSetMediaTrackInfo_String(track, "P_NAME", label, true)
end
reaper.Undo_BeginBlock()
reaper.SetOnlyTrackSelected(track)
reaper.SelectAllMediaItems(0, false)
reaper.SetEditCurPos(reaper.GetCursorPosition(), true, false)
reaper.InsertMedia(cache.adopt(path, log), 0)
local item = reaper.GetSelectedMediaItem(0, 0)
if item then
  local take = reaper.GetActiveTake(item)
  if take then reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", label, true) end
end
reaper.Undo_EndBlock("Import ReaComfy video output", -1)
reaper.UpdateArrange()
log("Imported video output: " .. path)
