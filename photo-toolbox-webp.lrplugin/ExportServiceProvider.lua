-- ExportServiceProvider.lua
-- Main export service provider for WebP export plugin

local LrView    = import "LrView"
local LrLogger  = import "LrLogger"
local LrTasks   = import "LrTasks"
local LrHttp    = import "LrHttp"
local LrDialogs = import "LrDialogs"

local logger = LrLogger("WebPExport")
logger:enable("logfile")

local ExportDialog = require "ExportDialog"
local WebPExporter = require "WebPExporter"
local json         = require "JSON"

local exportServiceProvider = {}

-- Force TIFF as the intermediate render format to avoid double lossy compression
-- (LR -> JPEG -> cwebp would degrade quality before WebP encoding).
-- We rely on `allowFileFormats` and `allowColorSpaces` to constrain the user
-- choice; we deliberately do NOT seed `LR_format` / `LR_export_bitDepth` /
-- `LR_tiff_compressionMethod` defaults in `exportPresetFields` because the
-- accepted constants vary across LR Classic SDK builds and trigger
-- "bad argument #3 to '?' (number expected, got string)" on dialog open.
exportServiceProvider.allowFileFormats        = { "TIFF" }
exportServiceProvider.allowColorSpaces        = { "sRGB" }
exportServiceProvider.hideSections            = { "fileNaming", "fileSettings", "imageSettings" }
exportServiceProvider.canExportVideo          = false
exportServiceProvider.exportPresetFields      = {
    { key = "webp_quality",    default = 80 },
    { key = "webp_preset",     default = "photo" },
    { key = "webp_method",     default = 4 },
    { key = "webp_lossless",   default = false },
    { key = "webp_metadata",   default = "all" },

    -- Resize (LR-native model: checkbox + constraint + primary/secondary edge)
    { key = "resizeEnabled",    default = false      },
    { key = "resizeConstraint", default = "longEdge" },
    { key = "resizePrimary",    default = 2048       },
    { key = "resizeSecondary",  default = 2048       },

    -- File naming template
    { key = "namingTemplate", default = "original" },
    { key = "namingSuffix",   default = ""         },
}

function exportServiceProvider.startDialog(props)
    -- Update checker (silent on network errors)
    LrTasks.startAsyncTask(function()
        local ok, body = LrTasks.pcall(function()
            local result, _ = LrHttp.get(
                "https://www.photo-toolbox.fr/api/plugin/latest"
            )
            return result
        end)
        if ok and body then
            local parsed_ok, data = LrTasks.pcall(function()
                return json.decode(body)
            end)
            if parsed_ok and data and data.version then
                local current = "1.2.2"
                if data.version ~= current then
                    LrDialogs.showBezel(
                        "Photo Toolbox WebP v" .. data.version
                        .. " available \xe2\x80\x94 www.photo-toolbox.fr",
                        4
                    )
                end
            end
        end
    end)
end

function exportServiceProvider.sectionsForTopOfDialog(f, propertyTable)
    return ExportDialog.sectionsForTopOfDialog(f, propertyTable)
end

function exportServiceProvider.processRenderedPhotos(functionContext, exportContext)
    return WebPExporter.processRenderedPhotos(functionContext, exportContext)
end

return exportServiceProvider
