# Toss 界面规范手册

**适用范围**　Toss for iPhone+iPad 的 macOS 设置窗口、菜单栏弹窗和设置引导。字体、颜色与控件样式以 Toss 2.0.1（Build 222，源码提交 `5060da1`）为准。实测表保留原窗口的测量基线，尺寸单位为 macOS 点（pt）。[字体要求图][requirements] · [颜色要求图][color-requirements] · [设置窗口][settings]

## 配色 · Paper & Ink

颜色必须按用途使用下表的 sRGB 色值。配色表和配图使用 Paper White `#FAF9F6`。

| 用途 | 浅色 Light | 深色 Dark |
| --- | --- | --- |
| 设置窗口、菜单栏弹窗、设置引导底色 `background` | `#FAF9F6` | `#060606` |
| 大标题、分组标题、设置项名称 `ink` | `#060606` | `#FAF9F6` |
| 胶囊按钮文字、键帽符号、引导检查状态主文字 | `#060606` | `#FAF9F6` |
| 辅助说明、一般状态文字、下划线按钮文字 `secondaryText` | `#757575` | `#757575` |
| 分隔线与文字按钮下划线 `divider` | `#DCDAD2` | `#242424` |
| 胶囊按钮和键帽底色 | `#FAF9F6` | `#191919` |
| 胶囊按钮和键帽描边 | `#D8D3C8`，1 pt | — |
| 下拉菜单默认 / 按下底色 | `#EDECEA` / `#E2E1DF` | macOS 原生 |
| 下拉菜单文字和箭头 | `#242424`（macOS 系统文字色采样） | macOS 原生 |
| 暂停、等待的状态圆点 `muted` | `#65645F` | `#A3A19A` |
| 已连接、已配对、已允许的状态圆点 `ok` | `#2E9E5B` | `#2E9E5B` |
| 连接中、未连接的状态圆点 `accent` | `#DD652D` | `#DD652D` |
| 设置引导步骤条 · 已完成 | `#060606` | `#FAF9F6` |
| 设置引导步骤条 · 当前步骤 | `#060606` | `#242424` |
| 设置引导步骤条 · 未到达 | `#DCDAD2` | `#242424` |
| 活动进度条（轨道 / 填充） | `#DCDAD2` / `#060606` | `#262626` / `#FAF9F6` |
| 菜单栏上传箭头（Codex / Claude） | `#0285FF` / `#DD652D` | `#0285FF` / `#DD652D` |

窗口统一使用实色背景，透明标题栏与内容连成一面。状态圆点配合文字，文字应说清楚当前状态。页首状态有 ` · ` 分隔符时，前半段必须使用主文字色。[配色与窗口样式][palette] · [状态更新][status] · [菜单栏分隔线][popover-rule] · [引导分隔线和步骤条][guide-rule]

设置窗口和设置引导的深色键帽必须与胶囊按钮共用 `#191919`。设置窗口的快捷键加号使用 `#757575`，引导里的加号使用 `muted`。[键帽样式][guide-keycaps] · [引导快捷键][guide-shortcuts]

菜单栏弹窗的标题、说明、状态点和分隔线沿用上表。弹窗里的 `Check connection` 和 `Settings` 用胶囊按钮配色，`Export Logs` 和 `Diagnostics` 用文字按钮及下划线配色。[弹窗背景][popover-surface] · [弹窗控件][popover-controls] · [上传箭头][upload-arrow]

Build 216 的数码测色计记录保留作外观参照。深色下拉菜单的静止底色在本机量到 `#191919`，该控件由 macOS 原生绘制。[下拉菜单样式][picker]

Toss 品牌强调色为 `#770707`。规范图用它标示重点尺寸。

## 字体与层级

大标题与分组标题必须使用 Source Serif 4 SemiBold（英文）和宋体 SC 粗体（简中，`STSongti-SC-Bold`）。字号按使用位置确定。

| 标题 | 字号 |
| --- | ---: |
| 设置窗口主标题 `Toss` | 34 pt |
| 设置分组标题 `Shortcuts`、`Setup` | 18 pt |
| 菜单栏弹窗标题 | 22 pt |
| 设置引导步骤标题 | 26 pt |

正文与控件文字必须使用 Hanken Grotesk（英文）和冬青黑体（简中，Hiragino Sans GB）。简中常规及中等字重使用 W3。键帽符号必须使用 macOS 系统字体。

