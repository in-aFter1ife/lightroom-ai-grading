local LrDialogs = import 'LrDialogs'
local Bridge = require 'BridgeCore'

Bridge.restart()
LrDialogs.message('Antigravity AI 调色桥接', '已重启后台监听服务。\n通信目录：' .. Bridge.getBridgeDir(), 'info')
