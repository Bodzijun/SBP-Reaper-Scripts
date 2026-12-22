-- @description ReaComfy - list and picker of cached ComfyUI audio results
-- @noindex
--
-- Shared by the launcher and "AI Import ComfyUI result": both list the same
-- files the same way and draw the same picker window.
--
-- Results come from two places:
--   comfy_to_reaper_YYYYMMDD_HHMMSS_mmm.wav               the "Back to REAPER" node
--   reaper_clean_YYYYMMDD_HHMMSS_<id>_N[_<workflow>].wav  a launcher job (bridge)
-- Both carry their time in the name, so the list is sorted by that time,
-- newest first, whatever the prefix.
--
-- Use: local results = dofile(root .. "/reaper/ReaComfy Results.lua")

local M = {}

local AUDIO = {wav = true, flac = true, mp3 = true, ogg = true, m4a = true, aiff = true, aif = true}

-- True for an audio result written by ReaComfy (node or launcher job).
function M.is_result(filename)
  local lower = tostring(filename or ""):lower()
  local ext = lower:match("%.([%w]+)$")
  if not ext or not AUDIO[ext] then return false end
  return lower:match("^comfy_to_reaper[_%-]") ~= nil or lower:match("^reaper_clean_") ~= nil
end

-- Parses one file name: sortable time, readable time, job key (files of one
-- run share it) and the workflow name when the launcher recorded it.
function M.parse(filename)
  local y, mo, d, h, mi, s = filename:match("(%d%d%d%d)(%d%d)(%d%d)_(%d%d)(%d%d)(%d%d)")
  local info = {stamp = "00000000000000", when = "?", job = filename, kind = "node"}
  if y then
    info.stamp = y .. mo .. d .. h .. mi .. s
    info.when = string.format("%s-%s-%s %s:%s:%s", y, mo, d, h, mi, s)
  end
  local stem = filename:gsub("%.[^%.]+$", "")
  local job, rest = stem:match("^(reaper_clean_%d+_%d+_%x+)_%d+(.*)$")
  if job then
    info.kind = "launcher"
    info.job = job
    local workflow = rest:match("^_(.+)$")
    if workflow and workflow ~= "" then info.workflow = (workflow:gsub("_", " ")) end
  else
    info.job = stem
  end
  return info
end

-- Every cached audio result in `folders`, newest first. `describe(path)` names
-- the folder of each file (optional).
function M.list(folders, describe)
  local found, seen = {}, {}
  for _, folder in ipairs(folders or {}) do
    local where = describe and describe(folder .. "/x") or folder
    local index = 0
    while true do
      local filename = reaper.EnumerateFiles(folder, index)
      if not filename then break end
      if M.is_result(filename) then
        local path = folder .. "/" .. filename
        local key = path:gsub("\\", "/"):lower()
        if not seen[key] then
          seen[key] = true
          local info = M.parse(filename)
          info.path, info.filename, info.where = path, filename, where
          info.source = info.workflow or (info.kind == "launcher" and "launcher job" or "ComfyUI node")
          info.label = info.when .. "   " .. info.source .. "   " .. filename
          found[#found + 1] = info
        end
      end
      index = index + 1
    end
  end
  table.sort(found, function(a, b)
    if a.stamp ~= b.stamp then return a.stamp > b.stamp end
    return a.filename:lower() < b.filename:lower()
  end)
  return found
end

-- Selection for a fresh list: every file of the newest run (stems of one job).
function M.default_selection(files)
  local selected = {}
  local first = files[1]
  if not first then return selected end
  for i, file in ipairs(files) do
    if file.job == first.job then selected[i] = true end
  end
  return selected
end

-- Picker window -------------------------------------------------------------

local THEME = {
  {"WindowBg", 0x1E1E1EFF}, {"ChildBg", 0x1E1E1EFF}, {"PopupBg", 0x202020FF},
  {"FrameBg", 0x151515FF}, {"FrameBgHovered", 0x333333FF}, {"FrameBgActive", 0x404040FF},
  {"Text", 0xDEDEDEFF}, {"TextDisabled", 0x7E7E7EFF}, {"Border", 0x3A3A3AFF},
  {"Button", 0x3A3A3AFF}, {"ButtonHovered", 0x4A4A4AFF}, {"ButtonActive", 0x555555FF},
  {"Header", 0x292929FF}, {"HeaderHovered", 0x3B3B3BFF}, {"HeaderActive", 0x484848FF},
  {"CheckMark", 0x2D8C6DFF}, {"SliderGrab", 0x28755FFF}, {"SliderGrabActive", 0x35A482FF},
  {"TitleBg", 0x181818FF}, {"TitleBgActive", 0x202020FF}, {"Separator", 0x4A4A4AFF},
  {"ScrollbarGrab", 0x3A3A3AFF}, {"ScrollbarGrabHovered", 0x4A4A4AFF}, {"ResizeGripActive", 0x2D8C6DFF},
  {"TableHeaderBg", 0x262626FF}, {"TableRowBgAlt", 0x232323FF},
  -- Tab colours; older ReaImGui calls the selected tab "TabActive".
  {"Tab", 0x262626FF}, {"TabHovered", 0x2E7D69FF},
  {"TabActive", 0x226757FF}, {"TabSelected", 0x226757FF}, {"TabSelectedOverline", 0x35A482FF},
}

-- The launcher's look. Returns the counts to pass to pop_theme.
function M.push_theme(ctx)
  local count = 0
  for _, entry in ipairs(THEME) do
    local enum = reaper["ImGui_Col_" .. entry[1]]
    if enum then reaper.ImGui_PushStyleColor(ctx, enum(), entry[2]); count = count + 1 end
  end
  local vars = 0
  if reaper.ImGui_StyleVar_FrameRounding then reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_FrameRounding(), 5); vars = vars + 1 end
  if reaper.ImGui_StyleVar_WindowPadding then reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_WindowPadding(), 14, 12); vars = vars + 1 end
  if reaper.ImGui_StyleVar_ItemSpacing then reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_ItemSpacing(), 8, 5); vars = vars + 1 end
  return count, vars
