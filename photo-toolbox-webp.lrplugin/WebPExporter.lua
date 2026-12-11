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

--- Convert a persisted setting to a number.
-- Accepts numbers and numeric strings, including a comma decimal separator
-- ("80,5"). Before v1.3.1 the Quality and Method edit fields were text
-- fields, so a typed value was persisted by LR as a string.
-- @param value  any
-- @return number or nil
function WebPExporter.parseNumber(value)
    if type(value) == "number" then
        return value
    end
    if type(value) ~= "string" then
        return nil
    end
    local s = value:gsub("^%s+", ""):gsub("%s+$", ""):gsub(",", ".")
    return tonumber(s)
end

--- Round to the nearest integer and clamp to [minValue, maxValue].
-- Falls back to defaultValue when value is not numeric.
local function toIntInRange(value, minValue, maxValue, defaultValue)
    local n = WebPExporter.parseNumber(value)
    if not n or n ~= n then -- nil or NaN
        return defaultValue
    end
    n = math.floor(n + 0.5)
    if n < minValue then n = minValue end
    if n > maxValue then n = maxValue end
    return n
end

-- Numeric settings: key, min, max, default. Ranges match the dialog controls.
local NUMERIC_SETTINGS = {
    { key = "webp_quality",    min = 1, max = 100,   default = 80 },
    { key = "webp_method",     min = 0, max = 6,     default = 4 },
    { key = "webp_max_width",  min = 0, max = 16383, default = 0 },
    { key = "webp_max_height", min = 0, max = 16383, default = 0 },
}

--- Repair numeric settings in place so every one holds an integer number.
-- Must run before the dialog controls are built: a string value bound to
-- f:slider crashes the dialog with "bad argument #3 to '?' (number
-- expected, got string)". Writes only the keys that need a change.
-- @param propertyTable  LR export property table
function WebPExporter.normalizeSettings(propertyTable)
    for _, spec in ipairs(NUMERIC_SETTINGS) do
        local current = propertyTable[spec.key]
        local fixed   = toIntInRange(current, spec.min, spec.max, spec.default)
        if current ~= fixed then
            propertyTable[spec.key] = fixed
            logger:info("Repaired setting " .. spec.key .. " (was " .. type(current) .. ")")
        end
    end
end

local VALID_PRESETS  = { default=true, photo=true, picture=true, drawing=true, icon=true, text=true }
local VALID_METADATA = { all=true, exif=true, xmp=true, icc=true, none=true }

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

--- Build the cwebp command-line arguments from export settings.
-- @param srcPath   string  source image file (TIFF/JPEG from LR)
-- @param dstPath   string  destination .webp file
-- @param settings  table   export preset fields
-- @return string   shell command to execute
local function buildCommand(srcPath, dstPath, settings)
    local cwebp = getCwebpPath()
    local args  = {}

    local quality = WebPExporter.parseNumber(settings.webp_quality)
    if not quality or quality < 0 or quality > 100 then
        quality = 80
    end
    quality = math.floor(quality)

    local preset = tostring(settings.webp_preset)
    if not VALID_PRESETS[preset] then
        preset = "photo"
    end

    local method = WebPExporter.parseNumber(settings.webp_method)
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

    if settings.webp_resize then
        local maxW = WebPExporter.parseNumber(settings.webp_max_width) or 0
        local maxH = WebPExporter.parseNumber(settings.webp_max_height) or 0
        maxW = math.max(0, math.min(16383, math.floor(maxW)))
        maxH = math.max(0, math.min(16383, math.floor(maxH)))
        if maxW > 0 or maxH > 0 then
            args[#args + 1] = "-resize " .. tostring(maxW) .. " " .. tostring(maxH)
        end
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
            local dstDir  = LrPathUtils.parent(srcPath)
            local dstName = LrPathUtils.removeExtension(LrPathUtils.leafName(srcPath)) .. ".webp"
            local dstPath = LrPathUtils.child(dstDir, dstName)

            local cmd    = buildCommand(srcPath, dstPath, exportContext.propertyTable)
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
