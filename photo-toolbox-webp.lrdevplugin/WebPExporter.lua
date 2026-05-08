-- WebPExporter.lua
-- Core conversion logic: calls cwebp binary to produce WebP files

local LrTasks       = import "LrTasks"
local LrFileUtils   = import "LrFileUtils"
local LrPathUtils   = import "LrPathUtils"
local LrLogger      = import "LrLogger"
local LrDialogs     = import "LrDialogs"
local LrStringUtils = import "LrStringUtils"

local logger = LrLogger("WebPExport")
logger:enable("logfile")

local WebPExporter = {}

local quarantineCleared = false

--- Resolve the platform-specific path to the bundled cwebp binary.
-- @return string path to cwebp executable
local function getCwebpPath()
    local pluginDir = _PLUGIN.path
    local binDir    = LrPathUtils.child(pluginDir, "bin")

    if WIN_ENV then
        return LrPathUtils.child(LrPathUtils.child(binDir, "win"), "cwebp.exe")
    else
        return LrPathUtils.child(LrPathUtils.child(binDir, "mac"), "cwebp")
    end
end

--- Remove macOS Gatekeeper quarantine attribute from the cwebp binary.
-- Must be called once before the first cwebp invocation.
local function ensureGatekeeperCleared()
    if WIN_ENV or quarantineCleared then
        return
    end
    local cwebp = getCwebpPath()
    -- Remove quarantine extended attribute so macOS allows execution
    LrTasks.execute('xattr -dr com.apple.quarantine "' .. cwebp .. '" 2>/dev/null')
    -- Ensure the binary is executable
    LrTasks.execute('chmod +x "' .. cwebp .. '" 2>/dev/null')
    quarantineCleared = true
    logger:info("Gatekeeper quarantine cleared for cwebp")
end

local VALID_TEMPLATES  = { original=true, suffix=true }
local VALID_PRESETS    = { default=true, photo=true, picture=true, drawing=true, icon=true, text=true }
local VALID_METADATA   = { all=true, exif=true, xmp=true, icc=true, none=true }
local VALID_CONSTRAINT = { longEdge=true, shortEdge=true, width=true, height=true, fitBoth=true }

--- Build the cwebp -resize arguments based on the LR-native constraint model.
--- cwebp: -resize W H (0 on either axis = preserve aspect ratio).
--- Values are clamped to [1, 65535].
--- @param props   table   exportProps from the dialog
--- @param photoW  number  source width  (cropped dimensions, in px)
--- @param photoH  number  source height (cropped dimensions, in px)
--- @return string         arguments to inject into the cwebp command, or ""
local function buildResizeArgs(props, photoW, photoH)
    if not props.resizeEnabled then return "" end

    local primary   = tonumber(props.resizePrimary)   or 0
    local secondary = tonumber(props.resizeSecondary) or 0
    primary   = math.max(1, math.min(65535, math.floor(primary)))
    secondary = math.max(1, math.min(65535, math.floor(secondary)))

    local c = props.resizeConstraint
    if not VALID_CONSTRAINT[c] then return "" end

    if c == "width"   then return string.format("-resize %d 0",  primary)              end
    if c == "height"  then return string.format("-resize 0 %d",  primary)              end
    if c == "fitBoth" then return string.format("-resize %d %d", primary, secondary)   end

    -- longEdge / shortEdge: derive the constrained axis from source orientation.
    if photoW and photoH and photoW > 0 and photoH > 0 then
        local isLandscape = photoW >= photoH
        if c == "longEdge" then
            if isLandscape then return string.format("-resize %d 0", primary)
            else                return string.format("-resize 0 %d", primary) end
        end
        if c == "shortEdge" then
            if isLandscape then return string.format("-resize 0 %d", primary)
            else                return string.format("-resize %d 0", primary) end
        end
    end

    return ""
end

--- Sanitize a shell argument: reject anything outside safe characters.
-- @param value  string
-- @return string  sanitized value, or nil if invalid
local function sanitize(value)
    local s = tostring(value)
    if s:find("[^%w%.%-_]") then
        return nil
    end
    return s
end

--- Build the destination file name (without folder) for a converted photo.
--- Strict whitelist on user-provided suffix: only [A-Za-z0-9-_] allowed,
--- everything else is stripped. Suffix never reaches the shell directly.
--- @param originalLeaf string  source file name (e.g. "IMG_0001.tif")
--- @param props        table   exportProps from the dialog
--- @return string              final file name with .webp extension
local function buildOutputName(originalLeaf, props)
    local template = props.namingTemplate
    if not VALID_TEMPLATES[template] then template = "original" end

    local suffix = ""
    if template == "suffix" then
        local raw = tostring(props.namingSuffix or "")
        local clean = raw:gsub("[^%w%-_]", "")
        if clean ~= "" then
            suffix = "-" .. clean
        end
    end

    local base = LrPathUtils.removeExtension(originalLeaf)
    return base .. suffix .. ".webp"
end

