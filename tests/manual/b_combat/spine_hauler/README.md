# 回流清运机灰盒交接

用 Godot 4.7.2 Compatibility 打开仓库项目。Boss 图集由 Git LFS 下载。GitHub Desktop 克隆时会处理 LFS，命令行克隆后可运行 `git lfs pull` 补齐图集，再等 Godot 完成导入。

| 场景 | 操作 |
| --- | --- |
| `spine_hauler_second_playtest.tscn` | **F6** 运行，按 **F9** 直达登台检查点，**R** 重试，**O** 查看朝向、帧号和爪尖固定点。正常入口可从哨机打到吸入和登台。 |
| `hauler_frame_reference.tscn` | **F6** 打开动作参考，选择动作与朝向，可播放、暂停和逐帧查看实机共用图集。 |
| `spine_hauler_playtest.tscn` | **F6** 运行暗道出口初遇，**F7** 重置到暗道出口，**L / F8** 切到二次遭遇。 |

## 修复复现

- **开局接敌与贴身转向**。在二次遭遇按 F9。小一不开火，分别沿 Boss 两侧走，停在机身扫掠附近再移开。预期让位转身能结束，两爪落稳且小一脱离机身后，血条出现并开始战斗。用 O 记录状态、动作、帧号、朝向和小一站位。
- **机首与前臂遮挡**。记录实机方向、左右换步和帧号，在动作参考场景停到同一帧。对照实机与源帧，区分源帧前臂轮廓、拆层接缝和阀体遮挡。
- **Valve2 撞毁和重试**。亮血条后，用 Valve2 隔开小一与 Boss，引导双爪冲刺撞阀。检查 Boss 撞点刹停、残骸、缺口通行及掩护。按 R 后检查阀体恢复。精确碰撞夹具见 `second_valve2_dash_check.gd`。

主要接手入口是 `claw_stride.gd`（移动、转身和支撑）、`claw_stride_art.gd` 与 `claw_reseat.gdshader`（帧与头爪拆层）、`second_skills.gd`（技能、受击和血条）、`second_playtest.gd`（阀体、调试入口和重试）。该目录属于独立战斗灰盒，正式旅程的接入及队友复测另行验收。

### 已知回归点

- `check.gd` 的整段路线在「用实际脉冲击败初遇 Boss 并开放通路」处失败。初遇的独立战斗检查 `first_encounter_check.gd` 通过。
- `second_skills_check.gd` 的长程引怪在 `lure_to_cover()` 后等待停稳超时。独立近战、死亡延迟、跨阀横扫和 Valve2 冲撞检查通过。

## 原有试玩流程

在 Godot 打开 `spine_hauler_playtest.tscn` 按 F6。**F7** 回到暗道出口，向黄色落脚标记前进即可触发初遇。站到阀体与机首之间，等预警线锁向阀体后横移。每次有效撞阀熄灭一格机首装甲，三次后自动破甲。破甲后用左臂消耗机身的 30 格耐久。**R** 重试。**L** 或 **F8** 可直接试玩胸腔门前战。

在 Godot 打开 `spine_hauler_second_playtest.tscn` 按 F6 可试玩哨机甲板的二次遭遇。用 WASD 移动、左键攻击，按 1 或 2 切换手臂。击败本区五台哨机后有 5 秒找掩护。倒计时结束时，躲在阀体背风侧可继续看 Boss 登台，留在空地会被卷入红管。吸入动画期间按 R，或在死亡菜单选择重试，都会回到吸收预警。Boss 登台后按 R 会重新从 F170 的落稳姿势开始撑身。

登台后按当时的朝向完成撑身，随后用新版八向图集换步、转身、追击和停爪。游戏内按 **O** 显示当前与目标朝向、动作帧和左右爪的固定落点。 `second_stride_check.gd` 从正常入口开始，验证绕后转身、绕阀、停爪再起步、技能收招接回步态和重试。

旧重爪和火球资源供原回归脚本使用。回归脚本设置 `preview_legacy_combat` 以单独演练这些攻击。

在场景树 `First/Encounter` 下调整路径和事件落点。`Trigger/Shape` 是初遇区，`EntryPath`、`ExitPath` 是头节路径。`GripBody` 是抓柱时头节的路径位置，`GripPoint` 对准红柱管箍，`EntryLip` 是入场翻沿附近的路径位置。`Landing`、`ExitLip` 和 `ExitPipe` 分别对应头节落地、尾刷摩擦和贴粗红管转向。移动这些标记时也将对应曲线段对齐。`EntryCamera` 和 `ExitCamera` 控制两段的镜头中心。

`first_encounter.gd` 从走过的曲线采样后续身节，按分件外廓切换护沿前后层，独立检查甲板实体状态。该脚本的 `ground_contact` 同步驱动落地音、钢屑、震波、字幕和镜头震动。震退结束后由 `first_charge.gd` 接管装甲冲刺。`rim_scraped` 在尾刷通过外沿时只发一次。`encounter_fx.gd` 管理砸痕和音效，重试会清除两者。

`art/armored_charge` 保留两张原始图集和时序挂点 JSON。`armored_charge_art.gd` 按实时车身和碰撞点播放尾焰、撞阀火星及机首回弹。

`art/encounter/entry` 取自用户提供的「入场退场重制版 / 入场动作分件」，`art/encounter/exit` 取自「退场沿管校正版 / 动作分件」。视频只用于节奏对照。铜罐、废料斗和正常战斗沿用原灰盒分件，音频沿用借光现有机械音和战斗音效。

```powershell
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/first_encounter_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_claw_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_suction_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_opening_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_turn_setup_check.gd
godot --headless --path . --script res://tests/manual/b_combat/spine_hauler/second_valve2_dash_check.gd
```
