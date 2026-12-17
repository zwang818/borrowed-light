# 输能脊柱 · 维护回路试玩

用 Godot 4.7.2 打开 `spine_slider_playtest.tscn` 按 F6，直接从检修台前开始，试玩进度独立。正式旅程共用这套交互。

观察甲板蜘蛛，按 E 开启检修台。点击、拖动或用方向键沿相邻线路还原路线。在蜘蛛停顿的中心按住接点或空格完成校准，回到起点后自动接入隐身。右键或退格撤销，R 重置，Esc 暂离保留进度。死亡重试会清空未完成的线路，已接入的回执保留。

自动检查使用 `godot --headless --path . --fixed-fps 60 --script res://tests/manual/gameplay/protocol_slider/slider_check.gd`。原截图目录展示旧版滑块玩法。
