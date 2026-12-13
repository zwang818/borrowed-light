# 第三关 Boss · 胸腔维护总机战斗灰盒

在 Godot 4.7.2 打开 [thorax_mainframe_playtest.tscn](thorax_mainframe_playtest.tscn)，按 **F6**。出生点在门左侧原控制台 `Map/Markers/CoreMaintenanceConsole` (1165, 741)，按 **E** 开战。双桥片均已就位且距离不超过 78 世界单位时才接受交互。中央地板已移除重复启动器。本场预置两枚桥片、小一满耐久（随主线配置，当前 5 格）和 8 格弹压。它使用正式胸腔的地图实例，单独运行，全程不会写旅程存档。

**后续 Boss 搭建和调试统一使用本场景。** 完整战斗、四个形态练习、动作预览和判定显示共用同一个 Boss、玩家和战场。旧的美术预览与第三形态入口仍可打开这套场景。其他流程灰盒保持独立。

## 切换起点

按 **F1** 或点击右上角「战斗起点」。菜单会暂停模拟，按 **Esc** 原地返回。选择一项会重置这次试玩。也可在根节点的 `Start Point` 属性设置 F6 默认起点。平时的 1、2、3 仍然切换武器。

| 菜单内按键 | 起点 | 进入后的操作 |
| --- | --- | --- |
| 0 | 完整 Boss 战 | 在门左按 E，重看完整登场并依次打完四形态 |
| 1 | 双掌镇压 | 跳过唤醒，练习诱导重拍和拆腕销 |
| 2 | 黑暗逮捕 | 从探照灯转场开始，练习躲避激光与右掌回流 |
| 3 | 紧急维护协议 | 从右掌报废开始，练习强光显形、抢修与双臂复机 |
| 4 | 最后的维护指令 | 练习双眼射线、击中门上焦点、开盖与通关 |

选好形态后在门左按 E 开战。练习会预置上一形态完成时的部件状态，可继续打到停机开门。

| 操作 | 按键 |
| --- | --- |
| 移动、疾跑 | WASD、Shift |
| 瞄准、攻击 | 鼠标、左键。脉冲可按住蓄力再松开，热工按住持续喷射 |
| 脉冲、散射、热工 | 1、2、3，保留 R 切臂 |
| 战前确认、暂停 | E、Esc |
| 切换起点、查看判定 | F1 打开选择面板。F2 显示弱点、预警、命中、锁点和最近一次武器接触，支持第三形态并行攻击 |
| 回安全位 | P 回门左，按 E 重试所选起点。完整战斗看过登场后重试会跳过唤醒。要重看登场，按 F1 后选 0 |

## 战斗镜头

四个形态共用[战斗镜头](combat_art/art_room.gd)。唤醒、换形和停机时保留总机全景。交还操作前镜头降到甲板，平时优先看清小一、两座和脚边预警。近景中总机头部可能位于画面上方。战斗时收起左下操作提示，重试回到控制台时重新显示。

双掌夹击、探照与光路封锁、双臂复机、头部扇形脉冲与双眼射线会拉开一些。连续招式之间保持同一构图。锁腕、锁掌和露芯时，镜头根据小一与目标的距离推近，反击窗口结束前回到甲板视角。

## 从登场到进门

红橙色区域标记危险，随动期间可以引导落点。左上出现「已锁定」后让小一脚底撤出。金色标记可拆的部件。出现「反击窗口」时读秒开始。小一头顶的青色小标记在巨掌遮住角色时仍然可见。

