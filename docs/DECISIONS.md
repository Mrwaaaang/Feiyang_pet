# 技术决策

## ADR-001 使用 Flutter 桌面，而不是 Tauri / Electron

**背景**：最初按"纯粹独立应用"考虑过 Tauri。

**决定**：Flutter。

**理由**：
- 课表要复用 Bugaoshan（Flutter）的解析与认证代码，换栈等于重写
- fy 设计系统与角色组件是 Dart 实现，可直接复制
- Bugaoshan 已有 Windows/Linux 桌面运行经验（`window_manager`）

**代价**：体积与常驻内存高于 Tauri；透明与点击穿透需要自写平台代码。

## ADR-002 以 AGPL-3.0 开源

**背景**：Bugaoshan 是 AGPL-3.0，复制其代码会传染。

**决定**：整个项目 AGPL-3.0，README 与 THIRD-PARTY 署名。

**影响**：不能闭源分发；若要闭源，只能 clean-room 重写课表部分。

## ADR-003 Windows 首发

**理由**：目标用户以 Windows 校园机为主；透明与穿透在 Windows 上最可控。macOS 需要额外处理，Linux 需要改 GTK runner。

## ADR-004 MVP 用单窗口双形态

**背景**：Flutter 多窗口仍不成熟，`desktop_multi_window` 有稳定性风险。

**决定**：一个小窗口承载桌宠，展开时把同一窗口放大为面板。稳定后再评估第二窗口。

**代价**：打开面板时桌宠暂时不可见，可接受。

**验证（阶段 4）**：先按第二窗口方案接了 `desktop_multi_window 0.2.1`，
第二窗口能创建但 Flutter 视图不绘制，随后进程以 `0xC0000005` 崩溃，
因此退回本 ADR 的单窗口方案并实机跑通。

## ADR-005 课表只做路径 1 与路径 2

| 路径 | 说明 | 采用 |
|---|---|---|
| 1 | 在线拉取（川大统一认证 + 教务接口） | 是 |
| 2 | 教务处 JSON 粘贴 | 是（路径 1 的降级方案） |
| 3 | Bugaoshan 分享 JSON | 否 |
| 4 | ICS 文件 | 否 |

**理由**：路径 2 覆盖教务系统夜间关站、验证码异常、用户不愿登录等场景，必须保留。

## ADR-006 凭据策略：系统凭据库 + OCR 续期

**决定**：
- 仅在用户勾选"记住密码"且登录成功后，学号与密码通过现有 `win32` 依赖写入 Windows 凭据管理器；取消勾选会删除已保存凭据
- access token 只放内存，TTL 1 小时
- 仅在会话失效证据明确时，才用保存的凭据 + 本机验证码 OCR 自动续期；每次只重登录并重试请求一次
- 仅服务端明确返回 `invalid_captcha` 时重试验证码，最多 5 次；凭据错误不触发验证码重试
- 连续 3 次自动续期认证失败后关闭自动续期，需用户检查凭据并手动登录
- SSO 仅允许 `id.scu.edu.cn` HTTPS 与 `zhjw.scu.edu.cn` HTTP；Bearer Token 不发送到教务主机，Cookie 按主机隔离
- 登录前明确告知教务接口使用 HTTP 明文；保留 JSON 粘贴导入作为网络/登录失败的降级方案
- 不写自定义 OCR，不后台轮询，失败不循环重试

**权衡**：密码落盘带来风险，但川大 token 只有 1 小时且无 refresh token，不存密码就必须每小时重登。

**验证范围**：自动化测试使用模拟 HTTP 响应验证认证、Cookie 隔离、验证码重试与续期上限；真实账户登录与校园网环境仍需本机手动验证。

## ADR-007 不接入任何 foc_app 业务

不读工单、不读大修、不接登录态。课表与工具箱都是本地功能。

**理由**：独立应用不应继承云上飞扬的账号与权限面。

## ADR-008 Windows 桌宠态采用色键透明

**状态**：当前 Windows 11 ARM64 设备普通桌宠态通过；标准 x64 与点击穿透状态待复验。

**背景**：`window_manager.setBackgroundColor(Colors.transparent)` 使用的旧式 Accent Policy、
DWM 单独扩展及分层 alpha 方案都曾在实机显示黑底。DWM 扩展本身不足以让 Flutter 表面按预期透明。

**决定**：桌宠态使用 `WS_EX_LAYERED`、`SetLayeredWindowAttributes(LWA_COLORKEY)` 和
`DwmExtendFrameIntoClientArea` 全客户区扩展。Flutter 用 `WindowService.transparencyKeyColor`
填充桌宠画布；切到面板时移除分层样式并重置 DWM margins，收回桌宠后重新启用。禁止调用
`window_manager.setBackgroundColor`。

**理由**：色键方式已在当前设备消除黑底；分层合成只在小尺寸桌宠态需要，面板为不透明窗口，不应持续承担该开销。

**权衡与验证**：近黑色键减少了亮色边缘污染，但色键透明可能仍有抗锯齿边缘差异。用户确认当前设备普通桌宠态透明正常；
在 Release 版切换面板后关闭分层样式，用户确认面板明显更流畅。点击穿透与标准 x64 设备仍需实机复验，
构建和单元测试不能代替这些验证。
