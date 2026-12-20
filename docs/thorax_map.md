# A · 第三关胸腔地图美术与照明

## 正式旅程

完成散弹手臂装配后，在第二关接通胸腔终端，走过开启的出口门。过场用三个镜头呈现小一离开红铜管廊、穿过接收通道、望见核心门。画面在 Godot 内播放，带镜头推移、灯光、字幕和音效，播完进入共用加载页。

小一从地图南侧的接收套筒落点进入，带着双臂、所选手臂、剩余散弹和耐久。首次靠近电闸按 E 开始校准，菱形对槽时按空格或左键扣合。校准成功后点亮对应区域，同一路电闸冷却结束后可直接拉动。标题的「继续旅程」恢复角色、区域照明和左胸救助进度。正式主线可经右胸和维护总机进入核心。

过场分镜图 `assets/video/spine_to_thorax.png` 以项目上一段过场为风格参考，用 ImageGen 生成。正式场景为 `scenes/gameplay/thorax_level.tscn`，跨关回归入口为 `tests/manual/gameplay/thorax_journey_check.gd`。

## 左胸救助与护送

小一在生命之门前与神明交谈，得知需要左右桥片。她前往左胸，首次交互将盖板向左滑开，再次调查井口才听见孪生机求救。孪生机摔坏了一条手臂，无法爬出检修井。小一在左上方的圆形换向站接通管路，电流沿右侧线缆送到检修升降平台，井口指示灯亮起。小一回到井口按 E 启动平台，图文演出中平台升起，小一伸手接她上来。两人交谈后在双罐装置完成三次同步，得知启动隔离舱要耗尽一台小型机器人的核心能量。孪生机主动选择入舱。

门前对话结束后，通风盖板（`WestLipVent`）和左胸电闸同时开放交互。听完求助后在 `TwinPipeStation` 旋转管段，接通左上入口与右下出口。回到盖板边与孪生机对话，她会走到双罐装置（`LeftOuterIsland`）。青蓝和琥珀触点同时到达顶部时按 E、空格或鼠标左键接通，共完成三轮。

井口位于换向站电缆末端，南侧原备用摇杆保留原位，与左近电闸共用照明和冷却。救援供电不改变电闸状态。追击者由左近管口出来，拖棍从后方逼近小一。孪生机接近设备岛转角时，截路者从前方管口出场，在转角横扫并留下短暂地弧。两只清扫者错开锁向和有效攻击。追击者锁向后，小一可侧移避开短冲横扫。有效命中扣 1 格耐久，存活时麻痹 0.30 秒。同一招的横扫和余弧共用一次命中结算。

孪生机沿 `RouteWaypoints/TwinEscort` 的通道中心走。前路被敌人、锁定攻击或地弧占住时，她会就近停靠护住胸灯。小一可引空截路者的横扫，或走设备岛西侧通道绕到左远闸。路重新打开后，回到跟随距离内接她继续前进。

左近闸 `p3_left_near_switch` 控制追击者，左远闸 `p3_left_far_switch` 控制截路者。两路各亮 18 秒，最后 3 秒闪烁，熄灭后冷却 8 秒。点亮会立即清除本区预警、地弧和有效攻击。右近与右远闸各自驱离对应巡逻者，时间与左侧相同。

在隔离舱外与孪生机告别，等她完全入舱后在舱外拉封舱闸。舱门关闭且胸灯熄灭后，走到左桥片柜前按 E，完成对话后获得左桥片。走到门左检修台 `CoreMaintenanceConsole` 按 E，确认后将左桥片插入上杆。插片点亮通往右胸的控制线路。

救助点、照明电闸、舱体、封舱操作位和桥片柜由正式地图的 `Markers` 定位。前方管口、转角停靠点及地弧端点由 `scenes/levels/thorax/thorax_escort_layout.tscn` 定位。正式死亡菜单从最近安全检查点恢复护送，清空双方攻击和左胸两个限时灯。要独立复测，可打开 `tests/manual/b_combat/thorax_twin/thorax_twin_escort_preview.tscn` 按 F6，按 P 从救助重来。正式回归入口为 `tests/manual/gameplay/thorax_left_rescue_integration_check.gd`。

### 成员 D 待办 · 左胸图文细化

- 第一段「井底求救」在第二次按 E 调查井口时开始。先画井口透下的光，再切到坐在断电平台上、胸灯仍亮的孪生机。台词需点明左上方圆形换向站。第一次移盖后地图上只留黑洞。
- 第二段「升起检修平台」在通电后返回井口按 E 时开始。建议分镜为平台灯亮起、平台沿导轨上升、小一伸手、孪生机握住她的手。最后一页结束后，由关卡脚本让孪生机出现在小一身边。
- 临时插画在 `scenes/npcs/thorax_twin/rescue_illustration.gd`。对白在同目录 `thorax_left_rescue.gd` 的 `HELP_LINES` 和 `CLIMB_LINES`。请细化插图与台词，保留两次触发顺序及最后一页的会合逻辑。

