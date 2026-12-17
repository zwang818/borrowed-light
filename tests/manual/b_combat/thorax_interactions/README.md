# 胸腔机械交互 · F6

在 Godot 4.7.2 中选择 `interaction_playtest.tscn` 按 F6。试玩继承正式胸腔，使用独立的角色状态和空存档路径。数字键会重建对应站位。正式关卡仍需走到换向站、双罐装置或电闸旁按 E。

| 键 | 操作 |
|---|---|
| 1 | 右近电闸。菱形通过槽口时按空格或左键。方向移动、右键或 Esc 可撤离。重新走近按 E 续接 |
| 2 | 左上换向站。WASD 或方向键选管，E、空格或左键顺转，右键逆转。左上进液，右下输出 |
| 3 | 双罐。青蓝、琥珀两枚触点同时到顶部时按 E、空格或左键。连续失败三次后本轮窗口扩大 20% |
| R / P | 当前机关重玩 / 全场重置 |
| F2 | 显示时钟、阶段、帧号、窗口、连通、相位、提交次数、生命、麻痹与最近清扫者距离 |
| Esc | 在提交前退出交互 |

单项试玩入口为 `res://tests/manual/b_combat/power_calibrator/deck.tscn`、`res://pipe_calibrator/pipe_calibrator.tscn` 与 `res://core_synchronizer/core_synchronizer.tscn`。换向台单项可用 1、2、3 切换三个预设。

## 逻辑交接

- 电闸在 `enable_interaction_time()` 后参与全场时间仲裁。展开先停 0.50 秒，转轮期间按原世界倍率的 15% 运行，每次成功停 0.12 秒。最后合闸暂停至 F17，随后用 0.30 秒恢复。普通动画预览可不启用该功能。相同电路只在首次使用时校准，未完成的扣合数量沿用原存档。
- 两个剧情面板继承 `thorax_puzzle_panel.gd`。保留 `present()`、`dismiss()`、`reset()`、`complete` 和 `solved`。新增 `committed` 在接触帧发出，`closed(success)` 负责关闭清理。共享时间所有权由 `interaction_time_controller.gd` 维护。旧脚本路径保留为继承入口，原先直接调用六格按钮和灯位索引的测试改用视口输入。
- 管路 F21 与同步 F25 分别将稳定存档推进到 `CLIMB` 和 `DECISION`。关盖后 `solved` 才让地图或对话接管。断电管路不拉动区域电闸，同步检测不结算隔离舱。重试不会重放已经提交的谜题。
- `thorax_structure.gd` 统一提供甲板的管线和固定扣位置。救援端将挂点投影到弧长，依次点亮。区域灯继续使用原回路与世界时钟。

## 验证

在工程目录运行以下示例，建议先设置独立 APPDATA。导入后保留 Godot 的 .import 旁文件。两套图集按 JSON 动态寻址，精简导出时保留整套目录和用到的机械音效。

```powershell
$env:APPDATA = Join-Path $env:TEMP ('thorax-' + [guid]::NewGuid().ToString('N'))
godot --headless --fixed-fps 60 --script res://tests/manual/gameplay/thorax_interaction_integration_check.gd
godot --headless --fixed-fps 60 --script res://tests/manual/gameplay/thorax_left_rescue_integration_check.gd
godot --headless --fixed-fps 60 --script res://tests/manual/b_combat/thorax_twin/thorax_twin_escort_check.gd
```

美术生成源和录像在工程外的 `F:/youxi/asset_collection/第三关_胸腔/机械交互系统/`。
