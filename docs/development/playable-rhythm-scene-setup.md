# 可人工试玩节奏场景接线

本页是旧灰盒的手动接线兼容说明。Codex 不创建或修改 `.tscn`，除非用户对该具体场景任务一次性、精确授权；无论由谁修改，都应保留用户的节点层级、材质、灯光、摄像机与构图调整。

> 这是旧灰盒/手动接线的兼容指南，其 `PlayerStamina` / `FishStamina` 双节点仅供历史回归。新第一人称骨架只使用卡片上方的单一张力槽，请优先按[Godot 骨架生成与接线](fishing-world-slice-setup.md)操作。

## 卡片模板（PackedScene）

注意力目标是当前卡片；卡面符号只表示下一次空格 `fishing_action` 动作。换卡预告使用指定旧卡的局部抖动，游标只在实际拍点或成功进度后移动；确认使用颜色加压下／回弹或失去张力。不要添加判定词、分数或解释性文字。

1. 新建一个 `Node3D` 根节点，例如命名为 `Card`，挂载 `RhythmCardView3D`。
2. 在根节点下新建 `Node3D`，命名为 `Animated`。将需要整体抬升、缩放和确认动作的可见节点放在其下。
3. 在 `Animated` 下创建并命名以下 `Node3D` 可见根：`Rest`、`Tap`、`Double`、`Triple`、`Hold` 和 `HoldFill`。
4. 为前五种卡制作不依赖解释文字的清晰符号：空拍为留白／空心符号；单击为一个击点；双击与三连击为分离的两个／三个击点；长按为持续动作符号。`HoldFill` 是长按进度条或填充物，沿本地 X 轴从左到右填充。
5. 在 `Animated` 下添加至少一个 `GeometryInstance3D`（例如面板网格），并为它的 **Material Override** 指派 `StandardMaterial3D`。脚本会为 `color_target_paths` 指向的材质复制独立实例，并在确认时改变颜色，避免污染其他卡片；不支持 ShaderMaterial 等无法设置确认色的覆盖材质。
6. 在 `RhythmCardView3D` Inspector 中依次赋值：
   - `animated_root_path` → `Animated`
   - `rest_visual_path`、`tap_visual_path`、`double_visual_path`、`triple_visual_path`、`hold_visual_path`、`hold_fill_path` → 对应的 `Animated/...` 子节点
   - `color_target_paths` → 至少一个 `Animated/...` 下的 `GeometryInstance3D`
7. 根据画面调节 `anticipation_scale`、`beat_scale`、`anticipation_lift`、`motion_seconds` 与三种确认颜色；不要用这些表现参数改变节奏判定或拍点。
8. 将此场景保存为你自己的卡片 `PackedScene`。

`RhythmCardView3D` 的 Inspector 警告会逐项提示缺少或指向错误类型的路径。运行时如果模板配置不完整，卡轨会保留当前卡片并跳过本次替换。

## 卡轨

1. 在你的节奏表现区域创建 `Node3D` 轨道根节点，挂载 `RhythmCardRail3D`。
2. 在轨道根下创建一个 `Node3D` 游标（例如 `Cursor`），并按你的风格放置其模型或光效。
3. 在 `RhythmCardRail3D` Inspector 中将 `cursor_path` 指向这个游标，并把上一步保存的卡片场景拖到 `card_scene`。
4. 设置 `available_width` 为镜头中卡轨可使用的局部宽度；再以单张卡在该空间内的本地宽度设置 `card_width`。用 `preferred_gap` 控制偏好间距，用 `min_scale` 设置允许的最小缩放。
5. 修复 Inspector 中任何 `card_scene`、`cursor_path` 或布局参数警告后再运行。脚本不会猜测节点路径，也不会创建标签节点。

## 编辑器人工检查

完成接线后，分别让轨道显示 3、4、6、8 张卡，确认：

- 全部卡片居中、按从左到右顺序排列，边缘没有越出 `available_width`。
- 当前卡最显眼，游标移动到它；它的符号能让玩家知道下一次空格要做的动作。
- 预告是抬升／发光／缩放，拍点与输入有清晰脉冲，确认从颜色和弹跳或泄力读出结果，而没有任何评级文字。
- 双击、三连击与长按填充在远距离仍可辨；`HoldFill` 在本地 X 轴从 0 填到 1。
- 段间替换时旧卡退场、新卡进场只影响视觉，不等待动画完成才接收下一条节奏命令。
- 缺少模板或游标、错误路径、非法布局参数时，控制台有可定位的警告，既有卡片不被半成品替换。

