# 第一关 C 交互与显示接入（2026-11-02）

任务：P1-C-INTERACT；负责人：林昆泽（C）；状态：待非作者复测。
当前说明反映本次提交的最终行为。依据组长交接与用户后续确认：取消任务指引，改为剧情通讯；终端区域入口在清场后开放；管道逐点解锁；成就与机械心显示按后续要求接入。

## 运行流程与界面

F5 主入口 `scenes/main.tscn` → 标题 → 开场 → 腹腔；可用 F6 单独运行 `scenes/gameplay/abdomen_level.tscn`。

玩家探索到图纸台按 E，完成通讯与传输后，激光图纸进入背包。按 Tab 打开背包，点击图纸查看用途。回制造台按 E，确认提交图纸后开始装配。缺少图纸时，制造台在场景中显示原有提示。装配成功消耗图纸，取消装配可重新提交。图纸室和小房间分别藏有前／后两段维护口令，玩家通过交互记录获知。清场开放终端区域后，按 E 输入维护口令开启出口。

图纸室通往首战区的格栅路口有一道装配门。装配完成后门自动打开。装配前碰门会提示「请先到制造台装配激光装置。」读档和死亡重试按已装配能力恢复门状态，整关重开会锁门。

常驻仅有机械心耐久；靠近有效物件才给局部 E 提示。没有目标栏、方向／距离、WASD、开场指路，也不显示“下一步”和“阅读时世界暂停”说明。对话和暂停菜单仍冻结世界，Esc 取消或关闭当前窗口，完成本句／本段不能同时攻击。

图纸台、制造台、小房间操作台、通讯点和出口终端统一使用管道的暖金方框。小一进入可交互范围时，最近且无遮挡的交互标记会高亮，并立即显示操作提示，移动中也可查看。清场后，出口终端先标记右侧扳手。通电后方框移到左侧显示屏，输对口令后消失。玩家从对应部件正前方的可走地面操作。返程工坊的制造台和返回管道共用同一套方框提示。

三颗像素机械心对应当前 3 HP，数值与形状消费 B 的真实耐久；受伤提亮、1 HP 缓慢脉动、0 HP 空壳和离线、重试恢复，暂停冻结动画。视图支持小数快照的半心，当前伤害仍为原整数规则。

## 固定交互点与 D 接口

坐标为当前无变换腹腔地图中的世界坐标，按 A 的家具下沿计算，未修改地图布局文件。

| 内容 ID | 家具锚点 | 交互位置 | 完成效果 |
| --- | --- | --- | --- |
| `pulse_blueprint` | `Walls/GunRackBase` | `(432, 1929.6)` | 记录图纸，不授予攻击 |
| `pulse_workbench` | `Walls/AssemblyBase` | `(320, 2512)` | 需要图纸；制造后授予 `pulse_gun` 能力 |
| `workshop_origin` | `Walls/WorkshopBench` | `(1056, 1520)` | 记录已读，允许手动回听 |

交互距离从方框标记中心计算，并检查实体墙遮挡。站到附近可走的地面上即可按交互键。

```gdscript
level.interaction_requested.connect(presenter.present)
level.interaction_finished.connect(presenter.close_request)
# present(content_id: StringName, payload: Dictionary, token: int)
# 整段完成：level.finish_interaction(token, true)
# 取消／中断：level.finish_interaction(token, false)
# close_request(token, completed)：关闭对应演出并停止对应配音。
```

- payload 包含 `title`、`summary`、`confirm`、`category`、`state`、`replay`；通讯另提供 `dialogue: Array[Dictionary]`，每句为 `{speaker, text}`。
- 没有展示方时，C 的面板按 E／点击逐句推进，最后确认才提交完成。连接 D 展示方后仅由其展示，不自动判定完成；D 应在整段结束后回调。
- C 发请求前暂停世界，维护唯一有效 token；旧 token、取消后回调、重复回调都不推进。D 展示方需 `PROCESS_MODE_ALWAYS`，接收结束信号清理窗口与声音，消费关闭输入。
- `get_interaction_state()` 提供图纸、已学能力、故事已读与终端状态快照，以及独立复制的 `terminal_clues` 字典；D 不直接改世界字段。
- 当前短稿按用户的“预留战斗模块、带图纸回醒来处左侧制造台”例子接入，并点出既定的小一制造与接口信息；正式对白、美术、配音和音效仍由 D 润色替换。

## 门禁与房间重试

