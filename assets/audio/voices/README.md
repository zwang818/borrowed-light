# Voices — 语音帧

## 神明通讯

正式旅程使用 `deity/` 下的 44.1 kHz 立体声 WAV。A01 保留选定的 E 版听筒录音，A02–A24 根据同一参考男声使用 Qwen3-TTS 在本地合成，A06 使用复审版。四种短音使用参考音片段与合成音。发行前需确认参考声音和模型的使用授权。

| 文件 | 触发位置 |
|---|---|
| a01–a04 | 开幕神明对白，小一沿用 frame04_xiaoyi.wav |
| a05–a09 | 腹腔首次接通 |
| a10–a15 | 脉冲图纸、左臂装配、操作台记录 |
| a16–a22 | 检修侧路、散射图纸、返程装配、补压教学、胸腔闸三种分支 |
| a23–a24 | 第二关出口转场的第二、三镜 |
| call、calm、guide、alert | 唤名、安抚、指引、急警，配合战斗字幕 |

第一关到第二关的转场字幕已压入视频。`assets/video/abdomen_to_spine.ogv` 的音轨包含原环境声、钢板脚步、管道回响和约 3.94 秒开始的 A22。替换 A22 时也要更新该音轨，避免在播放脚本重复叠加。

图文页的语音与机械音独立，翻页或关闭会停止。调整图文镜头顺序时同步检查 `abdomen_voice.gd` 中的镜头编号。修改战斗提示文字时同步检查 `spine_deity_radio.gd` 的字幕映射。

## 旧版开幕文件清单（仅小一仍在使用）

| 文件 | 角色 | 用途 |
|---|---|---|
| `frame03_deity.wav` | 神明 | 开场帧 03 的神明台词 |
| `frame04_xiaoyi.wav` | 小一 | 开场帧 04 的小一台词 |
| `frame05_deity.wav` | 神明 | 开场帧 05 的神明台词 |
| `frame06_deity.wav` | 神明 | 开场帧 06 的神明台词 |
| `frame08_deity.wav` | 神明 | 开场帧 08 的神明台词 |

> 上表所列旧版素材经 `assets/audio/generate_voices.py` 合成，循环无缝。

## 原始素材来源（不进仓库）

`assets/audio/sources/` 目录已被 `.gitignore` 排除（约 100MB），包含：

| 来源 | URL |
|---|---|
| Kenney Voiceover | https://kenney.nl/assets/voiceover （CC0） |
| Madness Voice Pack | https://freesound.org/people/madness/packs/159/ （CC BY 3.0） |

队友如需重跑 `generate_voices.py`，自行前往上述链接下载原始包。

## 再生成

```bash
python3 assets/audio/generate_voices.py
```

脚本会从 `sources/` 读取素材 → 合成 → 输出到 `voices/`。
