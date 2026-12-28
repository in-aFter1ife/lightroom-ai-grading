local LrDialogs = import 'LrDialogs'
local LrApplication = import 'LrApplication'
local Bridge = require 'BridgeCore'

local running = Bridge.isRunning() and '运行中' or '未运行'
local msg = string.format(
    '服务状态：%s\nLightroom 版本：%s\n通信目录：%s\n预览目录：%s',
    running,
    LrApplication.versionString(),
    Bridge.getBridgeDir(),
    Bridge.getPreviewDir()
)
LrDialogs.message('Antigravity AI 调色桥接', msg, 'info')
