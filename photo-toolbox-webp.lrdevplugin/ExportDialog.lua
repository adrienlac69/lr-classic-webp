-- ExportDialog.lua
-- UI sections for the WebP export dialog

local LrView = import "LrView"

local ExportDialog = {}

function ExportDialog.sectionsForTopOfDialog(f, propertyTable)
    local bind = LrView.bind

    return {
        {
            title = "WebP Settings",
            synopsis = bind { key = "webp_quality", object = propertyTable },

            f:row {
                f:static_text {
                    title = "Quality:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:slider {
                    value = bind "webp_quality",
                    min   = 1,
                    max   = 100,
                    width_in_chars = 20,
                },
                f:edit_field {
                    value = bind "webp_quality",
                    width_in_chars = 4,
                },
            },

            f:row {
                f:static_text {
                    title = "Preset:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:popup_menu {
                    value = bind "webp_preset",
                    items = {
                        { title = "Default", value = "default" },
                        { title = "Photo",   value = "photo" },
                        { title = "Picture", value = "picture" },
                        { title = "Drawing", value = "drawing" },
                        { title = "Icon",    value = "icon" },
                        { title = "Text",    value = "text" },
                    },
                },
            },

            f:row {
                f:static_text {
                    title = "Method (0-6):",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:slider {
                    value = bind "webp_method",
                    min   = 0,
                    max   = 6,
                    integral = true,
                    width_in_chars = 10,
                },
                f:edit_field {
                    value = bind "webp_method",
                    width_in_chars = 3,
                },
            },

            f:row {
                f:static_text {
                    title = "Lossless:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:checkbox {
                    value = bind "webp_lossless",
                    title = "Enable lossless compression",
                },
            },

            f:row {
                f:static_text {
                    title = "Metadata:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:popup_menu {
                    value = bind "webp_metadata",
                    items = {
                        { title = "All",   value = "all" },
                        { title = "EXIF",  value = "exif" },
                        { title = "XMP",   value = "xmp" },
                        { title = "ICC",   value = "icc" },
                        { title = "None",  value = "none" },
                    },
                },
            },

            f:separator { fill_horizontal = 1 },

            f:row {
                f:static_text {
                    title = LOC "$$$/WebP/Dialog/ResizeLabel=Resize:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:checkbox {
                    value = bind "resizeEnabled",
                    title = LOC "$$$/WebP/Dialog/ResizeToFit=Resize to fit",
                },
            },

            f:row {
                f:static_text {
                    title = "",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:popup_menu {
                    value = bind "resizeConstraint",
                    enabled = bind "resizeEnabled",
                    items = {
                        { title = LOC "$$$/WebP/Dialog/LongEdge=Long edge",            value = "longEdge"  },
                        { title = LOC "$$$/WebP/Dialog/ShortEdge=Short edge",          value = "shortEdge" },
                        { title = LOC "$$$/WebP/Dialog/Width=Width",                   value = "width"     },
                        { title = LOC "$$$/WebP/Dialog/Height=Height",                 value = "height"    },
                        { title = LOC "$$$/WebP/Dialog/FitBoth=Width & Height (fit)",  value = "fitBoth"   },
                    },
                },
                f:edit_field {
                    value = bind "resizePrimary",
                    width_in_chars = 6,
                    enabled = bind "resizeEnabled",
                    min = 1,
                    max = 65535,
                    increment = 1,
                    precision = 0,
                },
                -- Secondary edge: only consumed by buildResizeArgs when
                -- resizeConstraint == "fitBoth". Always rendered (no
                -- conditional `visible`/transform) to keep the dialog free
                -- of anonymous-function callbacks that some LR Classic
                -- builds reject during dialog construction.
                f:edit_field {
                    value = bind "resizeSecondary",
                    width_in_chars = 6,
                    enabled = bind "resizeEnabled",
                    min = 1,
                    max = 65535,
                    increment = 1,
                    precision = 0,
                },
                f:static_text { title = "px" },
            },
        },
        {
            title = LOC "$$$/WebP/Dialog/FileNaming=File Naming",

            f:row {
                f:static_text {
                    title = LOC "$$$/WebP/Dialog/Template=Template:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:popup_menu {
                    value = bind "namingTemplate",
                    items = {
                        { title = LOC "$$$/WebP/Dialog/OriginalFilename=Original filename",   value = "original" },
                        { title = LOC "$$$/WebP/Dialog/OriginalSuffix=Original + suffix",     value = "suffix"   },
                    },
                },
            },

            -- Suffix is always editable. When the template is "original"
            -- the suffix is ignored by buildOutputName regardless of what
            -- the user typed, so leaving the field always-enabled is safe
            -- and avoids the LrView.bind transform callback that crashes
            -- some LR Classic builds during dialog construction.
            f:row {
                f:static_text {
                    title = LOC "$$$/WebP/Dialog/Suffix=Suffix:",
                    alignment = "right",
                    width = LrView.share "label_width",
                },
                f:edit_field {
                    value          = bind "namingSuffix",
                    width_in_chars = 12,
                },
            },
        },
    }
end

return ExportDialog
