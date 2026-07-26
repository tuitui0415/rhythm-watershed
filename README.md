# 节奏流域（Rhythm Watershed）

《节奏流域》是一款模块化 3D 节奏钓鱼游戏。玩家从码头乘木舟进入相连的湖泊与河流，在持续的世界节拍中选择钓点，并通过鱼竿咒语、环境节奏和鱼的性格变化完成捕获。

## 当前玩法

当前版本已经接通完整的单次运行循环：

1. 在码头查看区域鱼类、仓库和商店。
2. 驾驶木舟寻找节奏与鱼群不同的水域。
3. 依次完成抛竿、等待、角力和收竿四个节奏阶段。
4. 捕获的鱼进入仓库，可在商店逐条出售并购买新鱼竿。
5. 不同鱼竿会放大特定节奏卡的效果；鱼的性格决定角力时更偏好改变哪些卡。

世界节拍在航行和钓鱼之间持续运行。位置会平滑改变 BPM，抛竿完成后则冻结本次钓鱼的环境快照。仓库、金币和鱼竿所有权只在本次运行中保留，关闭游戏后重置。

## 操作

- `W / S`：木舟前进、后退
- `A / D`：转向
- 鼠标：操作码头设施、选择鱼竿
- `Space`：输入节奏与鱼竿咒语

## 运行源码

项目使用 Godot 4.7 stable、Forward+ 与 GDScript。

1. 使用 Godot 4.7 stable 导入 `fishing-flow/project.godot`。
2. 等待首次资源导入完成。
3. 运行项目主场景。

macOS 开发环境可在仓库根目录执行自动检查：

```sh
scripts/check_project.sh
```

该脚本会检查 Godot 版本、导入工程、解析脚本并运行 GUT 全量测试；人工节奏手感和真实目标设备仍需单独试玩。

## 下载

最新 Windows x86_64 与 macOS Universal 试玩包，以及玩法演示视频，发布在 [GitHub Releases](https://github.com/tuitui0415/rhythm-watershed/releases/latest)。

macOS 包已在开发机实际启动。Windows 包已验证 PE、PCK 与 ZIP 结构，但尚未在真实 Windows 设备启动。当前两个平台的构建均未进行商店签名或公证。

## 设计与结构

- [核心玩法规格](docs/superpowers/specs/2026-07-21-modular-rhythm-fishing-design.md)
- [码头策略层](docs/superpowers/specs/2026-07-24-dock-strategy-layer-design.md)
- [模块化第一人称钓鱼切片](docs/superpowers/specs/2026-07-22-modular-first-person-fishing-slice-design.md)
- [可玩节奏表现](docs/superpowers/specs/2026-07-22-playable-rhythm-presentation-design.md)

项目将节奏、环境、鱼竿、鱼、结算、流程、经济和表现拆成可替换模块。运行时内容以 Godot Resource 为真源，表现层只消费领域事件并传递玩家意图。
