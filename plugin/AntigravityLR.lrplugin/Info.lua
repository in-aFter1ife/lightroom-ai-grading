return {
    LrSdkVersion = 13.0,
    LrSdkMinimumVersion = 6.0,

    LrToolkitIdentifier = 'com.antigravity.lightroom.bridge',
    LrPluginName = 'Antigravity AI 调色桥接',

    LrForceInitPlugin = true,
    LrInitPlugin = 'Init.lua',
    LrShutdownPlugin = 'Shutdown.lua',

    LrLibraryMenuItems = {
        {
            title = 'Antigravity 桥接：查看连接状态',
            file = 'ShowStatus.lua',
        },
        {
            title = 'Antigravity 桥接：重启监听服务',
            file = 'RestartBridge.lua',
        },
    },

    LrExportMenuItems = {
        {
            title = 'Antigravity 桥接：查看连接状态',
            file = 'ShowStatus.lua',
        },
        {
            title = 'Antigravity 桥接：重启监听服务',
            file = 'RestartBridge.lua',
        },
    },

    VERSION = { major = 1, minor = 1, revision = 0, build = 1 },
}
