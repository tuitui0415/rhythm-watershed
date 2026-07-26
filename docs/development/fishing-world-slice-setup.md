# 第一人称木舟钓鱼骨架：Godot 生成、检查与替换

本页首先说明可选的内存生成工具；该工具只创建未保存的内存场景树，不写入 `.tscn`、不替换已打开场景。当前项目已经有可运行的 `fishing_world_slice.tscn` 主场景，不需要先运行生成器。Codex 不创建或修改 `.tscn`，除非用户对该具体场景任务一次性、精确授权。

## 生成步骤

1. 先保存或提交无关工作，并确认没有未保存的场景页签。生成器发现任何未保存场景时会拒绝运行。
2. 在 Godot 选择 `Scene > New Scene`，确保当前没有场景根节点。
3. 在 Script Editor 打开 `res://scripts/editor/fishing_world_slice_builder.gd`。
4. 使用 `Ctrl+Shift+X`（macOS 可能按编辑器键位显示为 `Cmd+Shift+X`）或 `File > Run` 运行当前脚本。
5. 确认新根节点 `FishingWorldSlice` 带有未保存标记；检查 Scene dock 和每个关键节点的配置警告。
6. 如需保留新树，请另存为新路径并先与现有 `res://scenes/fishing_world_slice.tscn` 比较。
7. 当前 Main Scene 已是 `fishing_world_slice.tscn`；生成工具不会修改该设置。
8. 通过下文的挂点替换低模为 glTF/GLB；不要把判定、体力、随机、背包或奖励逻辑移入场景。

生成器只构造未保存的内存场景树；不会保存或修改 `.tscn`、`project.godot` 或 InputMap。`fishing_action` 的物理空格和木舟 `W/S/A/D` 是当前项目已有配置；如需改动 `project.godot` 或 InputMap，必须先取得用户明确授权。

### 已保存旧场景缺少航行输入时

如果运行旧生成场景后，Output 持续报告 `canoe_forward`、`canoe_reverse`、`canoe_turn_left` 或 `canoe_turn_right` 不存在，先停止游戏。由用户在 Project Settings 检查/补齐 InputMap，或一次性、明确授权修改 `project.godot` 后再重开已有 `res://scenes/fishing_world_slice.tscn`。生成器产生的临时场景不需要保存，可直接关闭。旧错误仍会留在 Output 历史中，可清空 Output 或重启编辑器后再判断新一轮运行；控制器发现配置仍缺失时只报告一次，不再逐帧刷屏。

## 骨架构图与镜头

- `World/`：相互重叠的 `LakeZone` / `RiverZone`、水面、环境光、雾和环境声接口。玩家航行时数值随位置平滑变化；完成抛竿后快照冻结，天气不随时间变化。
- `Canoe/`：固定第一人称 `CameraRig/Camera3D`、暖色低模船头、两根可点选鱼竿和 W/S/A/D 控制器。速度归零后才能装备鱼竿或开始空格抛竿。
- `Fishing/`：两只手、鱼竿挂点、鱼线、节奏卡轨、单一张力槽、“上钩啦！”与三种结果挂点。`FishingViewFollower` 使这些视觉跟随固定机位。
- `Runtime/`：可替换 Demo 数值提供器和航行—钓鱼—结果—返回航行协调器。

默认构图是船头在画面下方，双手与鱼竿居中，节奏卡为半透明深色底且符号不透明，单一张力槽在卡片上方。鱼竿、鱼线和浮漂可被卡片遮挡；卡片透明度保留对水面和鱼线的感知。

## 注意力与动画合同

| 时机 | 注意力目标 | 玩家下一步 | 预告 | 确认 |
| --- | --- | --- | --- | --- |
| 装备鱼竿 | 船上鱼竿 | 左键点击 | 悬停抬起 | 只更换装备，不开始钓鱼 |
| 抛竿 | 四张咒语卡／黄色提示点 | 按世界拍拍空格 | 停船两拍后淡入；显示前也可输入 | 成功卡前进，Miss 回第一张 |
| 阶段切换 | 整行卡 | 继续跟随世界拍 | 要变旧卡在自身 activation 前两拍局部预抖，首次角力整行短动 | 半拍后逐张揭示；连续拍不插入空拍 |
| 角力换卡 | 将变化的旧卡 | 继续当前卡并预读未来卡 | 每张旧卡抖动半拍 | 新符号稳定一拍半后按自身 activation 判定 |
| 命中 | 张力节点 | 继续跟拍 | 卡片的按下形变 | 节点向有利方向冲击并回到体力平衡位；不显示 Perfect/Good/Miss 文字 |
| 鱼体力归零 | 中央“上钩啦！” | 准备收竿咒语 | 双手/鱼竿拉扯加强 | 美漫式字样与高优先级音效 |

## 场景脚本 Inspector 接线

