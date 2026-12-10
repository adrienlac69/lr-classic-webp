# Changelog

## [1.3.1] — 2026-12-10 — Fix: export dialog crash after typing a value

### Root cause (corrects the v1.2.x → v1.3.0 diagnosis)
The `bad argument #3 to '?' (number expected, got string)` crash is a bug
in the plugin code, present since v1.0.0, not a corruption of LR's
persisted state. The Quality and Method `f:edit_field` controls had no
`min` / `max` / `precision`, so they were text fields: a typed value was
stored as a string (`"85"`). LR persists it with the last-used export
settings, and on the next opening the `f:slider` bound to the same key
receives a string and the dialog fails to construct. The identifier bump
of v1.3.0 only reset the persisted state; the crash came back as soon as
a user typed a value. Reported by a user on LR Classic 16.0.1 / macOS
15.8.4 ("worked once, second time this error", value typed in Quality).

### Fixed
- `WebPExporter.normalizeSettings()` converts persisted numeric settings
  (`webp_quality`, `webp_method`, `webp_max_width`, `webp_max_height`)
  back to clamped integers. Called in `startDialog` and at the top of
  `sectionsForTopOfDialog`, before any control is built: users already
  stuck on v1.3.0 recover by installing v1.3.1 over it, without a new
  identifier.
- Quality and Method edit fields are now numeric (`min`, `max`,
  `increment = 1`, `precision = 0`); the Quality slider is `integral`.
- `WebPExporter.parseNumber()` accepts a comma decimal separator
  (`"80,5"`). Before, `tonumber` returned nil and the export silently
  fell back to quality 80.

### Other changes
- `Info.lua` VERSION → `{ 1, 3, 1, 0 }`; identifier unchanged
  (`com.photo-toolbox.webp-export-v2`, rule 1.1 of the release checklist).
- Update checker `current` → `"1.3.1"`.
- `docs/RELEASE_CHECKLIST.md`: new hard rule 1.8 and smoke-test step
  "type a value, export, reopen the dialog".

## [1.3.0] — 2026-05-08 — Plan E: new plugin identifier (clean slate)

### Why
v1.2.4 reverted the Lua sources byte-identically to the working v1.1.2
baseline, yet still crashed at the click of File → Export with the
same `bad argument #3 to '?' (number expected, got string)`. Diagnostic
performed with the user (find on `~/Library`, no plugin-specific files
surfaced) confirmed the crash is **not in our code** — it is in the
property-table state Lightroom Classic persists per plugin
identifier (in the catalog file and/or
`com.adobe.LightroomClassicCC7.plist`). The five v1.2.x attempts
wrote keys/values that LR carries forward across uninstall/reinstall
and that even the v1.1.2 dialog cannot read back.

### Fix
The plugin identifier is bumped from
`com.photo-toolbox.webp-export` to `com.photo-toolbox.webp-export-v2`.
Lightroom treats this as a brand-new plugin, with zero persisted
state to inherit. Code stays at the v1.2.4 baseline (= v1.1.2 stable).

### User-visible impact
- Plug-in Manager will list two entries for users who already had a
  v1.2.x install: the legacy "Photo Toolbox WebP Export" (broken,
  cannot be repaired in place) and the new one of the same name.
  Users should remove the legacy entry manually after installing
  v1.3.0.
- File → Export → WebP service should now render the dialog cleanly
  on a first-time install of v1.3.0.

### Other changes
- `Info.lua` VERSION → `{ 1, 3, 0, 0 }`.
- `Info.lua` `LrToolkitIdentifier` → `com.photo-toolbox.webp-export-v2`.
- Update checker `current` → `"1.3.0"`.

### Path forward
Same as v1.2.4: features lost (LR-native resize UI, file naming
template, TIFF intermediate guarantee) will be reintroduced one at a
time on a v1.3.x track, each one tested in LR Classic before merge.

## [1.2.4] — 2026-05-08 — Plan D: full revert of Lua sources to v1.1.2 stable base

### Fixed
- v1.2.0 / v1.2.1 / v1.2.2 / v1.2.3 all crashed with the same
  `bad argument #3 to '?' (number expected, got string)` at the click
  of File → Export. Each hotfix removed one suspected cause:
  - v1.2.1: removed `LR_*` preset-field defaults
  - v1.2.2: removed `LrView.bind { transform = ... }` callbacks
  - v1.2.3: removed `allowFileFormats` / `allowColorSpaces` restrictions
  None unblocked the dialog. The remaining novelties (new
  `exportPresetFields` keys for resize/naming, new `f:popup_menu` and
  `f:edit_field` widget configurations with `min/max/precision`,
  `buildResizeArgs` / `buildOutputName` consumers) are too
  intertwined to bisect on a live user, so this release performs a
  **full revert** of the three Lua sources to the v1.1.2 baseline
  that worked.
