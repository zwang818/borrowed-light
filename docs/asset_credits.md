# 素材来源与许可

记忆档案模块沿用正式机械面板、原画与音效。`scenes/ui/title_screen/archive_art/` 中 8 张缩略图来自本项目第三、四关的场景实录，第一、二关由 `archive_art.gd` 选择工程已有剧情图。`archive_glyphs.ttf` 为 Noto Sans SC 400 的十二字补充子集，许可见 `assets/fonts/OFL-NotoSansSC.txt`。第四关档案预览取自加载页右侧插画。档案字体源 SHA-256 为 `a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da`，输出为 `194058a1273b6cc1cb3961f78ecfca0263416d0fdb69fb32415d2ecacc9af4c0`。维护总机的机械部件标志由 HUD 代码以像素绘制。

2026-11-09 通关收尾：用户取消第二关进场动画，已移除对应演出代码；第一关通关后的加载页沿用 Godot 控件，标题已通关状态继续使用有来源记录的 Noto Sans SC 400／SIL OFL，无新增外部素材。

2026-11-09 标题存档：沿用现有控件与美术，没有新增外部图片或声音；Noto Sans SC 400 游戏主题子集补齐标题档案与保存反馈文案，继续按 SIL OFL 分发，来源 URL、字形数量与哈希见 `assets/fonts/gameplay_ui_source.json`。

| 素材路径 | 来源 / 作者 | 许可与说明 |
| --- | --- | --- |
| `assets/backgrounds/title/*.svg` | 本项目，Codex 辅助编写的原创几何剪影 SVG | 标题界面占位美术，非最终像素素材；未使用第三方图片或 ImageGen |
| `assets/sprites/title/title_robot.svg` | 本项目，Codex 辅助编写的原创几何 SVG | 小机器人占位图，第二版增加金属侧面与明暗 |
| `assets/sprites/ui/pulse_arm_blueprint.svg` | 本项目，Codex 辅助编写的原创 SVG | 依据 `tests/manual/b_combat/art/xiaoyi/xiaoyi_laser_8dir.png` 中左臂一体式激光模块绘制为爆炸分解图，并标注聚焦发射口、磁轨聚焦筒、脉冲蓄能芯、装甲罩及左臂接口；参考用户提供的机械图纸排版，不复制其实物手枪结构。制造台提示使用，运行时半透明淡出 |
| `assets/sprites/ui/maintenance_duct_sign.svg` | 本项目，Codex 辅助编写的原创 SVG | 参考地下公用管廊的钢管、弯头与法兰结构绘制的高分辨率金属管道交互标识；无虚线与模糊滤镜，仅在管道弹窗上方短暂出现并淡出 |
| `assets/fonts/borrowed_light_title.ttf` | IPAex Gothic 003.01 的项目裁剪版 | IPA Font License v1.0；许可与替换说明在字体目录，旧最小标题资源保留 |
| `assets/fonts/noto_sans_sc_menu_regular.ttf` | Google Fonts / Noto Sans SC，400 字重，Google Fonts 文本子集接口 | SIL Open Font License 1.1；仅覆盖当前菜单所需字符与基本 ASCII |
| `assets/fonts/noto_sans_sc_menu_semibold.ttf` | Google Fonts / Noto Sans SC，600 字重，同上 | 同上 |
| `assets/fonts/noto_sans_sc_gameplay_ui.ttf` | Google Fonts / Noto Sans SC，400 字重，官方文本子集接口，2026-10-26 | SIL Open Font License 1.1，许可副本 `assets/fonts/OFL-NotoSansSC.txt`；325 个请求字符，来源 URL 与 SHA-256 见 `assets/fonts/gameplay_ui_source.json`；本轮 HUD、暂停／成就界面消费 |
| `scenes/gameplay/game_menus.gd`、`achievement_toasts.gd` 中的界面面板和菱形符号布局 | 本项目，Codex 辅助编写的代码绘制与 Unicode 文本 | 未加入第三方图片、Steam 图标或 SDK；符号字形由上述有许可记录的字体提供 |
| `tests/manual/a_map/assets/graybox_labels.ttf` | Google Fonts / Noto Sans SC，400 字重，按腹腔预览文案下载的文本子集 | SIL Open Font License 1.1；来源与下载记录见 [SOURCE.md](../tests/manual/a_map/assets/SOURCE.md)，[许可副本](../tests/manual/a_map/assets/OFL-NotoSansSC.txt)；仅供 A 地图测试，不作为 D 的正式 UI 字体 |
| `scenes/levels/abdomen/`、`scenes/levels/graybox/` 中的地板、墙体与机械物件几何占位 | 本项目，Codex 辅助编写的原创几何与布局 | 腹腔灰盒占位，未使用第三方地图贴图；不是最终环境美术 |
| `assets/sprites/environment/abdomen/terrain_atlas.png`、`props_atlas.png`、`service_cavity.png` | 2026-10-27，Codex 内置 ImageGen 生成，依据用户认可的像素腹腔概念图设计 | 当前腹腔环境美术初版；未使用第三方素材包，不标称第三方 CC0 或独占版权。来源、图集编号及生成提示摘要见 [素材说明](../assets/sprites/environment/abdomen/README.md)。角色、敌人、枪械和 UI 不在此次生成范围内 |
| `assets/sprites/environment/abdomen/welding_station_parts.png` | 2026-10-27，Codex 内置 ImageGen，以本项目生成的 `props_atlas.png` 为参考拆分重绘 | 出生区机械臂的固定台面、上臂、前臂与轴盖；来源与提示摘要见上述素材说明，未引入第三方素材包。火花由环境动画脚本绘制 |
| `assets/sprites/environment/abdomen/compressor_parts.png` | 2026-10-27，Codex 内置 ImageGen，以本项目 `props_atlas.png` 压缩机为参考重绘动态分件 | 固定机身、六叶转子、两侧活塞及固定防护罩；出口前大风扇复用转子／罩，轴心修复仅改绘制坐标。透明源图保留，来源和提示见素材目录说明，未引入第三方素材包 |
| `assets/sprites/environment/abdomen/fleeing_spider.png`、`service_cavity_clean.png` | 2026-10-27，Codex 内置 ImageGen；蜘蛛原创生成，去网补底以本项目原管线图为参考编辑 | 四帧环境蜘蛛及 9 处去网补底，不新增战斗敌人；原图保留，仅补底局部被采样。提示摘要见素材目录 README，未引入第三方素材包 |

