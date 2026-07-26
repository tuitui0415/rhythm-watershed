# 四种鱼模型与世界空间展示预览

这一预览用于在接入码头主场景前，检查四种程序化鱼模型、信息牌、悬停反馈、确认反馈和镜头过渡。它只创建编辑器内存中的未保存场景，不修改 `.tscn`、`project.godot`、InputMap 或主场景。

## 生成预览

1. 在 Godot 4.7 打开 `fishing-flow/project.godot`。
2. 保存或关闭其他未保存内容。
3. 选择 **Scene → New Scene**，确保场景树中没有根节点。
4. 在 FileSystem 打开
   `res://scripts/editor/fish_presentation_preview_builder.gd`。
5. 在脚本编辑器选择 **File → Run**；macOS 也可使用
   `Cmd+Shift+X`。
6. 场景树出现未保存的 `FishPresentationPreview` 后，切到 3D 视图。

生成器若发现已有场景根节点或其他未保存场景，会停止并给出错误，不会覆盖现有内容。

## 检查内容

- 从左到右应为鲶鱼、鲫鱼、黑鱼、溪鳟；它们分别具有宽头和触须、高而圆的身体、深色条带和大嘴、斑点和分叉尾。
- 每条鱼上方显示名称、示例数量和两张偏好节奏符号。
- 选中场景树中的 `PreviewController`，Inspector 会显示四个
  **Focus...** 工具按钮。点击某条鱼的按钮时，该鱼重新生成并播放揭示强调，同时镜头在 `0.6s` 内经过一个抬高的中点靠近该陈列；过渡期间其他选择被锁定。
- 点击同一 Inspector 中的 **Return Overview** 可让镜头返回全览。
- 鱼陈列和画面左侧金色 `↩` 实体已经接好运行时鼠标命中、悬停和点击信号，供下一阶段接入实际码头场景；Godot 的普通 3D 编辑视图不会把 `Area3D` 当作正在运行的游戏输入，因此检查这个未保存场景时请使用上述 Inspector 工具按钮。

模型是脚本组合的低面数基础形，目的是先验证轮廓、接口和展示行为，不是最终美术。可在 Inspector 调整：

- `FishHost/reveal_seconds`；
- `Hover` 的缩放、摆动、抬升和响应时间；
- `Confirmation` 的时长、弹跳、抖动和颜色；
- 根节点下 `CameraTransition/transition_seconds`。

## 替换最终模型

展示目录位于
`res://data/demo_fish_presentation_catalog.tres`。每条记录的
`replacement_scene` 可指向根节点为 `Node3D` 的模型场景。存在合法替换场景时会优先使用；未填写时继续使用程序化模型；根节点类型错误或鱼 ID 未知时会显示匿名剪影并只报告一次诊断。

玩法、仓库和商店只依赖 `fish_id`，不依赖模型内部网格。替换模型若需要通用动画挂点，应保留或自行提供等价的 `Body`、`Head`、`TailPivot`、`Fins`、`Eyes` 语义分组。

## 当前边界

预览中的数量和偏好卡是展示用副本，点击不会出售鱼、购买鱼竿、增加发现、改变金币或写入本次运行状态。码头、地图、仓库、商店、登船与靠岸仍要在下一阶段取得具体场景授权后集成。

预览用于观察后可直接关闭并选择不保存。若希望保留其中的手动调整，必须先明确决定保存路径；Codex 不会自动保存它。
