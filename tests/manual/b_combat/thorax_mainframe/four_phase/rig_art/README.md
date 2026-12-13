# 胸腔维护总机四阶段 Rig 素材

- 原门分层、机械头、胸甲、双臂各部件和 `wake_v3_timeline.json` 来自《借光》`thorax_mainframe_humanoid_v3/parts_2d`。唤醒使用原表的 70 帧、12 FPS，门顶对齐生产地图 `Art/CoreGate`，运行图层覆盖相同世界矩形。
- `palm_00.png` 至 `palm_05.png` 和 `right_pulse.json` 来自《借光》`thorax_phase2_pulse/right_palm`。原图集帧区、384×384 单格、腕轴和发射点保持不变。局部蒸汽等 PixelFX 像素特效的 MIT 许可见 [PIXELFX-LICENSE.txt](PIXELFX-LICENSE.txt)。
- `gate_passage.png` 是从《借光》`thorax_mainframe_foldout_v3/body/open_passage.png` 生成的透明局部。门洞轮廓取自 `thorax_finale/motion/gate.mjs`。两扇门以门洞遮罩裁切，在 Godot 里分别滑开。
- 双掌支撑底座、额炮展开和肩甲断裂参考 `thorax_finale/motion/giant.mjs`、`motion.mjs`，由 Rig 节点绘制并随当前姿势更新。
