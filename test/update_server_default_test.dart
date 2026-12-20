import 'package:feiyang_pet/providers/config_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('更新服务器默认主地址使用 HTTPS 域名', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final config = ConfigProvider();
    await config.load();
    expect(config.updateServerUrl, 'https://feiyangup.misakamikoto.com.cn');
    expect(
      ConfigProvider.kDefaultUpdateServerUrl,
      'https://feiyangup.misakamikoto.com.cn',
    );
    config.dispose();
  });

  test('旧版保存过的局域网默认地址自动迁移到新主服务器域名并持久化', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('update.serverUrl', 'http://192.168.10.35:8787/');
    final config = ConfigProvider();
    await config.load();
    expect(config.updateServerUrl, 'https://feiyangup.misakamikoto.com.cn');
    expect(
      prefs.getString('update.serverUrl'),
      'https://feiyangup.misakamikoto.com.cn',
    );
    config.dispose();
  });

  test('用户自定义的其他更新服务器地址保持不变', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'update.serverUrl',
      'https://updates.example.com:9443',
    );
    final config = ConfigProvider();
    await config.load();
    expect(config.updateServerUrl, 'https://updates.example.com:9443');
    expect(
      prefs.getString('update.serverUrl'),
      'https://updates.example.com:9443',
    );
    config.dispose();
  });
}
