# 借光 · 脊液供电校准器

## 第三关追猎模式

正式场景 `res://scenes/gameplay/thorax_level.tscn` 和护送灰盒 `res://tests/manual/b_combat/thorax_twin/thorax_twin_escort_preview.tscn` 共用真实区域电闸。首次通电时靠近电闸按 E，左胸电闸在神明对话后开放。校准器停靠在屏幕侧下方，角色脚底保持可见。距离 300 像素内拖棍声增强，200 像素内红色边缘表示来袭方向，120 像素内出现电弧。攻击预警与侧盖相交时会在装甲边缘画出真实危险轮廓。

这两个入口启用 `allow_emergency_release`。按移动键、Esc 或鼠标右键可在接通前打断，已锁滚轮按电路独立保存，两个共用电路的手柄共享进度。第三轮已完成但尚未合闸时，重开后继续合闸。F17 或中断当帧恢复行动，关闭动画自行收尾。存档字段为 `snapshot.room.breaker_locks` 和 `snapshot.room.calibrated_circuits`。校准不暂停世界，小一仍会被命中。

下文介绍的是独立动画工作台及旧的单敌演示入口。它们保持原有独立测试配置，默认整体播放合闸段。

本组件由三组黄铜滚轮、双侧伸缩护盖、脊液管和合闸机构组成。程序只在激活状态以黑色 25% 蒙层压暗甲板，角色、清扫者和回路继续按物理时钟运行。按键提示由宿主绘制，纹理只含机械结构、表面数字和指示符。

## 上手

- **独立试玩**。解压素材包，在 Godot 项目管理器导入包根目录的 `project.godot`，按 F5。已有工程可直接在这个目录打开 `bench.tscn` 按 F6。
- **《借光》实景**。在已有工程中打开 `res://tests/manual/b_combat/power_calibrator/deck.tscn` 按 F6。小一已站在左近电闸旁，按 E 打开。等待顶部琥珀箭头所指滚轮的青色菱形经过中央槽，按空格或鼠标左键扣合。失败可以重试，前一枚已锁的滚轮保留。Esc 或右键收回，P 重置甲板、清扫者、回路和操作面板。该演示直接使用工程里的地图、角色、敌人、管口、灯光和音效，未写入正式旅程或存档。
- **每道电闸只校准一次**。首次在 F17 拉闸成功才记录解锁。左近灯持续 18 秒，最后 3 秒闪烁，熄灭后冷却 8 秒。再次可用时，按 E 直接开灯。P、死亡重试和重新打开场景都保留解锁。取消和未合闸的中断不会解锁。Shift + P 仅用于主动清除该测试电闸的解锁进度。
- **独立工作台**。1、2、3 分别停住或重启一枚滚轮。左右方向键逐帧查看当前滚轮，G 切换黑底与灰底。工作台用青色底表示通电。成功后按 P 熄灯，再按 E 直接点亮，Shift + P 重新体验校准。
- **进度隔离**。甲板试玩与独立工作台分别使用 `user://power_calibrator_playtest.cfg` 和 `user://power_calibrator_bench.cfg`。键为电闸 ID。自动测试和录制不读写玩家的解锁记录，不影响正式旅程。
- **视频和对照**。交付包中的 `preview.mp4` 是 11 秒实机 3× 预览，`preview_1x.mp4` 为同次采集的 640×360 版本，`cancel_and_reopen.mp4` 演示中途收回，`comparison/` 含透明、黑、灰、实景及通电时刻的 1× 和 3× 图。仅独立工作台随包运行，实景需要《借光》工程。

## 动作和坐标

图集共 26 张 RGBA PNG，239 个帧矩形，24 FPS，逐像素硬边。640×360 坐标以画面左上为原点，面板原点在 (170, 85)，主体 300×190。侧盖展开后占用额外的左右空间，开放动画最大帧框 464×204。按宽高等比居中，`Artwork` 使用 Nearest。