## 右胸取件与终战

第二关击败回流清运机后，在遗骸处按 E 取得启动芯片。漏捡时出口自动补收。热工模块留在右胸的热能交换器中。

1. 在门左检修台提交左桥片，上杆亮起并自动接通右胸。
2. 从中央甲板下沿向东走，依次拉右近、右远电闸。沿右远闸向东到吊臂台，首次按 E 显示提示，期间可以移动。再次按 E 提交启动芯片。插入芯片后右侧发电罐才可交互。按 E 检查发电罐，得知需要热工模块。
3. 在发电罐下方的长条形热能交换器（RightNorthRack）前按 E 检查。前往左侧双罐（RightInnerIsland），用 5 格和 3 格的储罐让左罐留下 4 格冷却液。可以注满、排空或互相转移，转移到一边空或另一边满为止。
4. 启动循环后蓝色管线亮起，交换器开盖。回到交换器按 E 取出热工模块，自动入包并装备。到右侧发电罐注入一格弹压，空弹时用应急滴注。再按 E 点火，保持在罐前直到运行灯亮。
5. 回吊臂控制台按 E 进入作业视角。手动吊运配重和钢板，恢复重载动力，将封锁板放稳在后排卸货位。离开控制台后向西北走到桥片柜前，按 E 取出右桥片，带回门左检修台确认插入下杆。取消提交时桥片留在背包里。
6. 到门左检修台确认开战。击败总机后沿暖光走到北侧出口，可进入第四关安全落点。战后读档若回到胸腔，走到门后按 E 进入核心。

## 右胸吊臂试玩

打开 [gantry_playtest.tscn](../tests/manual/b_combat/thorax_gantry/gantry_playtest.tscn) 按 F6。发电罐已点火，小一站在控制台旁。按 E 开始。首次自检后资料槽弹出维护手册。悬停或用方向键查看剖面，选中后按空格放大或恢复整页。按 E、H、Esc 或点击收起。手柄用十字键选图、A 放大、B 返回。

| 操作 | 键盘 | 手柄 |
| --- | --- | --- |
| 横移 | A/D | 左摇杆或十字键左右 |
| 自动抓取并提升、自动放下并回升 | 空格 | A |
| 逆时针、顺时针各转 90° | Q/E | LB/RB |
| 后排、前排 | W、S（Tab 可切换） | 左摇杆或十字键上下（Y 可切换） |
| 复位吊装布局 | 按住 R 0.8 秒 | 按住 X 0.8 秒 |
| 离开控制台 | Esc | B |
| 随时查看维修图纸 | H | Back |

吊耳进入同轨 22 像素范围且上方没有遮挡时出现琥珀定位框。空格起吊，超载会卸力回升。移动到想停放的地台上方，投影显示悬吊物的实际占地，空格仅尝试当前位置的落位。前后排沿同一 X 坐标换轨，负载仍受机械限位、边界和旋转净空限制。开启图纸会冻结吊装动作、摆动与音效，收起时接续。工作灯只照亮作业区。清扫者、地弧和限时照明在操作时冻结，离开后按原进度继续。

F6 专用调试键为 F1 选阶段、F2 显示挂点和占地、F3 切换预览、F4 重播变形、P 重开试玩。F5 正式旅程从原有剧情进入。下方地图预览的数字键只用于独立美术检查。

## 独立预览

在 Godot 编辑器打开 `tests/manual/a_map/thorax_preview.tscn`，按 F6。预览使用第一关正式流程的小一模型、八方向步态和移动碰撞。探索镜头以小一脚底为跟随目标，使用 1.25 倍缩放和地图边界限位。接近核心门时镜头逐渐上移，给门环和门扇留出画面空间，离开后回到常规跟随位置。按 Tab 可同屏查看南侧落点与中央核心门。可在 `scenes/levels/thorax/thorax_graybox.tscn` 编辑地图。

| 操作 | 效果 |
| --- | --- |
| WASD／方向键 | 移动 |
| L | 在当前机位切换明亮检查和玩家暗场 |
| E | 靠近照明电闸拉闸。每只电闸合上对应区域的灯路 |
| Tab | 切换全图和跟随镜头 |
| 1／2 | 分别切换左／右桥片的空槽和归位外观 |
| 3 | 循环切换左胸隔离舱状态（待机 → 入舱就绪 → 封舱锁定） |
| 4 | 循环切换左桥片柜状态（上锁闭门 → 解锁发光 → 取走空槽） |
| 5 | 切换右胸检修吊臂移开／复位重型挡板动画 |
| 6 | 循环切换右桥片柜状态（上锁闭门 → 解锁发光 → 取走空槽） |
| G | 查看碰撞、点位、候选范围和试走线 |
| R | 回到入口，恢复跟随镜头和区域断电 |

