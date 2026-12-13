# 借光 · 胸腔维护总机战斗动画

开发和动作验收统一打开 [胸腔战斗灰盒](../thorax_mainframe_playtest.tscn)，按 F6。按 F1 选取任意形态，按 E 开战，F2 查看预警和实际命中。旧 `art_preview.tscn` 是兼容书签，继承同一个场景。动作继续放在本目录，判定与时序由 `../four_phase/` 维护，试玩起点由 `../graybox/` 管理。共享时保留必要的 .import 和 .uid。正式关卡入口保持原样。

## 行为

- 出场后按当前战斗事件播放设备破碎、检修座升起和锁爪合拢。动作跟随实际命中和锁定的世界坐标。
- 重拍、诱掌和按半区追踪的三连捶使用 `atlas/palm_tracks.json` 的演示轨迹。用当前锁定位置修正轨迹终点，原战斗脚本继续控制伤害、判定与计时。
- 五指囚笼、脉冲、地带、双眼光束和额炮使用实时落点。[战斗镜头](art_room.gd) 以甲板为基准，`DECK_PADDING` 控制常规留白，`WIDE_ATTACKS` 与 `WIDE_SCALE` 控制哪些招式拉开以及拉开的幅度。双臂复机读取左右臂的实际状态。锁腕、锁掌和露芯时优先让目标与小一同框。
- 按 P 重试时清空局部效果。移动、瞄准、武器切换和重试沿用当前 F6 提示。

## 最后的维护指令

[粒子图集](atlas/last_directive/particles.png) 与 [元数据](atlas/last_directive/particles.json) 共 7 个一次性动作、112 帧。每格 128×128，16 列，锚点 (64, 64)，发射闪光默认朝右。使用无损导入、最近邻过滤。[特效脚本](last_directive_fx.gd) 读取关节、射线、门环与甲板危险区。焦点随主控舱升至门缝下沿，四枚箭头收拢，金色圆环指示剩余时间。实际命中后触发冲击环，芯盖回到甲板才展开。替换动画时保留开盖、受伤和回收事件的物理时序。

粒子使用 PixelFX JavaScript 工具绘制并烘焙，[MIT 许可](atlas/last_directive/PIXELFX-LICENSE.txt) 随附。灰盒里的 [断电播报](atlas/last_directive/shutdown_zh.wav) 来自本机 Microsoft Huihui Desktop 合成，经过断句、带通和短回声处理，供本地试玩。正式发布前需要替换或确认配音授权。

## 透明分件

每个 PNG 都有同名 JSON，`cell` 是单格宽高，`columns` 是每行格数，`pivot` 是相对单格左上角的像素锚点。单格序号从 0 起，横向优先。每个 `clips` 条目提供 `start`、`count`、`fps` 和 `loop`。用近邻过滤、无损导入，按片段实际长度读取，末页空格不参与播放。

| 文件 | 帧数 | 内容 |
|---|---:|---|
| hands | 202 | 左右手起落、横扫、夹击、扣腕和撑门 |
| seats | 116 | 升座、待机、金环诱导、锁齿 |
| crush | 48 | 左右旧设备分开破碎 |
| overload | 205 | 机械头、散热片、眼灯、额炮、泄压停机 |
| shutter | 41 | 铜芯护板开合 |
| energy | 82 | 掌炮、回流、地带、瞄准与诱导 |
| impacts | 111 | 落掌、擦地、受击、夹击和排汽 |
| rupture | 48 | 爆裂、碎屑和落烟 |

本目录共 853 帧分件。动作层复用《借光》胸腔场景与总机原模型。粒子特效使用 PixelFX，MIT 许可见 [PIXELFX-LICENSE.txt](atlas/PIXELFX-LICENSE.txt)。
