# 双爪登台

`entry_atlas_1.png` 至 `entry_atlas_3.png` 取自项目提供的《重爪入场_透明逐帧.zip》。三张图按文件编号合并了 170 个透明格，保留原裁切框、尺寸与帧序。配套 `frames.json` 来自同一素材包。

`heavy_battle_pose.png` 将同一素材包第 170 帧拆成七节机身、两只完整长爪和下颚。每格沿用入场帧裁切后的坐标。十格重合时逐像素还原末帧，由灰盒脚本接到关节上。

`heavy_recovery_skin.png` 和 `heavy_recovery_layout.json` 记录同一项目的重爪首招参考方向及八方向图集各自的收招帧分件，包括各节切口和炮口挂点。交回自由战斗时按实际选中的方向使用。

`claw/` 的参考方向源自《重爪抓击_动作与分层特效.zip》，同源八方向来自《重爪八方向_动作特效与选向.zip》。每张图集保留原帧序和裁切坐标。`body_collision.json` 按同帧透明轮廓生成，只用于子弹命中机身。三段单声道音效从《第二次遭遇_重爪抓击.mp4》的原声按动作事件截取。

`rebound/` 保留《撞阀回弹_F34_F35_F36_八方向.zip》的原图集、钩齿挂点和法线方向铜屑。每个回弹末格与相应八方向抓击的第 56 帧对齐，复用该方向的实战收爪分件。

`heavy_jaws.png` 与 `heavy_jaws.json` 取自八方向实战收爪头像，逐方向分出两片铲颚并标出铰链和内缘。双颚静止时用原头部，张口时用分件驱动火核位置。

灰盒的首招按八方向包的 20 FPS 播放三层图集，原包的 `frames.json` 在工程中保存为 `claw/directions.json`，用于对位、帧事件和三枚钩齿扫掠。随包的 PixelFX 许可见 `claw/PixelFX-MIT.txt`。

`suction/player_intake_6x6.png` 和 `suction/frames.json` 取自项目提供的《小一_吸入死亡_36帧.zip》，保留透明格和 30 FPS 帧事件。`suction/intake_wind.wav` 取自同目录《小一被吸入_甲板动画预览.mp4》的前 6.2 秒音轨，由灰盒在吸收起手播放，并在脱离吸力或死亡的当帧停止。

`locomotion/stance/` 取自《清运机_双爪撑身与待机_八方向透明动作帧.zip》，`locomotion/crawl/` 取自《双爪爬行_八方向透明动作帧.zip》。两个目录分别保留原 20 FPS 图集及 `frames.json`。撑身、待机读取姿态枢轴，爪行还使用原逐帧位移和着地坐标。
