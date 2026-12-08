# 输能脊柱 · 滑块试玩

用 Godot 4.7.2 打开本副本的 `project.godot`。打开 `spine_slider_playtest.tscn` 后按 F6。默认从正式二关地图的检修观察区附近开始，试玩进度独立。要从二关入口开始，可以把场景根节点的 `playtest_start` 改为 0。

用 WASD 或方向键移动，鼠标瞄准，左键发射脉冲。清扫者回位打开外壳后，用两发点射打掉它。走到方块后方，顶着方块沿轨推行。到转角时绕到新的后方继续推。每走完一段，导轨会亮起。方块回到起点后按 E 松开轨道锁扣，再从地面把它推入底座。方块下沉并点亮后按 E 接入隐身。

- 方块使用 Blender 渲染素材。底座由 `socket_art.gd` 使用第二关设备的颜色与画法绘制。
- `slider_fixture.gd` 管导轨、实体滑块和底座状态。 `slider_playtest.gd` 将交互接入原二关测试副本。
- `screenshots/` 保存正常游戏镜头下的五个阶段。
- 自动检查命令为 `godot --headless --path . --fixed-fps 60 --script res://tests/manual/gameplay/protocol_slider/slider_check.gd`。去掉 `--headless` 可运行实窗检查并重新生成截图。