1. **双掌镇压**　重拍、横扫、五指囚笼和连续捶击由起手时小一所在半区的手负责，夹击在门中线会合，诱导锁腕用左手。重拍跟踪 0.35 秒，锁定 0.69 秒后落地。五指按 0.115 秒间隔落地，0.62 秒时检查小一脚底。逃出中心 84 单位即可避开投技，擦到指尖仍会扣血。留在中心会被提起，第 26 帧捏合时直接死亡。等左座亮起后站入金环，锁定后撤开，4 秒内射掉三枚腕销，超时保留进度。
2. **黑暗逮捕**　探照器从黑暗中扫过甲板，锁定后横移并避开余火。光路从两侧向内封锁，沿亮线之间移动。留意右侧金属摩擦声和指影，手指合拢前离开掌心。掌炮扇射和双带清除后，将重脉冲引到右座。回流抓腕后有 4.5 秒拆两侧卡扣，再打掉 3 格掌心耐久。最后一扣与掌心必须分两次攻击。
3. **紧急维护协议**　右掌炮炸裂，右臂坠落。机械头低下，原探照灯闪三次后熄灭，头部始终留在门顶。调度环升起，检修强光照出两台暗夜清扫者，每台 5 血。机械头重新抬起，独立锁定小一并发射短激光。四条维修臂在两侧警戒、抢修。先打掉金锁，再拆掉各 4 血的控制器。
4. **最后的维护指令**　两臂断电后保持在原检修座。躲开逐排清除、头部扇形脉冲、双眼射线与额炮。主控舱升到核心门下沿，门环两侧的光流汇入中央金色焦点。焦点亮起 **4 秒**，脉冲、散射或热工火流直接命中一次即可解锁。错过后芯盖保持关闭，下一轮从逐排清除开始。

**先解锁，再打铜芯。** 命中焦点不扣主控耐久。主控舱滑回甲板并完成开盖后，留出 **3.15 秒**攻击铜芯。散射同发只解锁一次，残留灼烧不能触发焦点。总机的 8 格主控耐久归零后才解除大门封锁，走进 `Map/Markers/CoreExit` 通关。全程可以只用脉冲。

## 第三形态到第四形态

F1 选 4 从两臂都未抢修成功的状态进入同一段 4.5 秒转场。选 3 或 0 可以改变抢修结果。过场期间暂停交战，P 可重试。门后的心脏一直受门体保护，玩家攻击的是门前的维护主控舱。

| 时段 | 观察点 |
| --- | --- |
| 0–1.2 秒 | 清扫者和旧攻击断电。保留第三形态腕位，抬起的臂先后坠落，垂在原位的手不重复砸地 |
| 1.2–2.6 秒 | 四条维修臂折断回收，调度环的六个节点依次熔断，环体倾倒 |
| 2.6–3.8 秒 | 小探照灯收回，双眼亮起，额炮展开，原肩甲分片甩脱 |
| 3.8–4.5 秒 | 主控舱闭盖滑出，到位后才显示独立耐久。左掌锁在检修座，右掌炮保持垂落，两臂不再参与战斗 |

## 头部激光

第一形态保留双掌攻击。第二至第四形态使用相同的锁线规则，先跟踪，再固定方向，最后沿预警带开火。红线定住后横移，整次激光最多损失 1 格耐久。

| 形态 | 跟踪和锁定 | 开火表现 |
| --- | --- | --- |
| Ⅱ 黑暗逮捕 | 搜索 0.87 秒，锁定 0.56 秒 | 小探照灯射出宽光束，0.31 秒后转为地面余火，危险区总计 1.13 秒 |
| Ⅲ 紧急维护 | 跟踪 0.50 秒，锁定 0.72 秒 | 短激光持续 0.35 秒，冷却 3.75 秒。双臂同时出招时推迟下一次跟踪。任一控制器开盖即停火，盖回后至少留 0.55 秒再开始跟踪 |
| Ⅳ 最后的维护指令 | 跟踪 0.39 秒，锁定 0.68 秒 | 双眼射线同时发射 0.40 秒，锁点处两束光的命中范围相接，需移出两条光带 |

第三形态的检修强光只让清扫者显形。玩家恢复操作后才会出现激光瞄准线。即使巨掌或掌炮抢修成功，激光也沿用同一套冷却。

## 紧急维护的打法

开场 4.5 秒内暂停行动与伤害。3.2 秒两处通风口出现红眼，3.8 秒检修光照到清扫者，显形持续到本场结束。小一可以先杀清扫者，也可以先抢拆控制器。清扫者的蓄电横击仍会扣 1 血并麻痹 0.3 秒。两台错开瞄准，击杀后本场不会补员。第三形态结束时清除剩余敌人。探索和护送段的灯光驱离规则保持原样。

