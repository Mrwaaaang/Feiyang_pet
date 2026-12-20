# 美术资产

## 形象初稿致谢

飞扬娘形象初稿由 **MisakaMikotoOmO** 绘制（GitHub: <https://github.com/Mrwaaaang>、个人网站: <http://misakamikoto.com.cn/>、抖音: MisakaMikotoOmO）。

## 已入库

```
assets/mascot/pose/       6 个姿态 × 深浅双版（webp）
assets/mascot/expr/       1 个表情 × 双版
assets/mascot/figure/     1 个全身立绘 × 双版
assets/fonts/             Chakra Petch 400/600/700、IBM Plex Mono 400/500/600
design/png/chibi/         Q 版源图 10 张
design/png/normal/        正常比例源图 14 张（含色板）
design/Feiyang_Showcase_Board.png   4K 展示板
```

webp 由 `foc_app/tool/gen_mascot.py` 生成（Pillow，quality 90，method 6，总量控制在 2MB 内）。深色版是程序化加浅色描边，避免黑外套糊在深色底上。

## 未使用资产与用途规划

当前只用了 8 张源图，剩 17 张可在后续阶段变成状态语汇：

| 源图 | 规划用途 |
|---|---|
| `07_Chibi_Coffee` | 深夜状态（23:00 后仍在操作） |
| `08_Chibi_Wink_Smirk` | 被逗、连续点击 |
| `09_Chibi_Angry` | 连续戳、专注被打断 |
| `10_Chibi_Shocked` | 出错、网络异常 |
| `02_Side_View` / `03_Back_View` | 关于页、周视图空态 |
| `04_Head_Neck_Detail` | 关于页 |
| `05_Leg_Armor_Detail` | 技术展示 |
| `08`–`14_Expr_*` | 今日卡与气泡的表情切换 |
| `06_Color_Palette` | 设计参考，不进应用 |

## Photoshop 源文件

3 个 PSD 约 **255MB**，未入库（`.gitignore` 已排除）：

```
Feiyang_Chibi_Sheet_v3.psd
Feiyang_Normal_Sheet_v3.psd
Feiyang_Showcase_Board_4K_Dark.psd
```

原始目录：`C:\Users\Keqing\Downloads\Feiyang_Complete_Design_Sheets`。
换设备时如需修改分层，用 Git LFS 或网盘单独同步；只做开发不需要 PSD。

## 重新生成 webp

`gen_mascot.py` 的上游路径是硬编码的旧机器路径。在新项目中执行时用环境变量覆盖：

```powershell
$env:FOC_MASCOT_SOURCE = "D:\feiyang_pet\design\png"
python tool\gen_mascot.py
```

注意源图目录结构（`chibi_png_layers/`、`normal_png_layers/`）与原脚本期望不同，移植脚本时需要改 `JOBS` 表的相对路径。

## 角色配色（不可用于 UI 语义）

| 名称 | 色值 |
|---|---|
| Vermilion 朱砂红（头发） | `#E8523E` |
| Crimson 深红（领带/瞳孔） | `#C7302B` / `#8F2A26` |
| Gloay 近黑（战斗服） | `#232225` |
| Armor White 机甲白 | `#F3F2EC` |

角色固有色不参与 UI 语义；状态色一律走 fy 的 `ok / info / work / warn / danger`。
