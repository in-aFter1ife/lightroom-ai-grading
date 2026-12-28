# lightroom-ai-grading

将 **Antigravity** 直接接入本机 **Adobe Lightroom Classic**（无需 Codex、无 AI 绘画“AI味”），通过官方 Lightroom Lua SDK 实现真实、非破坏性的全自动 AI 修图闭环：

> **读取原片 EXIF/ISO 与预览图 → 自动创建虚拟副本（保护原片） → AI 下发调色/裁切/透视/原生蒙版 → 导出预览看图复盘 → 多轮精修与快照对比**

---

## 核心特性

- **原片零风险**：默认开启 `requireVirtualCopy` 保护，所有调色/重置操作只允许作用于**虚拟副本**，误选原片会被自动拦截。
- **ISO 噪点感知与 AI 降噪优先**：先检查机身、ISO 与暗部提亮幅度；需要降噪时优先使用 **Lightroom 原生 AI 降噪**（LR 14.5+ 自动通过 `setEnhance` 触发无损 AI 降噪；LR 14.3.x 等旧版自动识别并引导手动生成增强 DNG 后接管，避免传统明亮度降噪涂抹细节）。
- **全功能原生控制**：支持基础影调、自定义 RGB/明度曲线、HSL、三路色彩分级、4:5 等任意比例裁切（自动换算竖拍 `DA`/`BC` 传感器坐标）、Vertical Upright 垂直透视矫正，以及 Lightroom Classic 11+ **原生局部蒙版**（径向渐变 / 线性渐变）。
- **多版本快照对比**：每轮迭代自动在虚拟副本上保存 Lightroom 快照，随时一键 A/B 对比。
- **零外部依赖**：纯 Lua 5.1 插件 + Python 标准库 CLI；通信目录独立置于 `%LOCALAPPDATA%\AntigravityLR`，彻底避开 OneDrive 文件锁与 Windows 中文路径编码问题。

---

## 目录结构

```text
lightroom-ai-grading/
├── SKILL.md                          # Antigravity Skill 主指令
├── README.md                         # 项目说明文档
├── scripts/
│   ├── lr_cli.py                     # 本地 Python 控制脚本
│   └── install_plugin.ps1            # 一键安装 Lua 插件到 Lightroom Modules
├── plugin/
│   └── AntigravityLR.lrplugin/       # Lightroom Classic 原生 Lua 插件
│       ├── Info.lua
│       ├── BridgeCore.lua
│       ├── json.lua
│       ├── Init.lua
│       ├── Shutdown.lua
│       ├── ShowStatus.lua
│       └── RestartBridge.lua
└── references/
    └── lr-sdk-and-masks.md           # 竖拍裁切坐标、透视、蒙版与导出速查
```

---

## 快速安装（Windows + Lightroom Classic）

### 1. 安装为 Antigravity 全局 Skill
将本仓库克隆到 Antigravity 全局技能目录：

```powershell
git clone https://github.com/in-aFter1ife/lightroom-ai-grading.git "$env:USERPROFILE\.gemini\config\skills\lightroom-ai-grading"
```

### 2. 安装 Lightroom Classic 插件
运行一键安装脚本，将 `AntigravityLR.lrplugin` 复制到 `%APPDATA%\Adobe\Lightroom\Modules\`：

```powershell
powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.gemini\config\skills\lightroom-ai-grading\scripts\install_plugin.ps1"
```

### 3. 启用与验证
1. 启动（或重启）**Lightroom Classic**，插件会自动加载；也可在菜单 **文件 → 增效工具管理器** 确认「Antigravity AI 调色桥接」处于绿色运行状态。
2. 在目录中选中一张照片，测试连通性：

```powershell
python "$env:USERPROFILE\.gemini\config\skills\lightroom-ai-grading\scripts\lr_cli.py" ping
```

返回 `"ok": true` 即表示联调成功！

---

## 在新对话中使用

打开 Lightroom Classic 并选中照片，在任意新 Antigravity 对话中直接说：

- 「帮我修一下 Lightroom 里当前选中的这张图，想要温暖回忆胶片感，不要加颗粒」
- 「根据画面内容帮我拯救当前这张废片，可以裁切和矫正透视」
- 「屏幕有点太亮了，局部压暗一下」

Antigravity 会自动识别并加载 `lightroom-ai-grading` Skill 完成全流程闭环调色。

---

## 常用 CLI 命令

```powershell
# 检测连接状态
python scripts/lr_cli.py ping

# 读取当前选中照片的 EXIF、ISO、方向与调色参数
python scripts/lr_cli.py info
python scripts/lr_cli.py info --full

# 创建虚拟副本并自动切换至修改照片模块
python scripts/lr_cli.py virtual-copy --name "Antigravity 精修"

# 应用 JSON 参数文件（默认开启虚拟副本保护）
python scripts/lr_cli.py apply --file "$env:LOCALAPPDATA\AntigravityLR\iter1.json" --history "Antigravity 调色"

# 导出预览图供 AI 视觉复盘
python scripts/lr_cli.py export --tag iter1 --max-size 1600

# 启用 Lightroom 原生 AI 降噪（LR 14.5+ 自动生效，旧版自动提示）
python scripts/lr_cli.py ai-denoise --amount 45

# 保存快照供 A/B 对比
python scripts/lr_cli.py snapshot --name "Iter1-初稿"
```

## License

MIT