自动测试仅验证脚本接口与布局；完成以上编辑器检查后，才能继续进行整段节拍与人工试玩验证。

## 节奏引导音效

注意力目标仍是当前卡片和下一次 `fishing_action` 动作；普通拍只作低音量定位，输入、咬钩、上钩与结果提示必须更清楚。每次音效只确认已发生的节拍或领域事件，不等待音效结束，也不会推动判定、体力、库存或奖励。

1. 在你自己的表现节点下新建 `Node`，例如命名为 `FishingAudioGuide`，并挂载 `FishingAudioGuide`。不需要创建 `AudioStreamPlayer` 或 `Timer` 子节点：脚本会在运行时维持四个内部一次性播放通道（普通拍、输入、阶段、结果）。
2. 在 Inspector 中按需要拖入 `beat_stream`、`downbeat_stream`、`input_stream`、`phase_stream`、`bite_stream`、`hooked_stream`、`reel_stream`、`catch_stream` 与 `escape_stream`。所有槽位都可为空；空槽位会使用单声道、44.1 kHz、16-bit、线性衰减且不超过 45 ms 的程序化点击音，方便没有正式素材时测试节拍。
3. 已分配的 `AudioStream` 会逐项替代对应占位点击。请保持无背景音乐；普通拍从 `-18 dB` 开始，段首可略强，输入、咬钩、上钩和结果需明显更响但不要变成旋律。若把普通拍调得不低于段首、输入或结果音，Inspector 会提示层级警告。
4. 在你的控制脚本中保存这个节点的导出引用或场景引用；`FishingBeatPresenter` 不发出可在编辑器连接的命令信号。每次取得 `commands = beat_presenter.build_commands(timing, advanced)` 后调用 `audio_guide.apply_commands(commands)`；每次取得流程 `advanced` 后调用 `audio_guide.apply_events(advanced.get("events", []))`。命令中的 `beat`（段首时 `is_downbeat`）和 `hit`／`confirm`／`phase_changed` 以及语义事件 `fish_bite`、`hooked`、`line_recalled`、`fish_revealed`、`fish_escaped` 分别调度对应提示。未知或格式错误的信息会被安全忽略。

## 音效人工检查

- 先让控制脚本每帧（或每个虚拟时钟更新）按上述顺序调用 `build_commands` 和 `apply_commands`，连续运行多个拍点；确认普通拍是最轻的定位提示，段首略有强调，但没有音乐或旋律。
- 再将一次 `advance` 返回的 `events` 传给 `apply_events`，依次验证输入、咬钩、上钩、收线、捕获和逃脱；确认它们都比普通拍更容易辨认，且替换任何一个 Inspector 流只影响该提示。
- 在播放中重复进入或重新挂载节点，确认没有重复音频通道或计时器；音频播放结束后，流程状态、判定、体力和奖励均不改变。
- 在 macOS 与 Windows 最终导出中实机检查延迟与混音。headless 自动测试不验证硬件播放，只验证命令／事件映射与占位资源格式。

## 可试玩循环接线

这一层的注意力目标始终是**卡轨中的当前卡**；卡面符号表示下一次空格按下／松开。局部抖动预告换卡，游标不提前跳位；卡片颜色、动作和短音效确认已发生的输入。只有领域判定已冻结后，才显示最高优先级的漫画式 `Hooked` 提示。不要增加判定词、分数或路线按钮。

用户在 Godot 编辑器中创建下列节点；名称可按项目风格调整，路径均由 Inspector 指派，脚本不会假定此树或修改 `.tscn`：

```
FishingDemoRoot (Node)
├── FishingDemoLoop (Node, FishingDemoLoop)
├── FishingDemoPresenter (Node, FishingDemoPresenter)
├── CardRail (Node3D, RhythmCardRail3D)
├── FishingAudioGuide (Node, FishingAudioGuide)
├── Hooked (Label3D，必须初始隐藏)
├── CaughtResult (Node3D，可选，初始隐藏)
├── RecalledResult (Node3D，可选，初始隐藏)
├── EscapedResult (Node3D，可选，初始隐藏)
├── Outcome (Label3D，必填，初始隐藏)
├── PlayerStamina (Node3D)
├── FishStamina (Node3D)
├── Rod (Node3D，可选)
└── Float (Node3D，可选)
```

