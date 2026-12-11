return {
    LrSdkVersion        = 14.0,
    LrSdkMinimumVersion = 6.0,
    -- v1.3.0: identifier bumped to reset LR's persisted state after the
    -- v1.2.x crashes. v1.3.1 found the real cause (edit fields storing
    -- strings, see CHANGELOG): do NOT bump this identifier again.
    LrToolkitIdentifier = "com.photo-toolbox.webp-export-v2",
    LrPluginName         = "Photo Toolbox WebP Export",
    LrPluginInfoUrl      = "https://github.com/adrienlac69/lr-classic-webp",

    LrExportServiceProvider = {
        title    = "WebP Export",
        file     = "ExportServiceProvider.lua",
    },

    VERSION = { major = 1, minor = 3, revision = 1, build = 0 },
}
