# Voices — 语音帧

## 小一 · C 版机械声

使用 `xiaoyi/` 下的 WAV。X01 来自提供的参考录音，其余使用同一参考声线本地合成并处理。发行前需确认参考声音和模型的使用授权。

| 文件 | 触发位置 |
|---|---|
| x01 | 开幕回应神明 |
| x02–x09 | 腹腔机械臂、图纸、装配、记录与开门 |
| x10–x20 | 输能脊柱及返程装配 |
| x21–x33 | 胸腔生命之门与孪生机剧情 |
| x34–x40 | 胸腔吊臂首次提示 |
| t01 | 第二关独立试玩结束 |

除开幕外，按说话人和台词匹配。改字幕时同步更新对应脚本的 `XIAOYI_LINES`。口令页先播 X05，再播神明 A12。

## 孪生机 · C 版残存生命

第三关使用 `twin/` 下的 14 条 WAV，与小一共用参考声线，加入降调、供电波动与断续重复。S01–S03 为井底求救，S04–S05 为升降平台，S06–S07 为获救交谈，S08–S12 为隔离舱抉择，S13–S14 为舱门告别。

修改 `thorax_left_rescue.gd` 中的孪生机对白时，同步更新 `twin_dialogue.gd` 的 `TWIN_LINES`。三位角色共用对话播放器，翻页或关闭时停止上一句。

## 神明通讯

正式旅程使用 `deity/` 下的 44.1 kHz 立体声 WAV。A01 保留选定的 E 版听筒录音，A02–A26 和 C01 根据同一参考男声使用 Qwen3-TTS 在本地合成，A06 使用复审版。四种短音使用参考音片段与合成音。发行前需确认参考声音和模型的使用授权。

| 文件 | 触发位置 |
|---|---|
| a01–a04 | 开幕神明对白 |
| a05–a09 | 腹腔首次接通 |
| a10–a15 | 脉冲图纸、左臂装配、操作台记录 |
| a16–a22 | 检修侧路、散射图纸、返程装配、补压教学、胸腔闸三种分支 |
| a23–a24 | 第二关出口转场的第二、三镜 |
| a25–a26 | 第三关生命之门的两句引导 |
| c01 | 第三关关底「小一，最后这点光，借给你。」 |
| call、calm、guide、alert | 唤名、安抚、指引、急警，配合战斗字幕 |

第一关到第二关的转场字幕已压入视频。`assets/video/abdomen_to_spine.ogv` 的音轨包含原环境声、钢板脚步、管道回响和约 3.94 秒开始的 A22。替换 A22 时也要更新该音轨，避免在播放脚本重复叠加。

图文页的语音与机械音独立，翻页或关闭会停止。调整图文镜头顺序时同步检查 `abdomen_voice.gd` 中的镜头编号。修改战斗提示文字时同步检查 `spine_deity_radio.gd` 的字幕映射。

## 旧版开幕文件清单（已停用）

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
