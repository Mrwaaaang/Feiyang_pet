/// 编译进客户端的版本号。
///
/// 安装目录中的 `version.json` 会在热更新时被替换；没有该文件时（开发运行）
/// 使用这里的常量。发布新版本时请同步更新 `pubspec.yaml` 与本文件。
const String kAppVersion = '0.5.9';
const int kAppBuild = 14;
