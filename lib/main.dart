import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/window_service.dart';
import 'providers/config_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 先读配置，再建窗口：窗口位置依赖上次保存的坐标。
  final config = ConfigProvider();
  await config.load();

  await WindowService.instance.setupPetWindow(position: config.position);

  runApp(
    ChangeNotifierProvider<ConfigProvider>.value(
      value: config,
      child: const FeiyangPetApp(),
    ),
  );
}
