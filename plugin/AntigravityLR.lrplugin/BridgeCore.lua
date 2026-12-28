-- Antigravity Lightroom Classic 本地调色桥接核心
local LrApplication = import 'LrApplication'
local LrApplicationView = import 'LrApplicationView'
local LrDate = import 'LrDate'
local LrDevelopController = import 'LrDevelopController'
local LrExportSession = import 'LrExportSession'
local LrFileUtils = import 'LrFileUtils'
local LrLogger = import 'LrLogger'
local LrPathUtils = import 'LrPathUtils'
local LrTasks = import 'LrTasks'

local json = require 'json'

local logger = LrLogger('AntigravityLR')
logger:enable('logfile')

local Bridge = {}

local function nowUnix()
    return math.floor(LrDate.timeToPosixDate(LrDate.currentTime()))
end

local function nowClockStr()
    return LrDate.timeToUserFormat(LrDate.currentTime(), '%H:%M:%S')
end

-- 使用纯 ASCII 本地目录 (%LOCALAPPDATA%\AntigravityLR)，避免 OneDrive 文件锁和中文路径编码问题
function Bridge.getBridgeDir()
    local home = LrPathUtils.getStandardFilePath('home')
    if home and home ~= '' then
        return LrPathUtils.child(
            LrPathUtils.child(
                LrPathUtils.child(home, 'AppData'),
                'Local'
            ),
            'AntigravityLR'
        )
    end
    local tmp = LrPathUtils.getStandardFilePath('temp')
    return LrPathUtils.child(tmp, 'AntigravityLR')
end

function Bridge.getPreviewDir()
    return LrPathUtils.child(Bridge.getBridgeDir(), 'previews')
end

local function ensureDirs()
    local bridgeDir = Bridge.getBridgeDir()
    local previewDir = Bridge.getPreviewDir()
    if not LrFileUtils.exists(bridgeDir) then
        LrFileUtils.createAllDirectories(bridgeDir)
    end
    if not LrFileUtils.exists(previewDir) then
        LrFileUtils.createAllDirectories(previewDir)
    end
end

local function writeFileAtomic(targetPath, content)
    local tmpPath = targetPath .. '.tmp'
    local f, err = io.open(tmpPath, 'wb')
    if not f then
        error('无法写入临时文件: ' .. tostring(err))
    end
    f:write(content)
    f:close()
    if LrFileUtils.exists(targetPath) then
        LrFileUtils.delete(targetPath)
    end
    local ok, moveErr = LrFileUtils.move(tmpPath, targetPath)
    if not ok then
        -- 回退直接写入
        local f2, err2 = io.open(targetPath, 'wb')
        if not f2 then
            error('写入目标文件失败: ' .. tostring(moveErr) .. ' / ' .. tostring(err2))
        end
        f2:write(content)
        f2:close()
        if LrFileUtils.exists(tmpPath) then
            LrFileUtils.delete(tmpPath)
        end
    end
end

local function safeFormattedMetadata(photo, key)
    local ok, val = LrTasks.pcall(function() return photo:getFormattedMetadata(key) end)
    if ok then return val end
    return nil
end

local function safeRawMetadata(photo, key)
    local ok, val = LrTasks.pcall(function() return photo:getRawMetadata(key) end)
    if ok then return val end
    return nil
end

