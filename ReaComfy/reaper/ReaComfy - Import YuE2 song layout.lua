-- @description ReaComfy - Import a YuE2 song laid out on the timeline
-- @version 0.2.1
-- @noindex
-- @about
--   Reads reacomfy_song_layout.json written by the ComfyUI node "REAPER Song Layout"
--   and lays the song out like the ReaComfy song template: tempo and meter,
--   sections as regions, one Lyrics item per sung line, a Chords track, the vocal
--   melody as MIDI (with its syllables as lyric events) and the song audio.
--   Everything is placed where the song really sings it, so it can be edited and
--   sent back to YuE2 with the YuE2 / Music tab.

local script_path = ({reaper.get_action_context()})[2]
if script_path then script_path = script_path:gsub("^@", "") end
local source_path = debug.getinfo(1, "S").source:sub(2):gsub("^@", "")
local root = (script_path and script_path:match("^(.*)[\\/]reaper[\\/][^\\/]+$"))
  or source_path:match("^(.*)[\\/]reaper[\\/][^\\/]+$")
local function log(message) reaper.ShowConsoleMsg("ReaComfy: " .. tostring(message) .. "\n") end

-- Minimal JSON reader (objects, arrays, strings with \u escapes, numbers, true/false/null).
local function decode_json(text)
  local position = 1
  local function fail(message) error("JSON " .. message .. " at byte " .. position, 0) end
  local function skip() position = text:find("[^ \t\r\n]", position) or (#text + 1) end
  local value
  local function read_string()
    position = position + 1
    local parts = {}
    while true do
      local stop = text:find('["\\]', position)
      if not stop then fail("unterminated string") end
      parts[#parts + 1] = text:sub(position, stop - 1)
      if text:sub(stop, stop) == '"' then position = stop + 1; break end
      local escape = text:sub(stop + 1, stop + 1)
      local simple = ({b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/"})[escape]
      if simple then
        parts[#parts + 1] = simple; position = stop + 2
      elseif escape == "u" then
        local code = tonumber(text:sub(stop + 2, stop + 5), 16) or 63
        position = stop + 6
        if code >= 0xD800 and code <= 0xDBFF and text:sub(position, position + 1) == "\\u" then
          local low = tonumber(text:sub(position + 2, position + 5), 16) or 0xDC00
          code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
          position = position + 6
        end
        parts[#parts + 1] = utf8.char(code)
      else
        fail("bad escape")
      end
    end
    return table.concat(parts)
  end
  value = function()
    skip()
    local char = text:sub(position, position)
    if char == "{" then
      local result = {}
      position = position + 1; skip()
      if text:sub(position, position) == "}" then position = position + 1; return result end
      while true do
        skip()
        if text:sub(position, position) ~= '"' then fail("expected key") end
        local key = read_string(); skip()
        if text:sub(position, position) ~= ":" then fail("expected ':'") end
        position = position + 1
        result[key] = value(); skip()
        local separator = text:sub(position, position); position = position + 1
        if separator == "}" then return result end
        if separator ~= "," then fail("expected ',' or '}'") end
      end
    elseif char == "[" then
      local result = {}
      position = position + 1; skip()
      if text:sub(position, position) == "]" then position = position + 1; return result end
      while true do
        result[#result + 1] = value(); skip()
        local separator = text:sub(position, position); position = position + 1
        if separator == "]" then return result end
        if separator ~= "," then fail("expected ',' or ']'") end
      end
    elseif char == '"' then
      return read_string()
    elseif text:sub(position, position + 3) == "true" then position = position + 4; return true
    elseif text:sub(position, position + 4) == "false" then position = position + 5; return false
    elseif text:sub(position, position + 3) == "null" then position = position + 4; return nil
    else
      local number = text:match("^-?%d+%.?%d*[eE]?[%+%-]?%d*", position)
      if not number or number == "" then fail("unexpected character") end
      position = position + #number
      return tonumber(number)
    end
  end
  return value()
end

if not root and reaper.GetResourcePath then
  local scripts_root = reaper.GetResourcePath() .. "/Scripts/ReaComfy"
  if reaper.file_exists(scripts_root .. "/reaper/ReaComfy Cache.lua") then root = scripts_root end
end
if not root then log("Could not locate the ReaComfy folder."); return end
local cache = dofile(root .. "/reaper/ReaComfy Cache.lua")
-- Importing here means this is the project being worked on: ComfyUI's next
-- results go to its cache. ComfyUI may have written the layout into another
-- project's cache (the one that was active then) and a copy into the home
-- cache: take the newest one written, and copy its files into this project.
cache.point_here()
local content, manifest_path, newest = cache.newest("reacomfy_song_layout.json", root)
if not content then
  log("No song layout found. In ComfyUI run the 'REAPER Song Layout (YuE2 song -> REAPER)' node first.")
  return
end
-- A newer YuE2 score without a newer layout means the last song was made
-- without the Song Layout node: importing would bring back an older song.
do
  local _, score_path, score_made = cache.newest("reacomfy_score.json", root)
  if score_made and newest > 0 and score_made > newest + 60 then
    local answer = reaper.ShowMessageBox(
      "The newest song layout was made " .. cache.when(newest) .. ", but ComfyUI made a newer YuE2 score at " .. cache.when(score_made) .. ".\n\n"
      .. "That run had no 'REAPER Song Layout' node, so this layout is an older song.\n\n"
      .. "Yes: import the older layout anyway.\n"
      .. "No: stop. Add the REAPER Song Layout node to the workflow (or run the 'YuE2 song to REAPER' workflow on the new song) and import again. "
      .. "Import score and Import audio bring the new song's parts on their own.",
      "ReaComfy - Import YuE2 song layout", 4)
    if answer ~= 6 then
      log("Song layout not imported: the newest layout (" .. cache.when(newest) .. ") is older than the newest score (" .. tostring(score_path) .. ", " .. cache.when(score_made) .. ").")
      return
    end
  end
end
local ok, layout = pcall(decode_json, content)
if not ok or type(layout) ~= "table" then log("Could not read " .. manifest_path .. ": " .. tostring(layout)); return end
log("Importing " .. manifest_path .. " (made " .. cache.when(newest) .. ")")

local LYRICS = reaper.GetExtState("REAPER_AI", "yue2_lyrics_track"); if LYRICS == "" then LYRICS = "Lyrics" end
local CHORDS = reaper.GetExtState("REAPER_AI", "yue2_chords_track"); if CHORDS == "" then CHORDS = "Chords" end
local MELODY = reaper.GetExtState("REAPER_AI", "yue2_midi_track"); if MELODY == "" then MELODY = "Melody" end
local SONG, INSTRUMENT, PADS, ABC = "YuE2 Song", "Ins melody", "Chord pads", "YuE2 Score ABC"
local ARRANGEMENT = reaper.GetExtState("REAPER_AI", "arrangement_folder_name"); if ARRANGEMENT == "" then ARRANGEMENT = "Arrangement" end
local VOCAL_STEM, BACKING_STEM = "Vocals (stem)", "Backing (stem)"

local function lower(value) return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower() end
local function find_track(name)
  for index = 0, reaper.CountTracks(0) - 1 do
    local track = reaper.GetTrack(0, index)
    local _, track_name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
    if lower(track_name) == lower(name) then return track end
  end
end
local function track_named(name)
  local track = find_track(name)
  if track then return track end
  reaper.InsertTrackAtIndex(reaper.CountTracks(0), true)
  track = reaper.GetTrack(0, reaper.CountTracks(0) - 1)
  reaper.GetSetMediaTrackInfo_String(track, "P_NAME", name, true)
  return track
end

-- Ask before touching anything that is already there.
local existing_regions = 0
do
  local _, markers, regions = reaper.CountProjectMarkers(0)
  existing_regions = regions or 0
end
local existing_items = 0
for _, name in ipairs({LYRICS, CHORDS, MELODY, INSTRUMENT, PADS}) do
  local track = find_track(name)
  if track then existing_items = existing_items + reaper.CountTrackMediaItems(track) end
end
-- The Arrangement folder and its child tracks, as {folder, children}.
local function arrangement_folder()
  for index = 0, reaper.CountTracks(0) - 1 do
    local track = reaper.GetTrack(0, index)
    local _, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
    if lower(name) == lower(ARRANGEMENT) and reaper.GetMediaTrackInfo_Value(track, "I_FOLDERDEPTH") == 1 then
      local children, depth = {}, 1
      for child = index + 1, reaper.CountTracks(0) - 1 do
        local child_track = reaper.GetTrack(0, child)
        children[#children + 1] = child_track
        depth = depth + reaper.GetMediaTrackInfo_Value(child_track, "I_FOLDERDEPTH")
        if depth <= 0 then break end
      end
      return track, children
    end
  end
end
local existing_folder, existing_children = arrangement_folder()
local arrangement = type(layout.arrangement) == "table" and layout.arrangement or {}
local parts = arrangement.instruments or {}
local wants_arrangement = #parts > 0 or (arrangement.general or "") ~= "" or (arrangement.chords or "") ~= ""
if existing_folder and wants_arrangement then
  existing_items = existing_items + reaper.CountTrackMediaItems(existing_folder)
  for _, child in ipairs(existing_children) do existing_items = existing_items + reaper.CountTrackMediaItems(child) end
end
local replace = false
if existing_regions > 0 or existing_items > 0 then
  local answer = reaper.ShowMessageBox(
    string.format("This project already has %d region(s) and %d item(s) on the %s / %s / %s tracks and the Arrangement folder.\n\nYes: replace them with the song layout.\nNo: keep them and add the layout alongside.\nCancel: do nothing.",
      existing_regions, existing_items, LYRICS, CHORDS, MELODY),
    "ReaComfy - Import YuE2 song layout", 3)
  if answer == 2 then return end
  replace = answer == 6
end

local bpm = tonumber(layout.bpm) or 120
local signatures = layout.time_signatures or {}
local first_meter = signatures[1] or {num = 4, den = 4}
local num, den = tonumber(first_meter.num) or 4, tonumber(first_meter.den) or 4
local bar_seconds = num * (60 / bpm) * (4 / den)
local offset = tonumber(layout.offset) or 0
-- Put bar 1 of the song on a REAPER bar line: the audio starts a little later
-- than 0 so that YuE2's lead-in lands before it.
local lead_bars = math.max(0, math.ceil(offset / bar_seconds - 1e-6))
local shift = lead_bars * bar_seconds - offset
local function at(seconds) return (tonumber(seconds) or 0) + shift end

reaper.PreventUIRefresh(1)
reaper.Undo_BeginBlock()

-- Tempo and meter: one tempo for the whole song (YuE2's score tempo, corrected
-- by how fast the audio really goes), a marker wherever the meter changes.
for index = reaper.CountTempoTimeSigMarkers(0) - 1, 0, -1 do reaper.DeleteTempoTimeSigMarker(0, index) end
reaper.SetTempoTimeSigMarker(0, -1, 0, -1, -1, bpm, num, den, false)
for index = 2, #signatures do
  local meter = signatures[index]
  reaper.SetTempoTimeSigMarker(0, -1, at(meter.time), -1, -1, bpm, tonumber(meter.num) or 4, tonumber(meter.den) or 4, false)
end
reaper.UpdateTimeline()

if replace then
  for index = reaper.CountProjectMarkers(0) - 1, 0, -1 do
    local _, is_region, _, _, _, number = reaper.EnumProjectMarkers(index)
    if is_region then reaper.DeleteProjectMarker(0, number, true) end
  end
  for _, name in ipairs({SONG, ABC, LYRICS, CHORDS, MELODY, INSTRUMENT, PADS}) do
    local track = find_track(name)
    if track then
      for index = reaper.CountTrackMediaItems(track) - 1, 0, -1 do
        reaper.DeleteTrackMediaItem(track, reaper.GetTrackMediaItem(track, index))
      end
    end
  end
end

local function color(r, g, b) return reaper.ColorToNative(r, g, b) | 0x1000000 end
local SECTION_COLORS = {
  intro = color(110, 130, 160), verse = color(80, 140, 200), ["pre-chorus"] = color(150, 120, 200),
  chorus = color(210, 110, 80), bridge = color(120, 180, 110), outro = color(110, 130, 160),
  instrumental = color(150, 150, 150), interlude = color(150, 150, 150),
}
local function section_color(name)
  local clean = lower(name)
  if clean:match("pre[%s%-_]*chorus") then return SECTION_COLORS["pre-chorus"] end
  for key, value in pairs(SECTION_COLORS) do
    if clean:find(key, 1, true) then return value end
  end
  return 0
end

-- Song audio.
local song_track = track_named(SONG)
local audio_path = layout.audio_path
if audio_path and audio_path ~= "" and reaper.file_exists(audio_path) then
  audio_path = cache.adopt(audio_path, log)
  local source = reaper.PCM_Source_CreateFromFile(audio_path)
  if source then
    local item = reaper.AddMediaItemToTrack(song_track)
    local take = reaper.AddTakeToMediaItem(item)
    reaper.SetMediaItemTake_Source(take, source)
    reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", layout.label or "YuE2 song", true)
    reaper.SetMediaItemInfo_Value(item, "D_POSITION", shift)
    reaper.SetMediaItemInfo_Value(item, "D_LENGTH", (reaper.GetMediaSourceLength(source)))
    reaper.UpdateItemInProject(item)
  end
elseif audio_path then
  log("Song audio not found: " .. tostring(audio_path))
end

-- Sections as regions.
local sections = layout.sections or {}
for _, section in ipairs(sections) do
  reaper.AddProjectMarker2(0, true, at(section.start), at(section["end"]), section.name or "Section", -1, section_color(section.score_name or section.name))
end

-- One Lyrics item per sung line; approximate lines (more or fewer notes than syllables) are tinted.
local lyrics_track = track_named(LYRICS)
local approximate = 0
for _, line in ipairs(layout.lines or {}) do
  local item = reaper.AddMediaItemToTrack(lyrics_track)
  local start, finish = at(line.start), at(line["end"])
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", start)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", math.max(0.25, finish - start))
  reaper.GetSetMediaItemInfo_String(item, "P_NOTES", line.text or "", true)
  if line.kind and line.kind ~= "fit" then
    approximate = approximate + 1
    reaper.SetMediaItemInfo_Value(item, "I_CUSTOMCOLOR", color(200, 160, 60))
  end
end

-- Chords as text items, the format "Send chords" reads back.
local chords_track = track_named(CHORDS)
for _, chord in ipairs(layout.chords or {}) do
  local item = reaper.AddMediaItemToTrack(chords_track)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", at(chord.start))
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", math.max(0.05, at(chord["end"]) - at(chord.start)))
  reaper.GetSetMediaItemInfo_String(item, "P_NOTES", chord.name or "", true)
end

-- MIDI parts: vocal melody with its syllables as lyric events, the second line, and chord pads.
local function midi_part(name, notes, velocity, with_words)
  if not notes or #notes == 0 then return nil end
  local song_end = at(layout.song_end or notes[#notes]["end"])
  local track = track_named(name)
  local item = reaper.CreateNewMIDIItemInProj(track, shift, math.max(song_end, shift + 1), false)
  local take = item and reaper.GetActiveTake(item)
  if not take then return nil end
  reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", name, true)
  for _, note in ipairs(notes) do
    local start_ppq = reaper.MIDI_GetPPQPosFromProjTime(take, at(note.start))
    local end_ppq = reaper.MIDI_GetPPQPosFromProjTime(take, at(note["end"]))
    for _, pitch in ipairs(note.pitches or {note.pitch}) do
      reaper.MIDI_InsertNote(take, false, false, start_ppq, math.max(start_ppq + 1, end_ppq), 0, math.floor(pitch), velocity, true)
    end
    if with_words and note.text and note.text ~= "" then
      reaper.MIDI_InsertTextSysexEvt(take, false, false, start_ppq, 5, note.text)
    end
  end
  reaper.MIDI_Sort(take)
  return item
end
local notes = layout.notes or {}
midi_part(MELODY, notes.Vocal, 100, true)
midi_part(INSTRUMENT, notes.Ins, 90, false)
midi_part(PADS, layout.chords, 64, false)

-- Arrangement folder: one child track per instrument of the style line, each
-- with one item over the song, and a 'Style' item on the folder itself with
-- the rest (genre, voice, tempo). 'Send arrangement plan' reads both back.
local song_start = sections[1] and at(sections[1].start) or shift
local song_finish = at(layout.song_end or 0)
if song_finish <= song_start then song_finish = song_start + 8 end
local arrangement_note
if wants_arrangement then
  local folder = existing_folder
  if folder and not replace then
    arrangement_note = "kept the existing Arrangement folder (answer Yes to replace it)"
  else
    if folder then
      for index = #existing_children, 1, -1 do reaper.DeleteTrack(existing_children[index]) end
      for index = reaper.CountTrackMediaItems(folder) - 1, 0, -1 do
        reaper.DeleteTrackMediaItem(folder, reaper.GetTrackMediaItem(folder, index))
      end
      reaper.SetMediaTrackInfo_Value(folder, "I_FOLDERDEPTH", 1)
    else
      local count = reaper.CountTracks(0)
      reaper.InsertTrackAtIndex(count, true)
      folder = reaper.GetTrack(0, count)
      reaper.GetSetMediaTrackInfo_String(folder, "P_NAME", ARRANGEMENT, true)
      reaper.SetMediaTrackInfo_Value(folder, "I_FOLDERDEPTH", 1)
    end
    -- Style text on the folder: the general part over the first half of the
    -- song, a chord progression written into the style over the second, so
    -- each item stays readable.
    local general, chords_text = arrangement.general or "", arrangement.chords or ""
    local middle = (general ~= "" and chords_text ~= "") and (song_start + song_finish) / 2 or nil
    local function folder_item(start, finish, text)
      local item = reaper.AddMediaItemToTrack(folder)
      reaper.SetMediaItemInfo_Value(item, "D_POSITION", start)
      reaper.SetMediaItemInfo_Value(item, "D_LENGTH", finish - start)
      reaper.GetSetMediaItemInfo_String(item, "P_NOTES", text, true)
    end
    if general ~= "" then folder_item(song_start, middle or song_finish, "Style: " .. general) end
    if chords_text ~= "" then folder_item(middle or song_start, song_finish, "Style chords: " .. chords_text) end

    local folder_index = reaper.GetMediaTrackInfo_Value(folder, "IP_TRACKNUMBER")
    local last
    for offset_index, part in ipairs(parts) do
      reaper.InsertTrackAtIndex(folder_index + offset_index - 1, true)
      local track = reaper.GetTrack(0, folder_index + offset_index - 1)
      reaper.GetSetMediaTrackInfo_String(track, "P_NAME", part, true)
      reaper.SetMediaTrackInfo_Value(track, "I_FOLDERDEPTH", 0)
      local item = reaper.AddMediaItemToTrack(track)
      reaper.SetMediaItemInfo_Value(item, "D_POSITION", song_start)
      reaper.SetMediaItemInfo_Value(item, "D_LENGTH", song_finish - song_start)
      last = track
    end
    if not last then
      -- The style named no instrument: one empty child as a hint. A track
      -- with no items is not sent, so it changes nothing until it is used.
      reaper.InsertTrackAtIndex(folder_index, true)
      last = reaper.GetTrack(0, folder_index)
      reaper.GetSetMediaTrackInfo_String(last, "P_NAME", "Instrument (rename me)", true)
      arrangement_note = string.format("the style names no instrument; add tracks inside the %s folder (one per instrument, an item where it plays)", ARRANGEMENT)
    else
      arrangement_note = string.format("%d part(s) in the %s folder", #parts, ARRANGEMENT)
    end
    reaper.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", -1)
  end
end

-- Optional vocal / backing stems: the full mix is muted under them.
local stems = type(layout.stems) == "table" and layout.stems or {}
local stem_count = 0
for _, entry in ipairs({{stems.vocals, VOCAL_STEM}, {stems.backing, BACKING_STEM}}) do
  local path, name = entry[1], entry[2]
  if path and path ~= "" and reaper.file_exists(path) then
    path = cache.adopt(path, log)
    local source = reaper.PCM_Source_CreateFromFile(path)
    if source then
      local track = track_named(name)
      if replace then
        for index = reaper.CountTrackMediaItems(track) - 1, 0, -1 do
          reaper.DeleteTrackMediaItem(track, reaper.GetTrackMediaItem(track, index))
        end
      end
      local item = reaper.AddMediaItemToTrack(track)
      local take = reaper.AddTakeToMediaItem(item)
      reaper.SetMediaItemTake_Source(take, source)
      reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", name, true)
      reaper.SetMediaItemInfo_Value(item, "D_POSITION", shift)
      reaper.SetMediaItemInfo_Value(item, "D_LENGTH", (reaper.GetMediaSourceLength(source)))
      stem_count = stem_count + 1
    end
  end
end
if stem_count > 0 then reaper.SetMediaTrackInfo_Value(song_track, "B_MUTE", 1) end

-- The ABC and the style, for reference.
local abc_text
if layout.abc_path and reaper.file_exists(layout.abc_path) then
  local file = io.open(layout.abc_path, "rb")
  if file then abc_text = file:read("*a"); file:close() end
end
if abc_text and abc_text ~= "" then
  local abc_track = track_named(ABC)
  local item = reaper.AddMediaItemToTrack(abc_track)
  reaper.SetMediaItemInfo_Value(item, "D_POSITION", shift)
  reaper.SetMediaItemInfo_Value(item, "D_LENGTH", math.max(4, at(layout.song_end or 8) - shift))
  local notes_text = abc_text
  if layout.style and layout.style ~= "" then notes_text = "Style: " .. layout.style .. "\n\n" .. abc_text end
  reaper.GetSetMediaItemInfo_String(item, "P_NOTES", notes_text, true)
  reaper.SetMediaTrackInfo_Value(abc_track, "B_MUTE", 1)
end

reaper.Undo_EndBlock("ReaComfy: import YuE2 song layout", -1)
reaper.PreventUIRefresh(-1)
reaper.UpdateArrange()
reaper.UpdateTimeline()

log(string.format("YuE2 song layout imported: %d sections, %d lyric lines (%d approximate, tinted), %d chords, %.2f BPM %d/%d.",
  #sections, #(layout.lines or {}), approximate, #(layout.chords or {}), bpm, num, den))
log("Layout: " .. manifest_path .. (newest > 0 and os.date(" (made %Y-%m-%d %H:%M)", math.floor(newest)) or " (older layout without a date)"))
if layout.song_key and layout.song_key ~= "" then log("YuE2 song " .. layout.song_key:sub(1, 12) .. ": " .. tostring(layout.song_found or "")) end
log(string.format("Bar 1 of the song is at %.3f s (placed by %s%s).", shift + offset, tostring(layout.placed_by or "score"),
  layout.recalled and ", score and lyrics recalled from YuE2" or ""))
if layout.lyrics_paired == false then
  log("The lyrics sections did not match the score sections; lines were laid along the whole song. Check them by ear.")
end
if layout.style and layout.style ~= "" then log("Style: " .. layout.style) end
if arrangement_note then log("Arrangement: " .. arrangement_note .. ".") end
if stem_count > 0 then log("Vocal and backing stems imported; the full mix track is muted.") end