2026-11-09 最新出口流程：按用户要求删除第二关进场动画。终端口令开启出口后，玩家脚底进入门后出口区域，先自动保存知识进度与“第一关已通关”标记，再显示加载页返回标题；标题与记忆档案显示已通关，并允许重玩第一关。保留感应回调和脚底检查，避免大尺寸受击轮廓提前进入后漏触发；仅上半身碰到或终端未激活不会切换。保存／加载失败时保留第一关，离开出口区域再踏入可重试，不反复弹出加载。第二关战斗与跨关存档仍未接入；见 [存档说明](journey_save.md)。

2026-11-09 围栏实体显示补充：终端两侧围栏保留完整实体碰撞，并以每段围栏的实际下沿判断前后遮挡；玩家在围栏前方时，围栏不再压在头与躯干之上。围栏增加底边厚度和落地阴影，视觉占位与原碰撞对齐；不靠隐藏／禁用碰撞让角色通过，清场也只开门、不撤除两侧围栏。

2026-11-09 实体设施修正：终端在交互 Area2D 内增加世界碰撞层的 StaticBody2D 底座（42×36，中心向下偏移 10），挡住角色与普通弹道，不再允许走进设备。交互射线仅排除当前目标自己的底座，其他墙与关闭门仍阻挡交互。玩家站在设备前沿外侧（例如中心下方 40 单位）操作，不能用直接传送进底座内部作为交互站位。终端与门按角色脚底前后位置调整显示层级，站在前方时角色不再被设施画面盖住；门原有闭合碰撞、开启放行与重试恢复保持。外观仍沿用现有像素素材，新增的是实际碰撞体和空间遮挡关系。

新增 `p1_terminal_access_gate`，在终端下方 48 单位，宽 144、厚 16，配侧面与上沿实体围挡。清场前不能穿门、绕侧面或隔门 E；清场只开放区域入口，终端再开原 `p1_door_01`。最终出口也校验终端状态。

### 维护口令（2026-11-03，C-TERMINAL-01）

以下密码仅供开发和复测，正式游戏不自动显示完整答案：

| 线索内容 ID | 所在房间与载体 | 对白中的线索 |
| --- | --- | --- |
| `pulse_blueprint` | 图纸室，原图纸台 | 图纸页脚：维护口令前段 `04` |
| `workshop_origin` | 小房间，制造室操作台 | 记录末尾：维护口令后段 `17` |

按前后顺序组成 `0417`。沿用原有局部 E 点与逐句对白，图纸和小房间都可再次交互重读，不新增地图节点或方向提示。完整结束对应交互才向 `terminal_clues` 记录该片段；死亡重试保留已读记忆，新关卡实例清空。D 替换对白时应保留两段线索及其顺序，仍调用原 `finish_interaction` 接口。

终端 E 打开数字键盘：支持键盘数字、Enter、鼠标数字键、退格、清空与 Esc 返回。保留开头的零，空／不足四位提示补齐，错误四位提示核对记录，可不限次数重试；无伤害或锁死惩罚。终端只说明原始记录在图纸与制造室中，不显示已拼出的答案或添加任务 HUD。已知密码可直接验证，不把读过故事／日志当作强制收集条件。

功能面板由 C 直接展示，不送入 D 的 `interaction_requested` 演出接口。`interaction_sheet.code_submitted(token, code)` 交由 `_submit_terminal_code` 检查唯一请求 `terminal_access`、当前 token、玩家存活、距离／遮挡、清场和入口状态、准确口令，全部满足才激活、开出口和解锁原 `first_terminal` 成就。通用 `finish_interaction(token, true)` 不授予终端权限；取消、过期或重复提交无效。输入期间沿用长交互暂停，结束后延迟恢复输入。

重试使终端及两道门恢复锁定；清场后可使用记住的口令重新验证，无需重读线索。没有新增跨程序存档、随机密码、收集奖励或外部素材。

重试恢复敌人基线、两道门、终端、环境蛛网，清旧弹丸和门动画；按 REV-14 保留本关已完成的能力学习，不重播已完成教学、不生成实体枪。图纸与已读记录在关卡实例内保留；未读完的交互不授予进度。复活位置与恢复耐久沿用当前实现，没有新增复活点，也未将原满耐久默认值当作 OPEN-05 已裁定。

## 管道互传