Noto Sans SC 来源：https://fonts.google.com/noto/specimen/Noto+Sans+SC

菜单字体下载接口：https://fonts.googleapis.com/css2?family=Noto+Sans+SC:wght@400;600 （请求中通过 `text` 选择当前文案字符，字体文件由 `fonts.gstatic.com` 提供。）

Noto Sans SC 的许可副本：`assets/fonts/OFL-NotoSansSC.txt`。

第二版标题字体 `assets/fonts/noto_serif_sc_title.ttf`：Google Fonts / Noto Serif SC，600 字重，“借光”文本子集；SIL Open Font License 1.1，许可副本 `assets/fonts/OFL-NotoSerifSC.txt`。来源：https://fonts.google.com/noto/specimen/Noto+Serif+SC 。菜单 Noto Sans SC 子集已扩展至第二版全部文案。

腹腔灰盒按已认可的概念图安排空间；概念图与用户提供的风格参考图未作为图片资源纳入工程。本表的原创几何说明仅指布局实现，不代表参考图的版权归本项目。2026-10-27 起实际地图使用上表单独记录的 AI 生成环境素材；概念图中的人物、标注与黄色路线未贴入地图。后续若将参考图纳入交付材料，需另记来源与许可。

2026-11-02 C 第一关交互：更新游戏界面 Noto Sans SC 字体子集，覆盖八个 C 运行脚本的当前字符；准确字形请求数、原始 URL 及哈希以 `assets/fonts/gameplay_ui_source.json` 为准，继续使用 SIL OFL。新交互标记、功能面板及门禁使用 Godot 几何与控件，无新增外部图片或声音。