| 脚本 | 必需引用 | 主要可调参数 |
| --- | --- | --- |
| `fishing_environment_profile.gd` | 作为 Zone 的 `profile` Resource | BPM、每段拍数、等待卡、咬钩上下限/概率、鱼池、水色、波速/波幅、流向、雾、环境音量、环境光色/强度 |
| `fishing_environment_zone_3d.gd` | `profile` | 内/外半径；与节点位置一起决定权重 |
| `fishing_environment_blend_controller.gd` | `sample_target_path`、`zone_paths` | 水面、WorldEnvironment、环境声可选投影路径；`blend_response` |
| `canoe_controller.gd` | `body_path` | 前/后加速、阻力、极速、转向、停船阈值 |
| `selectable_fishing_rod_3d.gd` | `rod_id`、`visual_root_path` | 悬停高度与动画时间 |
| `rhythm_card_rail_3d.gd` | `card_scene`、`cursor_path` | 可用宽度、卡宽、首选间隔、最小缩放、光标速度 |
| `rhythm_card_view_3d.gd` | 动画根、5 种符号、hold fill、颜色目标 | 预告/拍点缩放、抬起量、动画时间、三种内部命中颜色 |
| `fishing_tension_meter_3d.gd` | `marker_path` | 行程、冲击、残局放大倍率、回弹时间 |
| `fishing_line_3d.gd` | `rod_tip_path`、`float_path` | 鱼线颜色和可见宽度；只绘制，不做判定 |
| `fishing_first_person_rig_3d.gd` | 相机、双手、鱼竿挂点、卡轨、张力槽 | 可选三结果根；动作时间和拉扯角度 |
| `fishing_audio_guide.gd` | 无必需外部流，有合成 fallback | 各提示音流和音量层级；普通拍必须最轻 |
| `fishing_demo_presenter.gd` | 卡轨、音效、Hooked Label、单张力槽、Outcome Label | 可选 rig/鱼竿/浮漂/三结果根；灰盒双体力节点仍作为兼容路径 |
| `fishing_world_demo_content.gd` | 无 Inspector 引用；内置两根非单卡咒语鱼竿与夹具鱼 | 仅供骨架试玩；正式内容应替换此提供器，不在场景里复制领域规则 |
| `fishing_world_controller.gd` | 木舟、环境混合、Presenter、Rig、Content、鱼竿数组 | 空格 `fishing_action`、初始世界 BPM、逐拍变速响应、结果保留拍数、种子；`pause_on_focus_loss` 默认关闭 |

每个可能接线不完整的脚本都提供 `_get_configuration_warnings()`。先解决黄色配置警告，再开始调镜头和美术。

## 替换低模和水面

- 导入 glTF/GLB 后，将船体放到 `Canoe/Bow` 的位置，将鱼竿外观放入各 `Canoe/Rods/*/Visual`，将手部放入 `Fishing/Hands`。保留节点名、导出 NodePath 和碰撞形状，或在 Inspector 重新指向。
- 鱼竿会在钓鱼时临时挂到 `Fishing/RodMount`，返回航行时恢复原父节点、可见性和世界变换。鱼竿尖端为 `Fishing/RodMount/RodTip`。
- 水面材质使用 `res://shaders/stylized_water.gdshader`。先在 Zone 的 Profile 中调整 `water_color`、`wave_speed`、`wave_scale`、`fog_density` 和 `ambience_volume_db`；航行混合器会将当前值投影给材质/环境。
- 骨架自带很轻的程序化水声循环，不是背景音乐；其音量随 Profile 混合，播放速度随湖泊 `30`→河流 `50 BPM` 平滑变化。正式制作时可直接替换 `World/Ambience` 的 Stream，保留同一挂点和音量/BPM 投影。
- 卡片背板可换成你的半透明模型或材质，但 5 种符号需保持高对比、不透明。不要在场景中加 Perfect/Good/Miss 文字。

## 生成后的人工检查

请对下列每项记录“通过/不通过 + 备注”：

1. 航行从湖区经过渐变水道到河区时，水面、环境声和 BPM 逐步变化；世界拍不中断，完成抛竿后快照保持。
2. 速度归零、鱼竿悬停、左键装备和停船两拍后四张咒语卡淡入。
3. 空格在 tap、hold、double、triple 上的可读性与时序；显示前输入、成功推进和 Miss 复位正确。
4. 半透明卡片、不透明符号、鱼竿、鱼线、浮漂和水面同时可读。
5. 角力开始整行抖动；随后观察两个变化位置：各自旧卡在自身 activation 前两拍抖动半拍，逐张揭示后稳定一拍半，未变化卡与整排保持静止。
6. 张力节点的方向、平衡点，以及双方体力接近耗尽时更大的冲击幅度。
7. 成功、主动收线、脱钩三种表现，四拍保留和自动返回航行；只有成功产生鱼。
8. 船头、双手、鱼竿、浮漂、水面和固定第一人称构图是否可作为后续装饰基线。
9. 保持 `pause_on_focus_loss = false`，在编辑器内嵌游戏与编辑器面板间点击，确认不会因焦点通知停住；此时节拍继续，切出期间未输入可自然判为 Miss。只有专门复验最终失焦冻结语义时才临时勾选该属性，验证失焦暂停一次、回焦恢复一次。

自动测试只验证生成树、脚本合同和虚拟时间逻辑，不能代替上述观察；headless 不能证明 30/50 BPM 的主观速度、动画可读性或 `10–25` 秒等待后的流程时感。