--- Build the cwebp command-line arguments from export settings.
-- @param srcPath   string  source image file (TIFF from LR)
-- @param dstPath   string  destination .webp file
-- @param settings  table   export preset fields
-- @param photoW    number  source width (px) for longEdge/shortEdge resolution
-- @param photoH    number  source height (px) for longEdge/shortEdge resolution
-- @return string   shell command to execute
local function buildCommand(srcPath, dstPath, settings, photoW, photoH)
    local cwebp = getCwebpPath()
    local args  = {}

    local quality = tonumber(settings.webp_quality)
    if not quality or quality < 0 or quality > 100 then
        quality = 80
    end
    quality = math.floor(quality)

    local preset = tostring(settings.webp_preset)
    if not VALID_PRESETS[preset] then
        preset = "photo"
    end

    local method = tonumber(settings.webp_method)
    if not method or method < 0 or method > 6 then
        method = 4
    end
    method = math.floor(method)

    if settings.webp_lossless then
        args[#args + 1] = "-lossless"
    else
        args[#args + 1] = "-q " .. tostring(quality)
    end

    args[#args + 1] = "-preset " .. preset
    args[#args + 1] = "-m " .. tostring(method)

    local metadata = tostring(settings.webp_metadata)
    if not VALID_METADATA[metadata] then
        metadata = "all"
    end

    if metadata ~= "none" then
        args[#args + 1] = "-metadata " .. metadata
    end

    local resizeArgs = buildResizeArgs(settings, photoW, photoH)
    if resizeArgs ~= "" then
        args[#args + 1] = resizeArgs
    end

    if WIN_ENV then
        args[#args + 1] = '"' .. srcPath:gsub("/", "\\") .. '"'
        args[#args + 1] = "-o"
        args[#args + 1] = '"' .. dstPath:gsub("/", "\\") .. '"'
        return '""' .. cwebp:gsub("/", "\\") .. '" ' .. table.concat(args, " ") .. '"'
    else
        args[#args + 1] = '"' .. srcPath .. '"'
        args[#args + 1] = "-o"
        args[#args + 1] = '"' .. dstPath .. '"'
        return '"' .. cwebp .. '" ' .. table.concat(args, " ")
    end
end

--- Process all rendered photos from Lightroom and convert them to WebP.
function WebPExporter.processRenderedPhotos(functionContext, exportContext)
    local exportSession  = exportContext.exportSession
    local nPhotos        = exportSession:countRenditions()
    local progressScope  = exportContext:configureProgress {
        title = nPhotos > 1
            and LOC("$$$/WebP/Export/Progress=Converting ^1 photos to WebP", nPhotos)
            or  LOC("$$$/WebP/Export/ProgressOne=Converting 1 photo to WebP"),
    }

    -- Verify cwebp binary exists
    local cwebp = getCwebpPath()
    if not LrFileUtils.exists(cwebp) then
        LrDialogs.message(
            LOC("$$$/WebP/Export/ErrorTitle=WebP Export Error"),
            LOC("$$$/WebP/Export/ErrorNoBinary=cwebp binary not found. Please reinstall the plugin."),
            "critical"
        )
        return
    end

    -- Clear macOS Gatekeeper quarantine on first run
    ensureGatekeeperCleared()

    for i, rendition in exportContext:renditions { stopIfCanceled = true } do
        progressScope:setPortionComplete(i - 1, nPhotos)

        local success, pathOrMessage = rendition:waitForRender()
        if not success then
            rendition:renditionIsDone(false, pathOrMessage)
        else
            local srcPath = pathOrMessage

            -- Defensive check: intermediate render must be TIFF to avoid double
            -- lossy compression. Logged as warning (non-blocking) in case the LR
            -- pipeline ever falls back to another format.
            local srcExt = string.lower(LrPathUtils.extension(srcPath) or "")
            if srcExt ~= "tif" and srcExt ~= "tiff" then
                logger:warn("Intermediate file is not TIFF: " .. srcExt
                    .. " - artefacts may occur due to double lossy compression")
            end

            local dstDir  = LrPathUtils.parent(srcPath)
            local dstName = buildOutputName(LrPathUtils.leafName(srcPath), exportContext.propertyTable)
            local dstPath = LrPathUtils.child(dstDir, dstName)

            -- Source dimensions (cropped) needed to resolve longEdge/shortEdge.
            local photoW, photoH
            local photo = rendition.photo
            if photo then
                local ok, dims = LrTasks.pcall(function()
                    return photo:getRawMetadata("croppedDimensions")
                end)
                if ok and dims then
                    photoW = tonumber(dims.width)
                    photoH = tonumber(dims.height)
                end
            end

            local cmd    = buildCommand(srcPath, dstPath, exportContext.propertyTable, photoW, photoH)
            local result = LrTasks.execute(cmd)

            if result ~= 0 then
                logger:error("cwebp failed with code " .. tostring(result) .. " for " .. LrPathUtils.leafName(srcPath))
                rendition:renditionIsDone(false,
                    "WebP conversion failed (code " .. tostring(result) .. "). "
                    .. "If macOS blocked cwebp, run in Terminal:\n"
                    .. "xattr -cr \"" .. _PLUGIN.path .. "\""
                )
            else
                -- Remove the intermediate file (TIFF/JPEG) from LR
                LrFileUtils.delete(srcPath)
                rendition:renditionIsDone(true, dstPath)
                logger:info("Converted: " .. LrPathUtils.leafName(dstPath))
            end
        end

        progressScope:setPortionComplete(i, nPhotos)
    end
end

return WebPExporter