local function buildPhotoSummary(photo, includeFullSettings)
    if not photo then return nil end
    local info = {
        localIdentifier = photo.localIdentifier,
        fileName = safeFormattedMetadata(photo, 'fileName'),
        path = safeRawMetadata(photo, 'path'),
        fileFormat = safeRawMetadata(photo, 'fileFormat'),
        isVirtualCopy = safeRawMetadata(photo, 'isVirtualCopy') or false,
        copyName = safeFormattedMetadata(photo, 'copyName') or '',
        dimensions = safeFormattedMetadata(photo, 'dimensions'),
        croppedDimensions = safeFormattedMetadata(photo, 'croppedDimensions'),
        cameraModel = safeFormattedMetadata(photo, 'cameraModel'),
        lens = safeFormattedMetadata(photo, 'lens'),
        iso = safeFormattedMetadata(photo, 'isoSpeedRating'),
        shutterSpeed = safeFormattedMetadata(photo, 'shutterSpeed'),
        aperture = safeFormattedMetadata(photo, 'aperture'),
        focalLength = safeFormattedMetadata(photo, 'focalLength'),
        exposureBias = safeFormattedMetadata(photo, 'exposureBias'),
        dateTimeOriginal = safeFormattedMetadata(photo, 'dateTimeOriginal'),
        rating = safeRawMetadata(photo, 'rating'),
        colorLabel = safeRawMetadata(photo, 'colorNameForLabel'),
    }

    local okSettings, dev = LrTasks.pcall(function() return photo:getDevelopSettings() end)
    if okSettings and type(dev) == 'table' then
        if includeFullSettings then
            info.developSettings = dev
        else
            -- 返回常用核心调色参数，便于快速分析
            local coreKeys = {
                'ProcessVersion', 'CameraProfile', 'WhiteBalance', 'Temperature', 'Tint',
                'Exposure2012', 'Contrast2012', 'Highlights2012', 'Shadows2012',
                'Whites2012', 'Blacks2012', 'Texture', 'Clarity2012', 'Dehaze',
                'Vibrance', 'Saturation',
                'ParametricShadows', 'ParametricDarks', 'ParametricLights', 'ParametricHighlights',
                'ToneCurveName2012', 'ToneCurvePV2012',
                'HueAdjustmentRed', 'HueAdjustmentOrange', 'HueAdjustmentYellow', 'HueAdjustmentGreen',
                'HueAdjustmentAqua', 'HueAdjustmentBlue', 'HueAdjustmentPurple', 'HueAdjustmentMagenta',
                'SaturationAdjustmentRed', 'SaturationAdjustmentOrange', 'SaturationAdjustmentYellow',
                'SaturationAdjustmentGreen', 'SaturationAdjustmentAqua', 'SaturationAdjustmentBlue',
                'SaturationAdjustmentPurple', 'SaturationAdjustmentMagenta',
                'LuminanceAdjustmentRed', 'LuminanceAdjustmentOrange', 'LuminanceAdjustmentYellow',
                'LuminanceAdjustmentGreen', 'LuminanceAdjustmentAqua', 'LuminanceAdjustmentBlue',
                'LuminanceAdjustmentPurple', 'LuminanceAdjustmentMagenta',
                'SplitToningShadowHue', 'SplitToningShadowSaturation',
                'SplitToningHighlightHue', 'SplitToningHighlightSaturation',
                'ColorGradeMidtoneHue', 'ColorGradeMidtoneSat', 'ColorGradeMidtoneLum',
                'ColorGradeShadowLum', 'ColorGradeHighlightLum',
                'ColorGradeBlending', 'ColorGradeGlobalHue', 'ColorGradeGlobalSat', 'ColorGradeGlobalLum',
                'Sharpness', 'LuminanceSmoothing', 'ColorNoiseReduction',
                'PostCropVignetteAmount', 'GrainAmount', 'GrainSize', 'GrainFrequency',
                'CropTop', 'CropLeft', 'CropBottom', 'CropRight', 'CropAngle', 'HasCrop',
            }
            local core = {}
            for _, k in ipairs(coreKeys) do
                if dev[k] ~= nil then
                    core[k] = dev[k]
                end
            end
            info.developSettings = core
        end
    end

    return info
end

local function writeHeartbeat()
    local catalog = LrApplication.activeCatalog()
    local target = catalog and catalog:getTargetPhoto() or nil
    local hb = {
        alive = true,
        timestamp = nowUnix(),
        pluginVersion = '1.1.0',
        lrVersion = LrApplication.versionString(),
        aiDenoiseSupported = (type(LrDevelopController.setEnhance) == 'function'),
        currentModule = LrApplicationView.getCurrentModuleName(),
        catalogPath = catalog and catalog:getPath() or '',
        hasSelectedPhoto = target ~= nil,
        selectedFileName = target and safeFormattedMetadata(target, 'fileName') or nil,
        selectedIsVirtualCopy = target and (safeRawMetadata(target, 'isVirtualCopy') or false) or false,
    }
    LrTasks.pcall(function()
        writeFileAtomic(LrPathUtils.child(Bridge.getBridgeDir(), 'heartbeat.json'), json.encode(hb))
    end)
end

-- 命令处理器表
local handlers = {}

