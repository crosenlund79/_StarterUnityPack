# Optional modules (pack-managed)

Modules are never installed automatically. Each is independent (no module needs another), has its own assembly definition under `Assets/FrogBox/<Module>/`, works with Built-in, URP and HDRP, and degrades gracefully: missing assets, files or audio log a warning and gameplay continues.

```powershell
pwsh -File .frogbox/scripts/update-pack.ps1 -Module perf-overlay,audio-volume -DryRun   # preview
pwsh -File .frogbox/scripts/update-pack.ps1 -Module perf-overlay,audio-volume
pwsh -File .frogbox/scripts/update-pack.ps1 -RemoveModule perf-overlay                  # unmodified files only
```
(First install from a pack checkout: `install.ps1 -Target <repo> -Module ...`; list with `install.ps1 -ListModules`.)
Installing adds C# files only - no packages, scenes, settings or assets. Unity compiles them the next time the project opens; run `check.ps1` afterwards.

| Module | Folder | API | Persists to |
| --- | --- | --- | --- |
| `graphics-presets` | `GraphicsPresets` | `FrogBoxGraphics` | PlayerPrefs `FrogBox.Graphics.*` |
| `perf-overlay` | `PerfOverlay` | `FrogBoxPerfOverlay.Visible` | - |
| `audio-volume` | `AudioVolume` | `FrogBoxAudio`, `FrogBoxAudioSource` | PlayerPrefs `FrogBox.Audio.*` |
| `audio-loader` | `AudioLoader` | `FrogBoxAudioLoader` | - (session cache) |
| `settings` | `Settings` | `FrogBoxSettings` | `persistentDataPath/settings.json` |

Namespaces: `FrogBox.<Module>` (e.g. `using FrogBox.AudioVolume;`). If game code uses its own assembly definition, add a reference to `FrogBox.<Module>`; code in the default `Assembly-CSharp` sees modules automatically.

## graphics-presets
Presets are the project's own Quality levels (Project Settings > Quality), so each pipeline keeps its per-level assets. The module never creates or edits Quality levels.
`FrogBoxGraphics.PresetNames`, `SetPreset(index|name)`, `NextPreset()`, `SuggestPreset()` (hint only), `VSync`, `TargetFrameRate`, `SetDisplay(w, h, FullScreenMode)`, `ResetToDefaults()`, event `Changed`. Saved choices are applied before the first scene loads.

## perf-overlay
F9 toggles FPS, frame time, worst frame, memory, resolution, vSync, quality level, pipeline and GPU (draw calls/batches in Editor and Development builds). IMGUI, created automatically after the first scene loads, hidden by default. Works with the Input Manager, the Input System package, or both. Strip from a build with the scripting define `FROGBOX_PERF_OVERLAY_DISABLE`.

## audio-volume
Channels: `Master, Music, Sfx, Ui, Voice, Ambience` (linear 0..1, default 1).
- Master always drives `AudioListener.volume` (and `Muted`).
- Other channels: add `FrogBoxAudioSource` (channel + base volume) to an AudioSource, or use `FrogBoxAudio.PlayOneShot(source, clip, channel)` on untagged sources (null clip/source is ignored); or call `FrogBoxAudio.BindMixer(mixer)` to drive exposed mixer parameters named `MusicVolume`, `SfxVolume`, ... (format configurable). Bound channels are not applied to sources again.
`GetVolume`, `SetVolume(channel, v, save)`, `Muted`, `ResetToDefaults()`, event `VolumeChanged`.

## audio-loader
`FrogBoxAudioLoader.Load("music/theme", clip => { ... }, fallbackClip)` looks in order:
1. `custom/audio/` - in the Editor at the project root (outside `Assets/`, not imported), in Windows/Linux/macOS builds next to the executable. Drop or replace files there without rebuilding (restart the game).
2. `Assets/StreamingAssets/Audio/`
3. `Assets/Resources/Audio/`
4. the fallback clip (may be null).
Formats: `.ogg`, `.wav`, `.mp3`. Results are cached for the session (`ClearCache`). The callback always runs once, possibly with `null`; callers must accept that. Requires the built-in modules *Audio* and *Unity Web Request Audio* (enabled by default).

## settings
`FrogBoxSettings.SetInt("difficulty", 2); FrogBoxSettings.Save();` - `Get/Set` String/Int/Float/Bool, `Has`, `Remove`, `DeleteAll`, `Reload`, event `Changed`. Saves atomically; unsaved changes are written on quit. A corrupt file is copied to `settings.json.corrupt` and defaults are used.

## Removing or customizing
Prefer wrapping a module from game code over editing it: edited module files are reported as conflicts on upgrade. `-RemoveModule` deletes only unmodified files (with their `.meta`).