- `ExportDialog.lua`, `ExportServiceProvider.lua`, `WebPExporter.lua`
  restored verbatim from `git show v1.1.2 -- <file>`. Strings files
  (`en.lua` / `fr.lua`) keep their v1.2.x-added keys, harmlessly
  unused by the reverted dialog.

### Removed (temporarily)
- LR-native resize UI (Long edge / Short edge / Width / Height /
  Width & Height fit). Reverts to the v1.1.2 model: `webp_resize`
  checkbox + `webp_max_width` + `webp_max_height` (0 = auto).
- File naming template (Original / Original + suffix). Reverts to
  fixed `<base>.webp` output naming.
- TIFF intermediate format guarantee. Reverts to whatever LR's
  preset state contains.
- Defensive `logger:warn` and `croppedDimensions` probe (lived only
  in the v1.2.x WebPExporter).

### Other changes
- `Info.lua` VERSION → `{ 1, 2, 4, 0 }`.
- Update checker `current` → `"1.2.4"` (v1.1.2 had a stale `"1.1.0"`
  hardcoded; bumped so the bezel doesn't loop on freshly installed
  v1.2.4).

### Path forward
- v1.3.0 will reintroduce the new resize UI and file-naming template
  on top of this stable base, one feature at a time, with each one
  validated in LR Classic before merge to avoid another four-hotfix
  death march.

## [1.2.3] — 2026-05-08 — Hotfix: drop format/colorSpace allow-lists

### Fixed
- v1.2.2 still crashed with the same `bad argument #3 to '?'` at the
  click of "Export". Removing the `LR_*` defaults (v1.2.1) and the
  transform-bindings (v1.2.2) was not enough. The remaining v1.2.x
  novelty in the service config is the pair
  `allowFileFormats = { "TIFF" }` + `allowColorSpaces = { "sRGB" }`.
  These collide with property-table values LR persists across plugin
  uninstall/reinstall (preset state is keyed by plugin identifier
  `com.photo-toolbox.webp-export`, not by version). Users who exported
  on v1.1.x have a stored `LR_format = "JPEG"` that is now outside the
  allow-list, and LR's binding layer surfaces the rejection as a
  generic Lua type error during dialog construction.
- Both allow-lists removed. LR will now render in whatever format the
  user's preset specifies (or LR's own default).

### Trade-off
- The TIFF intermediate guarantee from v1.2.0 is **temporarily lost**.
  Some users may again see a JPEG intermediate, which can produce mild
  artefacts in the final WebP. The defensive `logger:warn` in
  `WebPExporter.lua` still flags non-TIFF intermediates so we can
  measure the impact in the field.
- A v1.2.4+ will restore the TIFF guarantee through a different
  mechanism (e.g., setting `LR_format` programmatically inside
  `processRenderedPhotos` before `waitForRender`, or warning the user
  in the dialog rather than restricting at the service-config layer).

### Other changes
- `Info.lua` VERSION → `{ 1, 2, 3, 0 }`.
- Update checker `current` → `"1.2.3"`.

## [1.2.2] — 2026-05-08 — Hotfix: remove anonymous-function bindings in dialog

### Fixed
- v1.2.1 still crashed at the click of "Export" with the same
  `bad argument #3 to '?' (number expected, got string)` even after
  removing the LR_* preset-field defaults. Root cause is the new
  conditional `visible` / `enabled` bindings in `ExportDialog.lua`
  built via `LrView.bind { key = ..., transform = function(v) ... end }`:
  the `transform` callback is the anonymous function ('?') the error
  message refers to, and some LR Classic builds reject the derived
  binding outright during dialog construction.
- Removed the two `LrView.bind { transform = ... }` blocks:
  - Resize secondary edge edit_field is always rendered (was conditionally
    `visible` only when constraint == "fitBoth"). It is still ignored by
    `buildResizeArgs` unless the user picks "Width & Height (fit)".
  - File-naming suffix label + edit_field are always enabled (were
    conditionally enabled only when template == "suffix"). The suffix is
    still ignored by `buildOutputName` unless template == "suffix".
- Slight UX cost (two controls always visible/enabled instead of
  contextually shown) accepted in exchange for crash-free dialog. Will
  reintroduce contextual visibility via a different mechanism in a
  future release.
- Update checker: `current` bumped to `"1.2.2"`.

## [1.2.1] — 2026-05-08 — Hotfix: defensive export preset fields

### Fixed
- v1.2.0 crashed at the moment the user clicked "Export" with
  `bad argument #3 to '?' (number expected, got string)` before the
  export dialog could even open. Root cause: the `LR_format` /
  `LR_export_bitDepth` / `LR_tiff_compressionMethod` defaults seeded in
  `exportPresetFields` use SDK constants that vary across LR Classic
  builds and triggered Lua type errors during preset
  serialization/restoration.
