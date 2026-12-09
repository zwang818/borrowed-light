# 输能脊柱 · 滑块试玩

用 Godot 4.7.2 打开 `spine_slider_playtest.tscn` 后按 F6，直接从检修观察区附近开始，试玩进度独立。正式旅程从第二关入口到达同一处装置，使用同一套玩法。

用 WASD 或方向键移动，鼠标瞄准，左键发射脉冲。先记住清扫者的路线，等它回位打开外壳后，用两发点射打掉它。沿「田」字导轨推动方块，按清扫者经过的方向和顺序换轨。走错时，把方块推回起点重试。完整复刻路线回到起点后，按 E 松开锁扣，再把方块推入底座。方块下沉并点亮后按 E 接入隐身。

- 方块的 Blender 渲染图在 `assets/sprites/interactables/spine_maintenance_cube.png`，底座用第二关设备的画法绘制。
- `scenes/gameplay/spine_slider/slider_fixture.gd` 管导轨、实体滑块和底座状态。正式旅程和试玩共用 `spine_story_level.gd` 的交互与提示。
- `screenshots/` 保存正常游戏镜头下的五个阶段。
- 自动检查命令为 `godot --headless --path . --fixed-fps 60 --script res://tests/manual/gameplay/protocol_slider/slider_check.gd`。去掉 `--headless` 可运行实窗检查并重新生成截图。
