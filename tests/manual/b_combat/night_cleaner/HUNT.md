# 胸腔暗夜清扫者 · 试玩与调参

## 入口与操作

- 正式旅程由第二关出口进入 `res://scenes/gameplay/thorax_level.tscn`。双机灰盒直接用 F6 启动 `res://tests/manual/b_combat/thorax_twin/thorax_twin_escort_preview.tscn`。两个入口共用胸腔地图、清扫者、电闸、孪生机和桥片逻辑。
- 从南侧到中央大门，往左胸检查舱口，解开管路，完成双机同步并带路。先看左近追击者的位置再拉闸。等截路者锁定后向西避开，也可绕岛去左远电闸。折返接停靠的孪生机，前往隔离舱，告别、封舱、取片后到中央交付。
- 每条电路首次靠近按 E，菱形到槽时按空格或鼠标左键。移动、Esc 或右键可撤离，回来保留已扣上的轮子。F17 实际供电就能走，别等盖板关好。敌人仍有一秒抵抗期。已校准电路等冷却结束按 E 直开。
- 正式旅程经死亡菜单重试，灰盒还可用 P。录制器使用独立的 SceneTree 入口，不参与实际游戏。

## 主要数值

下表为世界单位及物理秒。控制器从 `scenes/enemies/night_cleaner/hunt_balance.gd` 读取主要参数和四条巡逻路线，旧独立动作预览保留原控制器。

| 项目 | 修改前 | 本轮 |
|---|---|---|
| 小一正常走 / 加速 | 160 / 200 | 160 / 200 |
| 入场 | 四台从管口起步 | 四台已巡逻，各 5 点、不同起始相位 |
| 巡逻 / 追击 / 撤退 | 60.5 / 110 / 178 | 75 / 185 / 205，远距离短追 220 |
| 感知 | 原局部范围、管口激活距离 440 | 视距 600、前方 150°，150 内全向，实体遮视线，枪声 420 |
| 发现 / 转向 | 接近后跟进 | 确认 0.20，识别 0.23，加速 0.35，转向每秒 150° / 300° |
| 目标丢失 | 存在无灯回管 | 记忆 4，搜索 2.6，未找到则巡逻 |
| 寻路 | 重试间隔 0.32 | 0.19，0.35 内不足 5 像素重算，连续失败两次后试侧绕 |
| 电棍 | 近身短冲横击，常规前摇 0.82 | 近扫、追猎扑击、侧后反击，另保留转角封路与 0.8 秒地弧 |
| 双机协同 | 原间隔 0.45 | 上一招有效期结束后至少 0.55 才批准下一锁定，受击间隔保护 0.95 |
| 伤害 | 1 格，麻痹 0.30 | 同前，沿用角色无敌帧 |
| 光照 | 回路通知后驱离，另有非光照回管路径 | 脚底进入所属通电灯具范围才累计曝光，1 秒撤回，离开每秒衰减 1.5 |
| 电闸 | 18 秒亮灯，末 3 秒预警，冷却 8 秒 | 时长不变，新增屏幕方向提示与管盖倒计时演出 |

| 出招 | 起手距离 | 前摇 / 锁定 | 有效 / 收招 / 冷却 |
|---|---:|---:|---:|
| 横扫 | ≤110 | 0.55 / 0.32 | 0.22 / 0.45 / 1.10 |
| 扑击 | 130–220 | 0.45 / 0.25 | 120 ÷ 280 秒，后半挥击 / 0.55 / 3 |
| 侧后反击 | <90，贴后约 0.34 秒 | 0.48 / 0.24 | 0.21 / 0.45 / 2.5 |

