# MT4 Panel Performance Template（MQL4 面板性能基底模板）

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

一个面向 MetaTrader 4（MT4）的 MQL4 单文件面板基底模板（base template），聚焦在**界面性能与高 DPI 适配**，可作为后续策略面板（strategy panel）、订单管理面板的起步骨架。

## 能力特性（Features）

- **原生对象方案**：用 `OBJ_RECTANGLE_LABEL` 做背景、`OBJ_LABEL` 做文字，不依赖第三方 GUI 库。
- **系统字体**：Arial 系统字体直接支持中文，无需自定义点阵字体。
- **对象注册表（object registry）**：记录每个控件的相对坐标，拖动时批量移动，不重建对象。
- **事件节流（throttle）**：鼠标事件只写目标状态，由 `OnTimer` 按 30ms 间隔统一消费，避免高频重绘卡住 CPU。
- **可视行滚动**：滚动时只更新当前可视行的文字内容，200 行数据拖动也不卡顿。
- **DPI 感知**：通过 `TERMINAL_SCREEN_DPI` 读取系统 DPI，高分辨率屏幕自动等比放大。
- **字号缩放**：`UserFontSize` 输入参数调节字号，调整后面板整体等比放大。
- **基准尺寸集中定义**：所有基准宽高、行距、内边距以 `BASE_` 前缀宏定义，改一处全局生效。

## 文件结构（Structure）

| 文件 | 说明 |
| --- | --- |
| `PanelPerf_v5.00.mq4` | 单文件面板模板，含对象注册表、拖动节流、可视行滚动、DPI 与字号缩放。 |

## 使用方法（Usage）

1. 将 `PanelPerf_v5.00.mq4` 复制到 MT4 数据目录的 `MQL4/Experts/` 下。
2. 在 MetaEditor 中打开并编译（编译产物 `.ex4` 不纳入版本库）。
3. 把 EA 挂到任意图表，调节 `UserFontSize` 观察面板随字号等比缩放。

## 环境要求（Requirements）

- MetaTrader 4 终端
- MQL4 编译器（MetaEditor 4）
- 纯原生 MQL4，**无 DLL 依赖**

## 工程要点（Engineering Notes）

- **纯原生 MQL4**：不调用外部 DLL，仅使用 MT4 内置图表对象与定时器。
- **编译状态**：MetaEditor 4 编译通过，`0 errors, 0 warnings`。
- **性能设计**：对象注册表批量移动避免重建；`OnTimer` 30ms 节流消费鼠标事件；滚动只刷新可视行。
- **几何与字号解耦**：几何尺寸走缩放像素换算，字号取磅值本身，避免高 DPI 下双重放大。
- **编码规范**：源码 UTF-8 带 BOM，基准尺寸以 `BASE_` 前缀集中定义。

## 风险声明（Disclaimer）

本仓库为界面模板与学习示例，不构成任何投资建议。交易存在亏损风险，实盘使用前请在策略测试器（Strategy Tester）中充分回测并自行承担风险。

## 许可证（License）

MIT License，详见 [LICENSE](LICENSE)。
