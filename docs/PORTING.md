# Bugaoshan 移植清单

上游：<https://github.com/The-Brotherhood-of-SCU/Bugaoshan>（AGPL-3.0；本机副本路径依设备而异，不作为构建依赖）

本清单里的 `scu_backend/...` 等路径（相对上游 `lib/`）按上游分支 **`preview`** 记录；`main` 上这些模块已迁到 `lib/services/...` 等新路径，核对时注意分支（2026-12-21 核对：`preview/lib/scu_backend/core/scu_auth.dart` 存在，`main` 下为 `lib/services/auth/scu_auth.dart`；`models/schedule_config.dart` 两分支都有）。移植代码已在本仓库内维护，不跟随上游自动更新。

只移植**获取课表 / 考表数据与相关解析**的部分（另复用其校历数据 `academic_calendar.json`），界面全部自己实现。

## 一、路径 1：在线拉取

### 登录链路

```
统一认证 id.scu.edu.cn
  GET  /api/public/bff/v1.2/one_time_login/captcha      → base64 图片 + code
  GET  SM2 公钥                                          → 客户端加密密码
  POST OAuth2 token（grant_type=password）
       clientId     = 1371cbeda563697537f28d99b4744a973uDKtgYqL5B
       enterpriseId = scdx
  → access token（TTL 1 小时，无 refresh token）

换取教务会话
  GET https://id.scu.edu.cn/enduser/sp/sso/scdxplugin_jwt23
      ?enterpriseId=scdx&target_url=index
      Authorization: Bearer <token>
  → 跟随重定向 → zhjw.scu.edu.cn 的 session cookie

拉数据
  GET  http://zhjw.scu.edu.cn/student/courseSelect/calendarSemesterCurriculum/index
       → 正则 <option>，value 即 planCode（如 2025-2026-2-1）
  POST http://zhjw.scu.edu.cn/student/courseSelect/thisSemesterCurriculum/ajaxStudentSchedule/callback
       body: planCode=...  → JSON，根字段 xkxx
  GET  http://zhjw.scu.edu.cn/student/examinationManagement/examPlan/index
       → 考表 HTML，正则解析考试卡片（复用自 Bugaoshan 的解析思路，见 exam_info.dart）
```

注意：`zhjw.scu.edu.cn` 是 **HTTP 明文**，仅校园网/VPN 可用，界面要写清楚。教学周不再从教务首页正则抓取，改为按内置校历 / 用户设置的学期开始日期在本地计算（`semester_week.dart`）。

当前已实现：统一认证、验证码本机 OCR、SSO 建立教务会话、学期列表与课表读取、考表在线读取（离线持久化到 `schedule.exams.v1`）与内置校历读取。访问令牌只保存在内存；勾选记住密码后凭据保存到 Windows 凭据管理器；会话失效后最多自动重认证一次并重试请求。自动续期连续认证失败 3 次后关闭。验证码只在服务端明确返回 `invalid_captcha` 时重试——最多尝试 5 次（首次 + 4 次重试）。

SSO 跳转仅允许 `id.scu.edu.cn` HTTPS 与 `zhjw.scu.edu.cn` HTTP；Bearer Token 不会发送到 HTTP 教务主机，Cookie 按来源主机和路径限制。空响应、登录页及认证状态码会被视为会话失效。HTTP 请求可能暴露课表数据与会话 Cookie，因此登录前必须提示用户；JSON 粘贴导入仍可独立使用。

### 参考过的上游模块（本项目为独立实现）

| 上游模块 | 参考内容 |
|---|---|
| `scu_backend/core/scu_auth.dart`、`scu_backend/core/sm2_crypto.dart` | 统一认证、SM2 密码加密 |
| `scu_backend/core/cookie_client.dart`、`scu_backend/zhjw/zhjw_auth.dart` | SSO 重定向与教务 Cookie 会话 |
| `scu_backend/zhjw/zhjw_api_service.dart` | 学期和课表接口（考表解析思路见 `exam_info.dart` 注释） |
| `utils/secure_storage.dart` | 凭据保存策略 |
| `assets/academic_calendar.json`（上游同名资源） | 内置校历数据（复制到本仓库 `assets/academic_calendar.json`） |

## 二、路径 2：教务处 JSON 粘贴

### 原始 JSON 结构

```json
{ "xkxx": [ { "<课程键>": {
    "courseName": "高等数学",
    "id": { "coureSequenceNumber": "01" },
    "attendClassTeacher": "张三",
    "timeAndPlaceList": [{
      "classDay": 1,
      "classSessions": 3,
      "continuingSession": 2,
      "teachingBuildingName": "江安一教",
      "classroomName": "A101",
      "campusName": "江安校区",
      "classWeek": "1111111111111111000000000000"
    }]
} } ] }
```

三个必须注意的细节：

1. `classWeek` 是**位串**，第 N 位为 1 表示第 N 周有课，需拆成连续区间/单双周
2. `coureSequenceNumber` 是教务系统的拼写错误，必须原样读取
3. 节次：`startSection = classSessions`，`endSection = classSessions + continuingSession - 1`

### 需要移植的文件

| 文件 | 行数 | 改造 |
|---|---:|---|
| `models/course.dart` | 301 | `formatWeeks` 依赖 l10n，改为纯 Dart |
| `models/schedule_config.dart` | 551 | 原样（含江安、望江/华西两套时间表预设，覆盖三校区） |
| `utils/class_week_parser.dart` | 46 | 原样 |
| `utils/semester_week.dart` | 47 | 原样 |
| `pages/course/import/jwxt_parser.dart` | 185 | 去掉 Material 颜色依赖 |
| `utils/json_utils.dart` | 90 | 原样 |

## 三、不要移植

| 对象 | 原因 |
|---|---|
| `pages/course/**` | 界面自己用 fy 重写 |
| `providers/course_provider.dart` | 依赖 get_it + sqlite，桌宠只需一份课表 |
| `database_service.dart` | 用 `shared_preferences` 存一个 JSON 即可 |
| `injection/injector.dart` | 不需要 DI 容器 |
| `utils/app_logger.dart` | 556 行过重，换轻量日志并做脱敏 |
| `providers/scu_auth_provider.dart` | UI 面，重写 |
| 成绩 / 二课 / 报修 / 云打印 / 校园网认证 / 空闲教室 | 不属于桌宠 |

## 四、凭据与续期（当前实现）

```dart
登录成功且用户选择记住密码 → 凭据存 Windows 凭据管理器
access token → 仅驻留内存
明确会话失效 → 最多自动 OCR 登录一次，再重试原请求一次
连续 3 次自动续期认证失败 → 关闭自动续期，提示手动登录
```

验证码 OCR 仅在本机运行；只对服务端明确返回的 `invalid_captcha` 重试，最多尝试 5 次（首次 + 4 次重试），账号或密码错误不重试。取消记住密码会移除已保存凭据并关闭自动续期。日志禁止记录密码、验证码、token、课表原文。
