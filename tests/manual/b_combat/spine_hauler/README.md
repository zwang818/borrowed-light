# 回流清运机灰盒交接

用 Godot 4.7.2 Compatibility 打开仓库项目。先通过 Git LFS 下载正式脊柱的清运机图集，再导入 Godot。正式关卡共用的图集由仓库跟踪。仅供旧灰盒的图集保留在本地素材副本，运行相关场景时按原有子目录放回 `art/`。下载方法见 [版本管理](../../../../docs/version_control.md)。

| 场景 | 操作 |
| --- | --- |
| `spine_hauler_second_playtest.tscn` | **F6** 运行四阀追击，按 **F9** 直达登台检查点，**P** 重置当前检查点。正常入口从哨机打到吸入和登台。 |
| `hauler_frame_reference.tscn` | **F6** 打开动作参考，选择动作与朝向，可播放、暂停和逐帧查看实机共用图集。 |
| `spine_hauler_playtest.tscn` | **F6** 运行暗道出口初遇，**F7** 重置到暗道出口，**L / F8** 切到旧版闸门前练习。 |

## 正式脊柱接入

正式路线从检修暗道出口触发初遇。散射臂装配返程后，在胸腔闸前的上段甲板触发 Valve2。正式脊柱和本页 F6 场景共用 `spine_hauler_second_encounter.tscn` 中的炮阵和挂点。正式接战沿用地图原有哨机、小一和闸门。