| 位置 | 字号 | 英文字重 |
| --- | ---: | --- |
| 设置项名称 | 14.5 pt | Regular |
| 设置项和菜单栏说明 | 12.5 pt | Regular |
| 设置窗口页首状态 | 14 pt | Regular |
| 设置行内状态、菜单栏弹窗页首状态 | 13.5 pt | Regular |
| 菜单栏截图行标题 / 任务状态 | 13.5 / 13 pt | Regular |
| 引导步骤计数 / 列表编号 | 12 / 13 pt | Regular |
| 引导主说明 / 细节 / 检查状态 | 14 / 12.5 / 13.5 pt | Regular |
| 常规 / 紧凑胶囊按钮 | 13 / 12.5 pt | Medium |
| 下拉菜单、下划线文字按钮 | 13 pt | Regular |
| 键帽符号 | 13 pt | 系统 Medium |

页首状态有 ` · ` 分隔符时，前半段的英文使用 Medium。拉丁字体随应用打包，缺失时使用对应的 macOS 系统字体。[字体注册与回退][font] · [字体资源打包][assets] · [弹窗字体][popover-type] · [引导字体][guide-type]

## 布局与分组

- **内容列。** 内容列左右各留 `36 pt`。页首、分组标题、行标题、分隔线和底部操作沿同一内容列对齐。行标题在左，状态和控件分布在右侧，行内垂直居中。
- **垂直间距。** 顶部到内容栈是 `44 pt`，内容栈到窗口底部是 `36.75 pt`。页首到第一组标题 `30 pt`，两组之间 `28 pt`，分组标题到首条分隔线 `8 pt`。最后一条分隔线到页脚按钮行 `30 pt`，按钮行到卸载项 `18 pt`。
- **设置行。** 首尾和行间使用 `1 pt` 分隔线。每行上下内边距各 `12 pt`，行高至少 `52 pt`。说明在主标题下方，间隔 `4 pt`，换行时增加 `3 pt` 行间距。空说明折叠，较长说明可撑高所在行。窗口随内容调整高度，顶部保持在原位。
- **页首。** 主标题及其下方的说明或状态文字组成标题区。标题区与首个分组标题之间只留空白，不加分隔线。左侧为 `Toss` 和一行状态，间隔 `8 pt`。右侧为快捷键总开关操作 `Turn On` / `Turn Off`（打开 / 关闭），与状态所在的下方对齐。
- **快捷键 Shortcuts。** `ChatGPT / Codex` 使用左右 `⌥` 同时按下，`Claude` 使用左右 `⇧` 同时按下。iPad 和 iPhone 均配对时，两行英文说明分别为 `Both Option keys · press twice for iPhone` 和 `Both Shift keys · press twice for iPhone`。右侧用两枚键帽加 `+` 表示组合。
- **常规 Setup。** 从上到下为设备（`iPad / iPhone`）、辅助功能、连接、登录时打开、显示通知、外观、语言。设置项右端按作用提供状态、按钮、开关或下拉菜单。
- **页脚。** 左侧依次为设置引导、诊断信息和更多，右侧为退出 Toss。卸载入口单独位于下一行左侧。连接检查、取消截图、刷新权限、忘记设备归入「更多」。

[布局与分组实现][settings] · [窗口高度调整][fit]

### 菜单栏弹窗内边距

从弹窗主体的平直边缘起量，不计顶部箭头和外部阴影。顶边到 `Toss` 标题字形顶部、底边到胶囊按钮下缘各 `26 pt`。左右两边到分隔线的同侧端点各 `20 pt`。[Build 226 弹窗布局][popover-insets] · [边距测量方法][popover-measurement]

### 示意图比例

示意图可简化外观或省略控件。保留的元素沿用对应窗口状态的相对坐标、边距与间隔。局部放大时，两轴使用同一比例，标注仍写原始 pt 值。

窗控以外框左上角为原点，三个圆心依次为 `(16, 16)`、`(39, 16)` 和 `(62, 16)` pt，相邻圆心距 `23 pt`，可见外径约 `14 pt`。总览和局部图的三个窗控均采用缩放按钮的灰色 `#D7D6D3`。

## 控件