- Removed those four `LR_*` preset-field defaults. The TIFF intermediate
  format is still enforced by `allowFileFormats = { "TIFF" }` (a hard
  binding restriction at LR's level, not an opt-out default), and
  `allowColorSpaces = { "sRGB" }` keeps color-space coherence. The
  defensive `logger:warn` if the rendered file is not TIFF stays in
  place as a safety net.
- Update checker: `current` bumped to `"1.2.1"` so freshly installed
  v1.2.1 does not loop on the bezel notification.

## [2026-05-08] — Release fix v1.2.0

### Fixed
- ZIP distribué resynchronisé avec `Info.lua` v1.2.0 (le ZIP en production
  contenait encore `v1.1.0.1` car il avait été uploadé avant le merge du
  bump de version). Asset `photo-toolbox-webp-v1.2.0.zip` + `checksum.txt`
  remplacés sur la release GitHub via `gh release upload --clobber`.
- SHA256 mis à jour dans `photo-toolbox/lib/plugin-config.ts`
  (`c9603711d0d004cf77bf630563214e054030fe1179db1216fcc43646ff5c24e5`).
- `plugin-config.ts` : `version`, `downloadUrl` et `checksumUrl` bumpés
  de `1.1.2` à `1.2.0`.

## [1.2.0] — 2026-05-08 — Quality fix + Resize UX + File naming

### Fixed
- **P0 quality:** intermediate render format forced to TIFF (sRGB, 8-bit, uncompressed)
  to eliminate double lossy compression (`LR → JPEG → cwebp` → artefacts and oversized WebP).
  Implemented via `allowFileFormats = { "TIFF" }`, `allowColorSpaces = { "sRGB" }`, and
  `LR_*` defaults in `exportPresetFields`. Defensive non-blocking `logger:warn` if the
  intermediate file is ever not TIFF.

### Changed
- **Resize UI** rewritten to match Lightroom Classic's native model:
  checkbox "Resize to fit" + constraint popup (`Long edge` / `Short edge` / `Width` /
  `Height` / `Width & Height (fit)`) + primary edge value (+ secondary when "fit").
  Removes the previous unintuitive "0 = auto" two-field model.
- `WebPExporter.buildResizeArgs(props, photoW, photoH)` resolves `longEdge` / `shortEdge`
  from the photo's cropped dimensions (`getRawMetadata("croppedDimensions")`).

### Added
- **File naming template:** `Original filename` (default) or `Original + suffix`,
  with `WebPExporter.buildOutputName(originalLeaf, props)` and a strict suffix whitelist.
- Localization (EN + FR) for all new dialog labels under `$$$/WebP/Dialog/...`.

### Security
- Strict whitelist on `namingSuffix` (`gsub("[^%w%-_]", "")`); suffix never reaches the
  shell directly — only flows into `dstPath`, which is quoted in `buildCommand`.
- Resize primary/secondary clamped to `[1, 65535]` and injected via `string.format("%d", ...)`.
- Enum whitelisting on `resizeConstraint` (`VALID_CONSTRAINT`) and `namingTemplate`
  (`VALID_TEMPLATES`) — invalid values fall back to safe defaults.

## [1.1.0] — 2026-04-09

### Added
- **Resize output in pixels:** max width / max height fields with aspect ratio preservation (0 = auto)
- **Update checker:** calls `www.photo-toolbox.fr/api/plugin/latest` on export dialog open, shows bezel notification when a newer version is available
- Silent on network errors (double `LrTasks.pcall`)
- Bundled `JSON.lua` (rxi/json.lua, MIT license) for JSON decoding

### Changed
- Plugin version bumped from 0.1.0 to 1.1.0 in `Info.lua`
- Production `.lrplugin` now synced with `.lrdevplugin` (includes JSON.lua + update checker + resize)

## [1.0.0] — 2026-04-07 — M1 Core Export Plugin

### Added
- `Info.lua` — plugin registration (SDK 14.x, min 6.0, identifier `com.photo-toolbox.webp-export`)
- `ExportServiceProvider.lua` — export service with 5 preset fields (quality, preset, method, lossless, metadata)
- `ExportDialog.lua` — full UI with slider, popup menus, checkbox for all export options
- `WebPExporter.lua` — core conversion engine calling bundled cwebp binary
- cwebp 1.4.0 binaries: macOS arm64 (2.5 MB) + Windows x64 (726 KB)
- Localization strings: English and French
- Progress bar with cancel support during batch export
- Landing page at `/lightroom-plugin` with download CTA and feature grid
- `INSTALL.md` with setup instructions and troubleshooting guide
- Distribution via GitHub Releases (ZIP + SHA256 checksum)

### Security
- Input validation: preset and metadata values checked against whitelists
- Numeric ranges clamped: quality (0–100), method (0–6)
- Windows path handling: forward slashes converted to backslashes in `buildCommand()`
- Logger outputs filenames only (`LrPathUtils.leafName`), not full paths containing usernames
