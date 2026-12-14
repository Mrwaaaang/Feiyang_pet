# Bugaoshan 移植清单

上游：<https://github.com/The-Brotherhood-of-SCU/Bugaoshan>（AGPL-3.0，本地副本 `D:\Bugaoshan-preview`）

只移植**获取课表数据**的部分，界面全部自己实现。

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
  GET  http://zhjw.scu.edu.cn/  → 正则 第(\d+)周（假期返回"当前处于假期时间"）
```

注意：`zhjw.scu.edu.cn` 是 **HTTP 明文**，仅校园网/VPN 可用，界面要写清楚。

### 需要移植的文件

| 文件 | 行数 | 说明 |
|---|---:|---|
| `scu_backend/core/scu_auth.dart` | 821 | 登录、token、续期、登出 |
| `scu_backend/core/cookie_client.dart` | 337 | 基于 `http.BaseClient` 的 Cookie 会话 |
| `scu_backend/core/api_request.dart` | 163 | 401 重试包装 |
| `scu_backend/core/subsystem_auth.dart` | 18 | 接口定义 |
| `scu_backend/core/scu_exceptions.dart` | 67 | 异常分类 |
| `scu_backend/core/sm2_crypto.dart` | 37 | 密码加密 |
| `scu_backend/zhjw/zhjw_auth.dart` | 113 | 换教务 Cookie |
| `scu_backend/zhjw/zhjw_api_service.dart` | 1033 | **只取 `fetchSemesters` 与 `fetchJwxtSchedule`（约 120 行）** |
| `utils/secure_storage.dart` | 25 | 凭据存储 |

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
| `models/schedule_config.dart` | 551 | 原样（含江安/望江两套时间表） |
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

## 四、凭据与续期（最小实现）

```dart
// 登录成功
await credentials.write(username: u, password: p);   // 系统凭据库
_token = token;                                       // 只放内存

// 401
if (autoRenew && credentials.exists) {
  final captcha = await fetchCaptcha();
  final text = await ocr(captcha.image);              // scu_ocr_lite
  final ok = await login(username, password, captcha.code, text);
  if (!ok) markNeedsManualLogin();                    // 气泡提示一次，不重试
}

// 连续失败 3 次 → 关闭 autoRenew，直到手动登录
```

日志禁止记录密码、验证码、token、课表原文。