| 控件 | 规格与用法 |
| --- | --- |
| 胶囊按钮 `SettingsPill` | 主操作用 32 pt 规格，常规操作多用 27 pt 规格。两种尺寸使用同一套配色。浅色使用纸白底和 1 pt 描边。深色使用 `#191919`，阴影为 26% 黑色、向下偏移 2 pt、模糊半径 3 pt。 |
| 文字按钮 | `Quit Toss`、`Uninstall Toss…` 和引导页的 `Back` 使用下划线文字。 |
| 开关 `SettingsSwitch` | 用于持续生效的布尔设置。点击和拖拽由系统 `Toggle` 处理。登录项与通知开关保留对应的辅助功能名称。 |
| 键帽 `SettingsKeycap` | `28 × 26 pt`，绘制圆角为 `6 pt`。两枚键帽和 `+` 之间各留 `7 pt`。浅色沿用胶囊描边，深色沿用胶囊底色和阴影。键帽提供按压反馈，实际快捷键由左右修饰键触发。 |
| 下拉菜单 `NSPopUpButton` | 外观提供跟随系统、浅色和深色。语言默认跟随系统，各语言用自身名称显示。选择生效的语言后，Toss 重新打开并回到设置窗口。 |
| 状态 `SettingsStatus` | 圆点 `7 × 7 pt`，距文字 `8 pt`。右侧状态随配对、权限和连接状态更新，空状态折叠。 |

[按钮、开关、键帽与状态][controls] · [外观和语言选择][appearance]

### 胶囊按钮 · 高度和端部圆弧

Build 214 沿用这两种尺寸。胶囊两端各为半圆，浅色描边外缘的圆弧半径为可见高度的一半。

| 操作类型 | 可见高度 | 两端半径 | 按钮 |
| --- | ---: | ---: | --- |
| 主操作（Primary Actions） | 32 pt | R16 | 改变 Toss 的运行状态（`Turn On` / `Turn Off`），推进或完成设置引导（`Continue` / `Done`）。 |
| 辅助操作（Secondary Actions） | 27 pt | R13.5 | 重试连接（`Retry`）、打开设置引导（`Setup guide`）、查看诊断（`Diagnostics`）或打开更多选项（`More…`）。 |

[胶囊按钮样本与开关详图](drawings/Toss%20Settings%20Measurements%20-%2067.75%20pt%20-%20Switch%20Details.pdf)

### 开关 · 静止状态

以轨道外接矩形左上角为 `(0, 0)`，坐标单位为 pt，向右和向下为正。

- **轨道 Track。** 外接矩形宽 `34 pt`，高 `20 pt`。按以下步骤画外轮廓。

  1. **左端圆弧。** 以 `(10, 10)` 为圆心，取半径 `10 pt` 的 `180°` 左半圆。从上切点 `(10, 0)` 出发，经最左点 `(0, 10)` 到下切点 `(10, 20)`。
  2. **右端圆弧。** 将左弧沿垂直中线 `x = 17` 镜像，得到圆心为 `(24, 10)` 的右半圆。右弧从上切点 `(24, 0)` 出发，经最右点 `(34, 10)` 到下切点 `(24, 20)`。
  3. **水平切线。** 在 `y = 0` 连接两端上切点，在 `y = 20` 连接两端下切点。两段均从 `x = 10` 到 `x = 24`，各长 `14 pt`，在端点与圆弧相切。

- **滑块 Thumb。** 半径 `8 pt`，直径 `16 pt`。OFF 时圆心在 `(10, 10)`，ON 时在 `(24, 10)`，分别与所在的轨道半圆同心。上下边距各为 `2 pt`。沿水平中线，滑块到所在端的间距为 `2 pt`，到对侧端的间距为 `16 pt`。OFF 与 ON 之间的水平行程为 `14 pt`。

| 状态 | 浅色 Light 轨道 | 浅色 Light 滑块 | 深色 Dark 轨道 | 深色 Dark 滑块 |
| --- | --- | --- | --- | --- |
| OFF | `#DCDAD2` | `#FAF9F6` | `#262626` | `#FAF9F6` |
| ON | `#060606` | `#FAF9F6` | `#FAF9F6` | `#060606` |

静止时，轨道和滑块平绘。禁用状态以 50% 不透明度绘制。按下或拖动时使用系统开关的交互效果。尺寸以静止轮廓为准。