机械心参考：用户于 2026-11-02 提供三张手机截图，仅用于满／半／空三状态示意；截图未进入工程。`health_hearts.gd` 中心形像素网格、仪表板与铆钉以及 `facility_visual.gd` 门禁／终端，均为本项目 Godot 代码绘制，无新增图片依赖或第三方图片许可。

| 素材路径 | 来源 / 作者 | 许可与说明 |
| --- | --- | --- |
| `assets/sprites/interactables/bulkhead.png`、`access_terminal.png` | 2026-11-02 本项目内置 image_gen 按用户要求生成 | 生成素材，非下载的 CC0 资产；原始 PNG 和透明通道保留。风格参考为用户提供的本项目截图，未直接复制其截图像素。完整提示词、用途及哈希见同目录 `generation_source.json`；项目消费说明见同目录 README。 |

同日后续：门禁／终端由前述原生几何表现改为上述生成贴图；管道盖复用 A 的环境地形图集井盖格，来源继续沿用该图集的既有说明。

2026-11-02 C-ACH-02：趣味成就标题、短句和进度 UI 为本项目文案与原有控件，未使用蜘蛛侠图像、品牌图标、Steam SDK 或第三方图像／音频。字体子集已补齐本轮运行文案，继续使用同目录 OFL 与来源 JSON。

2026-11-02 C-STORY-01：小一／神明通讯为按用户剧情示例编写的可替换短稿；不提取《绝区零》字体、图标或截图素材。取消目标栏后没有新增目标字体或图标资源，现有中文子集已补齐实际运行台词。

2026-11-03 C-TERMINAL-01：数字键盘沿用 Godot 控件与本项目面板样式，未引入外部图片／声音。Noto Sans SC 400 字体子集补齐密码及分段线索文案，继续使用 SIL OFL；准确来源、请求字符数与哈希见 `assets/fonts/gameplay_ui_source.json`。

2026-11-03 A-SPINE-02（历史试做）：`scenes/levels/spine/` 的破壳外皮、红色管束、卷边、阀体、背景支架，以及第二关独立预览站立替身，均由本项目原生Polygon2D／Line2D／代码绘制，Codex辅助实现。用户认可的生成概念图仅作布局参考，未作为贴图或运行依赖纳入工程；未下载第三方素材、增加图片或声音，不据此确定最终美术规格。

2026-11-04 斜向 2D 灰盒修订 4：外皮、管束、支架、风扇及活塞占位均为本项目原生2D几何绘制，无新PNG、3D模型、声音或第三方素材。此前3D尝试及其生成材质已被用户否决并移出工程，未纳入当前资产。

2026-11-10 脊柱环境美术以用户确认的暗红机械循环舱概念图为构图与材质参考。舱壁、红色主管、回流、法兰、管壁观察窗、装甲和设施由原生 2D 节点、路径与着色器绘制。八组泵复用腹腔 `compressor_parts.png` 的固定机身及两根独立滑杆，沿用该图的生成来源记录。概念图用于制作对照。


2026-11-17 C-LOAD-CARDS：三张用户已排版的原PNG（腹腔工坊／输能脊柱／地下管道）与用户本地工程 `xiaoyi_run.png` 原样加入 `assets/loading/`。三张成图尺寸1672×941，源路径／SHA-256见 `assets/loading/loading_cards_source.json`；跑动图集768×96、8×96×96，不重绘、不转码，不新增第三方下载图片、声音或字体。原作者和独立分发许可未随本地素材单独提供，团队发布前需补齐，本文不虚构许可。原角色与环境资产来源沿用既有记录。运行时帧处理只复用原清理结果，不提交预计算帧或生成构建产物。

- 第二关流程试玩：复用现有A地图/B角色和音效；信号音、锁销、校准触点、压力表由代码绘制/生成。新增官方Noto Sans SC 400子集`assets/fonts/noto_sans_sc_spine_flow.ttf`，SIL OFL 1.1，来源与哈希见同目录`spine_flow_source.json`，保留既有OFL许可。未添加来源不明的第三方模型。