| 动作 | 时序与判定 |
| --- | --- |
| OPEN | 16 帧。F2 弹扣，F5 开滑，F12 限位回弹，F16 槽通电。完成后接受输入 |
| ROLL | 每组同源 24 帧，独占相位、停走和速度。默认每圈 2.1 / 1.8 / 1.5 秒，初始下标 6 / 8 / 13。数字与菱形投影在半径 42 像素的圆柱上 |
| LOCK_SUCCESS | 10 帧。F1 闪光，F4 棘爪扣合，F8 指示灯亮。最终切到独立静止图 `reel_locked` |
| LOCK_FAIL | 8 帧。以误按时的实际轮面为底，叠加透明卡扣和横向抖动，F3 迸出火星，播毕从原相位续转 |
| POWER_ON | 24 帧。三组全锁才触发。F2–4 继电器逐组吸合，F5 充液，F11 解锁，F17 拉杆到底且只发一次 `powered`，F18 起外壳脉冲，F22 稳定 |
| CLOSE / CANCEL | 各 12 帧。成功关闭保留青蓝中缝，取消不压杆、不给电。最后一帧额外展示 0.2 秒。开盖中取消会匹配当前开度，未展开的部分无需回放 |

- `frames.json` 的 `clips` 按动作索引，每项含相对文件名、帧率、循环、枢轴、事件与帧序列。矩形格式为 [左, 上, 宽, 高]。事件帧 **从 1 开始**，滚轮编号和轮面相位 **从 0 开始**。每帧在局部挂点减去 pivot 后绘制。单组半径、相位、可见性及各轮接触位置来自同一份几何。
- `anchors.json` 使用面板局部像素。每轮中心分别为 (86,88)、(150,88)、(214,88)。校准槽中心 y=88，范围 ±11。相位下标 23、0、1 的可见菱形中心在槽内，相当于每转 [23/24,1) 或 [0,2/24)。背面的接点不参与命中。以 `contact_track` 的 `visible`、`position` 和 `facing` 查询逐帧投影。锁定回弹另见 `locked_contact_track`。
- 拉杆铰链为 (271,88)，底部触点与电弧原点在 (269,129)。`lever_grip` 按帧给出握把位置。帧表的 `lever_angle` 采用弧度，角度 0 向上，握把相对铰链的位移为 (sin θ, −cos θ) × 41。
- 默认组件按背板、三个滚轮、机构、护盖的顺序画十条运行轨。成功和供电轨已经含对应零件与特效。需要换皮时，可单独用 `barrel`、`drive`、`slot`、`ratchet` 首帧、`indicator_idle` 按顺序还原普通滚轮。五层重组已与 24 张普通轮面逐像素比对。独立叠加时请避免与整组图重复绘制。

## 胸腔版外观与节奏

护盖沿用胸腔桥片柜的深蓝钢板、斜切倒角和细黄铜嵌边。中央锁芯与门环、检修台使用相同的分段圆环和拱形标记。滚筒两侧的蓝钢绝缘带把刻度与黄铜数字隔开，青蓝菱形标示导电触点。

三轮的转速分别约为 28.6、33.3、40.0 转/分。扣合区仍取实际轮面 23、0、1 三帧，每次通过时分别可操作 262.5、225、187.5 毫秒，比原版增加 50%。物理输入按 60 Hz 采样，边界可能相差一个物理帧。开盖、反馈、通电与清扫者的动作速度保持原样。

## 接入现有 Godot 工程

复制 `calibrator.gd`、`calibrator.tscn`、两份 JSON 和 `panel/`、`reels/`、`mechanism/`、`indicators/`、`vfx/` 到同一目录。保留子目录结构。导出时请包含动态加载的 JSON 和 PNG。主场景实例化 `calibrator.tscn` 并命名为 `PowerCalibrator`。下例沿用胸腔关卡的灯光接口。