[静止开关的几何与绘制][switch] · [浅色与深色配色][palette]

## 实测基准 · English / Light

下表保留 Build 188 的实测基线。按可见字形、分隔线中心和控件轮廓测量，从实际窗口边缘起算。测量图采用 Build 214 浅色窗口样式，状态点以 Build 215 配色为准，沿用原图的标线与取值。[窗口测量图](drawings/Toss%20Settings%20Measurements%20-%2067.75%20pt.png)

| 测量起止点 | Build 188 实测 |
| --- | ---: |
| 窗口顶部 → `Toss` 可见字形顶部 | 56.0 pt |
| 窗口左边 → `Toss` 可见字形左边（`x`） | 36.5 pt |
| 左上角窗口按钮底边 → `Toss` 可见字形顶部（`y`） | 33.0 pt |
| 窗口左右边 → 对应的内容列边界 | 左右各 36.0 pt |
| 窗口顶部 → `Toss` 可见字形垂直中点 | 67.75 pt |
| `Toss` 可见字形底部 → 状态文字顶部 | 22.5 pt |
| 快捷键末条分隔线底边 → `Setup` 可见字形顶部 | 34.5 pt |
| 设备、辅助功能、登录时打开、显示通知各行的上下分隔线中心 | 53.0 pt |
| 登录时打开的开关轨道 | 34.0 × 20.0 pt |
| 外观、语言下拉菜单的可见高度 | 各 24.0 pt |
| 卸载链接下划线 → 窗口底边 | 43.5 pt |
| 设置引导与卸载项之间可见留白的垂直中点 → 窗口底边 | 68.0 pt |

以 Build 214 的浅色配对窗口复核，页脚的这两个距离分别为 43.5 pt 和 68.0 pt。测量图沿用原标注中的 43.0 pt 和 67.75 pt。

走查优先确认内容左右对齐、分隔线完整、长说明仍保留留白、控件状态可识别。用浅色和深色各复核一次，再检查英文与简中；切换语言或设备状态后，重新核对窗口高度和底部操作位置。

[requirements]: drawings/Toss%20Settings%20Measurements%20-%2067.75%20pt%20-%20Switch%20Details.pdf#page=6
[color-requirements]: drawings/Toss%20Settings%20Measurements%20-%2067.75%20pt%20-%20Switch%20Details.pdf#page=7
[settings]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/TossApp.swift#L648
[palette]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/SettingsStyle.swift#L136
[status]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/SettingsStyle.swift#L664
[font]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/SettingsStyle.swift#L188
[assets]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/scripts/build-release.py#L147
[fit]: https://github.com/ashzene/Toss/blob/37231b17cc41171876d979f3928f0d2c0cf51b47/Sources/TossApp.swift#L1054
[controls]: https://github.com/ashzene/Toss/blob/37231b17cc41171876d979f3928f0d2c0cf51b47/Sources/SettingsStyle.swift#L301
[appearance]: https://github.com/ashzene/Toss/blob/37231b17cc41171876d979f3928f0d2c0cf51b47/Sources/TossApp.swift#L826
[switch]: https://github.com/ashzene/Toss/blob/37231b17cc41171876d979f3928f0d2c0cf51b47/Sources/SettingsStyle.swift#L456
[picker]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/SettingsStyle.swift#L363
[popover-rule]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/MenuBarStatus.swift#L254
[popover-insets]: https://github.com/ashzene/Toss/blob/6d0766a26c927360ad50ccbd52959708577d10ed/Sources/MenuBarStatus.swift#L204-L270
[popover-measurement]: https://github.com/ashzene/Toss/blob/6d0766a26c927360ad50ccbd52959708577d10ed/Tests/LogExportUITests.swift#L20-L62
[guide-rule]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/Onboarding.swift#L832
[guide-keycaps]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/SettingsStyle.swift#L603-L646
[guide-shortcuts]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/Onboarding.swift#L733
[popover-surface]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/MenuBarStatus.swift#L157
[popover-controls]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/MenuBarStatus.swift#L232
[popover-type]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/MenuBarStatus.swift#L274
[guide-type]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/Onboarding.swift#L694
[upload-arrow]: https://github.com/ashzene/Toss/blob/5060da155dd116273e14a94e7dfdcd6c7368046f/Sources/MenuBarStatus.swift#L130