| ID | A 的井盖锚点 | 入口中心 | 名称 |
| --- | --- | --- | --- |
| `duct_arrival` | `ArrivalHatch` | `(448, 2464)` | 出生区管道 |
| `duct_weapon` | `WeaponHatch` | `(768, 1952)` | 图纸区管道 |
| `duct_exit` | `ExitHatch` | `(792, 536)` | 终端区管道 |

每个入口到达后 E 确认解锁，再 E 打开井盖与目的地选择；仅列其他已解锁入口。Esc 返回会关井盖，选择目的地才移动。传送取消自身蓄力、清零速度并重置相机平滑，不增加免伤。优先在井盖下沿外侧落地，检查地板、实际玩家碰撞形状及敌人占位；被阻挡时留在原地并提示。到达口短暂打开后关闭。

管道标记按入口分别记录：未解锁时保留发现提示，取消首次解锁不会隐藏；成功解锁该口后隐藏常亮方框，之后靠近只显示局部 E 操作提示，仍可打开菜单与传送。死亡重试保留解锁状态，也保留隐藏效果；新一局重新显示未解锁口的标记。井盖本身与其解锁状态灯继续显示。

解锁在本局实例中保留，死亡重试不需重开；返回标题再开始是新一局，没有新增跨程序存档。快捷通路不激活终端、不跳过最终门禁。`interaction_sheet.gd` 的 `destination_selected(token, id)` 和 payload 的 `choices`／`disable_confirm` 仅供 C 功能选择，不送给 D 剧情展示方。旧 token、未知／锁定目标与自传送均拒绝。

## 成就、素材与共享影响

完整 11 项条件见 [成就目录](c_achievement_catalog.md)。同一趟旅程中每项成就首次解锁时弹出通知，进入新旅程时清零；全清统计实际可击破的 10 处室内蛛网，不要求清理数百片墙外装饰网。

B 的玩家、小一动画、机械臂和战斗接口直接复用；A 的共享接点仅给 `breakable_web.gd` 加两行一次性 `broken_once(web)` 信号与发送。地图检查同步 B 新发射口并隔离成就保存，未改伤害、蛛网物理或蜘蛛行为。

门与终端使用内置 image_gen 生成的透明 PNG，完整提示词及哈希见 [素材说明](../assets/sprites/interactables/README.md)。Godot 消费端拆分门片做开合、终端叠加状态，构成 2D 可动模型，不包含 3D 网格；原 PNG 保留。围挡与管道盖复用 A 图集，按 A 的颗粒基准换算。新 UI 与机械心由 Godot 绘制；中文字体 Noto Sans SC 子集的来源、字符数与 SHA 见 `assets/fonts/gameplay_ui_source.json`，许可继续用 SIL OFL。

`project.godot`、Input Map、Autoload、碰撞层定义、公共 TileSet、`scenes/main.tscn` 与 A 的布局场景均未修改。公共文档由 C 同步；没有代发群消息。

## 验证与人工复测

Windows / Godot 4.7.2 / Compatibility：

```sh
godot --headless --editor --import --path .
godot --headless --path . --script res://tests/manual/c_progress/interaction_check.gd
godot --headless --path . --script res://tests/manual/c_progress/terminal_password_check.gd
godot --headless --path . --script res://tests/manual/c_progress/progress_check.gd
godot --headless --path . --script res://tests/manual/c_progress/duct_check.gd
godot --headless --path . --script res://tests/manual/c_progress/achievement_check.gd
godot --headless --path . --script res://tests/manual/c_progress/achievement_events_check.gd
godot --headless --path . --script res://tests/manual/a_map/web_break_check.gd
```

本地检查已通过，并在提交前从暂存树导出干净副本重验；验证结果以 PR 为准。旧 `tests/manual/gameplay/presentation_check.gd` 入口复用新交互检查，替代旧自动拾枪／死亡丢枪断言；旧终端检查继续单独保留。

覆盖真实 E 打开且不跳首句、完整推进／取消、D 展示替换、墙体与门的真实碰撞、管道双向／阻挡／旧回调、死亡保留学习与世界回滚、机械心、成就与真实脉冲破网。配置主场景由命令行启动；没有人工按键 F5 验收。实际窗口 1152×648 检查了场景设施、无目标 HUD、逐句通讯、管道菜单与成就；截图使用镜头定位和驱动事件，不作为完整徒步通关证明。