end

function M.pop_theme(ctx, count, vars)
  if vars and vars > 0 then reaper.ImGui_PopStyleVar(ctx, vars) end
  if count and count > 0 then reaper.ImGui_PopStyleColor(ctx, count) end
end

local BUTTON_COLORS = {
  import = {0x226757FF, 0x29A889FF, 0x1B5347FF},
  neutral = {0x3A3A3AFF, 0x4A4A4AFF, 0x555555FF},
}

local function default_button(ctx, label, width, role)
  local colors = BUTTON_COLORS[role] or BUTTON_COLORS.neutral
  local pushed = 0
  if reaper.ImGui_Col_Button then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), colors[1]); pushed = pushed + 1 end
  if reaper.ImGui_Col_ButtonHovered then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonHovered(), colors[2]); pushed = pushed + 1 end
  if reaper.ImGui_Col_ButtonActive then reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonActive(), colors[3]); pushed = pushed + 1 end
  local clicked = reaper.ImGui_Button(ctx, label, width or 0, 28)
  if pushed > 0 then reaper.ImGui_PopStyleColor(ctx, pushed) end
  return clicked
end

-- Draws the picker window. state = {files, selected}. `button(label, width,
-- role)` draws a button (the launcher passes its own). Returns "import",
-- "cancel" (button or window closed) or nil while the window stays open.
function M.draw(ctx, state, button)
  button = button or function(label, width, role) return default_button(ctx, label, width, role) end
  local files, selected = state.files, state.selected
  if reaper.ImGui_SetNextWindowSize and reaper.ImGui_Cond_FirstUseEver then
    reaper.ImGui_SetNextWindowSize(ctx, 860, 480, reaper.ImGui_Cond_FirstUseEver())
  end
  local result
  local visible, open = reaper.ImGui_Begin(ctx, "ReaComfy — Cached results", true)
  if visible then
    reaper.ImGui_Text(ctx, "Select one or more cached ComfyUI results to import.")
    reaper.ImGui_TextDisabled(ctx, "Newest first. The newest run is selected; tick more rows to import several (stems, takes).")
    reaper.ImGui_Separator(ctx)
    local footer = 40
    if reaper.ImGui_GetFrameHeightWithSpacing then footer = reaper.ImGui_GetFrameHeightWithSpacing(ctx) + 14 end
    if reaper.ImGui_BeginChild(ctx, "cached_results_list", 0, -footer) then
      local flags = 0
      if reaper.ImGui_TableFlags_RowBg then flags = flags | reaper.ImGui_TableFlags_RowBg() end
      if reaper.ImGui_TableFlags_Resizable then flags = flags | reaper.ImGui_TableFlags_Resizable() end
      if reaper.ImGui_BeginTable and reaper.ImGui_BeginTable(ctx, "cached_results_table", 5, flags) then
        if reaper.ImGui_TableSetupColumn then
          local fixed = reaper.ImGui_TableColumnFlags_WidthFixed and reaper.ImGui_TableColumnFlags_WidthFixed() or 0
          local stretch = reaper.ImGui_TableColumnFlags_WidthStretch and reaper.ImGui_TableColumnFlags_WidthStretch() or 0
          reaper.ImGui_TableSetupColumn(ctx, "##use", fixed, 24)
          reaper.ImGui_TableSetupColumn(ctx, "Made", fixed, 140)
          reaper.ImGui_TableSetupColumn(ctx, "From", fixed, 130)
          reaper.ImGui_TableSetupColumn(ctx, "File", stretch)
          reaper.ImGui_TableSetupColumn(ctx, "Where", fixed, 150)
          if reaper.ImGui_TableHeadersRow then reaper.ImGui_TableHeadersRow(ctx) end
        end
        for i, file in ipairs(files) do
          reaper.ImGui_TableNextRow(ctx)
          reaper.ImGui_TableSetColumnIndex(ctx, 0)
          local changed, value = reaper.ImGui_Checkbox(ctx, "##cached_" .. i, selected[i] == true)
          if changed then selected[i] = value or nil end
          reaper.ImGui_TableSetColumnIndex(ctx, 1)
          reaper.ImGui_Text(ctx, file.when)
          reaper.ImGui_TableSetColumnIndex(ctx, 2)
          reaper.ImGui_Text(ctx, file.source)
          reaper.ImGui_TableSetColumnIndex(ctx, 3)
          reaper.ImGui_Text(ctx, file.filename)
          if reaper.ImGui_IsItemHovered(ctx) then reaper.ImGui_SetTooltip(ctx, file.path) end
          reaper.ImGui_TableSetColumnIndex(ctx, 4)
          reaper.ImGui_TextDisabled(ctx, tostring(file.where or ""))
        end
        reaper.ImGui_EndTable(ctx)
      else
        for i, file in ipairs(files) do
          local changed, value = reaper.ImGui_Checkbox(ctx, string.format("%02d  %s##cached_%d", i, file.label, i), selected[i] == true)
          if changed then selected[i] = value or nil end
        end
      end
      if #files == 0 then reaper.ImGui_TextDisabled(ctx, "No cached audio results found.") end
      reaper.ImGui_EndChild(ctx)
    end
    if button("Select all", 100, "neutral") then
      for i = 1, #files do selected[i] = true end
    end
    reaper.ImGui_SameLine(ctx)
    if button("Clear", 100, "neutral") then
      for i in pairs(selected) do selected[i] = nil end
    end
    reaper.ImGui_SameLine(ctx)
    if button("Import selected", 150, "import") then result = "import" end
    reaper.ImGui_SameLine(ctx)
    if button("Cancel", 100, "neutral") then result = "cancel" end
    reaper.ImGui_End(ctx)
  end
  if not open then result = "cancel" end
  return result
