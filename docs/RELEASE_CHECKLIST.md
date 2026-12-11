# Release Checklist

Pre-merge checks for every PR that touches `Info.lua`, `ExportServiceProvider.lua`, `ExportDialog.lua`, or `WebPExporter.lua`. Skipping items here cost us five broken releases (v1.2.0 → v1.2.4) before we shipped v1.3.0 with a clean slate.

---

## 1. The hard rules (never break these)

These rules are written in blood. Every one of them was discovered by a crash on a published release.

### 1.1 Never change `LrToolkitIdentifier` of a working release

Lightroom Classic persists each export service's property table **per identifier**, inside the user's catalog and/or `com.adobe.LightroomClassicCC7.plist`. The state survives uninstall/reinstall. Once your identifier has been on a release that wrote to that state, you cannot recover from a corrupted state without bumping the identifier.

- If a release introduces new `exportPresetFields` keys with non-trivial defaults: keep the identifier stable, add the keys, document them, and ship.
- If a release breaks something inside the persisted state and rolling back the code does not unstick the dialog: bump `LrToolkitIdentifier` (e.g. `…-v2`, `…-v3`).
- An identifier bump tells users "two entries will appear in Plug-in Manager — remove the old one." Worth it once. Not casually.

### 1.2 Never declare `allowFileFormats` / `allowColorSpaces` on an established service

These two `exportServiceProvider` fields filter LR's allowed values for the user. If a previously persisted preset has `LR_format = "JPEG"` and the new code declares `allowFileFormats = { "TIFF" }`, LR's binding layer raises a generic Lua type error during dialog construction (`bad argument #3 to '?' (number expected, got string)`) and the dialog never renders.

If you need to enforce a specific format, do it programmatically inside `processRenderedPhotos` (override `LR_format` on the rendition settings before `waitForRender`), not at the service-config layer.

### 1.3 Avoid `LR_*` defaults in `exportPresetFields`

Constants like `LR_export_bitDepth`, `LR_tiff_compressionMethod` accept different shapes across LR Classic SDK builds (number vs string, prefixed vs unprefixed enums). Seeding them as `{ key = "LR_*", default = … }` defaults is brittle: if LR rejects the type during preset serialization, the dialog fails to construct. Same error signature as 1.2.

If you need to nudge LR's render settings, do it programmatically inside `processRenderedPhotos`.

### 1.4 No `LrView.bind { transform = function(...) end }` for `visible` / `enabled`

The `transform` is an anonymous function. Some LR Classic builds reject derived bindings via transform callbacks during dialog construction and surface the rejection as the same generic Lua type error.

If you need contextual visibility:
- Render the controls always, gate the runtime behaviour in the export pipeline (`buildResizeArgs` / `buildOutputName`-style consumer logic).
- Or use `f:place_dynamic` to switch entire branches of the layout tree based on a property.
- Or split the row into multiple rows, each with simple `enabled = bind "key"` (boolean property, no transform).

### 1.5 Lua 5.1 strict, no globals

- Every variable / function / constant: `local`.
- The only globals expected are LR SDK imports (`LrView`, `LrTasks`, etc.) and `_PLUGIN`.
- Run `luac -p *.lua` locally if you have lua5.1 installed; if not, at least eyeball the diff for accidental missing `local`.

### 1.6 Logging hygiene

- All paths logged via `LrPathUtils.leafName(...)` only (no full paths — they contain usernames / PII).
- Use the existing `LrLogger("WebPExport")` instance; do not create new loggers.

### 1.7 Shell argument hygiene

Every value that flows into a `LrTasks.execute` command must be one of:
- A whitelist-validated enum (`VALID_PRESETS`, `VALID_METADATA`, `VALID_CONSTRAINT`, `VALID_TEMPLATES`).
- A number clamped to a known range and injected via `string.format("%d", n)` after `math.floor`.
- A user-supplied string passed through a strict character whitelist (`gsub("[^%w%-_]", "")`) before reaching the path or the command line.

No raw concatenation of user input into a shell command. Ever.

### 1.8 Every numeric `f:edit_field` declares `min`, `max`, `precision`

An `f:edit_field` without `min` / `max` / `precision` is a text field: a typed value is stored as a **string**. LR persists it, and on the next opening any `f:slider` bound to the same key fails with `bad argument #3 to '?' (number expected, got string)`. This, not a corrupted state, was the real cause of the v1.2.x crashes and of the v1.3.0 user report fixed in v1.3.1.

- Numeric fields: always `min`, `max`, `increment`, `precision`.
- Never trust persisted values: `WebPExporter.normalizeSettings()` repairs numeric keys before the dialog is built. Any new numeric `exportPresetFields` key must be added to its `NUMERIC_SETTINGS` table.

---

## 2. Manual smoke test in LR Classic — before merge

Plugin behaviour is not testable in CI. Every PR that touches the four core Lua files **must** be smoke-tested locally. Open the `.lrdevplugin` from this repo in LR Classic Plug-in Manager (Add → select the dev folder; do not zip first), then:

- [ ] Plug-in Manager loads the plugin without an error dialog.
- [ ] Plug-in Manager shows the expected version (matches `Info.lua` `VERSION` table).
- [ ] File → Export → choose the WebP service.
- [ ] **Export dialog renders without error.** This is the first line that broke v1.2.0–v1.2.4.
- [ ] **Type a value** (not the slider) in Quality and in Method, export, close, then reopen File → Export: the dialog must render and show the typed values. This is the case that broke v1.0.0 → v1.3.0.
- [ ] Upgrade path: with a state already broken by the previous release (dialog crashing), install the new version over it: the dialog must render.
- [ ] Run an actual export on:
  - A landscape photo.
  - A portrait photo.
  - A batch of 5+ photos.
- [ ] Output `.webp` files exist, open in a viewer, and show the expected resize/quality.
- [ ] `~/Documents/LrClassicLogs/WebPExport.log` shows no `ERROR` entries from this run.

If any item fails: fix in the PR or close it. Do **not** merge expecting "we'll hotfix later." Five hotfixes have proven that strategy doesn't work for this plugin.

---

## 3. Version bump checklist

Every release-bumping PR must update **all** of these in lock-step:

- [ ] `photo-toolbox-webp.lrdevplugin/Info.lua` `VERSION = { …, …, …, … }`
- [ ] `photo-toolbox-webp.lrdevplugin/ExportServiceProvider.lua` `local current = "X.Y.Z"` (update checker)
- [ ] `photo-toolbox-webp.lrplugin/` synced byte-identically from `.lrdevplugin/` (run `diff -q` to verify)
- [ ] `CHANGELOG.md` entry at the top with the new version + date

Not bumping `current` causes the update bezel to loop forever for users on the new version. Not syncing `.lrplugin` ships stale code in the release ZIP.

---

## 4. Release flow (after merge to main)

```bash
# 1. Pull and verify
git checkout main && git pull
git log --oneline -3   # confirm the bump merge is HEAD

# 2. Tag
git tag v<X.Y.Z> HEAD
git push origin v<X.Y.Z>

# 3. Build
rm -f photo-toolbox-webp-v<X.Y.Z>.zip checksum.txt
zip -r photo-toolbox-webp-v<X.Y.Z>.zip photo-toolbox-webp.lrplugin \
    --exclude "*.DS_Store" --exclude "__MACOSX/*"

# 4. Verify ZIP
unzip -p photo-toolbox-webp-v<X.Y.Z>.zip photo-toolbox-webp.lrplugin/Info.lua \
    | grep -E "Identifier|major|minor|revision"

# 5. Hash
shasum -a 256 photo-toolbox-webp-v<X.Y.Z>.zip | tee checksum.txt

# 6. Release with custom notes (NOT the workflow — its template is stale)
gh release create v<X.Y.Z> photo-toolbox-webp-v<X.Y.Z>.zip checksum.txt \
    --title "Photo Toolbox WebP Export v<X.Y.Z>" \
    --notes "..."

# 7. Verify the GitHub asset digest matches the local one
gh release view v<X.Y.Z> --json assets --jq '.assets[] | {name, digest}'
```

The `*.zip` and `checksum.txt` are gitignored (`.gitignore` at repo root). Do not commit them.

---

## 5. Downstream sync (photo-toolbox repo)

After the GitHub release is published with verified digests, open a PR on `photo-toolbox` to bump:

- [ ] `lib/plugin-config.js` (the `.js` is the runtime source, not the `.ts` — which has been deleted as dead code):
  - `version`
  - `downloadUrl` → `…/v<X.Y.Z>/photo-toolbox-webp-v<X.Y.Z>.zip`
  - `checksumUrl` → `…/v<X.Y.Z>/checksum.txt`
  - `sha256` (verify against the release asset digest)
- [ ] `lightroom-plugin.html` — three hardcoded version strings (lines ~46, ~175, ~310): JSON-LD `softwareVersion`, hero meta, footer meta.

Without this PR, the public download chain (`/api/download` → 302 to GitHub) keeps pointing at the previous version even after a new release ships.

---

## 6. Identifier bump checklist (only when you need to break the slate)

Reserved for cases where 1.1 / 1.2 / 1.3 / 1.4 hard rules failed and the persisted state is unrecoverable.

- [ ] New identifier in `Info.lua`: `com.photo-toolbox.webp-export-v<N>` (increment N).
- [ ] Release notes explicitly tell users to remove the legacy entry from Plug-in Manager.
- [ ] Landing page / docs surface the same instruction.
- [ ] The update checker on the legacy plugin (`ExportServiceProvider.lua`) is intentionally orphaned — users on the legacy identifier will not see a bezel pointing them to the new one. Plan the migration messaging accordingly.

---

## 7. Don't do this

- ❌ Re-running the `Create Release` GitHub Action (`.github/workflows/release.yml`) — its release-body template is stale (still mentions v1.1.x features) and will overwrite custom release notes you wrote manually.
- ❌ Pushing `--no-verify` on commits.
- ❌ Force-pushing main.
- ❌ Trusting that `git checkout v<old> -- <file>` is enough to make a regression go away — it didn't for v1.2.4. The state outside source code matters.
- ❌ Skipping the manual LR Classic smoke test "just this once."