| 现场提示 | 玩家能做什么 | 后果 |
| --- | --- | --- |
| 左夹爪、焊炬和右磁吸、切割轮同时活动 | 看清两侧红线，利用中线和未封闭的空地转移 | 离小一较近的一侧先尝试抢修，另一侧仍能出手。两侧可以同时读条 |
| 金色双扣，抢修读条 5 秒 | 对准同侧控制器射两发普通脉冲、近距离散射打出两片有效碎弹，或持续喷火 | 双扣断裂，翻盖 0.4 秒后有 3.5 秒反击时间。开锁的那发散射不能同时伤到内部 |
| 修好一侧，红锁亮起 | 避开重启的左掌重拍、横扫或补捶，右掌炮会扇射、发射重脉冲 | 同一侧每打完两招便过热，开盖后可反击 2.6 秒。错过后会再攻击 |
| 两边都抢修成功 | 一边躲掌，一边穿过弹道，等其中一侧过热 | 进入「双臂复机」。两只手沿用前两形态的攻击判定，时机各自独立 |
| 控制器亮起青色边框 | 攻击框内的铜色控制器。每发散射最多 3 点，热工每 0.5 秒 1 点 | 关盖保留伤害。某侧归零，三盏调度灯熄灭，该侧停机。本形态结束前不会再修复 |

调度环和控制器属于维护系统。中央门保护通往心脏的通道，两侧断电后门仍然关闭，直到第四形态停机演出结束。

## 代码及参数

| 入口 | 职责 |
| --- | --- |
| [thorax_mainframe_playtest.gd](thorax_mainframe_playtest.gd) 和同名场景 | 真实玩家、双桥片检查、灯光、门禁、围栏、镜头、HUD、暂停、重试、出口 |
| [起点](graybox/start_points.gd)、[选择面板](graybox/selector.gd)、[判定显示](graybox/contact_overlay.gd) | 练习只预置前置部件进度。新招式和形态继续由现有 `four_phase` 与 `combat_art` 实现，避免为练习入口复制战斗逻辑 |
| [four_phase/balance.gd](four_phase/balance.gd) | 耐久、换形阈值、武器上限、锁定和反击时长、速度、半径、列间空道。世界单位与物理秒 |
| [encounter.gd](four_phase/encounter.gd)、[motion.gd](four_phase/motion.gd) | 形态与单招状态、跟踪锁点、动画区间、控制权、停机 |
| [attacks.gd](four_phase/attacks.gd)、[hit_part.gd](four_phase/hit_part.gd) | 同一计划提供预警与逐帧扫掠。玩家脚底路径与有效区相交才受伤。独立部件在碰撞层 4 接受现有三种武器 |
| [seat.gd](four_phase/seat.gd)、[core_carriage.gd](four_phase/core_carriage.gd) | 旧设备实体和遮光切换、碎片、升起、抓腕、回流、芯盖和余焰遮挡 |
| [rig.gd](four_phase/rig.gd)、[rig_arm.gd](four_phase/rig_arm.gd)、[rig_head.gd](four_phase/rig_head.gd)、[rig_art.gd](four_phase/rig_art.gd)、[feedback.gd](four_phase/feedback.gd) | 分层原门、五指、掌炮、头炮、通道、局部特效和机械音效 |
| [调度与修复](four_phase/maintenance/service.gd)、[双侧攻击](four_phase/maintenance/attack_track.gd)、[调度环和维修臂](four_phase/maintenance/service_rig.gd) | 第三形态控制器、抢修、过热、关节与真实命中时间 |
| [头部激光](four_phase/maintenance/head_laser.gd)、[原探照灯](four_phase/directive.gd) | 第三形态独立跟踪、锁线、命中和停火。预警与伤害共用头部灯心和甲板上的同一条光带 |
| [强光显形](four_phase/maintenance/revealed_pair.gd)、[清扫者](four_phase/maintenance/revealed_cleaner.gd)、[近距离热工](four_phase/maintenance/contact_player.gd) | 仅此战覆盖伪装、血条、两台错峰攻击和喷嘴贴身命中 |
| [新阶段表现](four_phase/directive.gd)、[抓取分层](four_phase/grip/README.md)、[肩甲](four_phase/bellows/README.md)、[门焦点](combat_art/last_directive_fx.gd) | 原探照器、余火、指影、断肩、焦点指示和解锁反馈 |
| [战斗美术](combat_art/README.md) | 主灰盒与美术入口共用同一套动作、受击画面和镜头 |