先按照本页前两节配置 `CardRail` 和 `FishingAudioGuide`，再将下列属性拖入对应节点。将 `Hooked` 初始设为隐藏，并将它的缩放、`Rod` 的初始变换以及 `Float` 的初始可见性和变换设为每轮尝试结束后要恢复的基线。任何关键引用为空、缺失或类型不匹配时，Inspector 会给出属性名；运行时会对每个尚未修复的属性记录一次可定位错误并安全跳过表现，不会逐帧刷屏，也不会写入判定、体力或奖励。可选 `rod_path`、`float_path` 留空不会警告，但填入无效路径时会各警告一次。

| 挂载脚本 | 导出属性 | 指向／建议值 |
| --- | --- | --- |
| `FishingDemoPresenter` | `card_rail_path` | `CardRail`，必填，`RhythmCardRail3D` |
|  | `audio_guide_path` | `FishingAudioGuide`，必填，`FishingAudioGuide` |
|  | `hooked_label_path` | `Hooked`，必填，`Label3D` |
|  | `player_stamina_path` | `PlayerStamina`，必填，`Node3D` |
|  | `fish_stamina_path` | `FishStamina`，必填，`Node3D` |
|  | `rod_path`、`float_path` | `Rod`、`Float`，可留空；只承担视觉动作，重开时恢复首次解析该节点时记录的基线 |
|  | `caught_result_path`、`recalled_result_path`、`escaped_result_path` | 三个可选 `Node3D` 结果表现根。分别制作捕获、收线回船、脱钩逃脱的画面，全部必须初始隐藏；终局时只显示其中一个，重开或重置时脚本会强制清为隐藏。Inspector 会提示任何已接线但初始可见的结果根。留空不警告；填入不存在节点或非 `Node3D` 时 Inspector 与运行时会给出准确属性名且安全跳过该钩子。 |
|  | `outcome_label_path` | 必填 `Label3D` 通用结果钩子，必须初始隐藏。脚本在终局时显示它并设置为 `caught`、`recalled` 或 `escaped`，保证三条路线至少有一个可见结果；重开或重置时强制隐藏并恢复其初始文本。留空、不存在或非 `Label3D` 时，Inspector 与运行时都会给出可定位的必填引用诊断。 |
|  | `show_debug_phase_label` | 默认关闭；当前脚本不会创建、查找或假定任何阶段标签，单独开启也不会凭空显示 UI，正式体验始终不依赖标签 |
|  | `hooked_punch_scale`、`stage_motion_seconds` | 按画面调整，必须为正数；后者实际控制 `Hooked`／鱼竿冲击回弹时长 |
| `FishingDemoLoop` | `presenter_path` | `FishingDemoPresenter`，必填 |
|  | `auto_start` | 勾选后在运行时以固定夹具自动开始；关闭时不会在 `_ready` 创建尝试 |
|  | `seed` | 默认 `42`，人工复现时保持不变 |
|  | `result_hold_beats` | 默认 `4`；运行时最少保留四拍，即使 Inspector 误设为 `1` 也不会缩短 |
|  | `auto_restart_beats` | 默认 `0`；`0` 永远关闭自动重开，正数以结果所在共享拍边界计数，且实际重开不会早于四拍结果停留结束 |
|  | `pause_on_focus_loss` | Demo 默认关闭，以缓解编辑器内嵌试玩的自动失焦暂停；开启后才使用原有失焦冻结与回焦预备拍行为。它不诊断或保证解决独立的鼠标点击后卡住问题 |

需要连接的可选场景信号只有：`FishingDemoLoop.attempt_finished(outcome)`（结果出现一次）和 `FishingDemoPresenter.outcome_presented(outcome)`（对应表现出现一次）。它们都只用于场景动画、镜头或记录；不得连接到 `FishingFlow`、仓库、奖励或路线切换。成功的 `caught` 仍由流程输出的非空 `CatchResult` 交给之后的应用层；撤回和逃脱绝不产生奖励。

历史灰盒循环仍可用固定湖泊、稳健竿和种子 42 做领域回归；当前项目默认 `fishing_action` 为空格。Demo 的 `pause_on_focus_loss` 默认关闭：切出后节拍仍继续，未输入可能自然产生 Miss。只有手动开启该属性时才使用暂停／恢复路径。

