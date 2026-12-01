# 输能脊柱入口炮阵素材

`tower.png` 由项目提供的「输能脊柱_电塔与炮台_清晰提亮版／动作帧／电塔」36 帧合图。`cannon_01` 至 `cannon_08` 使用同一素材包的 Blender 场景「02 炮台」，保留甲板机位，按正式地图八个墙炮标记单独渲染炮架转向。每套的落地锚点是 `(120,144)`，炮口位置由 Blender 中的炮口锚点逐帧投影。

`muzzle`、`shell`、`impact` 和 `tower_wave` PNG 来自同一素材包的 `VFX` 目录。配套 JSON 的区域、枢轴、帧率和释放帧已转换成同名 Godot `SpriteFrames` 资源。电圈的 `source_radii` 从图集的实际 alpha 覆盖估算，用来留取圈内细闪，真实危险边缘沿用关卡物理采样。素材包标注其特效沿用 [PixelFX](https://github.com/patch-gg/pixelfx) 结构，项目已有的 PixelFX 许可和上游声明见[同目录旧版说明](../spine_entrance_inset/NOTICE.md)。