function handlers.ping(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    local selected = catalog:getTargetPhotos() or {}
    return {
        pluginVersion = '1.1.0',
        lrVersion = LrApplication.versionString(),
        aiDenoiseSupported = (type(LrDevelopController.setEnhance) == 'function'),
        currentModule = LrApplicationView.getCurrentModuleName(),
        catalogPath = catalog:getPath(),
        selectedCount = #selected,
        activePhoto = target and {
            localIdentifier = target.localIdentifier,
            fileName = safeFormattedMetadata(target, 'fileName'),
            isVirtualCopy = safeRawMetadata(target, 'isVirtualCopy') or false,
            copyName = safeFormattedMetadata(target, 'copyName') or '',
        } or nil,
    }
end

function handlers.get_photo_info(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('Lightroom 中当前未选中任何照片，请先选中一张照片。')
    end
    local full = params and params.full == true
    return {
        currentModule = LrApplicationView.getCurrentModuleName(),
        photo = buildPhotoSummary(target, full),
    }
end

function handlers.create_virtual_copy(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('Lightroom 中当前未选中任何照片，无法创建虚拟副本。')
    end

    local origId = target.localIdentifier
    local origFileName = safeFormattedMetadata(target, 'fileName')
    local copyName = (params and params.copyName) or ('Antigravity 调色 ' .. nowClockStr())
    local switchToDevelop = not (params and params.switchToDevelop == false)

    -- 仅针对当前主选中照片创建虚拟副本，避免误复制多张
    catalog:setSelectedPhotos(target, { target })
    LrTasks.sleep(0.1)

    local newCopies = nil
    local status = catalog:withWriteAccessDo('Antigravity: 创建虚拟副本', function()
        newCopies = catalog:createVirtualCopies(copyName)
    end, { timeout = 10 })

    if status ~= 'executed' then
        error('无法获取目录写入权限 (status=' .. tostring(status) .. ')，请确认 Lightroom 未打开模态对话框。')
    end

    if not newCopies or #newCopies == 0 then
        error('createVirtualCopies 未返回新的虚拟副本，请确认当前在图库或修改照片模块并选中了一张有效照片。')
    end

    local vc = newCopies[1]
    -- 确保新虚拟副本成为当前活动选中项
    catalog:setSelectedPhotos(vc, { vc })
    LrTasks.sleep(0.15)

    if switchToDevelop then
        LrApplicationView.switchToModule('develop')
        LrTasks.sleep(0.2)
    end

    return {
        originalLocalIdentifier = origId,
        originalFileName = origFileName,
        virtualCopy = buildPhotoSummary(vc, false),
    }
end

function handlers.create_snapshot(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片。')
    end
    local name = (params and params.name) or ('Antigravity 快照 ' .. nowClockStr())
    local status = catalog:withWriteAccessDo('Antigravity: 创建快照', function()
        target:createDevelopSnapshot(name, true)
    end, { timeout = 10 })
    if status ~= 'executed' then
        error('创建快照失败 (status=' .. tostring(status) .. ')')
    end
    return {
        snapshotName = name,
        localIdentifier = target.localIdentifier,
        copyName = safeFormattedMetadata(target, 'copyName') or '',
    }
end

function handlers.apply_settings(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片。')
    end

    local isVC = safeRawMetadata(target, 'isVirtualCopy') or false
    if params and params.requireVirtualCopy and not isVC then
        error('安全拦截：当前选中的是原片而非虚拟副本！请先调用 create_virtual_copy 或显式关闭 requireVirtualCopy。')
    end

    local settings = params and params.settings
    if type(settings) ~= 'table' then
        error('缺少 settings 参数（应为 JSON 对象）。')
    end

    local historyName = (params and params.historyName) or 'Antigravity AI 调色'
    local mode = (params and params.mode) or 'auto'
    local switchToDevelop = not (params and params.switchToDevelop == false)

    -- 如果用户设置了 Temperature 或 Tint，自动确保 WhiteBalance 为 Custom（除非显式指定了其他白平衡模式）
    if (settings.Temperature ~= nil or settings.Tint ~= nil) and settings.WhiteBalance == nil then
        settings.WhiteBalance = 'Custom'
    end

    if switchToDevelop then
        LrApplicationView.switchToModule('develop')
        LrTasks.sleep(0.15)
    end

    local appliedVia = ''
    local warnings = {}

    if mode == 'controller' then
        appliedVia = 'LrDevelopController'
        for k, v in pairs(settings) do
            local ok, err = LrTasks.pcall(function()
                LrDevelopController.setValue(k, v)
            end)
            if not ok then
                warnings[#warnings + 1] = tostring(k) .. ': ' .. tostring(err)
            end
        end
    else
        -- 默认使用 photo:applyDevelopSettings，一次性写入单一历史记录，支持曲线/分级/裁剪/校准等全部参数
        appliedVia = 'applyDevelopSettings'
        local status = catalog:withWriteAccessDo(historyName, function()
            if type(target.applyDevelopSettings) == 'function' then
                target:applyDevelopSettings(settings, historyName, true)
            else
                -- 兼容旧版回退：通过插件预设写入
                appliedVia = 'applyDevelopPreset'
                local preset = LrApplication.addDevelopPresetForPlugin(_PLUGIN, historyName, settings)
                target:applyDevelopPreset(preset, _PLUGIN)
            end
        end, { timeout = 10 })

        if status ~= 'executed' then
            error('应用调色参数失败 (status=' .. tostring(status) .. ')，请确认 Lightroom 未打开弹窗。')
        end
    end

    LrTasks.sleep(0.2)

    return {
        appliedVia = appliedVia,
        historyName = historyName,
        warnings = warnings,
        photo = buildPhotoSummary(target, false),
    }
end

function handlers.reset_develop(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片。')
    end
    local isVC = safeRawMetadata(target, 'isVirtualCopy') or false
    if params and params.requireVirtualCopy and not isVC then
        error('安全拦截：当前选中的是原片而非虚拟副本！')
    end

    LrApplicationView.switchToModule('develop')
    LrTasks.sleep(0.15)

    local paramName = params and params.param
    if paramName and type(paramName) == 'string' then
        LrDevelopController.resetToDefault(paramName)
    else
        LrDevelopController.resetAllDevelopAdjustments()
    end
    LrTasks.sleep(0.2)

    return {
        reset = paramName or 'all',
        photo = buildPhotoSummary(target, false),
    }
end

function handlers.auto_tone(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片。')
    end
    local isVC = safeRawMetadata(target, 'isVirtualCopy') or false
    if params and params.requireVirtualCopy and not isVC then
        error('安全拦截：当前选中的是原片而非虚拟副本！')
    end

    LrApplicationView.switchToModule('develop')
    LrTasks.sleep(0.15)
    LrDevelopController.setAutoTone()
    LrTasks.sleep(0.3)

    return {
        photo = buildPhotoSummary(target, false),
    }
end

function handlers.auto_wb(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片。')
    end
    local isVC = safeRawMetadata(target, 'isVirtualCopy') or false
    if params and params.requireVirtualCopy and not isVC then
        error('安全拦截：当前选中的是原片而非虚拟副本！')
    end

    LrApplicationView.switchToModule('develop')
    LrTasks.sleep(0.15)
    LrDevelopController.setAutoWhiteBalance()
    LrTasks.sleep(0.3)

    return {
        photo = buildPhotoSummary(target, false),
    }
end

function handlers.ai_denoise(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片。')
    end
    local isVC = safeRawMetadata(target, 'isVirtualCopy') or false
    if params and params.requireVirtualCopy and not isVC then
        error('安全拦截：当前选中的是原片而非虚拟副本！')
    end

    local lrVersion = LrApplication.versionString()
    if type(LrDevelopController.setEnhance) ~= 'function' then
        return {
            supported = false,
            lrVersion = lrVersion,
            message = '当前 Lightroom Classic (' .. lrVersion .. ') 的 Lua SDK 尚未开放原生 AI 降噪接口（需 14.5+）。请在 Lightroom 细节面板手动点击「降噪（AI 降噪）」生成增强 DNG 并选中它后再继续调色。',
        }
    end

    local enabled = true
    if params and params.enabled == false then
        enabled = false
    end
    local amount = (params and tonumber(params.amount)) or 45
    if amount < 1 then amount = 1 end
    if amount > 100 then amount = 100 end

    LrApplicationView.switchToModule('develop')
    LrTasks.sleep(0.15)

    LrDevelopController.setEnhance('denoise', enabled, amount)
    if enabled and type(LrDevelopController.changeDenoiseAmount) == 'function' then
        LrTasks.pcall(function()
            LrDevelopController.changeDenoiseAmount(amount)
        end)
    end
    LrTasks.sleep(0.5)

    local enhanceState = nil
    if type(LrDevelopController.getEnhancePanelState) == 'function' then
        local okState, st = LrTasks.pcall(function()
            return LrDevelopController.getEnhancePanelState()
        end)
        if okState then
            enhanceState = st
        end
    end

    return {
        supported = true,
        lrVersion = lrVersion,
        enabled = enabled,
        amount = amount,
        enhanceState = enhanceState,
        photo = buildPhotoSummary(target, false),
    }
end

function handlers.export_preview(params)
    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    if not target then
        error('当前未选中任何照片，无法导出预览图。')
    end

    ensureDirs()
    local previewDir = (params and params.outputDir) or Bridge.getPreviewDir()
    if not LrFileUtils.exists(previewDir) then
        LrFileUtils.createAllDirectories(previewDir)
    end

    local maxSize = (params and tonumber(params.maxSize)) or 1600
    local quality = (params and tonumber(params.quality)) or 0.85
    if quality > 1 then
        quality = quality / 100.0
    end
    local tag = (params and params.tag) or ('preview_' .. tostring(nowUnix()))
    -- 仅保留安全文件名字符
    tag = tostring(tag):gsub('[^%w_%-]', '_')

    local exportSettings = {
        LR_export_destinationType = 'specificFolder',
        LR_export_destinationPathPrefix = previewDir,
        LR_export_useSubfolder = false,
        LR_renamingTokensOn = true,
        LR_tokens = '{{custom_token}}',
        LR_tokenCustomString = tag,
        LR_collisionHandling = 'overwrite',
        LR_format = 'JPEG',
        LR_export_colorSpace = 'sRGB',
        LR_jpeg_quality = quality,
        LR_size_doConstrain = true,
        LR_size_resizeType = 'longEdge',
        LR_size_maxHeight = maxSize,
        LR_size_maxWidth = maxSize,
        LR_size_units = 'pixels',
        LR_size_doNotEnlarge = true,
        LR_reimportExportedPhoto = false,
        LR_minimizeEmbeddedMetadata = false,
        LR_metadata_keywordOptions = 'lightroomHierarchical',
    }

    local expectedPath = LrPathUtils.child(previewDir, tag .. '.jpg')
    if LrFileUtils.exists(expectedPath) then
        LrTasks.pcall(function() LrFileUtils.delete(expectedPath) end)
    end

    local exportSession = LrExportSession({
        photosToExport = { target },
        exportSettings = exportSettings,
    })

    if not exportSession then
        error('无法创建 LrExportSession。')
    end

    exportSession:doExportOnCurrentTask()

    local exportedPath = nil
    if LrFileUtils.exists(expectedPath) then
        exportedPath = expectedPath
    else
        -- 兜底扫描预览目录中最新生成的 jpg 文件
        local newestPath = nil
        local newestTime = -1
        for filePath in LrFileUtils.files(previewDir) do
            local ext = string.lower(LrPathUtils.extension(filePath) or '')
            if ext == 'jpg' or ext == 'jpeg' then
                local attrs = LrFileUtils.fileAttributes(filePath)
                local modTime = attrs and attrs.fileModificationDate or 0
                if modTime > newestTime then
                    newestTime = modTime
                    newestPath = filePath
                end
            end
        end
        exportedPath = newestPath
    end

    if not exportedPath or not LrFileUtils.exists(exportedPath) then
        error('导出已完成但未在预览目录找到 JPEG 文件: ' .. tostring(previewDir))
    end

    return {
        exportedPath = exportedPath,
        maxSize = maxSize,
        quality = quality,
        isVirtualCopy = safeRawMetadata(target, 'isVirtualCopy') or false,
        copyName = safeFormattedMetadata(target, 'copyName') or '',
        fileName = safeFormattedMetadata(target, 'fileName'),
    }
end

function handlers.select_photo_by_id(params)
    local catalog = LrApplication.activeCatalog()
    local targetId = params and tonumber(params.localIdentifier)
    if not targetId then
        error('缺少有效的 localIdentifier 参数。')
    end
    local photo = catalog:getPhotoByLocalId(targetId)
    if not photo then
        error('未找到 localIdentifier=' .. tostring(targetId) .. ' 的照片。')
    end
    catalog:setSelectedPhotos(photo, { photo })
    LrTasks.sleep(0.15)
    return {
        photo = buildPhotoSummary(photo, false),
    }
end

function handlers.switch_module(params)
    local mod = (params and params.module) or 'develop'
    LrApplicationView.switchToModule(mod)
    LrTasks.sleep(0.15)
    return {
        currentModule = LrApplicationView.getCurrentModuleName(),
    }
end

function handlers.probe_sdk(params)
    local devMethods = {}
    for k, v in pairs(LrDevelopController) do
        devMethods[#devMethods + 1] = tostring(k) .. ' (' .. type(v) .. ')'
    end
    table.sort(devMethods)

    local catalog = LrApplication.activeCatalog()
    local target = catalog:getTargetPhoto()
    local settingKeys = {}
    if target then
        local dev = target:getDevelopSettings()
        if type(dev) == 'table' then
            for k, _ in pairs(dev) do
                settingKeys[#settingKeys + 1] = tostring(k)
            end
            table.sort(settingKeys)
        end
    end

    return {
        lrVersion = LrApplication.versionString(),
        developControllerMethods = devMethods,
        developSettingKeysCount = #settingKeys,
        developSettingKeys = settingKeys,
    }
end

local function processCommandFile(cmdPath)
    local raw = LrFileUtils.readFile(cmdPath)
    -- 读取后立即删除命令文件，防止重复执行
    LrTasks.pcall(function() LrFileUtils.delete(cmdPath) end)

    if not raw or raw == '' then
        return
    end

    local okDecode, req = LrTasks.pcall(json.decode, raw)
    if not okDecode or type(req) ~= 'table' then
        logger:error('JSON 解析失败: ' .. tostring(req))
        return
    end

    local reqId = tostring(req.id or nowUnix())
    local cmd = tostring(req.command or '')
    local params = req.params or {}

    logger:info('收到命令: ' .. cmd .. ' (id=' .. reqId .. ')')

    local response = {
        id = reqId,
        command = cmd,
        ok = false,
        timestamp = nowUnix(),
    }

    local handler = handlers[cmd]
    if not handler then
        response.error = '未知命令: ' .. cmd
    else
        local okExec, result = LrTasks.pcall(handler, params)
        if okExec then
            response.ok = true
            response.data = result
        else
            response.ok = false
            response.error = tostring(result)
            logger:error('命令执行失败 [' .. cmd .. ']: ' .. tostring(result))
        end
    end

    local resPath = LrPathUtils.child(Bridge.getBridgeDir(), 'res_' .. reqId .. '.json')
    local okWrite, writeErr = LrTasks.pcall(function()
        writeFileAtomic(resPath, json.encode(response))
    end)
    if not okWrite then
        logger:error('写入响应失败: ' .. tostring(writeErr))
    end
end

function Bridge.isRunning()
    return rawget(_G, 'ANTIGRAVITY_LR_RUNNING') == true
end

function Bridge.start()
    ensureDirs()
    if rawget(_G, 'ANTIGRAVITY_LR_RUNNING') then
        logger:info('AntigravityLR 桥接已在运行中。')
        return
    end

    rawset(_G, 'ANTIGRAVITY_LR_RUNNING', true)
    local generation = (rawget(_G, 'ANTIGRAVITY_LR_GEN') or 0) + 1
    rawset(_G, 'ANTIGRAVITY_LR_GEN', generation)

    LrTasks.startAsyncTask(function()
        logger:info('AntigravityLR 后台监听已启动，目录: ' .. Bridge.getBridgeDir())
        local cmdPath = LrPathUtils.child(Bridge.getBridgeDir(), 'cmd.json')
        local tick = 0

        writeHeartbeat()

        while rawget(_G, 'ANTIGRAVITY_LR_RUNNING') and rawget(_G, 'ANTIGRAVITY_LR_GEN') == generation do
            if LrFileUtils.exists(cmdPath) then
                LrTasks.pcall(processCommandFile, cmdPath)
            end

            tick = tick + 1
            if tick >= 20 then -- 约每 3 秒更新一次心跳
                tick = 0
                writeHeartbeat()
            end

            LrTasks.sleep(0.15)
        end

        logger:info('AntigravityLR 后台监听已退出 (gen=' .. tostring(generation) .. ')')
    end)
end

function Bridge.stop()
    rawset(_G, 'ANTIGRAVITY_LR_RUNNING', false)
    logger:info('收到停止信号。')
end

function Bridge.restart()
    Bridge.stop()
    LrTasks.startAsyncTask(function()
        LrTasks.sleep(0.3)
        Bridge.start()
    end)
end

return Bridge
