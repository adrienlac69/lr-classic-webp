# CLAUDE.md — Photo Toolbox WebP Export Plugin

## Goal
Lightroom Classic export plugin that converts photos to WebP format using bundled `cwebp` binaries. Supports lossy/lossless compression with full control over quality, preset, method, and metadata options.

## Stack
- **Language:** Lua 5.1 (Lightroom SDK runtime)
- **SDK:** Lightroom Classic SDK 14.x
- **Binary dependency:** `cwebp` 1.4.0 from libwebp (bundled per-platform)
  - macOS: arm64
  - Windows: x64
- **Plugin format:** `.lrdevplugin` (development) / `.lrplugin` (production)
- **Web:** Next.js + Tailwind (landing page in `site/`)

## Owner
Adrien Lacour / Photo Toolbox

## Current Milestone
**M2 IN PROGRESS — Photo Toolbox integration** (last updated 2026-12-11, plugin v1.3.1)

Done: Vercel hosting, update checker, v1.3.1 stability fix (export dialog crash).
Code base = v1.1.2 model since v1.2.4: `webp_resize` checkbox + max width/height (0 = auto),
fixed `<base>.webp` naming, intermediate format left to LR's export settings.
Next (v1.3.x track, one feature per release, each smoke-tested in LR Classic):
reintroduce LR-native resize UI, file naming template, TIFF intermediate guarantee
(programmatic, inside `processRenderedPhotos`, see RELEASE_CHECKLIST 1.2); then output
folder picker, batch progress, complete localization, branded icon

## Known Issues
_None open._
- Resolved in v1.3.1 (released 2026-12-11): export dialog crash `bad argument #3 to '?'
  (number expected, got string)`. Real cause: Quality/Method `edit_field` stored typed text as
  a string, read back by the slider on the next opening (bug since v1.0.0; the v1.3.0
  identifier bump had only reset the state). Persisted strings are repaired by
  `WebPExporter.normalizeSettings()`. See CHANGELOG 1.3.1 and RELEASE_CHECKLIST rule 1.8.

## Binaries
- `cwebp` 1.4.0 bundled in `bin/mac/cwebp` and `bin/win/cwebp.exe`
- Downloaded from official Google libwebp releases

## Conventions
- Always use `local` for variables — no globals except LR SDK imports
- Use `LrTasks` for all async operations (file I/O, shell exec)
- Use `LrLogger("WebPExport")` for debug logging — log filenames only, never full paths
- Use `LrPathUtils` for all path manipulation (never raw string concat)
- Validate all user inputs against whitelists before shell concatenation
- Intermediate render format: not enforced today. Never declare `allowFileFormats` /
  `allowColorSpaces` (RELEASE_CHECKLIST 1.2); a TIFF guarantee must be set programmatically
  inside `processRenderedPhotos`
- Numeric settings: read through `WebPExporter.parseNumber()`; every numeric key listed in
  `NUMERIC_SETTINGS` (repaired before the dialog is built); every numeric `f:edit_field`
  declares `min`, `max`, `increment`, `precision` (RELEASE_CHECKLIST 1.8)
- Resize values clamped to `[0, 16383]` after `math.floor` (0 = auto)
- Plugin identifier: `com.photo-toolbox.webp-export-v2` since v1.3.0 — never bump it again
  without following RELEASE_CHECKLIST section 6
- Naming: `photo-toolbox-webp.lrdevplugin` (dev) → `photo-toolbox-webp.lrplugin` (prod)

## Project Structure
```
photo-toolbox-webp.lrdevplugin/
├── Info.lua                  # Plugin metadata & registration
├── ExportServiceProvider.lua # Export service entry point
├── ExportDialog.lua          # UI for export settings
├── WebPExporter.lua          # Core cwebp invocation logic + resize
├── JSON.lua                  # JSON decoder (rxi/json.lua, MIT)
├── bin/
│   ├── mac/cwebp             # macOS arm64 binary (cwebp 1.4.0)
│   └── win/cwebp.exe         # Windows x64 binary (cwebp 1.4.0)
├── resources/
│   └── icon.png              # Plugin icon (24x19)
└── strings/
    ├── en.lua                # English strings
    └── fr.lua                # French strings
```

## Distribution
- **Distribution method:** GitHub Releases only (no ZIP in repo)
- **Latest release:** [v1.3.1](https://github.com/adrienlac69/lr-classic-webp/releases/tag/v1.3.1) (2026-12-11)
- **Release workflow:** RELEASE_CHECKLIST section 4 (`gh release create --target main` with ZIP +
  checksum). Run it from the maintainer's machine: cloud Claude Code sessions cannot push tags
  or create releases (HTTP 403)

## Release Discipline
**Before any PR touching `Info.lua`, `ExportServiceProvider.lua`, `ExportDialog.lua`, or `WebPExporter.lua`: read [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md).** Five broken releases in a row (v1.2.0–v1.2.4) and a forced identifier bump to v1.3.0 codified the rules there. Skipping the manual LR Classic smoke test is what burned us.

## Build & Test
- **Dev install:** Symlink or copy `.lrdevplugin` folder into LR Classic plugin directory
- **macOS:** `~/Library/Application Support/Adobe/Lightroom/Modules/`
- **Windows:** `%APPDATA%\Adobe\Lightroom\Modules\`
- **Logs:** Check `~/Library/Logs/Adobe/Lightroom/LrClassicLogs/` or LR plugin manager log
- **Lua syntax check:** `luac -p *.lua` (requires lua5.1)
- **Package release:** ZIP the `.lrplugin` folder, generate SHA256 checksum, upload via `gh release create`
