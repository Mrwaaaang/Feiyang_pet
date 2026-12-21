# 美术资产

## 形象初稿致谢

飞扬娘形象初稿由 **MisakaMikotoOmO** 绘制（GitHub: <https://github.com/Mrwaaaang>、个人网站: <http://misakamikoto.com.cn/>、抖音: MisakaMikotoOmO）。

## 已入库

```
assets/mascot/pose/       10 个姿态 × 深浅双版（webp，20 个文件）
assets/mascot/expr/       1 个表情 × 双版（已生成，当前 UI 未使用）
assets/mascot/figure/     1 个全身立绘 × 双版（已生成，当前 UI 未使用）
assets/fonts/             Chakra Petch 400/600/700、IBM Plex Mono 400/500/600
design/png/chibi/         Q 版源图 10 张
design/png/normal/        正常比例源图 14 张（含色板）
design/Feiyang_Showcase_Board.png   4K 展示板
```

webp 由仓库内 `tool/gen_mascot.py` 生成（Pillow，quality 90，method 6，脚本预算 3MB，当前约 1.06MB / 24 个文件）。深色版是程序化加浅色描边，避免黑外套糊在深色底上。
生成方式与约定（`design/png/chibi|normal` → `assets/mascot/` + `lib/mascot/mascot_assets.dart`，不要手改生成物）以 `AGENTS.md` 硬约定第 8 条为准。

## 未使用资产与用途规划

当前已用到 12 张源图（全部 10 张 `chibi/` 对应 10 个姿态，`normal/01_Front_View` → `figure/front_lg`，`normal/07_Expr_Normal` → `expr/normal_sm`），剩余 12 张可在后续阶段变成状态语汇：

| 源图 | 规划用途 |
|---|---|
| `02_Side_View` / `03_Back_View` | 关于页、周视图空态 |
| `04_Head_Neck_Detail` | 关于页 |
| `05_Leg_Armor_Detail` | 技术展示 |
| `06_Color_Palette` | 设计参考，不进应用 |
| `08`–`14_Expr_*` | 表情切换（当前 UI 尚未使用 `expr`/`figure` 资产） |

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

在仓库根目录运行（`--check` 只校验存在与预算，不写盘）：

```powershell
python tool\gen_mascot.py --check
python tool\gen_mascot.py
```

源图目录为 `design/png/chibi/` 与 `design/png/normal/`，与脚本 `JOBS` 表的相对路径一致，无需环境变量。修改源图或增删差分后重跑脚本，它会同时重写 `lib/mascot/mascot_assets.dart`。

## 官网介绍页素材（website/）

`website/` 是自包含的静态目录：`index.html`、`fonts/`（6 个 woff2）、`mascot/`（3 张立绘）、`img/`（界面截图、图标与分享图 `og.jpg`）。

- `mascot/thumbsup.webp`、`cool.webp`、`wink.webp` 是 `assets/mascot/pose/` 中 `thumbsup_lg_dark`、`cool_sm_dark`、`wink_sm_dark` 的原样副本；重新运行 `gen_mascot.py` 后记得重新复制。
- `fonts/` 是 Chakra Petch 与 IBM Plex Mono 的 latin 子集，许可同 `assets/fonts/`（见 `docs/THIRD-PARTY.md`）。
- `img/panel-*.png|webp` 是面板的课表 / 专注 / 工具箱三页真实截图；`img/pet-hello.webp`、`pet-menu.webp`、`pet-shelf.webp` 是桌宠、右键菜单与抽屉态——这三个是分层色键窗口，截图时在窗口下方垫了与色键同色的深色底板再抓屏，事后把色键底抠成透明。截图取自 2026-12-20 的 v0.1.0 暂存 release 构建，屏幕缩放 200%。

**截图里的数据都是虚构的**：课表、教师名、教室与抽屉里的文件名均为示例，不要换成任何人的真实课表。

**更新截图的做法**：先备份并移走 `%APPDATA%\feiyang\Feiyang Pet\`，往新的 `shared_preferences.json` 预置 `flutter.schedule.courses.v1`（课程 JSON）、`flutter.schedule.semesterStartDate`、`flutter.dropHub.stash.v1`（示例文件路径，文件需真实存在），需要白天默认姿态时再加 `flutter.pet.lateNightSleepyEnabled: false`；运行 release 构建后按 2 倍缩放截取窗口（不透明面板可用 `PrintWindow`；桌宠与抽屉需垫底板后抓屏）；截完退出应用并删除临时数据目录。界面大改版后同步替换这些图片，并按 `index.html` 顶部注释更新版本号与下载地址。

## 角色配色（不可用于 UI 语义）

| 名称 | 色值 |
|---|---|
| Vermilion 朱砂红（头发） | `#E8452C` |
| Crimson 深红（领带/瞳孔） | `#B81D24` |
| Gloay 近黑（战斗服） | `#3A3A3A` |
| Armor White 机甲白 | `#E8E8E8` |
| Skin 肤色 | `#F2CDB8` |
| Eye 瞳色 | `#7A4A2A` |
| Nose Patch 鼻贴绿 | `#A8D44A` |

以上为 `lib/mascot/mascot_colors.dart`（ `FyMascotColors`，飞扬娘 v3 色板）的当前取值。

角色固有色不参与 UI 语义；状态色一律走 fy 的 `ok / info / work / warn / danger`。
