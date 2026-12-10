-- @description ReaComfy - cache folders shared by the launcher and the import scripts
-- @noindex
--
-- ComfyUI's REAPER nodes write their results into the folder named in
-- <home>/REAPER_AI_CACHE/current_project.txt (or the home cache when there is
-- none). This module keeps that pointer on the project that is active in
-- REAPER, finds the newest result of a kind in every cache, and copies a
-- result made in another project's cache into this project's cache on import,
-- so a project keeps its own files.
--
-- Use: local cache = dofile(root .. "/reaper/ReaComfy Cache.lua")

local M = {}

local function trim(text) return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

function M.norm(path)
  return (tostring(path or ""):gsub("\\", "/"):gsub("/+$", ""):lower())
end

function M.same(a, b)
  if not a or not b or a == "" or b == "" then return false end
  return M.norm(a) == M.norm(b)
end

function M.home()
  local home = os.getenv("USERPROFILE") or os.getenv("HOME")
  return home and (home .. "/REAPER_AI_CACHE") or nil
end

-- The active project's cache, or nil while the project is not saved.
function M.project()
  local _, file_name = reaper.EnumProjects(-1, "")
  if not file_name or file_name == "" then return nil end
  local project_dir = reaper.GetProjectPathEx(0, "")
  if not project_dir or project_dir == "" then return nil end
  return project_dir .. "/REAPER_AI_CACHE"
end

-- Where ComfyUI writes its next results.
function M.target()
  local home = M.home()
  if not home then return nil end
  local file = io.open(home .. "/current_project.txt", "r")
  if file then
    local pointed = trim(file:read("*a"))
    file:close()
    if pointed ~= "" then return pointed end
  end
  return home
end

-- Folders ComfyUI wrote to before the last switches (newest first), so a
-- result made there is still found after ComfyUI follows another project.
local RECENT_LIMIT = 8
function M.recent()
  local list = {}
  local home = M.home()
  local file = home and io.open(home .. "/recent_caches.txt", "r")
  if not file then return list end
  for raw in file:lines() do
    local line = trim(raw)
    if line ~= "" then list[#list + 1] = line end
  end
  file:close()
  return list
end

local function remember(folder)
  local home = M.home()
  if not home or not folder or folder == "" then return end
  local list = {folder}
  for _, known in ipairs(M.recent()) do
    if #list >= RECENT_LIMIT then break end
    if not M.same(known, folder) then list[#list + 1] = known end
  end
  local file = io.open(home .. "/recent_caches.txt", "w")
  if not file then return end
  file:write(table.concat(list, "\n") .. "\n")
  file:close()
end

-- Point ComfyUI at the active project's cache (the home cache while the project
-- is not saved). Returns the folder and whether it changed.
function M.point_here()
  local home = M.home()
  if not home then return nil, false end
  local wanted = M.project() or home
  local before = M.target()
  if M.same(wanted, before) then return wanted, false end
  reaper.RecursiveCreateDirectory(home, 0)
  reaper.RecursiveCreateDirectory(wanted, 0)
  local file = io.open(home .. "/current_project.txt", "w")
  if not file then return before, false end
  file:write(wanted)
  file:close()
  if before and not M.same(before, home) then remember(before) end
  return wanted, true
end

-- Every folder a result can be in, without repeats: this project's cache, the
-- folder ComfyUI writes to, the launcher's runtime folder and the home cache.
function M.folders(root)
  local list = {}
  local function add(path)
    if not path or path == "" then return end
    for _, known in ipairs(list) do if M.same(known, path) then return end end
    list[#list + 1] = path
  end
  add(M.project())
  local project_dir = reaper.GetProjectPathEx(0, "")
  if project_dir and project_dir ~= "" then add(project_dir .. "/REAPER_AI_CACHE") end
  add(M.target())
  if root then add(root .. "/runtime") end
  add(M.home())
  for _, folder in ipairs(M.recent()) do add(folder) end
  return list
end

function M.created(text)
  return tonumber(tostring(text or ""):match('"created"%s*:%s*([%d%.eE%+%-]+)')) or 0
end

-- The newest manifest called `name` in all folders: text, path, created
-- (seconds since 1970, 0 when the node did not record it). Among equal times
-- this project's cache wins, so a home-cache copy does not hide it.
function M.newest(name, root)
  local best, best_path, best_created = nil, nil, -1
  for _, folder in ipairs(M.folders(root)) do
    local path = folder .. "/" .. name
    local file = io.open(path, "rb")
    if file then
      local text = file:read("*a")
      file:close()
      if text and text ~= "" then
        local made = M.created(text)
        if made > best_created then best, best_path, best_created = text, path, made end
      end
    end
  end
  return best, best_path, best_created
end

function M.when(created)
  if not created or created <= 0 then return "time not recorded" end
  return os.date("%Y-%m-%d %H:%M", math.floor(created))
end

-- Where a file is, in words: "this project's cache", "the home cache" or the folder.
function M.describe(path)
  local folder = tostring(path or ""):match("^(.*)[\\/][^\\/]+$") or ""
  if M.same(folder, M.project()) then return "this project's cache" end
  if M.same(folder, M.home()) then return "the home cache" end
  return folder
end

local function copy_file(from, to)
  local input = io.open(from, "rb")
  if not input then return false end
  local output = io.open(to, "wb")
  if not output then input:close(); return false end
  while true do
    local chunk = input:read(1048576)
    if not chunk then break end
    output:write(chunk)
  end
  input:close()
  output:close()
  return true
end

local function size_of(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local size = file:seek("end")
  file:close()
  return size
end

-- A result that ComfyUI wrote outside this project's cache (another project's
-- cache or the home cache) is copied into this project's cache before it goes
-- on the timeline, so the project does not depend on another project's files.
-- Returns the path to use. Unsaved project or a failed copy: the original path.
function M.adopt(path, log)
  if not path or path == "" then return path end
  local here = M.project()
  if not here then return path end
  local folder, name = tostring(path):match("^(.*)[\\/]([^\\/]+)$")
  if not folder or M.same(folder, here) then return path end
  if not reaper.file_exists(path) then return path end
  reaper.RecursiveCreateDirectory(here, 0)
  local copy = here .. "/" .. name
  if reaper.file_exists(copy) and size_of(copy) == size_of(path) then return copy end
  if copy_file(path, copy) then
    if log then log("Copied " .. name .. " from " .. M.describe(path) .. " into this project's cache.") end
    return copy
  end
  return path
end

-- Files that items of the open project play, normalized, for Clear cache.
function M.used_files()
  local used = {}
  for index = 0, reaper.CountMediaItems(0) - 1 do
    local item = reaper.GetMediaItem(0, index)
    for take_index = 0, reaper.CountTakes(item) - 1 do
      local take = reaper.GetTake(item, take_index)
      local source = take and reaper.GetMediaItemTake_Source(take)
      while source do
        local parent = reaper.GetMediaSourceParent and reaper.GetMediaSourceParent(source)
        if not parent then break end
        source = parent
      end
      if source then
        local file = reaper.GetMediaSourceFileName(source, "")
        if file and file ~= "" then used[M.norm(file)] = true end
      end
    end
  end
  return used
end

return M
