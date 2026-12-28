# Lightroom Classic SDK 裁切、透视、蒙版与导出参考

仅在涉及**竖拍裁切**、**几何透视矫正**、**局部蒙版**或**导出参数建议**时查阅本文件。

---

## 1. 裁切坐标与 EXIF `orientation` 映射

Lightroom Classic 的 `CropLeft / CropRight / CropTop / CropBottom`（范围 `0.0 ~ 1.0`）始终定义在**未旋转传感器坐标系（`AB`）**中，而不是屏幕视觉方向。操作竖拍照片前必须先从 `lr_cli.py info --full` 读取 `orientation`：

- **`AB`**（0° 正常横拍）：直接使用视觉坐标 `(vLeft, vTop, vRight, vBottom)`。
- **`DA`**（逆时针旋转 90° / 顺时针 270°，常见相机竖拍）：
  - `CropTop = vLeft`
  - `CropBottom = vRight`
  - `CropLeft = 1 - vBottom`
  - `CropRight = 1 - vTop`
  - 传感器单点映射：`sx = 1 - vy`，`sy = vx`（写蒙版坐标时同样适用）。
- **`BC`**（顺时针旋转 90°）：
  - `CropTop = 1 - vRight`
  - `CropBottom = 1 - vLeft`
  - `CropLeft = vTop`
  - `CropRight = vBottom`
  - 传感器单点映射：`sx = vy`，`sy = 1 - vx`。
- **`CD`**（180° 倒置）：
  - `CropLeft = 1 - vRight`，`CropRight = 1 - vLeft`，`CropTop = 1 - vBottom`，`CropBottom = 1 - vTop`。

每次裁切后务必导出预览并用 `read_file` 复核画面构图。

---

## 2. 几何透视矫正（Transform / Upright）

- 开启条件：`"EnableTransform": true`，**务必同时设置 `"CropConstrainToWarp": 1`** 避免边缘出现白色未填充三角区。
- `PerspectiveUpright` 枚举值：
  - `0`：关闭
  - `1`：自动（Auto）
  - `2`：完全（Full，同时强拉水平和垂直；**两点透视斜角建筑慎用**，极易造成画面大角度歪斜）
  - `3`：水平（Level）
  - `4`：垂直（Vertical，建筑摄影最常用，只拉直所有竖直线）
- 推荐同步开启 `"EnableLensCorrections": true` 与 `"AutoLateralCA": 1` 消除强光紫边。

---

## 3. 原生局部蒙版（`MaskGroupBasedCorrections`）

Lightroom Classic 11+ 使用统一蒙版数组 `MaskGroupBasedCorrections`（需同步设置 `"EnableMaskGroupBasedCorrections": true`）。

### 局部滑块数值换算（与全局滑块不同）
- `LocalExposure2012`：范围 `[-1.0, +1.0]`，对应 `[-4.0 EV, +4.0 EV]`（例如 `-0.25` ≈ `-1.0 EV`）。
- 其余 `LocalHighlights2012`、`LocalShadows2012`、`LocalWhites2012`、`LocalBlacks2012`、`LocalContrast2012`、`LocalClarity2012`、`LocalDehaze`、`LocalTemperature`、`LocalSaturation`：范围 `[-1.0, +1.0]`，对应界面 `[-100, +100]`。

### 径向渐变蒙版（`Mask/CircularGradient`）模板
```json
{
  "EnableMaskGroupBasedCorrections": true,
  "MaskGroupBasedCorrections": [
    {
      "What": "Correction",
      "CorrectionAmount": 1,
      "CorrectionActive": true,
      "CorrectionName": "局部高亮压暗",
      "CorrectionSyncID": "A1B2C3D4E5F640018001000000000001",
      "LocalExposure2012": -0.22,
      "LocalHighlights2012": -0.60,
      "LocalWhites2012": -0.45,
      "LocalShadows2012": 0.25,
      "LocalBlacks2012": 0.12,
      "CorrectionMasks": [
        {
          "What": "Mask/CircularGradient",
          "MaskActive": true,
          "MaskName": "径向蒙版",
          "MaskBlendMode": 0,
          "MaskInverted": false,
          "MaskSyncID": "A1B2C3D4E5F640018001000000000011",
          "MaskValue": 1,
          "Top": 0.24,
          "Left": 0.18,
          "Bottom": 0.56,
          "Right": 0.52,
          "Angle": 0,
          "Midpoint": 60,
          "Roundness": 0,
          "Feather": 30,
          "Flipped": true,
          "Version": 2
        }
      ]
    }
  ]
}
```
> **暗部边界保护技巧**：压暗屏幕/窗户等高亮区域时，在同一个蒙版内加入正向 `LocalShadows2012`（`+0.20~0.28`）和 `LocalBlacks2012`（`+0.10~0.15`），可抵消羽化边缘对深色边框或前景暗物的误压，杜绝黑边光晕。

### 线性渐变蒙版（`Mask/Gradient`）模板
```json
{
  "What": "Mask/Gradient",
  "MaskActive": true,
  "MaskName": "顶部天空渐变",
  "MaskBlendMode": 0,
  "MaskInverted": false,
  "MaskSyncID": "B1B2C3D4E5F640028001000000000011",
  "MaskValue": 1,
  "FullX": 0.92,
  "FullY": 0.55,
  "ZeroX": 0.66,
  "ZeroY": 0.55
}
```
（`FullX/FullY` 为 100% 强度起点，`ZeroX/ZeroY` 为 0% 衰减终点；同样遵循 `orientation` 传感器坐标系。）

---

## 4. 白平衡与 RAW/JPEG 差异

- **RAW 文件**：`Temperature` 为开尔文色温（如 `5500`、`6800`），`Tint` 为 `-150 ~ +150`。
- **JPEG/TIFF/PNG 文件**：`Temperature` 和 `Tint` 均为相对值 `-100 ~ +100`。
- 插件在检测到 `Temperature` 或 `Tint` 时会自动补全 `"WhiteBalance": "Custom"`。

---

## 5. 推荐导出参数（画质与体积平衡）

| 场景 | 格式 | 品质 | 色彩空间 | 尺寸建议 |
| :--- | :--- | :--- | :--- | :--- |
| 社交平台（小红书/微信/手机） | JPEG | `82 ~ 85` | `sRGB` | 长边 `2560 ~ 3000 px`（避开平台暴力压缩） |
| 全尺寸高画质留档 | JPEG | `85` | `sRGB` | 不缩放（品质 85 比 100 体积省 60%+ 且肉眼无差） |
| 个人极限省空间存档（新设备） | AVIF | `75 ~ 80` | `sRGB` | 不缩放或按需（社交平台兼容性仍以 JPEG 为主） |

---

## 6. Lightroom 原生 AI 降噪版本兼容说明

| Lightroom Classic 版本 | AI 降噪形态 | Lua SDK 自动触发 | 插件行为 |
| :--- | :--- | :--- | :--- |
| **14.3.x 及更早** | 增强弹窗生成物理 `*-Enhanced-NR.dng` | 不支持 | `ping` 返回 `aiDenoiseSupported: false`；`ai-denoise` 返回明确提示，引导用户手动点一次 AI 降噪后接管 |
| **14.4** | 无损集成在「细节」面板 | 早期 14.4 缺失 SDK 接口 | 同上，自动检测 `LrDevelopController.setEnhance` 是否存在 |
| **14.5+** | 无损集成在「细节」面板 | 原生支持 `setEnhance("denoise", true, amount)` | `ai-denoise` 自动启用无损 AI 降噪并设定强度（推荐：中等噪点 `30~45`，高感夜景 `50~65`） |