**明亮检查**展示未经环境压暗的甲板与设备细节。**玩家暗场**预览默认开启小一的随身灯，暖白光从脚下向外渐暗，墙和设备会遮挡灯光。初始由核心门的暖白门环与蜜金反光指路。门环轻微闪烁，地板的反光随亮度起伏并分片闪动。门前实时灯也随门环变化，照到经过的小一。四组电闸各自锁定，拉闸后对应区域的灯窗和暖光在约四分之一秒内同时亮起，设备背面保留阴影。切换检查模式保留已拉闸状态，R 恢复入场状态。

随身灯半径为三块装甲地板的宽度（每块 76 世界单位，共 228 世界单位）。在预览场景中选中 `Player/PersonalLight`，用检查器的 `Texture Scale` 调灯光半径。当前 256 像素光源贴图的半径等于 `128 × Texture Scale` 世界单位。

## 分区照明

| 照明区域 | 灯数 | 灯具点位 |
| --- | ---: | --- |
| A 左上 | 10 | `Markers/LeftFarLight/A01…A10` |
| B 左下 | 10 | `Markers/LeftNearLight/B01…B10` |
| C 右上 | 10 | `Markers/RightFarLight/C01…C10` |
| D 右下 | 9 | `Markers/RightNearLight/D01…D09` |

栏边灯贴护栏内沿，设备罩灯贴设备检修面，双窗灯嵌入钢板。灯具的 `spill_offset` 可将光池朝通路侧调整，`light_radius` 控制渐变半径，`energy_scale` 可压低多盏灯相叠处的亮度。灯具外壳集中在 `assets/sprites/environment/thorax/parts/`。

## 地图与素材

核心门检修台位于左槽外侧，面板使用斜嵌玻璃、双条状态灯和分段黄铜拨轮。两个门脚插槽用一／两道刻纹区分。门脚装置保留外观和指示灯，不再接受插片。两枚桥片共用检修台交互点，上杆对应左桥片，下杆对应右桥片。提交后对应横杆亮起，流程可通过 `Art/CoreService.set_bridge_state(left_seated, right_seated)` 设置视觉状态。交互站位为 `Markers/CoreMaintenanceConsole`，可从中央通路靠近。F6 的 1／2 键用于单独验看两侧外观。

左胸隔离舱主体位于 `LeftDrumBank` 东南侧凹口，正朝南敞开，分地面捕获层（`z=0`）、U 形舱壁底座（`z=1`，碰撞与遮光在 `Facilities/LeftIsolationChamberBase`）和前景顶框格栅梁（`z=11`）三层；`Markers/LeftFarSwitch` 侧移至 `LeftInnerIsland` 西北外侧以留出直线入舱跑道。南侧门洞配左右双扇对开重型装甲门（碰撞与遮光联动 `LeftIsolationDoorBlocker`），东门柱外侧紧贴立式重型封舱拉闸桩（`Facilities/LeftSealingConsoleBase` 与交互站位 `Markers/LeftSealingConsole`），经地面控制线直连舱壁。流程可通过 `Art/LeftIsolationChamber.set_chamber_state(target_inside, sealed, immediate = false)` 切换待机、入舱就绪（地框、门槛与拉闸桩顶灯亮琥珀光）和封舱锁定（约 `0.3` 秒同步完成双扇门合拢咬合、拉杆扳下、门缝与线缆亮灯及启用门体碰撞／遮光）三态；入舱捕获多边形为 `Reservations/LeftIsolationCaptureZone`，中心锚点为 `Markers/LeftIsolationChamber`。F6 的 3 键用于预览整套三态与合拢动画。

左桥片柜（`Art/LeftBridgeCabinet` + `Markers/LeftBridgeCabinet` + `Facilities/LeftBridgeCabinetBase`）落在 `LeftDrumBank` 南缘 `Rect2(456, 732, 92, 78)`，支持上锁闭门（半透明玻璃挡板遮闭、内槽微亮）、解锁发光（挡板升入顶沿、蜜琥珀顶灯与桥片核心发亮）、取走空槽（六条黄铜导轨空槽）三态，对外接口为 `Art/LeftBridgeCabinet.set_cabinet_state(unlocked, taken)` 与 `set_interlock_powered(powered)`，F6 按 `4` 循环预览；原左胸核心电缆收口到隔离舱东墙外接点，由隔离舱西墙引出一条新的联锁电缆（经 `LeftFarSwitch` 西北侧绕行）连至左桥片柜右下线耳，封舱锁定完成时自动点亮联锁电缆。