- 战斗范围由房间的 `ARENA = Rect2(550, 560, 1750, 700)` 定义。围栏单独用物理层 20 限制小一，武器沿用墙体 1 和部件 4。控制器位于 (1105.04, 817)、(1745.04, 817)，避开左台实体。左、右座坐标为 (727, 844)、(2087, 952)。门顶与大小来自原场景 `Map/Art/CoreGate`。门前 `CoreAnchor` 在 (1425.04, 630)，芯匣、铜芯碰撞和 `BurnAnchor` 共同移动，门挡在开完门前保持实体。
- 开窗前按 `core_hatch.json` 的 `core_exposed` 事件等待。关盖进入 `core_covering` 后拒绝新命中，`latch_catch` 播落锁声。每发散射由玩家端扣一次弹压，按齐射和碎弹编号去重，掌心或核心合计上限为 3。热工复用玩家默认 116 距离、2 秒灼烧、每 0.5 秒 1 点。
- 默认入口没有自动操作。单独的 [diagnostics.gd](four_phase/diagnostics.gd) 用于复现某一形态，在命令行末尾传 1–4。按 E 后进入所选形态，按 P 再 E 重试。灰圈标装甲，金圈标弱点，白点为锁点，青点为脚底，右上显示阶段、命中来源、应用量或拦截原因。该入口会构造部件进度，不能用作完整通关证明。

## 武器接入

- 散射沿用主线弹压。部件实现 `allows_scatter_presplit() -> bool` 并返回真时，主弹可在接触前 32 个世界单位内提前分裂。枪口抵住部件时，分裂起点退到玩家这一侧。墙面优先阻挡。碎弹通过 `receive_scatter_fragment(amount, burst_id, pellet_index, at, normal)` 逐片结算。其他接收者继续走原有命中接口。
- 灰盒使用 [热工玩家脚本](../../../../scenes/gameplay/thorax_thermal_player.gd) 的 `equip_thermal_module()` 和 `select_thermal_mode()`，近身喷射由本场景的 `contact_player.gd` 处理。战斗不需要右胸发电罐，未接入残骸取件、吊运、旅程存档或正式切关。

## 给 C 的接线约定

- 房间先 `set_bridges_ready(left, right)`，两片齐备且玩家在控制台范围内按 E 后才调用 `boss.start_encounter(player) -> bool`。返回 true 时房间发 `encounter_started`。Boss 需要房间先调用 `configure_room(self)`，传入带地图、双座、芯匣标记、镜头反馈与门禁接口的宿主。
- `form_changed(current)` 表示四个形态，`phase_changed(current)` 表示单招阶段。用 `part_progress_changed` 和 `hud_status()` 读腕销、卡扣与掌心进度，`health_changed(remaining, maximum)` 读核心。可通过 `weapon_contact(part, weapon, applied, at)` 核对实际命中。
- 小一死亡调用 `stop_for_player_death()`，只发房间的 `player_failed`。本灰盒 `reset_playtest()` 会调用 `reset_encounter()`，重建机关、玩家及弹压并发 `encounter_reset`。正式流程接入时由 C 按检查点恢复装备和桥片。
- 核心归零先进入停机。完成开门动画才发一次 Boss 的 `stopped`，房间解除门挡、遮光与围栏并发 `passage_opened`。小一到出口才发一次 `encounter_completed`。正式旅程的存档与转场留给流程层。

## 素材

