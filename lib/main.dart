import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/window_service.dart';
import 'providers/config_provider.dart';
import 'providers/focus_provider.dart';
import 'providers/schedule_provider.dart';
import 'toolbox/drop_hub_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 先读配置，再建窗口：窗口位置依赖上次保存的坐标。
  final config = ConfigProvider();
  final focus = FocusProvider();
  final schedule = ScheduleProvider();
  final dropHub = DropHubService();
  await config.load();
  await focus.load();
  await schedule.load();
  await dropHub.init();

  await WindowService.instance.setupPetWindow(position: config.position);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ConfigProvider>.value(value: config),
        ChangeNotifierProvider<FocusProvider>.value(value: focus),
        ChangeNotifierProvider<ScheduleProvider>.value(value: schedule),
        ChangeNotifierProvider<DropHubService>.value(value: dropHub),
      ],
      child: const FeiyangPetApp(),
    ),
  );
}