三条路线不使用模式按钮：在角力前完整打出收竿节奏自然得到撤回；角力中持续失误自然得到逃脱；完成角力后，在“上钩啦！”提示结束后完成收竿自然得到捕获。每一种结果都至少可见四个共享环境拍；`result_hold_beats` 大于 `4` 时才会延长。若 `auto_restart_beats = 0`，无论等待多久都不会自动新开一局；若设置正数，循环会在结果所在共享拍边界上排定重开，且不会早于结果可见截止点。即使某一渲染帧晚于该时刻才观察到截止，下一轮仍以已排定的完整拍边界作为新网格原点，不以迟到帧重新起拍。重开会恢复 `Hooked`、鱼竿和浮漂基线，并重置卡轨／提示记忆。

## 可试玩循环人工检查

1. 在编辑器保存自己的场景并接好上述所有必填路径；故意留空、指向不存在节点或错误类型，确认 Inspector 列出准确属性名，运行时每个未解决属性只报一次错误且没有崩溃。再为可选鱼竿／浮漂填入无效路径，确认只出现一次警告；清空可选路径应保持安静。
2. 运行场景，确认先出现四拍预备，随后卡轨显示 `[长按、空拍、单击、单击]`；只看卡片和低音量拍点完成抛竿。确认当前卡的抬升与游标先行，确认反馈不显示任何判定词或分数。
3. 在等待转入角力时确认真正阶段命令触发整排卡移动／抖动但第一段卡面不被替换；后续变卡让每个事件列出的旧卡在自身下次 activation 前两拍播放局部 `change_preview`，半拍后仅替换该索引的新符号并稳定一拍半。当前卡仍可完整输入和判定，未选择卡与普通 mutation 的整排保持静止；行边界不插入中间阶段或空拍，也不播放 `row_shake`。检查 `Hooked` 只在判定冻结后出现，且比普通卡动画更醒目；离开 `hooked_cue` 阶段后自动隐藏。若单次 `advance` 同时带有 `hooked` 和 `fish_revealed`、`line_recalled` 或 `fish_escaped`，以最终公开状态为准：终局结果出现时 `Hooked` 不得残留，且上钩音与对应的捕获／收线／逃脱音都应可观察。
4. 分别完成捕获、角力前收竿撤回和角力脱钩；确认 `CaughtResult`、`RecalledResult`、`EscapedResult` 三者始终互斥，通用 `Outcome` 只在终局出现。只有捕获路径显示 `caught` 且流程带来非空 `CatchResult`；撤回和逃脱不产生奖励。
5. 对每一种结果从事件所在共享拍边界开始数四拍，确认相应结果节点与 `Outcome` 持续可见；把 `result_hold_beats` 和 `auto_restart_beats` 都设为 `1`，仍应完整保留四拍且只在第四拍截止边界重开。将 `auto_restart_beats` 设为 `0` 验证结果会一直保留、永不自动重开；故意造成低帧率时，验证新一轮节拍仍源自已排定边界而不是迟到帧。
6. 触发 `Hooked` 与鱼竿冲击、隐藏浮漂和任一结果后手动重开，确认 `Hooked`、三个结果根与 `Outcome` 都被强制清为隐藏（即使场景错误地保存为可见），且鱼竿变换以及浮漂可见性／变换也回到初始基线，没有逐轮累积偏移。
7. 默认关闭 `pause_on_focus_loss` 时，验证焦点通知不会自动暂停循环，且切出期间漏拍仍按正常时间线处理。再临时开启该属性，检查失焦冻结与回焦预备拍没有跳拍或额外生成 Miss。当前主场景的节奏键已改为空格，鼠标只装备鱼竿；分别在湖泊 `30 BPM` 与河流 `50 BPM` 观察 base `10/25` 阈值、effective minimum 与 segment-boundary 咬钩，以及逐卡预告。最终仍需在目标硬件另行检查主观 BPM、动画可读性、流程时感、按键延迟和混音；headless 测试不宣称真实可玩性或平台验证。

## 交接时请反馈的观察

完成接线并运行你的场景后，请逐条记录“通过／未通过”及观察到的问题；这些观察是后续配置与 TDD 调整的输入，不授权修改你的场景。

1. 成功捕获：是否通过；哪些拍点看不懂或跟不上。
2. 角力前主动收杆：是否通过；收杆咒语开始拍是否清楚。
3. 角力脱钩：是否通过；玩家／鱼体力与逃脱反馈是否清楚。
4. 卡片数量：分别用 3、4、6、8 张检查遮挡、大小和间距。
5. 音效层级：普通节拍是否足够听见，但明显弱于输入、咬钩和“上钩啦！”。

在收到这些人工观察前，自动测试只证明脚本契约和控制器结果，不能证明 UI 可读性、节奏手感、音频层级、真实可玩性，或 macOS／Windows 导出。
