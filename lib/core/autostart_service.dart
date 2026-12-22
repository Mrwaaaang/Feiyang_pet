import 'dart:io';

/// 开机自启：写入当前用户的 Run 注册表项，不申请管理员权限。
abstract final class AutostartService {
  static const _key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _name = 'FeiyangPet';

  static Future<bool> isEnabled() async {
    if (!Platform.isWindows) return false;
    final result = await Process.run('reg', ['query', _key, '/v', _name]);
    return result.exitCode == 0;
  }

  static Future<void> setEnabled(bool enable) async {
    if (!Platform.isWindows) return;
    if (enable) {
      final exe = Platform.resolvedExecutable;
      await Process.run('reg', [
        'add',
        _key,
        '/v',
        _name,
        '/t',
        'REG_SZ',
        '/d',
        '"$exe"',
        '/f',
      ]);
    } else {
      await Process.run('reg', ['delete', _key, '/v', _name, '/f']);
    }
  }
}
