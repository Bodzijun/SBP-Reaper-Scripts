# Changelog

All notable changes to ReaComfy are documented here.

## [0.5.15] - 2026-12-22

### Fixed

- Text typed in the launcher reached the model as a string of letters and digits on Windows (ZONOS3 Speech Edit, ZONOS3 TTS, voice clone). The text travels percent-encoded, and the batch file that starts the bridge took `%D0%` and the like for variables and removed them. Job settings now go to the bridge in a UTF-8 file, so text, long texts and project folders with non-English names arrive unchanged.
- The cached-results list missed every result of a workflow run from the launcher (ZONOS3 TTS, voice clone, all presets): the bridge names those files `reaper_clean_<date>_<time>_<id>_<n>`, and the list only looked for `comfy_to_reaper_*`. Both are listed now, sorted by the time in the file name (newest first), and every file of the newest run is preselected.
- When a launcher job finished with **Choose cached result when importing** on, a plain message box with a number prompt opened. The launcher now opens its own picker with the new result on top. The **Import ComfyUI result** action opens the same picker (ReaImGui) when run on its own.
- Clear ReaComfy cache also removes `reaper_clean_*` results the open project does not play.

### Changed

- Launcher result files end with the preset name (`..._1_zonos3_tts.wav`), shown in the new **From** column. New shared module `reaper/ReaComfy Results.lua`.

## [0.5.14] - 2026-12-22

### Fixed

- Sending to ComfyUI from a project that has never been saved works again. REAPER names its default recording folder as the path of an unsaved project, so the send scripts wrote the request there while ComfyUI (since 0.5.12) looked in the home cache, and REAPER Input stopped with "REAPER input request not found". Every send script, the launcher's jobs and the import now take the folder from one place, `ReaComfy Cache.lua`: the project's cache, or the home cache until the project is saved.
- Import Score Output did nothing: in 0.5.12 and 0.5.13 its file held a copy of the cache module instead of the import. Restored.

## [0.5.13] - 2026-12-11

### Fixed

- Cross-project cache imports never intentionally replace an existing file with a different result of the same name. They reuse byte-identical files and give different results a numbered filename.

## [0.5.12] - 2026-12-10

### Changed

