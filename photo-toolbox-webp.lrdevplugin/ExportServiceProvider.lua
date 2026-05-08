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

-- v1.2.3 hotfix: dropped `allowFileFormats = { "TIFF" }` and
-- `allowColorSpaces = { "sRGB" }`. They were the last v1.2.x-specific
-- service config still in place, and they collide with the user's
-- previously-persisted preset values (LR keeps the property table for
-- `com.photo-toolbox.webp-export` across plugin uninstall/reinstall).
-- When LR rebuilds the dialog with a saved preset whose `LR_format` is
-- not in the allow-list, the binding pipeline raises
-- "bad argument #3 to '?' (number expected, got string)".
-- We surface the TIFF intermediate guarantee differently in a follow-up;
-- for now LR uses its default format and we keep the defensive
-- non-blocking warn in WebPExporter if the rendered file is not TIFF.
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
                local current = "1.2.3"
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