人工复测：F5 进入腹腔，探索图纸台按 E 阅读神明通讯及口令前段，回制造台装配，进入小房间阅读后段；击败三台清扫者和并联清扫者后观察终端入口开放，终端先输入错误口令再输入正确口令，确认只有验证成功才开出口；逐点解锁管道往返；破室内网观察成就；死亡后确认能力／已读线索保留、世界恢复。

2026-11-03 C-TERMINAL-01：Windows / Godot 4.7.2 下资源导入、`terminal_password_check`、`interaction_check`、`progress_check`、`duct_check`、`achievement_check`、`achievement_events_check` 与旧 `terminal_gate_check` 全部通过；实际 OpenGL 窗口再次运行密码检查通过，并核对字体与数字键盘布局。密码检查覆盖取消／旧回调、数字与前导零、错误反馈、重试／新局以及不依赖已读数量的正确验证。仍需非作者从 F5 徒步完成路线；命令行验证不等于人工按键验收。

2026-11-03 C-MARKER-01：远离制造台以及终端锁定／可用时的实际窗口标记已核对；从暂存文件导出的干净副本完成资源导入，`interaction_check`、`duct_check`、`terminal_password_check` 均通过，配置主入口以 OpenGL 窗口启动并正常退出。检查继续覆盖距离／遮挡与门禁、密码验证、解锁后管道传送与重试保留；本轮没有人工 F5 完整路线或其他平台验收。

## 待完成

至少一位非作者实机完整路线复测、macOS／Linux 与导出包检查；D 正式台词／演出／配音／音效；受控攻击教学、正式复活点与跨房间状态保存；真实可见性、完整空间记忆／地图日志及完整 P1 联合验收。当前 `_enemy_visible_query()` 仍只是地图边界占位，不计作 VISION-04 通过。后续关卡沿用剧情传达行动的原则，本轮没有制作尚不存在关卡的完整剧情。

## 腹腔出口小 Boss

正式旅程在出口小房间触发并联清扫者。两台出口清扫者停机后会合体，南侧主入口门关闭。Boss 战中死亡后可在主入口门外重试，已击败的清扫者保持停机，重新进门即可挑战满耐久的 Boss。Boss 停机后主入口门重开，终端区域入口在并联清扫者和其他清扫者均停机后开放。找到口令并完成终端授权，再从原出口转场去脊柱。Boss 的实体底盘、护甲命中、半血清场协议和随机安全缺口使用同一套运行资源。

- `BossEntrance` 和 `BossRetryPoint` 是腹腔运行场景的入口与重试标记。战斗入口门 `p1_boss_entry_gate` 由战斗状态恢复，沿用第 1 层世界碰撞。
- Boss 的搜索、抬手预警和攻击区延伸到关闭门的房内侧，门外按实体遮挡处理。`configure_arena(zone, doors)` 接收房间多边形与门的矩形碰撞形状，覆盖仍在战斗房内但已越出地板多边形的门槛站位。
- 并联清扫者的背壳和金属下缘沿用第 3 层受击查询。腹腔运行场景的 Boss 底盘与小一脚底分别使用第 9、10 层，命中判定继续使用原伤害代理。管道落点查询包含当前角色移动掩码。
- 左臂按住攻击键蓄力，松开发射，满 0.8 秒自动发一发。折角脉冲射程随蓄力从 100 增至 220 世界单位，飞行首碰结算一次伤害。蓄力至少 0.60 秒且在距炮口 100 单位内接触时扣 2 点，其他有效命中扣 1 点。脉冲通过 `take_pulse_hit(amount, shooter)` 向并联清扫者传递命中来源。
- 正式腹腔、输能脊柱、返程工坊和 Combat Test 共用 `scenes/weapons/directional_pulse/`。第一关仍由原工作台授予左臂能力。
- 第二关取到散弹图纸后返回原制造台，在确认窗口提交图纸并完成装配。右臂正式解锁后，每发重弹消耗一份压力，分裂成五枚独立结算的弹丸。
- `snapshot.room.parallel_cleaner` 保存 Boss 胜负、耐久与清场协议进度。旅程存档也可恢复飞行中的脉冲、重弹和分裂弹，旧存档中的已发射齐射仍能完成。

[F6 独立测试房](../tests/manual/b_combat/parallel_cleaner/abdomen_boss_playtest.tscn) 继续提供 B 快进、R 重试和 O 调试。 [正式旅程回归](../tests/manual/gameplay/abdomen_boss_journey_check.gd)覆盖合体门禁、正式脉冲、半血存档、死亡重试、终端口令和第二关转场。