end

-- Paths of the ticked rows, in list order.
function M.chosen(state)
  local paths = {}
  for i, file in ipairs(state.files) do
    if state.selected[i] then paths[#paths + 1] = file.path end
  end
  return paths
end

-- A picker in its own window (when the launcher is not open). Calls
-- on_import(paths) after "Import selected", nothing on cancel.
function M.run_window(files, on_import)
  local ctx = reaper.ImGui_CreateContext("ReaComfy — Cached results")
  local state = {files = files, selected = M.default_selection(files)}
  local function close()
    if reaper.ImGui_DestroyContext then reaper.ImGui_DestroyContext(ctx) end
  end
  local function loop()
    if reaper.ImGui_GetMainViewport and reaper.ImGui_Viewport_GetCenter and reaper.ImGui_SetNextWindowPos then
      local cx, cy = reaper.ImGui_Viewport_GetCenter(reaper.ImGui_GetMainViewport(ctx))
      reaper.ImGui_SetNextWindowPos(ctx, cx, cy, reaper.ImGui_Cond_FirstUseEver(), 0.5, 0.5)
    end
    local colors, vars = M.push_theme(ctx)
    local result = M.draw(ctx, state)
    M.pop_theme(ctx, colors, vars)
    if result == "import" then
      local paths = M.chosen(state)
      if #paths == 0 then reaper.defer(loop); return end
      close()
      on_import(paths)
    elseif result == "cancel" then
      close()
    else
      reaper.defer(loop)
    end
  end
  reaper.defer(loop)
end

return M