右胸检修吊臂（`Art/RightGantry`）拆分为固定塔座（`TowerLayer`）、前景水平悬臂与滑轨（`BoomLayer` `z=11`）、可动滑车双爪（`TrolleyLayer` `z=10`）、重型装甲挡板（`BaffleLayer`）及地面落位垫（`PadLayer`），并在底座南侧凹位配设吊臂操作台（`ConsoleLayer`＋`Facilities/RightGantryConsoleBase`＋站位 `Markers/RightGantryConsole`）与沿右主电缆北侧接入塔座的地面控制线（`ConsoleCableLayer`）；流程可通过 `Art/RightGantry.set_gantry_state(baffle_moved, immediate = false)` 与 `is_baffle_moved()` / `is_animating()` 同步驱动操作台横推拨杆、控制线与状态灯并触发抓取→微升→沿横梁东移→落位→松爪动画；挡板原位与东侧落位区（`Reservations/RightBaffleDropZone` / `Markers/RightBaffleDropZone`，位于 `RightGantryBase` 与底灯 `C02` 以西）分别对应动态阻塞与遮光体 `RightBaffleOriginBlocker` 和 `RightBaffleDropBlocker`，F6 按 `5` 可实时预览整套往返移板效果。

右桥片柜（`Art/RightBridgeCabinet` + `Markers/RightBridgeCabinet` + `Facilities/RightBridgeCabinetBase`）置于吊臂西侧格栅凹位正中 `Rect2(2070, 442, 92, 78)`（`CabinetLayer` `z=1`，位于挡板 `BaffleLayer` `z=2` 下方），水平镜像使线耳朝左接驳西来线路，底座采用与核心门右槽一致的**两道黄铜刻纹**；对外接口为 `Art/RightBridgeCabinet.set_cabinet_state(unlocked, taken)`、`set_interlock_powered(powered)`、`is_unlocked()` 与 `is_taken()`，F6 按 `6` 循环预览三态；[thorax_structure.gd](../scenes/levels/thorax/thorax_structure.gd) 已将原右胸核心主电缆从 `RightBridgeSocket` 收口接入该柜左下黄铜线耳（取消原中南侧冗余断尾）。

本版按概念图摆放南侧接收套筒、左侧配电筒组与设备岛、右侧检修吊架与设备列，以及北侧的封闭核心门和休眠总机。碰撞与遮光多边形按美术底座调整。吊架悬臂单独分层，角色从下方经过时会被臂端遮挡。中央开阔甲板及左右两侧均保留试走路线。1 格 = 32 世界单位，扣除实体占位的净地板约 **2393 格²**。

- `assets/sprites/environment/thorax/floor_tiles.png` 是独立生成的四格图集，含三种装甲钢板和一块通风格栅。用贴地材质绘制可编辑的甲板多边形，世界空间颗粒固定在一单位。各板磨损与色调按固定位置变化。
- `assets/sprites/environment/thorax/parts/` 包含独立生成并从图集中分出的六类透明精灵。配电筒组、配电站、设备岛、检修机架、吊架和核心门各自落位，材质与绘制顺序可单独调整。井壁、肋骨、平台包边和线缆由 `thorax_structure.gd` 分层绘制。
- 图集和设备精灵使用内置 imagegen 生成。钢板图集提示要求正俯视、四个等大方格、三种兼容磨损程度和一个深色格栅。设备图集提示以第一关素材的硬像素边缘为质感参考，按胸腔概念图的设备类型与靛蓝配色生成分开的透明部件。
- 核心门框与门扇使用独立精灵，门环、随时间闪动的地板倒影和 `Lighting/CoreSpill` 实时光源分别绘制。四处照明点使用低矮电闸盒 `thorax_light_switch.tscn`，壳体和黄铜 T 形拨杆为独立精灵。拉闸后拨杆翻下，灯窗亮起蜜金色。
- `Floors/Deck` 同时负责甲板纹理裁切、地板碰撞边界和周界遮光。 `Facilities` 的实体各自有独立碰撞和遮光。
- `Lighting` 提供 `pull_switch(world_position)` 和 `switch_pulled(switch_id)`，供正式玩家接入自己的交互输入。 `set_inspection_mode` 用于查看美术，`reset_lighting` 恢复区域断电。
- `Markers` 保留原有稳定 ID，包含四组电闸和灯位、双插槽、总机、候选重试点以及核心转场点。双桥片归位后可启动总机，停机后开放核心门。参见 [Bible 第 6 节](bible/09_level_flow.md#6-第三关胸腔)。