- ComfyUI follows the active project (issue #17). ComfyUI's REAPER nodes write into the folder named in `~/REAPER_AI_CACHE/current_project.txt`, which until now only a send from REAPER changed: a song made in ComfyUI after opening another project still went to the previous project's cache. The launcher now keeps that folder on the project tab you are in while it is open (the home cache while the project is not saved), and every send and import switches it too. The console says when it switches. New shared module `reaper/ReaComfy Cache.lua`.
- Imports copy a result that was made in another project's cache into this project's cache before placing it, so the project does not depend on another project's files.
- Settings > Cache shows one folder, this project's cache, with buttons to open it and the home cache.

### Fixed

- Import song layout brought back an older song when the last YuE2 run had a Score Output but no Song Layout node. It now asks first and says which run is newer.
- Import ComfyUI result took the first `comfy_to_reaper.json` found (this project's cache first) instead of the newest; it now takes the newest from every cache, including caches ComfyUI wrote to before a switch, and the cached-result list shows those too with the folder of each.
- Among results with the same time, this project's cache wins over the home-cache copy, so the console no longer names the home cache for a result that is also in the project.
- Clear ReaComfy cache kept deleting result files that items of the open project still played; those are kept now, and the pointer to ComfyUI's folder is no longer removed.

## [0.5.11] - 2026-12-09

### Added

- Settings > Cache (issue #17): shows the folder ComfyUI writes results to and this project's cache, with a button to open each. It says when the project is not saved yet (results then go to the home cache) and when ComfyUI is still writing to another project's cache.

### Fixed

- Import Score + ABC + Lyrics, Import external MIDI, text and video imports could bring back an older result: they took the first manifest found (this project's cache before the folder ComfyUI writes to). They now take the newest one from this project's cache, the folder ComfyUI writes to and the home cache, and the console names the file and when it was made (the time needs ComfyUI-ReaComfy 0.6.9).
- YuE2 tab: Import song layout is described as the button that imports everything; a note explains that the other buttons each bring one part, from the newest run of their own node.

## [0.5.10] - 2026-12-08

### Removed

- Mova TTS preset. The ComfyUI node is removed in ComfyUI-ReaComfy 0.6.8.

### Fixed

- Import ComfyUI result did not see a result when another project tab (or an unsaved project) was open: it looked only in the open project's cache, while ComfyUI writes to the cache of the project that last sent material (named in `REAPER_AI_CACHE/current_project.txt`). That cache is now searched too, for the manifest and for the cached-result list.

## [0.5.9] - 2026-12-08

### Added

- Mova TTS preset (`mova_tts_api.json`): Ukrainian text-to-speech with the ComfyUI node `REAPER Mova TTS` (ComfyUI-ReaComfy 0.6.7). Pick one of four voices (tetiana, mykyta, oleksa, lada) or Voice = reference to clone the selected item (type its exact words). The selected item marks where the speech goes. The first run installs Mova TTS by itself; the audio codec needs a free Hugging Face token once (accept the terms on huggingface.co/neuphonic/neucodec, paste a Read token into the preset).

### Fixed

- TTS presets (Mova TTS, ZONOS3 TTS) import the whole generated speech at its own length, from its start. Before, the result was cut to the length and offset of the selected item. Presets can ask for this with `result_length = "full"` in `AI Workflow Macros.lua`.

## [0.5.8] - 2026-12-08

### Fixed

- Send MIDI source: a velocity or note value above 127 (MIDI data bytes stop at 127; some scripts push past it) is held at 127. Before, it was written as is and YuE2 stopped with "track N has an event cut short of its data bytes" (issue #8).

## [0.5.7] - 2026-12-07

### Added

- Import song layout recreates the arrangement: an `Arrangement` folder with one track per instrument from the YuE2 style line, each with an item over the song, and a `Style: ...` item on the folder with the genre, voice and tempo. With ComfyUI's `split_vocals` on it also imports `Vocals (stem)` and `Backing (stem)` and mutes the full mix. Replacing a layout also clears the previous song audio and ABC. Needs ComfyUI-ReaComfy 0.6.6.
- When the style names no instrument, the folder gets one empty `Instrument (rename me)` track as a hint; a chord progression from the style goes to its own `Style chords:` item.
- Import song layout takes the newest layout ComfyUI wrote (project cache, home cache), not the first one found, and logs which file and which YuE2 song it used.
- Send arrangement plan: items on the Arrangement folder track itself are sent as the song-wide style (`style`), also when the folder has no part items yet, and ComfyUI adds it to the style line, so an imported song goes back with the style it came with.

## [0.5.6] - 2026-12-07

### Added

- YuE2 / Music tab: **Import song layout (sections, lyrics, chords)**. Brings a finished YuE2 song back laid out like the song template, from the ComfyUI node `REAPER Song Layout` (ComfyUI-ReaComfy 0.6.5): the song tempo and meter, sections as regions, one `Lyrics` item per sung line at the time it is sung (tinted when the timing is approximate), a `Chords` track from the ABC chord symbols, `Melody` MIDI with each syllable as a lyric event, `Ins melody`, `Chord pads` and the song audio, with bar 1 on a REAPER bar line. Asks before replacing existing regions and items.

### Fixed

- Send MIDI source: the exported `.mid` was invalid when a MIDI item carried a track name or other meta event (for example MIDI imported from a file): meta events were written without their length, so YuE2 reported "data byte where an event should begin" or "event cut short", and REAPER could not open the file. Notation events are dropped, the REAPER track name is used once, and a note that ends and starts again on the same tick keeps its order.
- Send regions as lyrics: each Lyrics item goes to the region it overlaps most, so a line sung as a pickup before its section's first bar lands in that section.

## [0.5.5] - 2026-12-06

### Added

- YuE2 / Music tab: "Import audio result" button, so the generated song can be imported without switching tabs.
- MIDI range "Track by name" with a track name field (default `Melody`): sends the melody track without selecting items.
- "Style text from" for the Arrangement folder: item notes (default), item/take name, or track name only, so REAPER's automatic take names never end up in the style.

### Changed

- Timed chords carry the project tempo and the region starts, so ComfyUI lays chords and sections on your bars (needs ComfyUI-ReaComfy 0.6.4).
- "Import Score + ABC + Lyrics" imports the ABC and lyrics as text items even when the score has no MIDI.

## [0.5.4] - 2026-11-27

### Changed

- Audio Inpaint preset follows the rebuilt node in ComfyUI-ReaComfy 0.6.3: Amount defaults to 1.0 (full removal), new Output choice (`removed` plays only what was taken out), clearer help texts. If the launcher remembered your old Audio Inpaint values, press "Reset to defaults" once.

## [0.5.3] - 2026-11-27

### Added

- Launcher presets with controls for the remaining ComfyUI-ReaComfy nodes: `eq_match_api.json`, `dynamic_eq_match_api.json`, `room_match_api.json` (these three use a reference item sent with "Send reference audio"), `voice_leveler_api.json`, `clearvoice_enhance_api.json`, `clearvoice_super_resolution_api.json`, `audio_inpaint_api.json` and `lavasr_api.json`. They need ComfyUI-ReaComfy 0.6.1.
- ZONOS3 Speech Edit: "Unchanged words" option. By default the original recording is kept outside the fixed words.
- Launcher: a preset can show a short note (`note` in AI Workflow Macros.lua), and a choice can map its labels to node values (`values`, e.g. on/off).

## [0.5.2] - 2026-11-26

### Fixed

- Every workflow started from the ReaComfy launcher failed with `attempt to concatenate a nil value (local 'root')`. The helper scripts now locate the package folder from their own file path instead of the running action.

### Added

- `zonos3_speech_edit_api.json` preset (ZONOS3 Speech Edit): fixes a slip of the tongue in the selected item. Macros for the corrected and original text, language, the part to regenerate (found from the texts or the REAPER time selection), seed and variation. The preset always glues the item, whatever the input setting.
- Launcher: a preset can force its input preparation (`input_mode` in AI Workflow Macros.lua), and a choice macro can read the REAPER time selection inside the selected item (`time_selection`).
- `nemotron_reuse_api.json` preset (NVIDIA Nemotron RE-USE speech enhancement) with amount, bandwidth extension and chunk macros.
- `zonos3_tts_api.json` preset (ZONOS3-Mini TTS): clones the voice of the selected item; macros for text, language (Ukrainian by default), emotion and strength, pace, projection, mood, read/chatty, liveliness, accent and strength, character preset, seed, pause between lines. ZONOS3 is installed and started automatically by the ComfyUI node; no server to launch.
- These presets need ComfyUI-ReaComfy 0.6.0 or newer.

## [0.5.1] - 2026-11-26

### Changed

- Workflow Launcher redesigned with tabs: **Workflow** (send, preset, parameters, run, import), **YuE2 / Music**, **Video** and **Settings**. The Workflow tab is always the one shown at launch; the other sections no longer open all at once.
- Consistent button colours by role: orange sends data to ComfyUI, green imports results, blue runs the workflow, red deletes, grey for utilities. Send and import groups are labelled, and every button has a hover tooltip.
- A status line at the bottom of the launcher shows the last action, errors and a running timer while a ComfyUI job is in progress (previously only in the REAPER Console).
- Workflow parameters are remembered per preset between sessions, with a **Reset to defaults** button.
- Video track settings moved to the Video tab.

### Fixed

- Preferences were written to REAPER's extstate file on every frame (~20 writes per frame); they are now written only when a value changes.
- An empty required parameter closed the launcher without running anything; the launcher now stays open, highlights the field and names it in the status line.
- The **Cancel** button inside the Workflow section closed the whole launcher; removed (the window close button remains).
- A failed Send/Import action no longer closes the launcher, so the error stays visible.
- Removed unused launcher actions for regions, MIDI, chords and arrangement (the standalone scripts are unchanged).
- Preset labels from files ending in `_API.json` no longer show the suffix.

## [0.5.0] - 2026-11-26

### Added

- `REAPER Voice Isolator (Inworld)` ComfyUI node: separates the foreground voice from noise, music and background with Inworld Voice Isolator (Apache-2.0, 48 kHz). Offline and streaming (realtime) models, strength blend, per-channel or mono processing, `voice` and `background` outputs.
- `voice_isolator_api.json` workflow preset with a strength macro in the launcher.
- The ComfyUI nodes are packaged as a standalone custom-node repository (`ComfyUI-ReaComfy`) with `pyproject.toml` for the Comfy Registry, `requirements.txt`, LICENSE and tests.

### Changed

- Cross-platform paths: all REAPER scripts now join paths with `/`, which REAPER and Lua accept on Windows, macOS and Linux. The user cache falls back to `HOME` when `USERPROFILE` is not set, and absolute POSIX paths are recognised.
- The default bridge Python is `python3` on macOS/Linux and `python` on Windows.
- Video export runs FFmpeg directly on macOS/Linux (PowerShell only on Windows) and looks for FFmpeg in REAPER `UserPlugins` and common Homebrew/system locations.
- The Python bridge looks for FFmpeg in the REAPER resource folder on all three platforms.
- Removed the machine-specific `G:\pinokio` path from the node documentation.
### Included from the former Unreleased section

- Added optional **Choose cached result when importing** mode. It lists recent cached ComfyUI audio files with timestamps, allowing a specific iteration (or several selected files) to be imported without pulling in results from later runs.
- Replaced the text-based cached-result selector in the ReaImGui launcher with a checkbox table, including multi-selection for stem imports.
- Track imports now use only the configured track name; output labels remain on takes, and a new track with the same base name is created when the destination position is occupied.
- Fixed reuse of multiple same-named output tracks: each selected result now searches all free tracks in the group before creating another one.
- Added `REAPER Dynamic Voice Match`, a voice-focused time-varying EQ match with voice gating, temporal smoothing, and limited correction for interview/lavalier recordings.
- Added `REAPER Dynamic Voice Leveler`, an offline voice-dynamics stabilizer with gating, attack/release smoothing, correction limits, and peak safety.
- Added `REAPER Reference Input` for separate target/reference audio workflows; the Send reference action now preserves the target path and writes `reference_path`.
- Added optional `REAPER Output` resampling. It is disabled by default; when enabled, choose 44100, 48000, or 96000 Hz.
- Fixed ComfyUI execution caching for `REAPER Input` and `REAPER Reference Input`: changing the REAPER manifest now invalidates the cached audio result.
- Moved Send reference audio into the main Direct ComfyUI Bridge and moved Import Video Output next to the other import controls.
- The main audio bridge button now reflects the selected input mode: direct source transfer or temporary Glue export.
- Added **Selected track** as a return destination and improved source-position fallback when a stale bridge status manifest lacks the original item position.
- Additional host-specific setup guidance and broader platform testing.

## [0.4.4] - 2026-10-18

### Fixed

- Guarded text import against corrupted edit-cursor values and out-of-range subtitle timestamps that could freeze REAPER.

## [0.4.3] - 2026-10-18

### Fixed

- Text importer now verifies created REAPER objects, selects imported items, and moves the edit cursor to the imported range for immediate visibility.

## [0.4.2] - 2026-10-18

### Fixed

- Fixed invalid Lua path escaping in `ReaComfy - Import Text Output.lua`, which prevented the script from loading.

## [0.4.1] - 2026-10-16

### Fixed

- Added a compatibility shim for ClearVoice with librosa 0.11+, restoring the removed `librosa.util.normalize` API without downgrading ComfyUI dependencies.

## [0.4.0] - 2026-10-15

### Added

- `REAPER Text Output` for exporting SRT/VTT/plain text from ComfyUI.
- REAPER import as note items, project regions, or markers.
- Importer button in the main launcher bridge block.
- Clear separation between text output import and audio result import.
- Multi-output audio import support for stem workflows.

## [0.3.0] - 2026-09-20

First public release after three development iterations.

### Added

- ReaComfy workflow launcher with resizable ReaImGui interface and persistent setup.
- API workflow presets with refresh support, macro controls, additional workflow folders, and editable ComfyUI host URL.
- Audio bridge for original-source and glue workflows, WAV/FLAC output, 48 kHz conversion, source-position return, lanes, tracks, and multi-output imports.
- Direct `REAPER Input` and `REAPER Output` nodes for editable ComfyUI pipelines.
- Video source transfer and FFmpeg export from a REAPER time selection or cutscene item.
- Configurable video and cutscene track names.
- `REAPER Video Input` outputs for path, native ComfyUI video, Woosh video, PrismAudio images, and FPS, with optional frame-duration limiting.
- Frame-duration limiting is opt-in; full-duration frame extraction is now the default for compatibility with existing video pipelines.
- Added `REAPER EQ Match`, a reference-based STFT/iSTFT correction node for controlling excessive spectral emphasis in cloned voices.
- Fixed multi-output node exchange: all `REAPER Output` files from one job are now imported, while stale files from previous jobs are ignored through per-job manifests.
- Video output import back to the REAPER timeline.
- YuE2 source export for lyrics, regions, MIDI, chords, arrangement plans, and reference audio.
- Multi-track MIDI export, section markers, chord-only ABC generation, score output, MIDI output, and score import.
- Cache cleanup and project-local cache manifests.
- Cross-platform path resolution and user configuration without personal workflow paths in the release package.
- Node descriptions and README documentation for inputs, outputs, workflow contracts, and custom presets.

### Fixed

- Windows path handling for spaces, Unicode, parentheses, and nested project folders.
- Stale manifest/result selection and cache collisions between consecutive jobs.
- Long chord and arrangement items spanning multiple REAPER regions.
- Return placement and timing for source-position imports.
