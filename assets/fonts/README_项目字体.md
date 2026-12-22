# 《借光》项目字体库

> 全部免费商用（OFL 1.1），跨平台可直接导入 Godot 使用。

## 字体清单

| 文件 | 角色 | 用途 |
|---|---|---|
| `lxgw_wenkai.ttf` | 霞鹜文楷 Regular | 神明对话、正文、标题衬线风 |
| `lxgw_wenkai_mono.ttf` | 霞鹜文楷等宽 | 系统警告、菜单提示（等宽更规整） |
| `noto_sans_sc_inventory.ttf` | Noto Sans SC Regular 子集 | 背包、提交页面及键位设置的补充字形 |

胸腔的 `noto_sans_sc_thorax_salvage.ttf` 为同源 Noto Sans SC 字重 400 子集，补齐胸腔交互、孪生机对白、电闸校准、冷却与同步小游戏、维护总机和核心入口提示字形。授权见 [OFL-NotoSansSC.txt](OFL-NotoSansSC.txt)。

背包子集使用与 `spine_flow_source.json` 记录一致的 `NotoSansSC-VF.ttf` 源文件，固定字重 400，包含「×于包品情消物类获详速」。授权见 [OFL-NotoSansSC.txt](OFL-NotoSansSC.txt)。

## 授权

- **LXGW WenKai**：SIL Open Font License 1.1
  作者 LXGW（霞鹜），仓库 https://github.com/lxgw/LxgwWenKai
  可免费商用、可修改、可分发。

## 子集化说明（重要）

常规版保留已有字符和可打印 ASCII，并收录前三关剧情对白、过场和关卡文本。等宽版仍用于系统提示，单独维护。

更新台词后，先将新增的剧情文件加入 Git 跟踪。下载 [霞鹜文楷 Regular 1.530 完整版](https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Regular.ttf) 到仓库外，安装 Python 的 fonttools 后在项目根目录运行以下命令。

```bash
python3 assets/fonts/build_wenkai.py /path/to/LXGWWenKai-Regular.ttf
```

脚本扫描 Git 跟踪的脚本、场景、资源和数据文件，跳过插件和玩法测试目录。缺字时会停止并列出缺失字符。仅提交生成的子集，完整字体留在仓库外。

## Godot 使用方式

1. 字体文件放进本目录（`.ttf` / `.otf` 直接放，**不提交 `.import`**，Godot 会自动生成）
2. 代码中用 `preload("res://assets/fonts/lxgw_wenkai.ttf")` 加载
3. Label / Button 用 `add_theme_font_override("font", 字体对象)` 覆盖默认

## 当前映射

| 场景 | 字体 |
|---|---|
| 标题界面 | `borrowed_light_title.ttf`（自定义美术字） |
| 神明对话 | `lxgw_wenkai.ttf` |
| 维护系统警告 | `lxgw_wenkai_mono.ttf` |
| 操作提示 / HUD | `lxgw_wenkai_mono.ttf` |
| 对话正文 | `lxgw_wenkai.ttf` |