第三形态复用[紧急维护演示的图集](four_phase/maintenance/atlas/README.md)，许可文件随图集保留。第二形态保留原小探照灯和第一次开灯的滑盖过渡。[临时系统播报](four_phase/maintenance/protocol_zh.wav) 由本地 Windows 的 Microsoft Huihui 合成，经过带通、调速和短回声处理，仅供灰盒试听。正式发布前替换或核对配音授权。

使用《借光》已有的分层像素素材与局部动画，运行时都从 `res://` 取用。[分层和掌炮来源](four_phase/rig_art/README.md) 记录了 70 帧 12 FPS 唤醒、六页掌炮与 528 帧发射点表。双座、双掌和停机参考项目的 `thorax_phase1_palms/sides`、`thorax_phase2_pulse/motion` 和 `thorax_finale/motion`，由 Godot 按当前关节和玩家位置求姿势。局部冲击、泄压、蓄能和短脉冲使用 `thorax_mainframe_foldout_v3/fx` 的 PNG 与 `pose_fx.json`。PixelFX 的 MIT 许可随[特效](four_phase/effects/PIXELFX-LICENSE.txt)和[掌炮](four_phase/rig_art/PIXELFX-LICENSE.txt)保留。芯盖、武器、环境与机械声复用项目资源。没有打包参考视频或整段配乐。

## 验证

在项目根目录使用 PowerShell。将 Godot 4.7.2 加入 PATH，或将下方 `$godot` 改为本机控制台可执行文件的路径。可执行专项回归与键鼠通关测试。末行使用同一灰盒的第四形态预置并打开判定显示。

```powershell
$godot = 'godot'
$scene = 'res://tests/manual/b_combat/thorax_mainframe'
& $godot --headless --path . --import
& $godot --headless --path . --fixed-fps 60 --script "$scene/check_four_phase.gd"
& $godot --headless --path . --fixed-fps 60 --script "$scene/four_phase/playthrough.gd" -- mixed
& $godot --headless --path . --fixed-fps 60 --script "$scene/four_phase/playthrough.gd" -- zero_pressure
& $godot --headless --path . --fixed-fps 60 --script "$scene/four_phase/playthrough.gd" -- dual
& $godot --headless --path . --fixed-fps 60 --script "$scene/four_phase/playthrough.gd" -- retry
& $godot --path . --script "$scene/four_phase/diagnostics.gd" -- 4
```

[check_four_phase.gd](check_four_phase.gd) 用构造状态做专项测试。[playthrough.gd](four_phase/playthrough.gd) 和 [playthrough_navigation.gd](four_phase/playthrough_navigation.gd) 只在显式启动测试时运行，按当下可见弱点、预警与碰撞规划走位，通过实际玩家输入打通。完整路线不会传送、改血、切换形态或授予无敌。

### 本轮验收

- `check_four_phase.gd` 的 `final_handover()` 覆盖双臂四种抢修组合、剩余清扫者断电、主控舱锁止、形态直达与过场重试。`gate_focus_checks()` 验证三种武器、四秒超时、两臂保持停机、开盖不扣血、门体保持封锁和重试清场。
- `check_four_phase.gd` 在 1152×648、1920×1080、1024×768 检查登场全景、四形态甲板四角、锁定到命中时的构图、双臂复机和露芯近景。
- `check_four_phase.gd` 验证菜单仅含五个战斗起点、鼠标与快捷键切换、F1 暂停与返回、跨形态重置、原场景复用和 F2 多路命中显示。
- `check_four_phase.gd` 覆盖两枚桥片、左台启动、旧入口失效、半区手臂、投技死亡与中断、强光时序、转场头部可见、激光锁定和躲避、开盖停火、双边维修、控制器开锁与复机、门上焦点命中与错过、暂停重试与开门。
- `playthrough.gd` 已实测 mixed、zero_pressure 和 dual。三条输入路线都能击杀两台清扫者、打通四形态并各触发一次出口。dual 会等到双臂同时产生有效攻击范围才攻击控制器。retry 覆盖失败和复位。
- 仅限第三关 F6 场景。正式关卡的桥片进度和后续剧情由流程层接线。
