/// 应用当前版本号，唯一来源。
///
/// 构建期由 `--dart-define=APP_VERSION` 注入（`tool/package_release.ps1` 从
/// `pubspec.yaml` 提取并去掉 `+build` 后缀）；关于页与检查更新服务共用这里的
/// 常量，避免版本号散落多处。
library;

/// 原始注入值（无 `v` 前缀），如 `0.1.0`。
const String appVersionRaw = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '0.1.0',
);

/// 展示用版本号（带 `v` 前缀），如 `v0.1.0`。
String get appDisplayVersion {
  final trimmed = appVersionRaw.trim();
  if (trimmed.isEmpty) return 'v0.1.0';
  return trimmed.startsWith('v') ? trimmed : 'v$trimmed';
}