炮阵接战后死亡，在正式死亡菜单选择「重试」直接回到炮阵落锁后的检查点。按 **P** 重置和 **F9** 跳到登台只用于独立 Valve2 灰盒。 [正式路线与测试](../../../../docs/spine_playable_flow.md#胸腔闸前的回流清运机二次遭遇)

## 旧版长爪演练

在独立场景根节点关闭 `stationary_barrage` 后，可复现下面的长爪移动、转身和冲撞测试。

- **开局接敌与贴身转向**。在二次遭遇按 F9。小一不开火，分别沿 Boss 两侧走，停在机身扫掠附近再移开。预期让位转身能结束，两爪落稳且小一脱离机身后，血条出现并开始战斗。用 O 记录状态、动作、帧号、朝向和小一站位。
- **机首与前臂遮挡**。记录实机方向、左右换步和帧号，在动作参考场景停到同一帧。对照实机与源帧，区分源帧前臂轮廓、拆层接缝和阀体遮挡。
- **Valve2 撞毁和重试**。亮血条后，用 Valve2 隔开小一与 Boss，引导双爪冲刺撞阀。检查 Boss 撞点刹停、残骸、缺口通行及掩护。按 R 后检查阀体恢复。精确碰撞夹具见 `second_valve2_dash_check.gd`。

主要接手入口是 `claw_stride.gd`（移动、转身和支撑）、`claw_stride_art.gd` 与 `claw_reseat.gdshader`（帧与头爪拆层）、`second_skills.gd`（技能、受击和血条）、`second_playtest.gd`（阀体、调试入口和重试）。这组脚本和问题记录用于旧版动作回归。当前正式炮阵流程见下文。

### 旧版已知回归点

- `second_skills_check.gd` 的长程引怪在 `lure_to_cover()` 后等待停稳超时。独立近战、死亡延迟、跨阀横扫和 Valve2 冲撞检查通过。

## 试玩操作

在 Godot 打开 `spine_hauler_playtest.tscn` 按 F6。**F7** 回到暗道出口，向黄色落脚标记前进即可触发初遇。站到机首与墙壁或 Valve0 之间，等预警锁向后横移。正面撞墙与撞阀每次扣一格，共用三格装甲。擦边、撞到小一或冲刺落空后保留原装甲数。第三次有效撞击触发破甲，机身亮出十格血条后用左臂脉冲击退 Boss。**R** 从三格装甲重试。**L** 或 **F8** 可直接切到旧版闸门前练习。

### 哨机甲板四阀追击

打开 `spine_hauler_second_playtest.tscn` 按 **F6** 运行独立 Valve2 灰盒。用 WASD 移动、Shift 加速、左键攻击，按 **1** 选定向脉冲、**2** 选散射，**R** 快速切换。击败五台哨机后有 5 秒躲到阀体背风侧，躲过吸力即可看到 Boss 登台。聚焦游戏窗口后按 F9，可跳到接战检查点并开启 `HAULER_TRIAL` 帧日志。按 **P** 重置当前检查点，死亡菜单同样可用。

每台哨机击毁后，在实际击毁点留下七件残骸。第五台击毁后进入原 **5 秒**吸入。轻碎片先动，机头和炮架等重件贴甲板绕阀，过钢沿后进入吸口。每件入仓只结算一次，末件约在 **4.8 秒**入仓，接短泄压和原版扣爪登台。吸入期间或被吸入后按 **P**，用这五处击毁快照重新播放吸入。炮阵战斗中或战斗死亡后按 **P**，小一在第一阀入口侧重生，炮阵已经装配落锁。入场残骸和破阀后舱强化独立结算。

爬上甲板沿用原入场图集。落稳后的 **0.9 秒**里，双爪撑地，机首前探，颈部贴着机首下缘抬升，后方的缓冲环逐段拉开。过渡末帧接上运输姿态，清运机用 **4.8 秒**交替扣爪牵引，经过炮位侧面，沿闸门前的后侧装配轨爬行。尾节进入装配位后，再用 **2.2 秒**扣爪、逐节入轨、展开枪列。落锁后启用受击区并进入扫射。F9 从落稳开始，供复查登台装配。

四个炮位共用 **30 格机体血**，每个形态最多扣 **10 格**。登台落锁后，普通攻击命中炮位、机首或尾部即可削减机体血。点射扣 1 格，近距蓄力扣 2 格。一发散射在机体装甲前分裂成五枚碎弹，每枚有效命中扣 1 格，同发跨炮位最多扣 **3 格**。机体血降到 **20、10、0 格**时锁住。Boss 打完一次完整主炮攻击后，开启一个铜芯 **2 秒**，炮位上显示独立的两格橙色铜芯血。铜芯未打碎就收盖，剩余耐久保留到下次开放。打碎前两个铜芯分别换成翻盾破障炮和过载升轨主炮。单发散射对铜芯最多扣 1 格。最后一颗铜芯碎裂后，炮阵停止攻击。靠近亮起的锁臂按 **E**，完成断电后开启胸腔闸门。

- **低位三联扫射。** 四炮锁线后每隔 **0.17 秒**轮射，每门炮三发间隔 **0.06 秒**，弹速 **755 世界像素/秒**。橙金尾迹跟随实际弹头，撞墙或击中小一时在接触点喷出短火星。机首火球跟踪小一，发射前约 **0.26 秒**锁向。吸料强化用于下一次实际发射的机首火球，爆燃和地火半径放大 **1.25 倍**，强化余火持续 **0.9 秒**。
- **翻盾破障炮。** 四枚普通重弹以 **705 世界像素/秒**同帧发射，散射碎弹打到哪枚就在哪里空爆。吸料后，优先第三炮位从同一炮口按 **0、0.133、0.267 秒**射出三枚可拦截的小型追踪弹，速度为普通弹 **1.7 倍**。另外三门仍同帧发射普通弹，拆阀优先给普通弹。追踪进入近身 **50** 世界像素或达到引导时限后锁向。待发队列和已发弹体都结算后才开芯或冷却。
- **过载升轨主炮。** 两拍各四束，第一拍熄灭后重新预警、换线。光束穿阀，遇到实体墙或边界停止。吸料强化在第二拍发射时消耗，事先标明两条导电炮线。第二拍熄灭后，两线分段留 **0.6 秒**余弧，可以从亮线之间或断口横穿。第二拍与余弧均结束后才开芯。断开两侧锁扣可取消第一拍预警。

阀体沿用 Valve2 灰盒的实际摆位。Boss 从闸门向入口依次拆 **Valve3、Valve4、Valve2、Valve1**。每座阀体有 **2 格耐久**。机首火球直击、普通翻盾重弹直击或无遮挡的爆炸波及各扣一格，同一弹体只结算一次。首击持续漏汽，第二击播放碎裂。碎裂至撞击帧时移除碰撞和遮挡，登记一次推进。炮击收束后才移动。如果同一轮也满足开芯条件，先给反击窗口，再推进。窗口内打碎的阶段铜芯在推进落锁后触发换形。

炮阵沿用散射弹的 `receive_scatter_fragment` 回调，以单发编号和碎弹序号去重。同发碎弹打碎铜芯后，余下碎弹不能扣下一形态的机体血。阀体每次有效受击发出 `chase_valve_hit`，剩余耐久依次为 1 和 0。碰撞与遮挡解除时发出一次 `chase_valve_broken`，重试会清除未完成的碎裂事件。

每次推进先用约 **0.8 秒**松锁预警，炮阵沿开场到首阀的纵向间距停在下一处，第四次参照 `Second/BarrageChase/FinalArena`。四段分别推进约 **170、512、256、168 世界像素**，用现有拖行动作采样。Shift 加速沿甲板后撤。只有实际拖行会激活致死红带。红带接触小一脚底后先播撞击和顿帧，再显示死亡菜单。进入接收范围的残骸沿甲板滑入后舱，铜轮最后入仓。盖板落锁结算一格强化，上限一格。暖铜灯沿炮阵亮起，指定强化实际发射时熄灭。检查点重试恢复四座满耐久阀体、炮阵初始位置、30 格机体血和散射压力。

推进红带按甲板实际碰撞轮廓裁切，以小一脚底和炮阵的相对位移连续判定。炮阵停驻、松锁、拖行和落锁时均有实体阻挡，机首挡块覆盖爪子落地范围。小一站在炮阵正面且超出所有炮口转角时，机首在确认视线和撤离路线后给出补攻预警。最后一座阀体破坏前用火球，破坏后用吐息。补攻结束后继续主炮轮次。

拆阀期间，机首使用火球攻击，玩家或其他实体提前截获时按实际命中结算。普通火球地火持续约 **3.3 秒**。最后一座阀体碎裂、推进落锁后，机首先做一次吐息压制，之后每两轮主炮间穿插一次吐息。吐息按预警范围和甲板边界结算。常规炮轮收束后休整 **1.35 秒**。重置会清理旧弹体、预警、余火、余弧、吸料进度和待发队列。

四座阀体朝入口的一侧各有一座独立脊液台，阀体碎裂后仍可使用。走进地面的琥珀四角标记后会听到上扬的充能声，停留 1.25 秒即可补满右臂散射压力并听到两声确认音。提前离开会停止补压声并清零进度。甲板 HUD 显示压力余量和补压百分比。

**炮塔模型与精灵。** 落地后的清运机沿用重型长爪原型的铲形机首、两段液压臂和三指钩掌。爬向后侧装配轨时，机首、左爪和右爪分别绘制，两爪交替承重，货厢和尾节沿路径逐节跟进。转弯与入轨时，颈环两端对准机首与首节货厢的模型接座，首节货厢随颈座小幅横移。到位后进入扣爪动画，双爪和机首组成固定炮座。可编辑模型和出帧脚本位于项目旁的素材库 `asset_collection/回流清运机_原型长爪炮阵/`。游戏从 `art/long_claw_turret/` 读取爬行、扣爪、炮舱展开和重炮后坐的图集，按最近邻采样显示。炮口、喉口和锁扣按对应模型挂点摆放。原生粒子场景位于 `art/stationary_barrage_fx/`，PixelFX 的 MIT 许可证位于 `res://addons/pixelfx_particles/LICENSE`。

`second_barrage.gd` 管理机体受击、齐射和推进交接，`second_playtest.gd` 接入阀体、挂点与重试，`second_barrage_art.gd` 和 `second_barrage_fire.gd` 共用攻击时间轴和命中结果。`second_barrage_valve_art.gd` 读取 `art/valve_damage/` 内的三击图集与 24 FPS 帧表，素材来自 `passage_review/hauler_second/valve_damage_sprites/Valve2_阀体三次受击_素材包.zip`。推进素材沿用 `passage_review/hauler_second/barrage_advance/Valve2_整排推进_动画素材.zip` 和已烘焙的长段变体。后舱回收与强化攻击参照 `passage_review/hauler_second/skill_motion_set/rear_intake_v2` v2 预演及 `salvage_attack_fx/breach_homing_v2/assets/clips.json`；游戏按实时炮口、轨迹和接触点播放。

可从项目根目录复测四阀追击、固定炮阵和散射补压。`--chase` 从正常入口开始。追加 `--chase-checkpoint` 从登台检查点重走全程，追加 `--chase-fixtures-only` 可通过 F9 单独复测普通受击、换形、混合破阀、激光穿阀及各阶段重置。 `--chase-edge-fixtures-only` 检查两侧贴边补攻、预警后的躲避、实体阻挡和推进碾压。

`sentry_wreck_parts.gd`、`sentry_wreck_intake.gd` 和 `sentry_intake_vfx.gd` 接自 `passage_review/hauler_second/sentry_intake_v2/assets/`，用工程内的原哨机贴图和击毁快照实时组装、绕行。入场回归覆盖 35 次入仓、清场、玩家躲入阀后或被吸入，以及两种检查点重试。

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_suction_check.gd
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_barrage_check.gd -- --chase
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_barrage_check.gd -- --chase --chase-checkpoint
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_barrage_check.gd -- --chase --chase-fixtures-only
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_barrage_check.gd -- --chase --chase-edge-fixtures-only
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_barrage_check.gd
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_scatter_station_check.gd
godot --headless --path . --fixed-fps 60 --script res://tests/manual/b_combat/spine_hauler/second_barrage_scatter_check.gd
```

在场景根节点关闭 `barrage_chase_enabled` 可试玩原地炮阵。旧步态和横扫反打回归可关闭 `stationary_barrage`。`preview_legacy_combat` 用于更早的重爪演练。登场图集沿用 `phase_one_pixel_palette` 的暗色像素配色。

#### 自动回归

测试覆盖吸入、四段推进、两次换形和最终铜芯，也可复查普通脉冲、散射跨炮位命中、重弹拦截、激光穿阀以及重试。正式接入检查覆盖菜单重试、标题继续和胜利后加载胸腔。

正式集成检查结束时仍有对象清理提示。后续需队友在正式入口无跳点试走并复核战斗节奏。

### 暗道出口初遇的调试

在场景树 `First/Encounter` 下调整路径和事件落点。`Trigger/Shape` 是初遇区，`EntryPath`、`ExitPath` 是头节路径。`GripBody` 是抓柱时头节的路径位置，`GripPoint` 对准红柱管箍，`EntryLip` 是入场翻沿附近的路径位置。`Landing`、`ExitLip` 和 `ExitPipe` 分别对应头节落地、尾刷摩擦和贴粗红管转向。移动这些标记时也将对应曲线段对齐。`EntryCamera` 和 `ExitCamera` 控制两段的镜头中心。

`first_encounter.gd` 从走过的曲线采样后续身节，按分件外廓切换护沿前后层，独立检查甲板实体状态。该脚本的 `ground_contact` 同步驱动落地音、钢屑、震波、字幕和镜头震动。震退结束后由 `first_charge.gd` 接管装甲冲刺。`rim_scraped` 在尾刷通过外沿时只发一次。`encounter_fx.gd` 管理砸痕和音效，重试会清除两者。

`art/armored_charge` 保留两张原始图集和时序挂点 JSON。`armored_charge_art.gd` 按实时车身和碰撞点播放尾焰、撞击火星及机首回弹。

`art/encounter/entry` 取自用户提供的「入场退场重制版 / 入场动作分件」，`art/encounter/exit` 取自「退场沿管校正版 / 动作分件」。视频只用于节奏对照。铜罐、废料斗和正常战斗沿用原灰盒分件，音频沿用借光现有机械音和战斗音效。

初遇回归覆盖连续撞墙、连续撞 Valve0、墙与阀混合扣甲和重试复原。正式集成检查验证实弹削减十格耐久、撤退解封及存档恢复。

```powershell
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/first_encounter_check.gd
godot --headless --path . --fixed-fps 60 --script res://tests/manual/gameplay/spine_hauler_first_integration_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_claw_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_suction_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_stride_check.gd
```
