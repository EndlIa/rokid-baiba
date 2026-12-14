# 摆摆

你的 AI 空间整理搭子 —— 看一眼乱掉的桌面，生成有顺序的整理步骤，陪你一步一步做完。

## 定位

摆摆是一个 Rokid AIUI 智能体。用户选择整理目标（腾出工作空间 / 整理桌面 / 腾出绘图空间），主动拍一张桌面照片，助手结合照片与目标生成 3–5 条可执行步骤，一次显示一条，用户单击推进，走完给出结束状态。

## 能力边界

- ✅ 已实现：首页吉祥物动画（离线烘焙图集 + Canvas 逐帧播放）、目标选择、主动拍照（带单色绿四角取景 HUD）、视觉模型分析（`LanguageModel` 多模态）、物体与目标落点归一化框（`box` / `targetBox`）与九宫格方位（`from` / `to`）生成与校验、实拍单色绿线稿与空间轨迹叠加 Canvas HUD、点头确认（`enableWorldAwareness` + `onHeadGesture`）、逐步引导、完成后的可选再拍一张与前后对比/单图降级回看反馈、失败重试、独立的示例流程
- 已开发、待模拟器与真机验证：人体工学照片分析、断舍离逐件决策、用户确认的物品位置记录及语音查找、房间概念布局与方案动画；支持情况以设备与服务实际运行结果为准。
- 已开发、待验证：整理步骤支持主动触发语音播报和限定语音指令（上一/下一步、播报、停止）；长按交互、语音服务及权限需实际设备验证。
- ⏳ 待接入：其他功能的语音控制、实时三维（等 AIUI 0.22 的 `<model>` 与空间模式铺到真机）
- ❌ 不承诺：实时视频流持续追踪。相机拍摄范围与眼镜显示范围不同，分析存在延迟，叠加线稿与轨迹框基于当次拍摄静态帧锚定

## 页面结构

| 页面 | 路径 | 职责 |
|---|---|---|
| 首页 | `pages/index/index.ink` | 动画形象与功能入口 |
| 整理流程 | `pages/organize/organize.ink` | 选目标、拍照分析、逐步引导、可选回看 |
| 舒适办公 | `pages/ergonomics/ergonomics.ink` | 结合照片和场景给出通用建议 |
| 断舍离 | `pages/declutter/declutter.ink` | 识别可见物品，用户逐件选择去向并回顾 |
| 物品记忆 | `pages/memory/memory.ink` | 用户确认的本地文字记录、查找与管理 |
| 房间布局 | `pages/room/room.ink` | 概念方案与非实测的动态示意 |

## 模块划分

- `utils/organizer.js` — 目标定义、示例数据、prompt、`LanguageModel` 调用、JSON 解析与结构校验
- `utils/spatial.js` — 桌面物体框/九宫格方位归一化、透视区域映射、贝塞尔轨迹计算与 Sobel 单色绿边缘线稿提取
- `utils/visionCanvas.js` — AIUI Canvas 2D 实拍线稿底图解码与空间锁定框/弧形轨迹叠加渲染
- `utils/camera.js` — 拍照取图（保留原始二进制与 base64 dataUrl），封装超时
- `utils/flow.js` — 纯状态逻辑：单击意图、步骤推进边界、界面文案。不碰 DOM、相机和模型，可单独测试
- `utils/featureAnalysis.js`、`utils/featurePage.js` — 扩展功能的模型分析、校验与页面逻辑
- `utils/roomTransition.js` — 房间方案示意的过渡插值
- `utils/memory.js` — 用户确认的物品位置存储和查询
- `utils/async.js` — 带超时的 `raceTimeout`
- `utils/appInfo.js` — 应用名与文案
- `utils/mascot.js` — 首页吉祥物的图集播放器：按经过时间取帧，并叠加程序化浮动
- `assets/logo.png` — 智能体图标，由 `app.json` 的 `logo` 字段引用；提审时另需在 AIUI Studio 的「构建与提审」上传一份
- `assets/mascot-atlas.png` — 离线烘焙的吉祥物动画图集（8 列 × 7 行，每格 128 像素，共 53 帧，取自 `preset:biped:greet_01`）

整理主流程状态判断走 `utils/flow.js`；扩展页面使用 `utils/featurePage.js`。

## 数据与安全

- 模型输出一律不信任：解析失败或字段不合格时进入失败状态并可重试，不静默兜底、不把示例当作真实结果
- 抛出的错误带 `stage` 字段，失败页直接显示出错的环节
- 示例流程由 `?mode=example` 触发，界面始终显示「示例」
- 只在用户单击确认后调用相机；照片仅用于本次分析，用完即弃，不落盘
- 回看只用本次页面生命周期内的整理前后照片。双图对比调用失败时降级为单图评估，并在反馈里注明未做前后对比，不编造对比结论
- 不自动处置物品，去留由用户决定

## 交互约定

- 单击 = 当前动作（确认 / 拍照 / 下一步 / 完成 / 重试 / 执行结束页选中的那个选项）
- 滑动镜腿前/后 = 切换目标、回看步骤、或在结束页与回看结果页的两个选项之间切换
- 双击 = 返回，保留主机默认行为，不重新定义
- 所有页面同时支持 `bindtap`，模拟器可用鼠标点击

## 本地校验

仓库外的 `D:\dshproj\tools` 下有静态检查和单元测试，改动后应全部通过：

- `node tools/validate-ink.mjs <项目根> <临时目录>` — 结构、JSON、语法、处理器、导入路径
- `node tools/test-organizer.mjs` — 模型输出的解析与校验（含回看结果校验）
- `node tools/test-flow.mjs` — 状态推进与界面文案（含结束页选项与回看阶段）
- `node tools/test-spatial.mjs` — 归一化框、九宫格方位、轨迹与边缘线稿计算
- `node tools/test-mascot.mjs` — 吉祥物图集的取帧与浮动位移
- `node tools/test-features.mjs` — 扩展功能校验、决策与方案过渡
- `node tools/test-memory.mjs` — 位置记忆存储和异常路径