- 追击者会等玩家退速变慢或进入扑击有效距离才出手。截路者预判前方 145 或 100 像素的合法点，护送到转角后优先守位。转角保留旧图集的时序、让位和地弧事件。
- `hunt_attack.gd` 按动作有效帧读取棍头甲板投影，把相邻样本间的胶囊合并后按墙体截断。预警已计入玩家脚底半径。每帧以棍头与玩家相对运动连续扫掠，同次命中最多一次。扑击移动经机体实际碰撞检查。锁定前对 16 个移动方向做短程可行性检查，另考虑旧地弧和双机锁定占用。
- 满 0.25 秒曝光减速，0.65 秒起停止新攻击，1 秒清除攻击和危险区。剧情暂停威胁；校准面板保留目标。300 内加强拖行声，200 内显示暗红方向，120 内附加短弧。灯灭后近管口有 0.95 秒出管提示，远处 0.46 秒，出管另有 0.48 秒进攻延迟。

## 修改文件与资源

- `scenes/enemies/night_cleaner/` 中的 `night_cleaner.gd`、`night_cleaner_escort_attack.gd` 连接原角色及转角招。新增 `hunt_brain.gd`、`hunt_balance.gd`、`hunt_attack.gd`、`hunt_visual.gd`、`hunt_effects.gd`。
- `scenes/levels/thorax/` 中的 `thorax_night_cleaner_encounter.gd`、`thorax_lighting.gd`、`night_cleaner_pipe.gd` 管理巡逻、协同、有效灯区和管口。复用 `timed_lighting.gd` 和 `thorax_left_rescue.gd` 的原接口。
- `scenes/gameplay/` 中的 `thorax_player.gd`、`thorax_level.gd`、`thorax_calibration_feedback.gd` 与 `power_calibrator/calibrator.gd` 处理枪声、方向反馈、面板输入、存档和操作权。
- `assets/sprites/enemies/night_cleaner/hunt/` 下的 14 套八向动作、接触加密姿势、帧表、挂点及 `pipe/` 内 4 套管口动作使用最近邻采样。基础方向从东顺时针，0 基帧。原图为自有追击者图集。未找到同角色三维源模型，从原图拆出 11 件重建关节，背面和隐藏结构按原材质补绘。八方向之外，攻击有效帧按 9° 重新烘焙。
- `assets/vfx/night_cleaner/light_overload.gdshader` 负责感光器过曝。粒子复用 `addons/pixelfx_particles/textures/glow16.png`、`dot3.png`，来源见该插件的 `UPSTREAM.txt`。声效复用 `assets/audio/mechanicals/` 中项目原有录音，通过音调、事件、空间衰减和播放声道区分动作，映射见 `hunt_effects.gd` 的 BANK 及管口脚本。
- 生成源在工程外 `F:/youxi/asset_collection/cleaner_hunt/`，按 README 重建与验证。在 `F:/youxi/asset_collection/cleaner_hunt_pipe/` 运行 `node pipe.mjs F:/youxi/borrowed-light/assets/sprites/enemies/night_cleaner/hunt/pipe` 重建管口。运行游戏不依赖 Node 或外部目录。

## 回归入口

在工程目录用 Godot 4.7.2 运行。正式旅程测试用单独存档，从二关旧档继续进入第三关。引空路线可在正式集成命令尾部添加 `-- escort_lure`。录制脚本 `tests/manual/b_combat/thorax_twin/hunt_record.gd` 驱动正常操作，`hunt_record_reset.gd` 专测五个死亡时机。测试时建议把 APPDATA 指向独立临时目录。

```powershell
godot --headless --fixed-fps 60 --script res://tests/manual/gameplay/thorax_entry_patrol_check.gd
godot --headless --fixed-fps 60 --script res://tests/manual/gameplay/thorax_breaker_check.gd
godot --headless --fixed-fps 60 --script res://tests/manual/b_combat/night_cleaner/hunt_strike_check.gd
godot --headless --fixed-fps 60 --script res://tests/manual/b_combat/thorax_twin/thorax_twin_escort_check.gd
godot --headless --fixed-fps 60 --script res://tests/manual/gameplay/thorax_left_rescue_integration_check.gd
```