2026-11-17 标题设置页新增 `assets/fonts/noto_sans_sc_settings.ttf`，官方Noto Sans SC 400文本子集，SIL OFL 1.1；来源URL、请求字符与SHA-256见`assets/fonts/settings_source.json`，许可副本`OFL-NotoSansSC.txt`随仓库保留。按钮动画与设置控件由代码实现，无新增第三方图片或音频。

## 并联清扫者

运行资源和测试房共用 `assets/sprites/enemies/parallel_cleaner/`。Boss 身体动作来自团队的项目素材包，PixelFX 图集、帧数据和原许可随素材保存。[来源与许可索引](../tests/manual/b_combat/parallel_cleaner/README.md#素材来源)

吐丝收线、短夹、宽扫、重砸、抓投和半血清场使用 `assets/audio/parallel_cleaner/` 中本项目原创合成的 22 段声音，无第三方录音或采样。[战斗音效说明](../assets/audio/README.md#并联清扫者战斗音效)

「并联断开」使用原并联清扫者机身图和现有 Noto Sans SC 字体。最后一击、支腿落点、机身砸地、拔电拉扯与松脱和胜利收束音为项目原创合成。待拔电伺服声和插头卡扣声使用项目内已有的机械音试听素材，适用范围见[音效声明](../assets/audio/mechanicals/README.md)。[合成音说明](../assets/audio/README.md#并联断开)

## 定向脉冲、分裂散射与脊柱入口防线

| 素材路径 | 来源与许可 |
| --- | --- |
| `addons/pixelfx_particles/` | [pixelfx-godot](https://github.com/winkidney/pixelfx-godot) 的运行依赖，原始修订和 MIT 许可随 [UPSTREAM.txt](../addons/pixelfx_particles/UPSTREAM.txt) 与 [LICENSE](../addons/pixelfx_particles/LICENSE) 保存。 |
| `bracket_pulse_fx/`、`scenes/weapons/scatter_split/art/` | 项目使用 PixelFX 图集与改编特效。分别保留目录内 `LICENSE` 与 `NOTICE.md`，含 Patch、Hugo Duprez 与其上游署名。目录内不含 PixelFX 展示字体。 |
| `assets/vfx/spine_entrance_bright/` | 项目提供的《输能脊柱》素材包与原 Blender 炮架。八个方向按地图炮位重新输出，电塔用原 36 帧。源图和 VFX 记录见 [素材声明](../assets/vfx/spine_entrance_bright/NOTICE.md)。PixelFX 部分沿用随素材包提供的 MIT 许可，项目装置源帧单独记载。 |
| `assets/vfx/spine_entrance_inset/` | 项目电塔源帧和 PixelFX 特效。原许可及两者适用范围见 [素材声明](../assets/vfx/spine_entrance_inset/NOTICE.md)。 |
| `tests/manual/b_combat/audio/sentry_fire.wav` | 入口炮台复用已有合成音；来源见 [战斗音效说明](../tests/manual/b_combat/audio/README.md)。 |

## 回流清运机灰盒

团队提供的机身、登台、爬行、小碎步、转身和技能序列以图集和逐帧挂点存放在 `tests/manual/b_combat/spine_hauler/art/`。运行场景与动作参考场景共用源文件。[二次遭遇来源](../tests/manual/b_combat/spine_hauler/art/second_encounter/NOTICE.md)、[技能来源](../tests/manual/b_combat/spine_hauler/art/second_encounter/skills/NOTICE.md)、[初遇来源](../tests/manual/b_combat/spine_hauler/art/first_fight/NOTICE.md)和目录内的许可随资源交付。课程项目以外单独分发动作用图时，需核对对应素材声明。

正式脊柱与 Valve2 灰盒共用 `art/long_claw_turret/` 的项目长爪模型出帧和推进动画、`art/valve_damage/` 的三次受击图集，以及 `art/stationary_barrage_fx/` 的炮口、弹道和撞击粒子。入场残骸用原哨机贴图实时组装。炮阵所用 PixelFX 运行依赖随项目保留上游修订和 MIT 许可。 [炮阵与阀体素材来源](../tests/manual/b_combat/spine_hauler/README.md#哨机甲板四阀追击) · [PixelFX 许可](../addons/pixelfx_particles/LICENSE)

新增的 PixelFX 依赖包括火球、落地尘环、气流箭头和速度尾迹，沿用仓库所附 [上游版本](../addons/pixelfx_particles/UPSTREAM.txt)与 [MIT 许可](../addons/pixelfx_particles/LICENSE)。

## 左胸孪生机与暗夜清扫者

孪生机的 `scenes/npcs/thorax_twin/art/twin_single_arm_atlas.png` 和 `twin_escort_cover.png` 使用内置 ImageGen 参考本项目角色和胸腔美术生成。孪生机的场景动作使用单臂图集，对话头像使用独立的 `twin_dialogue_portrait.png`。小一头像取自项目已有角色图。双头像对话继续使用仓库所附的霞鹜文楷。隔离舱、配电闸、桥片柜和检修台复用胸腔环境部件。 [字体与许可记录](../assets/fonts/README_项目字体.md)

`scenes/enemies/night_cleaner/art/` 中的清扫者基础图集、追击者短冲和截路者横扫图集以项目角色为参考，经内置 ImageGen 制作。地弧图集与麻痹粒子使用 PixelFX，地弧帧表和 [MIT 许可](../scenes/enemies/night_cleaner/art/PIXELFX-LICENSE.txt) 随素材保留。运行粒子沿用仓库的 [PixelFX 依赖与许可](../addons/pixelfx_particles/LICENSE)。

`assets/audio/mechanicals/night_cleaner_strike.wav` 复用本项目合成的 `cleaner_attack.wav`。其余机械提示与动作音沿用仓库已有试听音，原有授权范围适用。 [合成音记录](../tests/manual/b_combat/audio/README.md) · [机械音试听说明](../assets/audio/mechanicals/README.md)

## 胸腔维护总机战斗灰盒

- [本场音效与配器](../tests/manual/b_combat/thorax_mainframe/score/README.md)含 26 个动作与命中音效、5 个小一音效、7 个伴奏分层，均由程序合成。战斗节奏复用仓库的 `assets/audio/thorax_cathedral.wav` 与 `assets/audio/thorax_mainframe.wav`，不附独立试听曲。沿用项目既有授权范围，公开发行前由团队核实配乐许可。
- [扫描、双机电场、抢修和透镜特效](../tests/manual/b_combat/thorax_mainframe/combat_art/README.md)由 PixelFX 生成，图集目录内保留相应 MIT 许可。

- [总机分件与动作](../tests/manual/b_combat/thorax_mainframe/four_phase/rig_art/README.md)沿用《借光》的胸腔门、检修设备和小一。机械头与拳套的早期设计、[主控舱内芯](../scenes/enemies/thorax_mainframe/art/NOTICE.md)和热工喷嘴由内置 ImageGen 参考项目美术生成。项目脚本导出关节、掌炮、手臂动作和命中帧表。
- [战斗特效](../tests/manual/b_combat/thorax_mainframe/combat_art/README.md)、泄压、灼烧和火流使用 [PixelFX](https://github.com/winkidney/pixelfx-godot) 工具生成并烘焙为图集。保留 Patch 和 Hugo Duprez 的 MIT 许可，见[总机](../tests/manual/b_combat/thorax_mainframe/four_phase/effects/PIXELFX-LICENSE.txt)、[主控舱](../scenes/enemies/thorax_mainframe/art/PIXELFX-LICENSE.txt)和[热工模组](../scenes/weapons/thermal_module/art/PIXELFX-LICENSE.txt)目录。
- `protocol_zh.wav` 和 `shutdown_zh.wav` 由 Windows Microsoft Huihui Desktop 合成，经过断句、调速或滤波和短回声处理，仅供灰盒试听。[现有机械音](../assets/audio/mechanicals/README.md)沿用原使用范围。公开发行前须核对授权或替换试听音。
