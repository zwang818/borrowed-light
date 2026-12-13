# 第三形态 · 紧急维护协议

这些透明图集来自《借光》胸腔维护总机的修订版演示。画面采用原机架的像素比例，使用最近邻采样。此目录不包含第一、第二形态的头部或探照灯替代图。

| 组 | 文件 | 用途 |
| --- | --- | --- |
| 半圆调度环 | `deploy_*.png`、`cycle_0.png`、`offline_0.png`、`trip_left_0.png` | 48 帧展开、32 帧供能循环、24 帧整体退场、18 帧单侧断电。右半环故障复用镜像。 |
| 维修臂 | `arm_link_0.png`、`tools.png` | 伸缩连杆、夹爪、焊炬、磁盘、切割轮、轴承和四种损坏动作。 |
| 控制器 | `relay_*.png` | 封盖、双扣、开盖、通电、崩解。强制复机时封盖，过热后再开盖。 |
| 引擎外创作的粒子序列 | `weld.png`、`cut.png`、`suction.png`、`arc.png`、`impact.png`、`steam.png`、`blast.png` | 复用演示中由本项目脚本和 PixelFX JavaScript 生成的接触火花、磁吸、电弧、冲击、蒸汽和爆炸。PixelFX 的 MIT 声明见 [PIXELFX-LICENSE.txt](PIXELFX-LICENSE.txt)。 |

`catalog.json` 从演示图集索引筛出本节点使用的片段。每页的 `images` 项按文件名、列数、帧宽、帧高、轴心 X、轴心 Y 排列。`start` 是该段起始格，`cap` 是每页可容纳的格数。所有帧号从 0 开始。24 FPS 片段由 [service_rig.gd](../service_rig.gd) 根据战斗时间取帧，工具尖端和控制器坐标由战斗逻辑传入。