```gdscript
@onready var panel = $PowerCalibrator
@onready var lighting = $Map/Lighting
const Memory := preload("res://power_calibrator/breaker_memory.gd")
const PROGRESS := "user://power_calibrator_playtest.cfg"
var pending_id := ""

func _ready() -> void:
    panel.powered.connect(_commit_switch)
    panel.closed.connect(_release_actor)

func interact() -> void:
    var marker = lighting.switch_near($Player.global_position)
    if panel.is_open() or $Player.is_dead or marker == null or not lighting.can_pull_switch(marker.object_id):
        return
    pending_id = marker.object_id
    if Memory.unlocked(PROGRESS, pending_id):
        _commit_switch()
    elif panel.open_panel():
        $Player.controls_enabled = false

func _commit_switch() -> void:
    var marker = lighting.switch_near($Player.global_position)
    if $Player.is_dead or marker == null or marker.object_id != pending_id:
        return
    if lighting.pull_switch($Player.global_position):
        Memory.store(PROGRESS, pending_id, true)
        $Cleaner.set_zone_lit(true)

func _release_actor(_success: bool) -> void:
    if not $Player.is_dead:
        $Player.controls_enabled = true
```

示例还需要复制同目录的 `breaker_memory.gd`。首次从 `powered` 回调拉闸，已解锁时直接调用同一入口。宿主负责暂停输入优先级和死亡清理。不要在 `cue("power_on", -1)` 或 `closed(true)` 再次拉闸。若同一场景使用多只清扫者，只给该回路对应的敌人传递灯光状态。正式旅程接入时可将解锁 ID 存入旅程档，与临时点灯时间分别保存。

| 接口 | 用途 |
| --- | --- |
| `open_panel() -> bool`、`cancel_panel() -> bool` | 请求打开或中止。开盖和滚动阶段可中止，含单轮反馈。合闸动画开始后不能普通中止 |
| `reset_panel()` | 强制复位并清除旧事件，不触发 closed 或 powered。重试时宿主同时重建开关和角色状态 |
| `set_reel_period(i, seconds)`、`set_roll_frame(i, pose)` | 改每圈用时、直接定位轮面。隐藏时设置的相位作为下次打开时的起点 |
| `stop_reel(i)`、`restart_reel(i, pose = -1)` | 独立停转或恢复，−1 表示保留当前轮面。未合闸前可重新启动已锁定的一组 |
| `current_reel()`、`get_roll_frame(i)`、`get_reel_state(i)`、`is_lockable(i)` | 查询操作目标、0–23 轮面、独立状态、当前能否成功 |
| `attempt_lock(i = -1) -> bool` | 默认选择当前组，也可指定组。返回是否受理，结果由 `attempted(reel, success)` 发出。锁定动画期间拒绝重复输入，其他未锁定滚轮仍转动 |
| `phase`、`phase_frame()`、`cue(event, reel)` | 查询整机阶段和 1 基帧号，监听动作事件。整机事件的 reel 为 −1 |

## 交付验证

Godot 4.7.2 真实组件通过图集边界、72 个接点、各轮停走、开盖各帧取消、低帧率跨事件、失败保留进度和单次合闸检查。甲板专项覆盖受击至停机、死亡重试、通电传播期间重置。独立项目验证了停止第二组时第三组继续转动、逐帧前进后退、取消和再次完成。

实机录像使用自动键盘输入，物理 60 Hz，游戏倍率 1.0。0.50 秒 E，2.75 秒锁一，3.38 秒错二，4.50 秒重新锁二，6.38 秒锁三，7.45 秒 F17 接通，8.43 秒开始撤退，9.73 秒入管。最高抬棍姿势沿用清扫者原始节奏，仅保持约一个视频帧。录像未做慢放。详见交付包中的 `preview.log`。

面板图形由程序按像素原创绘制。交付包保留 `source/*.mjs`，可用 Node.js 执行 `node source/forge.mjs ./rebuilt` 重新生成图集与元数据。运行组件不需要 Node.js。实景中的甲板、角色、清扫者和声音均复用《借光》已有资源。
