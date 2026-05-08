return {
    LrSdkVersion        = 14.0,
    LrSdkMinimumVersion = 6.0,
    -- v1.3.0: identifier bumped to break LR's persisted property-table
    -- state for the v1.2.x line. The original identifier
    -- (com.photo-toolbox.webp-export) carried corrupted state across
    -- uninstall/reinstall and crashed the export dialog with
    -- "bad argument #3 to '?' (number expected, got string)" even on
    -- code byte-identical to the working v1.1.2 baseline.
    LrToolkitIdentifier = "com.photo-toolbox.webp-export-v2",
    LrPluginName         = "Photo Toolbox WebP Export",
    LrPluginInfoUrl      = "https://github.com/adrienlac69/lr-classic-webp",

    LrExportServiceProvider = {
        title    = "WebP Export",
        file     = "ExportServiceProvider.lua",
    },

    VERSION = { major = 1, minor = 3, revision = 0, build = 0 },
}
