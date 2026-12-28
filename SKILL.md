---
name: lightroom-ai-grading
description: >-
  Control local Adobe Lightroom Classic via its Lua bridge plugin and Python CLI
  for non-destructive AI photo editing and visual-feedback grading loops. Use when
  the user asks to edit, color-grade, rescue, crop, straighten, denoise, or locally
  mask photos open in Lightroom Classic, create virtual copies/snapshots, adjust
  develop sliders, or troubleshoot the AntigravityLR plugin.
---

# Lightroom Classic AI 调色工作流

通过本地 `AntigravityLR.lrplugin` 插件与 `scripts/lr_cli.py` 直接操控本机 Adobe Lightroom Classic，完成「分析原片 → 建虚拟副本 → 调色/裁切/蒙版 → 导出预览看图复盘 → 迭代精修」的闭环。

## 路径与工具约定

- **CLI 脚本**：本 skill 目录下的 `scripts/lr_cli.py`（Windows 全局默认位于 `~/.gemini/config/skills/lightroom-ai-grading/scripts/lr_cli.py`）。
- **插件安装脚本**：`scripts/install_plugin.ps1`（将 `plugin/AntigravityLR.lrplugin` 同步到 `%APPDATA%\Adobe\Lightroom\Modules\`）。
- **通信与预览缓存目录**：`%LOCALAPPDATA%\AntigravityLR`（纯 ASCII 本地目录，避免 OneDrive 文件锁和 Windows Lua 中文路径编码问题）。
- **参数传递**：调色 JSON 一律写入 `%LOCALAPPDATA%\AntigravityLR\*.json` 后通过 `--file` 传入 `lr_cli.py apply`，避免 PowerShell 引号转义出错。

## 标准修图流程

按顺序执行；每一步都有明确的完成判据，不得跳过看图复盘直接交付。

### 1. 检查连接状态
```powershell
python "<skill_dir>\scripts\lr_cli.py" ping
```
- **完成判据**：返回 `"ok": true` 且 `activePhoto` 非空；同时记录 `lrVersion` 与 `aiDenoiseSupported`（决定后续高感降噪能否自动触发原生 AI 降噪）。
- **若超时或插件未加载**：提醒用户确认 Lightroom Classic 已打开且选中照片；若首次安装，运行 `powershell -ExecutionPolicy Bypass -File "<skill_dir>\scripts\install_plugin.ps1"` 并在 Lightroom「文件 → 增效工具管理器」中点击「重新载入增效工具」。

### 2. 读取原片信息、ISO 噪点审计与 AI 降噪决策
```powershell
python "<skill_dir>\scripts\lr_cli.py" info
python "<skill_dir>\scripts\lr_cli.py" export --tag before_orig --max-size 1600
```
- 用 `read_file`（高分辨率）打开导出的 `before_orig.jpg` 仔细审图。
- **先检查 ISO、暗部提亮需求与实际噪点**，降噪一律**优先使用 Lightroom 原生 AI 降噪**，避免盲目使用传统涂抹式明亮度降噪：
  - **低感干净（ISO ≤ 400 且无需重度拉暗部）**：无需 AI 降噪，保持 `LuminanceSmoothing = 0`（仅留默认 `ColorNoiseReduction = 25`），保住最大锐度。
  - **高感或暗部噪点明显（ISO ≥ 800 或需要大幅拉亮阴影）**：
    1. 若 `aiDenoiseSupported` 为 `true`（LR 14.5+）：创建虚拟副本后直接执行 `python "<skill_dir>\scripts\lr_cli.py" ai-denoise --amount <30~60>` 启用无损 AI 降噪，同时保持 `LuminanceSmoothing = 0`。
    2. 若 `aiDenoiseSupported` 为 `false`（如 LR 14.3.1 等旧版 SDK 尚未开放 AI 降噪接口）：**暂停调色并明确提示用户在 Lightroom「细节」面板手动点击一次「降噪（AI 降噪）」生成干净的 `-Enhanced-NR.dng` 后选中它**，再由 Agent 接管建虚拟副本并继续精修；仅在用户明确表示跳过 AI 降噪时，才改用克制的传统 `LuminanceSmoothing`。
- **若计划裁切、透视矫正或局部蒙版**：再读一次 `info --full` 获取 `orientation` 字段，并查阅 [`references/lr-sdk-and-masks.md`](references/lr-sdk-and-masks.md)。
- **完成判据**：明确写出原片 EXIF/ISO 噪点评估与 AI 降噪决策、曝光与白平衡问题、构图取舍和目标色彩方向。

### 3. 创建虚拟副本保护原片
```powershell
python "<skill_dir>\scripts\lr_cli.py" virtual-copy --name "Antigravity 精修"
```
- `lr_cli.py apply` / `reset` / `auto-tone` / `auto-wb` 默认开启虚拟副本保护（`requireVirtualCopy = true`），若误选原片会被自动拦截。
- **完成判据**：返回的 `virtualCopy.isVirtualCopy` 为 `true`，且 Lightroom 已自动切换到该虚拟副本的 `develop` 模块。

### 4. 分轮调色与视觉闭环复盘
1. 将调色参数写入 `%LOCALAPPDATA%\AntigravityLR\iter1.json`，执行写入并导出预览：
   ```powershell
   python "<skill_dir>\scripts\lr_cli.py" apply --file "$env:LOCALAPPDATA\AntigravityLR\iter1.json" --history "Antigravity 初调：..."
   python "<skill_dir>\scripts\lr_cli.py" export --tag iter1 --max-size 1600
   ```
2. 用 `read_file` 检查 `iter1.jpg`，重点核验：
   - 高光是否过曝/发死、暗部是否发灰发闷；
   - 裁切是否精准、透视矫正后是否出现白边角；
   - 局部蒙版是否准确命中目标且边缘无黑边/生硬光晕；
   - 是否严格遵守用户约束（例如用户要求「不要颗粒」则必须显式保持 `GrainAmount = 0`）。
3. 至少完成一次针对性二次精修（修正初稿瑕疵或叠加局部蒙版），并用 `snapshot` 留存关键版本方便用户在 Lightroom 左侧「快照」面板一键 A/B 对比：
   ```powershell
   python "<skill_dir>\scripts\lr_cli.py" snapshot --name "Iter1-初稿"
   ```
- **完成判据**：最终预览图经 `read_file` 肉眼确认无裁剪白边、无过曝死白、无异常色偏或穿帮蒙版，且最新状态已保存快照。

### 5. 按需参考扩展文档
- 竖拍裁切坐标映射（`DA`/`BC`）、`PerspectiveUpright` 枚举、`MaskGroupBasedCorrections` 蒙版 JSON 结构、导出画质与体积建议，按需读取：[`references/lr-sdk-and-masks.md`](references/lr-sdk-and-masks.md)。
